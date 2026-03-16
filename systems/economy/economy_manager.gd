extends Node
## Economy system orchestrator. Autoloaded singleton.
## Manages player gold, cargo hold, per-port economies, and the NPC economy tick.

const STARTING_GOLD: int = 500
const CARGO_CAPACITY: int = 120  # tons
const NPC_TICK_INTERVAL: float = 30.0  # seconds
const RECOVERY_PER_TICK: int = 2  # stock units recovered toward midpoint

# Number of goods each port stocks (random range)
const MIN_PORT_GOODS: int = 4
const MAX_PORT_GOODS: int = 8

# Port-to-faction mapping for reputation price modifiers
const PORT_FACTIONS: Dictionary = {
	"san_miguel": "spain", "havana": "spain", "cartagena": "spain",
	"port_royal": "england", "nassau": "england",
	"bridgetown": "netherlands", "maracaibo": "netherlands",
	"tortuga": "pirates",
}

# Price modifier per reputation tier (index = tier 0..7)
const REPUTATION_PRICE_MODIFIERS: Array[float] = [
	1.50, 1.30, 1.15, 1.00, 0.95, 0.90, 0.85, 0.80
]

var player_gold: int = STARTING_GOLD:
	set(value):
		if value != player_gold:
			player_gold = value
			GameEvents.gold_changed.emit(player_gold)
## cargo: Dictionary  good_id -> quantity (int)
var cargo: Dictionary = {}
var cargo_weight_used: int = 0
## Weight reserved by provisions (updated by ShipManager each frame).
var provisions_weight: int = 30

## good_id -> TradeGood resource
var goods_catalog: Dictionary = {}
## port_id -> PortEconomy
var port_economies: Dictionary = {}

## The port the player is currently docked at, or "" if at sea.
var _current_port_id: String = ""
var _npc_tick_timer: Timer
var _world_seed: int = 0


func _ready() -> void:
	_load_goods_catalog()
	_setup_npc_timer()

	# Subscribe to signals
	GameEvents.player_docked.connect(_on_player_docked)
	GameEvents.player_departed.connect(_on_player_departed)
	GameEvents.reputation_changed.connect(_on_reputation_changed)

	# Defer port economy initialization to let WorldGenerator finish
	call_deferred("_initialize_port_economies")


## Load all TradeGood resources from data/goods/
func _load_goods_catalog() -> void:
	var goods_dir := "res://data/goods/"
	var dir := DirAccess.open(goods_dir)
	if not dir:
		push_warning("EconomyManager: Could not open goods directory: %s" % goods_dir)
		return

	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if file_name.ends_with(".tres"):
			var resource := load(goods_dir + file_name)
			if resource is TradeGood:
				goods_catalog[resource.good_id] = resource
		file_name = dir.get_next()
	dir.list_dir_end()

	print("EconomyManager: Loaded %d trade goods" % goods_catalog.size())


## Initialize port economies. Each port gets a random selection of goods with random stock.
func _initialize_port_economies() -> void:
	# Get the world seed from the WorldGenerator for deterministic assignment
	var world_node := get_tree().current_scene
	if world_node and world_node.has_method("get") and "world_seed" in world_node:
		_world_seed = world_node.world_seed
	else:
		_world_seed = 42

	# Find all port nodes in the scene tree
	var ports_parent := get_tree().current_scene.get_node_or_null("Ports")
	if not ports_parent:
		push_warning("EconomyManager: Ports node not found. Will initialize on first dock.")
		return

	var rng := RandomNumberGenerator.new()
	var all_good_ids: Array = goods_catalog.keys()

	for port_node in ports_parent.get_children():
		if not port_node.has_method("get") or not "port_id" in port_node:
			continue

		var port_id: String = port_node.port_id
		if port_id.is_empty():
			continue

		# Create a deterministic seed per port
		rng.seed = hash(str(_world_seed) + port_id)

		var port_econ := PortEconomy.new(port_id)
		port_econ.faction_id = PORT_FACTIONS.get(port_id, "")
		var num_goods := rng.randi_range(MIN_PORT_GOODS, MAX_PORT_GOODS)
		num_goods = mini(num_goods, all_good_ids.size())

		# Shuffle a copy of good IDs using port-specific RNG
		var shuffled_ids := all_good_ids.duplicate()
		for i in range(shuffled_ids.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp = shuffled_ids[i]
			shuffled_ids[i] = shuffled_ids[j]
			shuffled_ids[j] = tmp

		# Assign goods with random starting stock
		for i in range(num_goods):
			var good_id: String = shuffled_ids[i]
			var starting_stock := rng.randi_range(15, 85)
			port_econ.add_good(good_id, starting_stock)

		port_economies[port_id] = port_econ

	print("EconomyManager: Initialized economies for %d ports" % port_economies.size())


## Setup the NPC economy tick timer.
func _setup_npc_timer() -> void:
	_npc_tick_timer = Timer.new()
	_npc_tick_timer.wait_time = NPC_TICK_INTERVAL
	_npc_tick_timer.autostart = true
	_npc_tick_timer.timeout.connect(_on_npc_tick)
	add_child(_npc_tick_timer)


## NPC economy tick: drift all port stocks toward equilibrium.
func _on_npc_tick() -> void:
	for port_id in port_economies:
		var port_econ: PortEconomy = port_economies[port_id]
		port_econ.tick_recovery(RECOVERY_PER_TICK)

		# Emit price updates for the port the player is currently at
		if port_id == _current_port_id:
			_emit_price_updates(port_id)


## Emit price_updated signals for all goods at a port.
func _emit_price_updates(port_id: String) -> void:
	var port_econ: PortEconomy = port_economies.get(port_id)
	if not port_econ:
		return
	for good_id in port_econ.stocks:
		var trade_good: TradeGood = goods_catalog.get(good_id)
		if trade_good:
			var price := port_econ.calculate_price(trade_good)
			GameEvents.price_updated.emit(port_id, good_id, price)


# --- Player Actions ---

## Buy a quantity of a good from the current port.
## Returns the number actually bought (may be 0 if can't afford, cargo full, etc.)
func buy_good(good_id: String, quantity: int) -> int:
	if _current_port_id.is_empty():
		return 0

	var trade_good: TradeGood = goods_catalog.get(good_id)
	if not trade_good:
		return 0

	var port_econ: PortEconomy = port_economies.get(_current_port_id)
	if not port_econ:
		return 0

	# Check stock availability
	var available_stock := port_econ.get_stock(good_id)
	if available_stock <= 0:
		return 0

	# Limit by what's in stock
	var actual_qty := mini(quantity, available_stock)

	# Limit by cargo capacity (weight)
	var weight_per_unit: int = trade_good.weight
	var remaining_capacity := get_remaining_capacity()
	var max_by_weight := remaining_capacity / weight_per_unit
	actual_qty = mini(actual_qty, max_by_weight)

	if actual_qty <= 0:
		return 0

	# Calculate total cost (price at current stock level, per unit)
	var total_cost: int = 0
	for i in range(actual_qty):
		# Recalculate price each unit since stock changes
		var unit_price := port_econ.calculate_price(trade_good)
		total_cost += ceili(unit_price)
		# Check if player can afford this unit
		if total_cost > player_gold:
			total_cost -= ceili(unit_price)
			actual_qty = i
			break
		port_econ.buy_stock(good_id, 1)

	if actual_qty <= 0:
		return 0

	# Deduct gold
	player_gold -= total_cost

	# Add to cargo
	cargo[good_id] = cargo.get(good_id, 0) + actual_qty
	_recalculate_cargo_weight()

	# Emit signals
	GameEvents.trade_completed.emit(_current_port_id, good_id, actual_qty, true)
	GameEvents.cargo_changed.emit(cargo.duplicate())
	_emit_price_updates(_current_port_id)

	return actual_qty


## Sell a quantity of a good to the current port.
## Returns the number actually sold.
func sell_good(good_id: String, quantity: int) -> int:
	if _current_port_id.is_empty():
		return 0

	var trade_good: TradeGood = goods_catalog.get(good_id)
	if not trade_good:
		return 0

	var port_econ: PortEconomy = port_economies.get(_current_port_id)
	if not port_econ:
		return 0

	# Check player has this good
	var player_qty: int = cargo.get(good_id, 0)
	if player_qty <= 0:
		return 0

	var actual_qty := mini(quantity, player_qty)

	# Sell one unit at a time, accumulating gold at current price
	# Price is calculated BEFORE stock mutation (matching buy_good behavior)
	var total_earned: int = 0
	for i in range(actual_qty):
		var unit_price := port_econ.calculate_price(trade_good)
		var sold := port_econ.sell_stock(good_id, 1)
		if sold == 0:
			actual_qty = i
			break
		total_earned += floori(unit_price)

	if actual_qty <= 0:
		return 0

	# Add gold
	player_gold += total_earned

	# Remove from cargo
	cargo[good_id] = cargo.get(good_id, 0) - actual_qty
	if cargo[good_id] <= 0:
		cargo.erase(good_id)
	_recalculate_cargo_weight()

	# Emit signals
	GameEvents.trade_completed.emit(_current_port_id, good_id, actual_qty, false)
	GameEvents.cargo_changed.emit(cargo.duplicate())
	_emit_price_updates(_current_port_id)

	return actual_qty


## Recalculate the total weight of all cargo.
func _recalculate_cargo_weight() -> void:
	cargo_weight_used = 0
	for good_id in cargo:
		var trade_good: TradeGood = goods_catalog.get(good_id)
		if trade_good:
			cargo_weight_used += trade_good.weight * cargo[good_id]


## Remove cargo without selling (used by quest delivery consumption).
func remove_cargo(good_id: String, quantity: int) -> void:
	var current: int = cargo.get(good_id, 0)
	var removed := mini(quantity, current)
	if removed <= 0:
		return
	cargo[good_id] = current - removed
	if cargo[good_id] <= 0:
		cargo.erase(good_id)
	_recalculate_cargo_weight()
	GameEvents.cargo_changed.emit(cargo.duplicate())


## Returns the total cargo capacity (from ShipManager if available, else default).
func get_cargo_capacity() -> int:
	var ship_mgr := get_node_or_null("/root/ShipManager")
	if ship_mgr and ship_mgr.current_stats:
		return ship_mgr.current_stats.cargo_capacity
	return CARGO_CAPACITY


## Returns the remaining cargo capacity in tons (accounts for provisions weight).
func get_remaining_capacity() -> int:
	return get_cargo_capacity() - cargo_weight_used - provisions_weight


## Returns true if the player can buy at least one unit of this good.
func can_buy(good_id: String) -> bool:
	var trade_good: TradeGood = goods_catalog.get(good_id)
	if not trade_good:
		return false
	var port_econ: PortEconomy = port_economies.get(_current_port_id)
	if not port_econ:
		return false
	var stock := port_econ.get_stock(good_id)
	if stock <= 0:
		return false
	var price := ceili(port_econ.calculate_price(trade_good))
	if price > player_gold:
		return false
	if trade_good.weight > get_remaining_capacity():
		return false
	return true


## Returns true if the player has at least one unit of this good to sell.
func can_sell(good_id: String) -> bool:
	return cargo.get(good_id, 0) > 0


# --- Signal Handlers ---

func _on_player_docked(port_id: String) -> void:
	_current_port_id = port_id
	# Ensure the port economy exists (safety net)
	if not port_economies.has(port_id):
		push_warning("EconomyManager: No economy data for port '%s'" % port_id)
		return


func _on_player_departed(port_id: String) -> void:
	# Snapshot prices for trend tracking before leaving
	var port_econ: PortEconomy = port_economies.get(port_id)
	if port_econ:
		port_econ.snapshot_prices(goods_catalog)
	_current_port_id = ""


## Get the current port's economy (or null if not docked).
func get_current_port_economy() -> PortEconomy:
	if _current_port_id.is_empty():
		return null
	return port_economies.get(_current_port_id)


## Get a specific port's economy by ID.
func get_port_economy(port_id: String) -> PortEconomy:
	return port_economies.get(port_id)


func _on_reputation_changed(faction_id: String, _old_tier: int, new_tier: int) -> void:
	var modifier: float = REPUTATION_PRICE_MODIFIERS[clampi(new_tier, 0, 7)]
	for port_id in port_economies:
		var port_econ: PortEconomy = port_economies[port_id]
		if port_econ.faction_id == faction_id:
			port_econ.reputation_modifier = modifier
	# Refresh prices at current port if it belongs to the affected faction
	if not _current_port_id.is_empty():
		var current_econ: PortEconomy = port_economies.get(_current_port_id)
		if current_econ and current_econ.faction_id == faction_id:
			_emit_price_updates(_current_port_id)

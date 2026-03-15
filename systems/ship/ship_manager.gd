extends Node
## ShipManager — autoload singleton for ship state management.
## Manages hull sections, sail condition, damage/repair, crew, provisions,
## and applies stat modifiers to the ship node each frame.

# --- Ship type definitions ---
var ship_types: Dictionary = {}

# --- Current ship stats (base values from ShipStats resource) ---
var current_stats: ShipStats
var base_max_speed: float = 0.0
var base_acceleration: float = 0.0
var base_turn_speed: float = 0.0

# --- Hull sections ---
# Each section has HP from 0 to section_max (hull_max / 4).
var hull_sections: Dictionary = {
	"bow": 0.0,
	"port": 0.0,
	"starboard": 0.0,
	"stern": 0.0,
}
var section_max: float = 0.0

# --- Sail condition (0-100%) ---
var sail_condition: float = 100.0

# --- Crew & Provisions ---
var crew: CrewManager
var provisions: Provisions

# Gold delegates to EconomyManager (single source of truth for all gold).
var gold: int:
	get:
		var econ := get_node_or_null("/root/EconomyManager")
		return econ.player_gold if econ else 0
	set(value):
		var econ := get_node_or_null("/root/EconomyManager")
		if econ:
			econ.player_gold = value

# --- Docking state ---
var is_docked: bool = false
var docked_port_id: String = ""

# --- Timers ---
var _morale_timer: float = 0.0
const MORALE_TICK_INTERVAL: float = 10.0  # seconds between morale ticks

var _starvation_timer: float = 0.0
var _starvation_morale_timer: float = 0.0
const STARVATION_INTERVAL: float = 30.0  # seconds between crew deaths from starvation

# --- Ship node reference ---
var _ship_node: CharacterBody2D

# --- RNG for storm damage ---
var _rng: RandomNumberGenerator


func _ready() -> void:
	_rng = RandomNumberGenerator.new()
	_rng.randomize()

	_define_ship_types()

	crew = CrewManager.new()
	provisions = Provisions.new()

	# Start with a Sloop
	switch_ship("Sloop")

	# Connect to GameEvents
	GameEvents.weather_event_started.connect(_on_weather_event_started)
	GameEvents.player_docked.connect(_on_player_docked)
	GameEvents.player_departed.connect(_on_player_departed)


func _define_ship_types() -> void:
	var sloop := ShipStats.new()
	sloop.ship_type = "Sloop"
	sloop.max_speed = 250.0
	sloop.acceleration = 120.0
	sloop.turn_speed = 2.0
	sloop.cargo_capacity = 80
	sloop.hull_max = 100.0
	sloop.crew_capacity = 20
	sloop.description = "A nimble single-masted vessel. Fast and maneuverable, ideal for scouting and light trade."
	ship_types["Sloop"] = sloop

	var brigantine := ShipStats.new()
	brigantine.ship_type = "Brigantine"
	brigantine.max_speed = 200.0
	brigantine.acceleration = 80.0
	brigantine.turn_speed = 1.2
	brigantine.cargo_capacity = 150
	brigantine.hull_max = 180.0
	brigantine.crew_capacity = 40
	brigantine.description = "A two-masted merchant vessel. Good balance of speed and cargo capacity."
	ship_types["Brigantine"] = brigantine

	var frigate := ShipStats.new()
	frigate.ship_type = "Frigate"
	frigate.max_speed = 160.0
	frigate.acceleration = 50.0
	frigate.turn_speed = 0.8
	frigate.cargo_capacity = 200
	frigate.hull_max = 300.0
	frigate.crew_capacity = 60
	frigate.description = "A heavy warship. Slow but durable with massive cargo holds."
	ship_types["Frigate"] = frigate


## Switch to a new ship type, resetting hull and stats.
func switch_ship(type_name: String) -> void:
	if not ship_types.has(type_name):
		push_warning("ShipManager: Unknown ship type '%s'" % type_name)
		return

	current_stats = ship_types[type_name]
	base_max_speed = current_stats.max_speed
	base_acceleration = current_stats.acceleration
	base_turn_speed = current_stats.turn_speed

	# Reset hull sections to full
	section_max = current_stats.hull_max / 4.0
	for section in hull_sections.keys():
		hull_sections[section] = section_max

	# Reset sail condition
	sail_condition = 100.0

	# Setup crew for this ship type
	crew.setup(current_stats.crew_capacity)

	# Setup provisions
	provisions.setup(30.0)

	# Reset timers
	_morale_timer = 0.0
	_starvation_timer = 0.0
	_starvation_morale_timer = 0.0

	# Emit initial signals
	GameEvents.crew_count_changed.emit(crew.current_crew, crew.max_crew)
	GameEvents.crew_morale_changed.emit(crew.current_tier)


func _process(delta: float) -> void:
	_ensure_ship_reference()
	_tick_morale(delta)
	_tick_provisions(delta)
	_tick_starvation(delta)
	_apply_modifiers()
	_sync_provisions_weight()


func _ensure_ship_reference() -> void:
	if not is_instance_valid(_ship_node):
		_ship_node = get_tree().get_first_node_in_group("ship")


## Apply speed/turn modifiers to the ship node based on sail condition,
## morale, and navigator skill.
func _apply_modifiers() -> void:
	if not is_instance_valid(_ship_node):
		return

	# Sail factor: damaged sails reduce max speed
	var sail_factor := sail_condition / 100.0

	# Morale factor
	var morale_factor := crew.get_morale_speed_factor()

	# Navigator bonus: each skill point above 5 adds 2% turn speed,
	# each below 5 subtracts 2%.
	var nav_skill := crew.get_navigator_skill()
	var nav_bonus := 1.0 + (nav_skill - 5) * 0.02

	# Team 6 modifications to ship.gd exports
	_ship_node.max_speed = base_max_speed * sail_factor * morale_factor
	_ship_node.acceleration = base_acceleration * morale_factor
	_ship_node.turn_speed = base_turn_speed * nav_bonus


func _tick_morale(delta: float) -> void:
	_morale_timer += delta
	if _morale_timer < MORALE_TICK_INTERVAL:
		return
	_morale_timer -= MORALE_TICK_INTERVAL

	var amount: float
	if is_docked:
		amount = 2.0  # recover morale when docked
	else:
		amount = -1.0  # decay at sea

	var tier_changed := crew.adjust_morale(amount)
	if tier_changed:
		GameEvents.crew_morale_changed.emit(crew.current_tier)


func _tick_provisions(delta: float) -> void:
	if is_docked:
		return  # no consumption while docked

	var events := provisions.tick(delta)
	if events.low:
		GameEvents.provisions_low.emit(int(provisions.days_remaining))
	if events.depleted:
		GameEvents.provisions_depleted.emit()


func _tick_starvation(delta: float) -> void:
	if not provisions.is_depleted():
		_starvation_timer = 0.0
		_starvation_morale_timer = 0.0
		return

	_starvation_timer += delta
	_starvation_morale_timer += delta

	# Morale penalty every tick interval (accumulator drain, not fmod)
	if _starvation_morale_timer >= MORALE_TICK_INTERVAL:
		_starvation_morale_timer -= MORALE_TICK_INTERVAL
		var tier_changed := crew.adjust_morale(-5.0)
		if tier_changed:
			GameEvents.crew_morale_changed.emit(crew.current_tier)

	# Crew deaths from starvation
	if _starvation_timer >= STARVATION_INTERVAL:
		_starvation_timer -= STARVATION_INTERVAL
		crew.lose_crew(1)
		GameEvents.crew_count_changed.emit(crew.current_crew, crew.max_crew)


## Keep EconomyManager's provisions_weight in sync with actual provisions.
func _sync_provisions_weight() -> void:
	var econ := get_node_or_null("/root/EconomyManager")
	if econ:
		econ.provisions_weight = int(ceilf(provisions.days_remaining))


# === Damage / Repair ===

## Apply damage to a specific hull section.
func apply_damage(section: String, amount: float) -> void:
	if not hull_sections.has(section):
		push_warning("ShipManager: Unknown hull section '%s'" % section)
		return
	amount = maxf(amount, 0.0)

	var actual := minf(amount, hull_sections[section])
	hull_sections[section] = maxf(hull_sections[section] - actual, 0.0)
	GameEvents.ship_damaged.emit(section, actual)


## Apply damage to sails.
func apply_sail_damage(amount: float) -> void:
	amount = maxf(amount, 0.0)
	var before := sail_condition
	sail_condition = clampf(sail_condition - amount, 0.0, 100.0)
	var actual := before - sail_condition
	if actual > 0.0:
		GameEvents.ship_damaged.emit("sails", actual)


## Repair a hull section. Returns gold spent.
func repair_section(section: String) -> int:
	if not hull_sections.has(section):
		return 0
	if not is_docked:
		return 0

	var missing: float = section_max - hull_sections[section]
	if missing <= 0.0:
		return 0

	var hp_before: float = hull_sections[section]
	var cost := int(ceilf(missing)) * 2  # 2 gold per HP
	if gold < cost:
		# Repair what we can afford
		var affordable_hp := floorf(float(gold) / 2.0)
		if affordable_hp <= 0.0:
			return 0
		cost = int(affordable_hp) * 2
		hull_sections[section] = minf(hull_sections[section] + affordable_hp, section_max)
	else:
		hull_sections[section] = section_max

	var repaired_amount: float = hull_sections[section] - hp_before
	gold -= cost
	GameEvents.ship_repaired.emit(section, repaired_amount)
	return cost


## Repair sails. Returns gold spent.
func repair_sails() -> int:
	if not is_docked:
		return 0

	var missing := 100.0 - sail_condition
	if missing <= 0.0:
		return 0

	var sail_before := sail_condition
	var cost := int(ceilf(missing)) * 3  # 3 gold per %
	if gold < cost:
		var affordable_pct := floorf(float(gold) / 3.0)
		if affordable_pct <= 0.0:
			return 0
		cost = int(affordable_pct) * 3
		sail_condition = minf(sail_condition + affordable_pct, 100.0)
	else:
		sail_condition = 100.0

	var repaired_amount := sail_condition - sail_before
	gold -= cost
	GameEvents.ship_repaired.emit("sails", repaired_amount)
	return cost


## Restock provisions at port. Returns days purchased.
func restock_provisions(days: float) -> float:
	if not is_docked:
		return 0.0

	var purchased := provisions.restock(days, gold)
	if purchased > 0.0:
		gold -= provisions.get_restock_cost(purchased)
	return purchased


# === Hull helpers ===

func get_total_hull() -> float:
	var total := 0.0
	for section in hull_sections.values():
		total += section
	return total


func get_total_hull_max() -> float:
	return section_max * 4.0


func get_hull_percentage() -> float:
	var max_hull := get_total_hull_max()
	if max_hull <= 0.0:
		return 0.0
	return get_total_hull() / max_hull * 100.0


# === Signal handlers ===

func _on_weather_event_started(event_type: String) -> void:
	if event_type == "storm" and not is_docked:
		# Random section takes 10-25 damage
		var sections := hull_sections.keys()
		var target_section: String = sections[_rng.randi_range(0, sections.size() - 1)]
		var hull_damage := _rng.randf_range(10.0, 25.0)
		apply_damage(target_section, hull_damage)

		# Sails take 5-15% damage
		var sail_damage := _rng.randf_range(5.0, 15.0)
		apply_sail_damage(sail_damage)


func _on_player_docked(port_id: String) -> void:
	is_docked = true
	docked_port_id = port_id


func _on_player_departed(_port_id: String) -> void:
	is_docked = false
	docked_port_id = ""


# === Debug ===

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F3:
			_debug_apply_damage()
		elif event.keycode == KEY_F4:
			# Debug: switch ship type (cycle through types)
			_debug_cycle_ship()


func _debug_apply_damage() -> void:
	var sections := hull_sections.keys()
	var target: String = sections[_rng.randi_range(0, sections.size() - 1)]
	var amount := _rng.randf_range(10.0, 25.0)
	apply_damage(target, amount)
	apply_sail_damage(_rng.randf_range(5.0, 15.0))
	print("DEBUG [ShipManager]: Damaged %s for %.1f HP, sails now %.1f%%" % [target, amount, sail_condition])


func _debug_cycle_ship() -> void:
	var types := ship_types.keys()
	var current_index := types.find(current_stats.ship_type)
	var next_index := (current_index + 1) % types.size()
	var next_type: String = types[next_index]
	switch_ship(next_type)
	print("DEBUG [ShipManager]: Switched to %s" % next_type)

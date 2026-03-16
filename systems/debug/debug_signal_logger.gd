class_name DebugSignalLogger
extends RefCounted
## Connects to all 22 GameEvents signals and maintains a ring buffer
## of the most recent 50 entries for display in the Signals tab.

const MAX_ENTRIES: int = 50

## Ring buffer of signal log entries (newest first).
var _entries: Array = []

## Pause toggle — when true, new signals are not recorded.
var _paused: bool = false


## Connect to all 22 GameEvents signals.
func connect_all() -> void:
	var ge := _get_game_events()
	if not ge:
		return

	# Navigation
	ge.player_docked.connect(_on_signal_1.bind("player_docked"))
	ge.player_departed.connect(_on_signal_1.bind("player_departed"))
	ge.player_moved.connect(_on_signal_2.bind("player_moved"))

	# Exploration
	ge.tile_revealed.connect(_on_signal_1.bind("tile_revealed"))
	ge.port_discovered.connect(_on_signal_1.bind("port_discovered"))
	ge.region_entered.connect(_on_signal_1.bind("region_entered"))

	# Economy
	ge.gold_changed.connect(_on_signal_1.bind("gold_changed"))
	ge.trade_completed.connect(_on_trade_completed)
	ge.cargo_changed.connect(_on_signal_1.bind("cargo_changed"))
	ge.price_updated.connect(_on_signal_3.bind("price_updated"))

	# Quests
	ge.quest_available.connect(_on_signal_2.bind("quest_available"))
	ge.quest_accepted.connect(_on_signal_1.bind("quest_accepted"))
	ge.quest_objective_completed.connect(_on_signal_2.bind("quest_objective_completed"))
	ge.quest_completed.connect(_on_signal_1.bind("quest_completed"))
	ge.quest_failed.connect(_on_signal_1.bind("quest_failed"))

	# Factions
	ge.reputation_changed.connect(_on_signal_3.bind("reputation_changed"))

	# Wind & Weather
	ge.wind_changed.connect(_on_signal_2.bind("wind_changed"))
	ge.weather_changed.connect(_on_signal_2.bind("weather_changed"))
	ge.weather_event_started.connect(_on_signal_1.bind("weather_event_started"))
	ge.weather_event_ended.connect(_on_signal_1.bind("weather_event_ended"))

	# Ship & Crew
	ge.ship_damaged.connect(_on_signal_2.bind("ship_damaged"))
	ge.ship_repaired.connect(_on_signal_2.bind("ship_repaired"))
	ge.crew_morale_changed.connect(_on_signal_1.bind("crew_morale_changed"))
	ge.crew_count_changed.connect(_on_signal_2.bind("crew_count_changed"))
	ge.provisions_low.connect(_on_signal_1.bind("provisions_low"))
	ge.provisions_depleted.connect(_on_signal_0.bind("provisions_depleted"))


func _get_game_events() -> Node:
	# GameEvents is an autoload at /root/GameEvents
	var tree := Engine.get_main_loop() as SceneTree
	if tree:
		return tree.root.get_node_or_null("GameEvents")
	return null


# --- Signal handlers for various arities ---

func _on_signal_0(sig_name: String) -> void:
	_record(sig_name, "")


func _on_signal_1(arg1: Variant, sig_name: String) -> void:
	_record(sig_name, str(arg1))


func _on_signal_2(arg1: Variant, arg2: Variant, sig_name: String) -> void:
	_record(sig_name, "%s, %s" % [str(arg1), str(arg2)])


func _on_signal_3(arg1: Variant, arg2: Variant, arg3: Variant, sig_name: String) -> void:
	_record(sig_name, "%s, %s, %s" % [str(arg1), str(arg2), str(arg3)])


func _on_trade_completed(port_id: String, good_id: String, quantity: int, is_buy: bool) -> void:
	var action: String = "buy" if is_buy else "sell"
	_record("trade_completed", "%s, %s, %d, %s" % [port_id, good_id, quantity, action])


func _record(signal_name: String, args: String) -> void:
	if _paused:
		return

	var entry := {
		"signal_name": signal_name,
		"args": args,
		"time": Time.get_ticks_msec() / 1000.0,
	}
	_entries.push_front(entry)

	# Trim ring buffer
	while _entries.size() > MAX_ENTRIES:
		_entries.pop_back()


## Toggle pause state.
func toggle_pause() -> void:
	_paused = not _paused


## Clear all logged entries.
func clear() -> void:
	_entries.clear()


## Return all entries (newest first).
func get_entries() -> Array:
	return _entries


## Whether logging is currently paused.
func is_paused() -> bool:
	return _paused

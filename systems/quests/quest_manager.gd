extends Node
## Autoload singleton managing quest lifecycle.
## Loads quest definitions from JSON, tracks state, evaluates objectives,
## and grants rewards. Communicates exclusively through GameEvents signals.

enum QuestState { AVAILABLE, ACTIVE, COMPLETED, FAILED }

const QUEST_DATA_PATH := "res://data/quests/"

# quest_id -> QuestDefinition
var _definitions: Dictionary = {}

# quest_id -> QuestState
var _quest_states: Dictionary = {}

# quest_id -> { objective_id: current_progress (int) }
var _quest_progress: Dictionary = {}

# Ports the player has visited (for explore objectives tracking)
var _visited_ports: Dictionary = {}  # port_id -> true

# Ports visited BEFORE a quest was accepted (for explore quests,
# only new discoveries after acceptance count)
var _ports_at_accept: Dictionary = {}  # quest_id -> Dictionary of port_ids

# Simple cargo tracking (updated via trade_completed signals).
# In Phase 3 this will be replaced by the economy system's real cargo.
var _cargo: Dictionary = {}  # good_id -> quantity

# The port the player is currently docked at (empty if sailing)
var _current_port: String = ""

# Gold is stored in EconomyManager (single source of truth)


func _ready() -> void:
	_load_all_quests()
	_connect_signals()
	print("QuestManager: loaded %d quest definitions" % _definitions.size())


func _unhandled_input(event: InputEvent) -> void:
	# F2: debug add test cargo for testing delivery quests
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F2:
			_debug_add_cargo()


# --- Public API (read-only, for UI) ---

func get_definition(quest_id: String) -> QuestDefinition:
	return _definitions.get(quest_id, null)


func get_state(quest_id: String) -> QuestState:
	return _quest_states.get(quest_id, QuestState.AVAILABLE)


func get_progress(quest_id: String) -> Dictionary:
	return _quest_progress.get(quest_id, {})


func get_active_quests() -> Array[String]:
	var result: Array[String] = []
	for quest_id in _quest_states:
		if _quest_states[quest_id] == QuestState.ACTIVE:
			result.append(quest_id)
	return result


func get_completed_quests() -> Array[String]:
	var result: Array[String] = []
	for quest_id in _quest_states:
		if _quest_states[quest_id] == QuestState.COMPLETED:
			result.append(quest_id)
	return result


func get_available_quests_at_port(port_id: String) -> Array[String]:
	var result: Array[String] = []
	for quest_id in _definitions:
		var defn: QuestDefinition = _definitions[quest_id]
		if defn.available_at != port_id:
			continue
		if _quest_states.has(quest_id):
			continue  # already accepted, completed, or failed
		if not _check_prerequisites(defn):
			continue
		result.append(quest_id)
	return result


func get_gold() -> int:
	var econ := get_node_or_null("/root/EconomyManager")
	return econ.player_gold if econ else 0


func get_cargo() -> Dictionary:
	return _cargo.duplicate()


func get_objective_progress_text(quest_id: String, objective: Dictionary) -> String:
	var progress: Dictionary = _quest_progress.get(quest_id, {})
	var obj_id: String = objective.get("id", "")
	var current: int = progress.get(obj_id, 0)
	var required: int = objective.get("quantity", 0)
	return "%s (%d/%d)" % [objective.get("description", ""), current, required]


# --- Quest Actions ---

func accept_quest(quest_id: String) -> bool:
	var defn: QuestDefinition = _definitions.get(quest_id, null)
	if not defn:
		push_warning("QuestManager: cannot accept unknown quest '%s'" % quest_id)
		return false

	if _quest_states.has(quest_id):
		push_warning("QuestManager: quest '%s' already in state %s" % [quest_id, _quest_states[quest_id]])
		return false

	if not _check_prerequisites(defn):
		push_warning("QuestManager: prerequisites not met for '%s'" % quest_id)
		return false

	# Initialize state and progress
	_quest_states[quest_id] = QuestState.ACTIVE
	_quest_progress[quest_id] = {}
	for objective in defn.objectives:
		_quest_progress[quest_id][objective["id"]] = 0

	# For explore quests, snapshot currently visited ports
	_ports_at_accept[quest_id] = _visited_ports.duplicate()

	GameEvents.quest_accepted.emit(quest_id)
	print("QuestManager: accepted quest '%s' — %s" % [quest_id, defn.title])
	return true


# --- Signal Handlers ---

func _connect_signals() -> void:
	GameEvents.player_docked.connect(_on_player_docked)
	GameEvents.player_departed.connect(_on_player_departed)
	GameEvents.trade_completed.connect(_on_trade_completed)
	GameEvents.port_discovered.connect(_on_port_discovered)


func _on_player_docked(port_id: String) -> void:
	_current_port = port_id

	# Track visited ports
	if not _visited_ports.has(port_id):
		_visited_ports[port_id] = true

	# Check delivery objectives for active quests
	_check_delivery_objectives(port_id)

	# Notify UI about available quests at this port
	var available := get_available_quests_at_port(port_id)
	for quest_id in available:
		GameEvents.quest_available.emit(quest_id, port_id)


func _on_player_departed(_port_id: String) -> void:
	_current_port = ""


func _on_trade_completed(_port_id: String, good_id: String, quantity: int, is_buy: bool) -> void:
	# Update local cargo tracking
	if is_buy:
		_cargo[good_id] = _cargo.get(good_id, 0) + quantity
	else:
		_cargo[good_id] = maxi(_cargo.get(good_id, 0) - quantity, 0)
		if _cargo[good_id] == 0:
			_cargo.erase(good_id)


func _on_port_discovered(port_id: String) -> void:
	if not _visited_ports.has(port_id):
		_visited_ports[port_id] = true

	# Check explore objectives for active quests
	_check_explore_objectives(port_id)


# --- Objective Evaluation ---

func _check_delivery_objectives(port_id: String) -> void:
	for quest_id in get_active_quests():
		var defn: QuestDefinition = _definitions[quest_id]
		var progress: Dictionary = _quest_progress[quest_id]
		var all_complete := true

		for objective in defn.objectives:
			var obj_id: String = objective["id"]
			if objective["type"] != "deliver":
				# Check if non-delivery objectives are already done
				if progress.get(obj_id, 0) < objective.get("quantity", 0):
					all_complete = false
				continue

			var target_port: String = objective.get("target_port", "")
			if target_port != port_id:
				if progress.get(obj_id, 0) < objective.get("quantity", 0):
					all_complete = false
				continue

			var good_id: String = objective.get("good_id", "")
			var required: int = objective.get("quantity", 0)
			# Read cargo from EconomyManager if available, else shadow copy
			var econ := get_node_or_null("/root/EconomyManager")
			var have: int = econ.cargo.get(good_id, 0) if econ else _cargo.get(good_id, 0)

			if have >= required and progress.get(obj_id, 0) < required:
				# Consume cargo from EconomyManager
				if econ:
					econ.remove_cargo(good_id, required)
				# Also update shadow copy
				_cargo[good_id] = maxi(_cargo.get(good_id, 0) - required, 0)
				if _cargo[good_id] == 0:
					_cargo.erase(good_id)
				progress[obj_id] = required
				GameEvents.quest_objective_completed.emit(quest_id, obj_id)
				print("QuestManager: objective '%s' completed for quest '%s'" % [obj_id, quest_id])
			elif progress.get(obj_id, 0) < required:
				all_complete = false

		if all_complete:
			_complete_quest(quest_id)


func _check_explore_objectives(_port_id: String) -> void:
	for quest_id in get_active_quests():
		var defn: QuestDefinition = _definitions[quest_id]
		var progress: Dictionary = _quest_progress[quest_id]
		var all_complete := true

		for objective in defn.objectives:
			var obj_id: String = objective["id"]
			if objective["type"] != "explore":
				if progress.get(obj_id, 0) < objective.get("quantity", 0):
					all_complete = false
				continue

			var required: int = objective.get("quantity", 0)
			var old_progress: int = progress.get(obj_id, 0)

			# Count ports discovered AFTER quest acceptance
			var ports_before: Dictionary = _ports_at_accept.get(quest_id, {})
			var new_count: int = 0
			for visited_id in _visited_ports:
				if not ports_before.has(visited_id):
					new_count += 1

			progress[obj_id] = mini(new_count, required)

			if progress[obj_id] >= required:
				# Only emit completion signal once (when crossing the threshold)
				if old_progress < required:
					GameEvents.quest_objective_completed.emit(quest_id, obj_id)
					print("QuestManager: objective '%s' completed for quest '%s'" % [obj_id, quest_id])
			else:
				all_complete = false

		if all_complete:
			_complete_quest(quest_id)


func _complete_quest(quest_id: String) -> void:
	if _quest_states.get(quest_id) != QuestState.ACTIVE:
		return

	_quest_states[quest_id] = QuestState.COMPLETED
	var defn: QuestDefinition = _definitions[quest_id]

	# Grant gold reward via EconomyManager
	var econ := get_node_or_null("/root/EconomyManager")
	if econ:
		econ.player_gold += defn.gold_reward
	print("QuestManager: granted %d gold" % defn.gold_reward)

	# Grant reputation rewards via FactionManager
	var faction_mgr := _get_faction_manager()
	if faction_mgr:
		for faction_id in defn.reputation_rewards:
			faction_mgr.change_reputation(faction_id, float(defn.reputation_rewards[faction_id]))

	GameEvents.quest_completed.emit(quest_id)
	print("QuestManager: quest '%s' completed — %s" % [quest_id, defn.title])


# --- Prerequisites ---

func _check_prerequisites(defn: QuestDefinition) -> bool:
	# Check reputation requirements
	var faction_mgr := _get_faction_manager()
	if faction_mgr:
		for faction_id in defn.min_reputation:
			var required: float = defn.min_reputation[faction_id]
			if faction_mgr.get_reputation(faction_id) < required:
				return false

	# Check completed quest requirements
	for req_quest_id in defn.completed_quests:
		if _quest_states.get(req_quest_id) != QuestState.COMPLETED:
			return false

	return true


# --- Loading ---

func _load_all_quests() -> void:
	var dir := DirAccess.open(QUEST_DATA_PATH)
	if not dir:
		push_warning("QuestManager: cannot open quest data directory '%s'" % QUEST_DATA_PATH)
		return

	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.ends_with(".json"):
			_load_quest_file(QUEST_DATA_PATH + file_name)
		file_name = dir.get_next()
	dir.list_dir_end()


func _load_quest_file(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		push_warning("QuestManager: cannot open '%s'" % path)
		return

	var json_text := file.get_as_text()
	file.close()

	var json := JSON.new()
	var error := json.parse(json_text)
	if error != OK:
		push_warning("QuestManager: JSON parse error in '%s': %s" % [path, json.get_error_message()])
		return

	if not json.data is Dictionary:
		push_warning("QuestManager: expected JSON object in '%s'" % path)
		return
	var data: Dictionary = json.data
	var defn := QuestDefinition.from_json(data)
	if defn.id.is_empty():
		push_warning("QuestManager: quest in '%s' has no id" % path)
		return

	_definitions[defn.id] = defn


# --- Helpers ---

func _get_faction_manager() -> Node:
	return get_node_or_null("/root/FactionManager")


func _debug_add_cargo() -> void:
	var test_goods := ["rum", "silk", "spices", "timber", "cotton"]
	var econ := get_node_or_null("/root/EconomyManager")
	for good_id in test_goods:
		_cargo[good_id] = _cargo.get(good_id, 0) + 10
		if econ:
			econ.cargo[good_id] = econ.cargo.get(good_id, 0) + 10
	if econ:
		econ._recalculate_cargo_weight()
		GameEvents.cargo_changed.emit(econ.cargo.duplicate())
	print("QuestManager [DEBUG]: added 10 of each test good")

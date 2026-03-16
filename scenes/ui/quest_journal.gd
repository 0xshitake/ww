extends CanvasLayer
## Quest Journal UI — toggle with J key.
## Shows available quest offers when docked, active quests with progress,
## and completed quests. Also displays faction reputation.
## All controls built in _ready() using Godot default theme.

# --- Quest Offer Panel (shown when docked at port with available quests) ---
var _offer_panel: PanelContainer
var _offer_title: Label
var _offer_desc: Label
var _offer_rewards: Label
var _offer_faction_label: Label
var _offer_accept_btn: Button
var _offer_close_btn: Button
var _pending_offers: Array[String] = []  # queue of quest_ids to offer
var _current_offer: String = ""

# --- Journal Panel (toggled with J) ---
var _journal_panel: PanelContainer
var _journal_visible: bool = false
var _active_list: VBoxContainer
var _completed_list: VBoxContainer
var _faction_list: VBoxContainer

# --- Completion Notification ---
var _notify_label: Label
var _notify_timer: float = 0.0
const NOTIFY_DURATION: float = 3.0

# --- Gold Display (top-right) ---
var _gold_label: Label


func _ready() -> void:
	layer = 10  # render above HUD
	_create_offer_panel()
	_create_journal_panel()
	_create_notification()
	_create_gold_display()
	_connect_signals()


func _process(delta: float) -> void:
	# Update notification fade
	if _notify_timer > 0.0:
		_notify_timer -= delta
		if _notify_timer <= 0.0:
			_notify_label.visible = false
		elif _notify_timer < 1.0:
			_notify_label.modulate.a = _notify_timer
	# Journal is refreshed on toggle and signal events, not every frame


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_J:
			_toggle_journal()
		elif event.keycode == KEY_ESCAPE:
			if _journal_visible:
				_toggle_journal()
			elif _offer_panel.visible:
				_dismiss_offer()


# === Quest Offer Panel ===

func _create_offer_panel() -> void:
	_offer_panel = PanelContainer.new()
	_offer_panel.visible = false
	_offer_panel.custom_minimum_size = Vector2(420, 280)
	_offer_panel.anchors_preset = Control.PRESET_CENTER
	_offer_panel.z_index = 20
	add_child(_offer_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	_offer_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	# Header
	var header_label := Label.new()
	header_label.text = "QUEST AVAILABLE"
	header_label.add_theme_font_size_override("font_size", 14)
	header_label.add_theme_color_override("font_color", Color(0.8, 0.7, 0.3))
	header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(header_label)

	_offer_title = Label.new()
	_offer_title.add_theme_font_size_override("font_size", 22)
	_offer_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_offer_title)

	var sep := HSeparator.new()
	vbox.add_child(sep)

	_offer_faction_label = Label.new()
	_offer_faction_label.add_theme_font_size_override("font_size", 13)
	_offer_faction_label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.7))
	vbox.add_child(_offer_faction_label)

	_offer_desc = Label.new()
	_offer_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_offer_desc.add_theme_font_size_override("font_size", 15)
	_offer_desc.custom_minimum_size = Vector2(380, 0)
	vbox.add_child(_offer_desc)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 4)
	vbox.add_child(spacer)

	_offer_rewards = Label.new()
	_offer_rewards.add_theme_font_size_override("font_size", 14)
	_offer_rewards.add_theme_color_override("font_color", Color(0.4, 0.8, 0.4))
	vbox.add_child(_offer_rewards)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	vbox.add_child(btn_row)

	_offer_accept_btn = Button.new()
	_offer_accept_btn.text = "Accept"
	_offer_accept_btn.custom_minimum_size = Vector2(120, 36)
	_offer_accept_btn.pressed.connect(_on_accept_pressed)
	btn_row.add_child(_offer_accept_btn)

	_offer_close_btn = Button.new()
	_offer_close_btn.text = "Decline"
	_offer_close_btn.custom_minimum_size = Vector2(120, 36)
	_offer_close_btn.pressed.connect(_on_decline_pressed)
	btn_row.add_child(_offer_close_btn)


func _show_offer(quest_id: String) -> void:
	var quest_mgr := _get_quest_manager()
	if not quest_mgr:
		return
	var defn: QuestDefinition = quest_mgr.get_definition(quest_id)
	if not defn:
		return

	_current_offer = quest_id
	_offer_title.text = defn.title
	_offer_desc.text = defn.description

	# Faction display
	var faction_mgr := _get_faction_manager()
	var faction_display := defn.faction.capitalize()
	if faction_mgr:
		var faction: Faction = faction_mgr.get_faction(defn.faction)
		if faction:
			faction_display = faction.display_name
	_offer_faction_label.text = "Faction: %s" % faction_display

	# Rewards
	var reward_parts: Array[String] = []
	if defn.gold_reward > 0:
		reward_parts.append("%d gold" % defn.gold_reward)
	for faction_id in defn.reputation_rewards:
		var rep_name: String = faction_id.capitalize()
		if faction_mgr:
			var f: Faction = faction_mgr.get_faction(faction_id)
			if f:
				rep_name = f.display_name
		reward_parts.append("+%d %s reputation" % [defn.reputation_rewards[faction_id], rep_name])
	_offer_rewards.text = "Rewards: " + ", ".join(reward_parts)

	_offer_panel.visible = true


func _dismiss_offer() -> void:
	_offer_panel.visible = false
	_current_offer = ""
	# Show next pending offer if any
	_show_next_offer()


func _show_next_offer() -> void:
	while _pending_offers.size() > 0:
		var next_id: String = _pending_offers.pop_front()
		var quest_mgr := _get_quest_manager()
		if quest_mgr and quest_mgr.get_state(next_id) == QuestManager.QuestState.AVAILABLE:
			_show_offer(next_id)
			return
	# No more offers


func _on_accept_pressed() -> void:
	if _current_offer.is_empty():
		return
	var quest_mgr := _get_quest_manager()
	if quest_mgr:
		quest_mgr.accept_quest(_current_offer)
	_dismiss_offer()


func _on_decline_pressed() -> void:
	_dismiss_offer()


# === Journal Panel ===

func _create_journal_panel() -> void:
	_journal_panel = PanelContainer.new()
	_journal_panel.visible = false
	_journal_panel.custom_minimum_size = Vector2(500, 500)
	_journal_panel.anchors_preset = Control.PRESET_CENTER
	_journal_panel.z_index = 25
	add_child(_journal_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	_journal_panel.add_child(margin)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(460, 460)
	margin.add_child(scroll)

	var main_vbox := VBoxContainer.new()
	main_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_vbox.add_theme_constant_override("separation", 12)
	scroll.add_child(main_vbox)

	# Title
	var title := Label.new()
	title.text = "QUEST JOURNAL"
	title.add_theme_font_size_override("font_size", 22)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	main_vbox.add_child(title)

	var hint := Label.new()
	hint.text = "Press J to close  |  F2 to add debug cargo"
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	main_vbox.add_child(hint)

	main_vbox.add_child(HSeparator.new())

	# Active Quests Section
	var active_header := Label.new()
	active_header.text = "Active Quests"
	active_header.add_theme_font_size_override("font_size", 18)
	active_header.add_theme_color_override("font_color", Color(0.9, 0.8, 0.3))
	main_vbox.add_child(active_header)

	_active_list = VBoxContainer.new()
	_active_list.add_theme_constant_override("separation", 8)
	main_vbox.add_child(_active_list)

	main_vbox.add_child(HSeparator.new())

	# Completed Quests Section
	var completed_header := Label.new()
	completed_header.text = "Completed Quests"
	completed_header.add_theme_font_size_override("font_size", 18)
	completed_header.add_theme_color_override("font_color", Color(0.4, 0.8, 0.4))
	main_vbox.add_child(completed_header)

	_completed_list = VBoxContainer.new()
	_completed_list.add_theme_constant_override("separation", 4)
	main_vbox.add_child(_completed_list)

	main_vbox.add_child(HSeparator.new())

	# Faction Reputation Section
	var faction_header := Label.new()
	faction_header.text = "Faction Standing"
	faction_header.add_theme_font_size_override("font_size", 18)
	faction_header.add_theme_color_override("font_color", Color(0.5, 0.7, 1.0))
	main_vbox.add_child(faction_header)

	_faction_list = VBoxContainer.new()
	_faction_list.add_theme_constant_override("separation", 4)
	main_vbox.add_child(_faction_list)


func _toggle_journal() -> void:
	_journal_visible = not _journal_visible
	_journal_panel.visible = _journal_visible
	if _journal_visible:
		_refresh_journal()


func _refresh_journal() -> void:
	var quest_mgr := _get_quest_manager()
	var faction_mgr := _get_faction_manager()
	if not quest_mgr:
		return

	# Clear previous entries
	for child in _active_list.get_children():
		child.queue_free()
	for child in _completed_list.get_children():
		child.queue_free()
	for child in _faction_list.get_children():
		child.queue_free()

	# Active quests
	var active_ids: Array[String] = quest_mgr.get_active_quests()
	if active_ids.is_empty():
		var empty_label := Label.new()
		empty_label.text = "No active quests. Visit a port to find work."
		empty_label.add_theme_font_size_override("font_size", 14)
		empty_label.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
		_active_list.add_child(empty_label)
	else:
		for quest_id in active_ids:
			_add_active_quest_entry(quest_id, quest_mgr)

	# Completed quests
	var completed_ids: Array[String] = quest_mgr.get_completed_quests()
	if completed_ids.is_empty():
		var empty_label := Label.new()
		empty_label.text = "No completed quests yet."
		empty_label.add_theme_font_size_override("font_size", 14)
		empty_label.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
		_completed_list.add_child(empty_label)
	else:
		for quest_id in completed_ids:
			var defn: QuestDefinition = quest_mgr.get_definition(quest_id)
			if defn:
				var label := Label.new()
				label.text = defn.title
				label.add_theme_font_size_override("font_size", 14)
				label.add_theme_color_override("font_color", Color(0.3, 0.6, 0.3))
				_completed_list.add_child(label)

	# Faction reputations
	if faction_mgr:
		for faction_id in faction_mgr.get_all_faction_ids():
			_add_faction_entry(faction_id, faction_mgr)


func _add_active_quest_entry(quest_id: String, quest_mgr: Node) -> void:
	var defn: QuestDefinition = quest_mgr.get_definition(quest_id)
	if not defn:
		return

	var entry := VBoxContainer.new()
	entry.add_theme_constant_override("separation", 2)

	# Quest title
	var title_label := Label.new()
	title_label.text = defn.title
	title_label.add_theme_font_size_override("font_size", 16)
	title_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.8))
	entry.add_child(title_label)

	# Quest description
	var desc_label := Label.new()
	desc_label.text = defn.description
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.add_theme_font_size_override("font_size", 13)
	desc_label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	desc_label.custom_minimum_size = Vector2(420, 0)
	entry.add_child(desc_label)

	# Objectives with progress
	for objective in defn.objectives:
		var obj_label := Label.new()
		obj_label.text = "  > " + quest_mgr.get_objective_progress_text(quest_id, objective)
		obj_label.add_theme_font_size_override("font_size", 14)

		var progress: Dictionary = quest_mgr.get_progress(quest_id)
		var obj_id: String = objective.get("id", "")
		var current: int = progress.get(obj_id, 0)
		var required: int = objective.get("quantity", 0)
		if current >= required:
			obj_label.add_theme_color_override("font_color", Color(0.4, 0.9, 0.4))
		else:
			obj_label.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
		entry.add_child(obj_label)

	_active_list.add_child(entry)


func _add_faction_entry(faction_id: String, faction_mgr: Node) -> void:
	var faction: Faction = faction_mgr.get_faction(faction_id)
	if not faction:
		return

	var rep_value: float = faction_mgr.get_reputation(faction_id)
	var tier: int = faction_mgr.get_tier(faction_id)
	var tier_name: String = faction_mgr.get_tier_name_for(faction_id)

	var label := Label.new()
	label.text = "%s: %s (%.0f)" % [faction.display_name, tier_name, rep_value]
	label.add_theme_font_size_override("font_size", 14)

	# Color based on tier
	var color: Color
	if tier <= 1:
		color = Color(0.9, 0.3, 0.3)  # red for hostile/unfriendly
	elif tier == 2:
		color = Color(0.9, 0.6, 0.3)  # orange for wary
	elif tier == 3:
		color = Color(0.7, 0.7, 0.7)  # grey for neutral
	elif tier <= 5:
		color = Color(0.4, 0.8, 0.4)  # green for acquainted/friendly
	else:
		color = Color(0.4, 0.7, 1.0)  # blue for trusted/allied
	label.add_theme_color_override("font_color", color)

	_faction_list.add_child(label)


# === Notification ===

func _create_notification() -> void:
	_notify_label = Label.new()
	_notify_label.visible = false
	_notify_label.add_theme_font_size_override("font_size", 20)
	_notify_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.3))
	_notify_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notify_label.anchors_preset = Control.PRESET_CENTER_TOP
	_notify_label.position = Vector2(0, 80)
	_notify_label.size = Vector2(1280, 40)
	_notify_label.z_index = 30
	add_child(_notify_label)


func _show_notification(text: String) -> void:
	_notify_label.text = text
	_notify_label.visible = true
	_notify_label.modulate.a = 1.0
	_notify_timer = NOTIFY_DURATION


# === Gold Display ===

func _create_gold_display() -> void:
	_gold_label = Label.new()
	_gold_label.add_theme_font_size_override("font_size", 16)
	_gold_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	_gold_label.position = Vector2(1100, 16)
	_gold_label.size = Vector2(160, 30)
	_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_gold_label)
	_update_gold_display()


func _update_gold_display() -> void:
	var econ := get_node_or_null("/root/EconomyManager")
	if econ:
		_gold_label.text = "Gold: %d" % econ.player_gold
	else:
		_gold_label.text = "Gold: ---"


# === Signal Connections ===

func _connect_signals() -> void:
	GameEvents.quest_available.connect(_on_quest_available)
	GameEvents.quest_accepted.connect(_on_quest_accepted)
	GameEvents.quest_completed.connect(_on_quest_completed)
	GameEvents.quest_objective_completed.connect(_on_quest_objective_completed)
	GameEvents.reputation_changed.connect(_on_reputation_changed)
	GameEvents.player_departed.connect(_on_player_departed)
	GameEvents.gold_changed.connect(_on_gold_changed)


func _on_quest_available(quest_id: String, _port_id: String) -> void:
	if _offer_panel.visible:
		# Already showing an offer; queue this one
		_pending_offers.append(quest_id)
	else:
		_show_offer(quest_id)


func _on_quest_accepted(_quest_id: String) -> void:
	_update_gold_display()
	if _journal_visible:
		_refresh_journal()


func _on_quest_completed(quest_id: String) -> void:
	var quest_mgr := _get_quest_manager()
	if quest_mgr:
		var defn: QuestDefinition = quest_mgr.get_definition(quest_id)
		if defn:
			_show_notification("Quest Complete: %s (+%d gold)" % [defn.title, defn.gold_reward])
	_update_gold_display()
	if _journal_visible:
		_refresh_journal()


func _on_quest_objective_completed(quest_id: String, objective_id: String) -> void:
	var quest_mgr := _get_quest_manager()
	if quest_mgr:
		var defn: QuestDefinition = quest_mgr.get_definition(quest_id)
		if defn:
			for obj in defn.objectives:
				if obj["id"] == objective_id:
					_show_notification("Objective Complete: %s" % obj.get("description", objective_id))
					break


func _on_reputation_changed(faction_id: String, _old_tier: int, new_tier: int) -> void:
	var tier_name := Faction.get_tier_name(new_tier)
	var faction_mgr := _get_faction_manager()
	var display_name := faction_id.capitalize()
	if faction_mgr:
		var faction: Faction = faction_mgr.get_faction(faction_id)
		if faction:
			display_name = faction.display_name
	_show_notification("%s standing: %s" % [display_name, tier_name])
	if _journal_visible:
		_refresh_journal()


func _on_gold_changed(_new_amount: int) -> void:
	_update_gold_display()


func _on_player_departed(_port_id: String) -> void:
	# Close offer panel when leaving port
	if _offer_panel.visible:
		_offer_panel.visible = false
		_current_offer = ""
		_pending_offers.clear()


# === Helpers ===

func _get_quest_manager() -> Node:
	return get_node_or_null("/root/QuestManager")


func _get_faction_manager() -> Node:
	return get_node_or_null("/root/FactionManager")

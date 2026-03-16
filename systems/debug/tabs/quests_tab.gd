extends DebugTab
## Quests tab — active and completed quests with objectives and progress.

var _active_container: VBoxContainer
var _completed_container: VBoxContainer


func _ready() -> void:
	super._ready()

	_add_section("Active Quests")
	_add_label_row("Active Count")
	_active_container = VBoxContainer.new()
	_active_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_active_container)
	_add_separator()

	_add_section("Completed Quests")
	_add_label_row("Completed Count")
	_completed_container = VBoxContainer.new()
	_completed_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_completed_container)


func update_tab() -> void:
	var qm := _get_quest_manager()
	if not qm:
		_labels["Active Count"].text = "N/A"
		_labels["Completed Count"].text = "N/A"
		return

	# Active quests
	var active: Array = qm.get_active_quests() if qm.has_method("get_active_quests") else []
	_labels["Active Count"].text = str(active.size())
	_rebuild_active_list(qm, active)

	# Completed quests
	var completed: Array = qm.get_completed_quests() if qm.has_method("get_completed_quests") else []
	_labels["Completed Count"].text = str(completed.size())
	_rebuild_completed_list(qm, completed)


func _rebuild_active_list(qm: Node, active_ids: Array) -> void:
	# Clear previous entries
	for child in _active_container.get_children():
		child.queue_free()

	for quest_id in active_ids:
		var defn = qm.get_definition(quest_id) if qm.has_method("get_definition") else null
		var title: String = quest_id
		if defn and "title" in defn:
			title = defn.title

		# Quest title label
		var title_lbl := Label.new()
		title_lbl.text = title
		title_lbl.add_theme_font_size_override("font_size", 13)
		title_lbl.add_theme_color_override("font_color", Color(0.9, 0.8, 0.3))
		_active_container.add_child(title_lbl)

		# Objectives
		if defn and "objectives" in defn:
			for objective in defn.objectives:
				var obj_text: String = qm.get_objective_progress_text(quest_id, objective) if qm.has_method("get_objective_progress_text") else str(objective)
				var obj_lbl := Label.new()
				obj_lbl.text = "  " + obj_text
				obj_lbl.add_theme_font_size_override("font_size", 11)
				obj_lbl.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
				_active_container.add_child(obj_lbl)


func _rebuild_completed_list(qm: Node, completed_ids: Array) -> void:
	for child in _completed_container.get_children():
		child.queue_free()

	for quest_id in completed_ids:
		var defn = qm.get_definition(quest_id) if qm.has_method("get_definition") else null
		var title: String = quest_id
		if defn and "title" in defn:
			title = defn.title

		var lbl := Label.new()
		lbl.text = title
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.5, 0.8, 0.5))
		_completed_container.add_child(lbl)


func _get_quest_manager() -> Node:
	return Engine.get_main_loop().root.get_node_or_null("QuestManager") if Engine.get_main_loop() else null

extends DebugTab
## Crew tab — crew count, morale, provisions, officers, and interactive controls.

var _morale_slider: HSlider
var _provisions_slider: HSlider
var _officers_container: VBoxContainer


func _ready() -> void:
	super._ready()

	_add_section("Crew")
	_add_label_row("Count")
	_add_label_row("Morale")
	_add_label_row("Morale Tier")
	_add_separator()

	_add_section("Provisions")
	_add_label_row("Days Left")
	_add_separator()

	_add_section("Officers")
	_officers_container = VBoxContainer.new()
	_officers_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_officers_container)
	_add_separator()

	_add_section("Controls")
	_morale_slider = _add_slider("Morale", 0.0, 100.0, 60.0, _on_morale_changed)
	_provisions_slider = _add_slider("Provisions", 0.0, 60.0, 30.0, _on_provisions_changed)
	_add_button("Lose Crew", _on_lose_crew)


func update_tab() -> void:
	var sm := _get_ship_manager()
	if not sm:
		for key in _labels:
			_labels[key].text = "N/A"
		return

	# Crew count
	if sm.crew:
		_labels["Count"].text = "%d / %d" % [sm.crew.current_crew, sm.crew.max_crew]
		_labels["Morale"].text = "%.1f" % sm.crew.morale
		_labels["Morale Tier"].text = sm.crew.get_tier_name() if sm.crew.has_method("get_tier_name") else "?"
	else:
		_labels["Count"].text = "N/A"
		_labels["Morale"].text = "N/A"
		_labels["Morale Tier"].text = "N/A"

	# Provisions
	if sm.provisions:
		_labels["Days Left"].text = "%.1f days" % sm.provisions.days_remaining
	else:
		_labels["Days Left"].text = "N/A"

	# Officers
	_rebuild_officers(sm)


func _rebuild_officers(sm: Node) -> void:
	for child in _officers_container.get_children():
		child.queue_free()

	if not sm.crew or not "officers" in sm.crew:
		return

	for officer in sm.crew.officers:
		var hbox := HBoxContainer.new()
		hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var name_lbl := Label.new()
		name_lbl.text = officer.get("name", "?")
		name_lbl.add_theme_font_size_override("font_size", 11)
		name_lbl.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
		name_lbl.custom_minimum_size.x = 130
		hbox.add_child(name_lbl)

		var role_lbl := Label.new()
		role_lbl.text = officer.get("role", "?")
		role_lbl.add_theme_font_size_override("font_size", 11)
		role_lbl.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
		role_lbl.custom_minimum_size.x = 90
		hbox.add_child(role_lbl)

		var skill_lbl := Label.new()
		skill_lbl.text = "Skill: %d" % officer.get("skill", 0)
		skill_lbl.add_theme_font_size_override("font_size", 11)
		skill_lbl.add_theme_color_override("font_color", Color(0.7, 0.8, 1.0))
		hbox.add_child(skill_lbl)

		_officers_container.add_child(hbox)


func _on_morale_changed(value: float) -> void:
	var sm := _get_ship_manager()
	if sm and sm.crew:
		var delta: float = value - sm.crew.morale
		var tier_changed: bool = sm.crew.adjust_morale(delta)
		if tier_changed:
			var ge: Node = Engine.get_main_loop().root.get_node_or_null("GameEvents") if Engine.get_main_loop() else null
			if ge:
				ge.crew_morale_changed.emit(sm.crew.current_tier)


func _on_provisions_changed(value: float) -> void:
	var sm := _get_ship_manager()
	if sm and sm.provisions:
		sm.provisions.days_remaining = value


func _on_lose_crew() -> void:
	var sm := _get_ship_manager()
	if sm and sm.crew and sm.crew.has_method("lose_crew"):
		sm.crew.lose_crew(1)
		var ge: Node = Engine.get_main_loop().root.get_node_or_null("GameEvents") if Engine.get_main_loop() else null
		if ge:
			ge.crew_count_changed.emit(sm.crew.current_crew, sm.crew.max_crew)


func _get_ship_manager() -> Node:
	return Engine.get_main_loop().root.get_node_or_null("ShipManager") if Engine.get_main_loop() else null

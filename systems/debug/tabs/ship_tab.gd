extends DebugTab
## Ship tab — hull sections, sail condition, base stats, and interactive controls.

var _sail_slider: HSlider


func _ready() -> void:
	super._ready()

	_add_section("Ship Type")
	_add_label_row("Type")
	_add_separator()

	_add_section("Hull Sections")
	_add_label_row("Bow")
	_add_label_row("Port")
	_add_label_row("Starboard")
	_add_label_row("Stern")
	_add_separator()

	_add_section("Sails")
	_add_label_row("Sail Condition")
	_add_separator()

	_add_section("Base Stats")
	_add_label_row("Max Speed")
	_add_label_row("Acceleration")
	_add_label_row("Turn Speed")
	_add_label_row("Cargo Capacity")
	_add_label_row("Hull Max")
	_add_separator()

	_add_section("Controls")
	_add_button("Apply Random Damage", _on_apply_damage)
	_add_button("Cycle Ship Type", _on_cycle_ship)
	_sail_slider = _add_slider("Sail %", 0.0, 100.0, 100.0, _on_sail_changed)


func update_tab() -> void:
	var sm := _get_ship_manager()
	if not sm:
		for key in _labels:
			_labels[key].text = "N/A"
		return

	# Ship type
	if sm.current_stats and "ship_type" in sm.current_stats:
		_labels["Type"].text = sm.current_stats.ship_type
	else:
		_labels["Type"].text = "?"

	# Hull sections
	var sections: Dictionary = sm.hull_sections if "hull_sections" in sm else {}
	var sec_max: float = sm.section_max if "section_max" in sm else 1.0
	for section_name in ["Bow", "Port", "Starboard", "Stern"]:
		var key: String = section_name.to_lower()
		if sections.has(key) and _labels.has(section_name):
			var hp: float = sections[key]
			var pct: float = (hp / sec_max * 100.0) if sec_max > 0.0 else 0.0
			_labels[section_name].text = "%.1f / %.1f (%.0f%%)" % [hp, sec_max, pct]

	# Sail condition
	var sail: float = sm.sail_condition if "sail_condition" in sm else 0.0
	_labels["Sail Condition"].text = "%.1f%%" % sail

	# Base stats
	if sm.current_stats:
		_labels["Max Speed"].text = "%.1f" % sm.current_stats.max_speed
		_labels["Acceleration"].text = "%.1f" % sm.current_stats.acceleration
		_labels["Turn Speed"].text = "%.2f" % sm.current_stats.turn_speed
		_labels["Cargo Capacity"].text = "%d t" % sm.current_stats.cargo_capacity
		_labels["Hull Max"].text = "%.0f" % sm.current_stats.hull_max


func _on_apply_damage() -> void:
	var sm := _get_ship_manager()
	if sm and sm.has_method("_debug_apply_damage"):
		sm._debug_apply_damage()


func _on_cycle_ship() -> void:
	var sm := _get_ship_manager()
	if sm and sm.has_method("_debug_cycle_ship"):
		sm._debug_cycle_ship()


func _on_sail_changed(value: float) -> void:
	var sm := _get_ship_manager()
	if sm:
		sm.sail_condition = value


func _get_ship_manager() -> Node:
	return Engine.get_main_loop().root.get_node_or_null("ShipManager") if Engine.get_main_loop() else null

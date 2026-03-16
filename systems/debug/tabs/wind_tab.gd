extends DebugTab
## Wind tab — live wind direction/strength, zone, and interactive controls.

var _dir_slider: HSlider
var _str_slider: HSlider


func _ready() -> void:
	super._ready()

	_add_section("Wind State")
	_add_label_row("Direction")
	_add_label_row("Strength")
	_add_label_row("Beaufort")
	_add_label_row("Zone")
	_add_label_row("Weather")
	_add_separator()

	_add_section("Controls")
	_dir_slider = _add_slider("Direction", 0.0, 360.0, 0.0, _on_direction_changed)
	_str_slider = _add_slider("Strength", 0.0, 30.0, 12.0, _on_strength_changed)
	_add_button("Reset Wind", _on_reset_wind)


func update_tab() -> void:
	var wm := _get_wind_manager()
	if not wm:
		for key in _labels:
			_labels[key].text = "N/A"
		return

	# Direction in degrees + compass name
	var dir_deg := rad_to_deg(wm.wind_direction)
	dir_deg = fmod(dir_deg + 360.0, 360.0)
	var compass: String = wm.get_compass_name(wm.wind_direction) if wm.has_method("get_compass_name") else "?"
	_labels["Direction"].text = "%.1f deg (%s)" % [dir_deg, compass]

	# Strength in knots + Beaufort
	_labels["Strength"].text = "%.1f kn" % wm.wind_strength
	var beaufort: String = wm.get_beaufort_name(wm.wind_strength) if wm.has_method("get_beaufort_name") else "?"
	_labels["Beaufort"].text = beaufort

	# Current zone — use public API with ship's tile Y coordinate
	var zone_name := "Unknown"
	var ship: Node = get_tree().get_first_node_in_group("ship") if get_tree() else null
	if ship and wm.has_method("get_zone_name_at"):
		var terrain: TileMapLayer = get_tree().current_scene.get_node_or_null("Terrain") if get_tree().current_scene else null
		if terrain:
			var cell := terrain.local_to_map(ship.global_position)
			zone_name = wm.get_zone_name_at(cell.y)
	_labels["Zone"].text = zone_name

	# Active weather
	var weather: String = wm.get_active_weather() if wm.has_method("get_active_weather") else ""
	_labels["Weather"].text = weather if not weather.is_empty() else "Clear"


func _on_direction_changed(value: float) -> void:
	var wm := _get_wind_manager()
	if wm:
		wm.wind_direction = deg_to_rad(value)


func _on_strength_changed(value: float) -> void:
	var wm := _get_wind_manager()
	if wm:
		wm.wind_strength = value


func _on_reset_wind() -> void:
	var wm := _get_wind_manager()
	if wm:
		# Restore normal drift by letting the noise-based system take over again.
		if "_target_direction" in wm and "_target_strength" in wm:
			wm.wind_direction = wm._target_direction
			wm.wind_strength = wm._target_strength


func _get_wind_manager() -> Node:
	return Engine.get_main_loop().root.get_node_or_null("WindManager") if Engine.get_main_loop() else null

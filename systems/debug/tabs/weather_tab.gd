extends DebugTab
## Weather tab — active weather event info and interactive controls.


func _ready() -> void:
	super._ready()

	_add_section("Current Weather")
	_add_label_row("Event Type")
	_add_label_row("Timer")
	_add_label_row("Duration")
	_add_label_row("Remaining")
	_add_label_row("Next Event In")
	_add_separator()

	_add_section("Controls")
	_add_button("Force Storm", _on_force_storm)
	_add_button("Force Calm", _on_force_calm)
	_add_button("Force Fog", _on_force_fog)
	_add_button("End Weather", _on_end_weather)


func update_tab() -> void:
	var wm := _get_wind_manager()
	if not wm:
		for key in _labels:
			_labels[key].text = "N/A"
		return

	var active: String = wm._active_weather if "_active_weather" in wm else ""
	_labels["Event Type"].text = active.capitalize() if not active.is_empty() else "Clear"

	if not active.is_empty():
		var timer: float = wm._weather_timer if "_weather_timer" in wm else 0.0
		var duration: float = wm._weather_duration if "_weather_duration" in wm else 0.0
		var remaining := maxf(duration - timer, 0.0)
		_labels["Timer"].text = "%.1f s" % timer
		_labels["Duration"].text = "%.1f s" % duration
		_labels["Remaining"].text = "%.1f s" % remaining
		_labels["Next Event In"].text = "—"
	else:
		_labels["Timer"].text = "—"
		_labels["Duration"].text = "—"
		_labels["Remaining"].text = "—"
		var next_timer: float = wm._next_weather_timer if "_next_weather_timer" in wm else 0.0
		_labels["Next Event In"].text = "%.1f s" % next_timer


func _on_force_storm() -> void:
	var wm := _get_wind_manager()
	if wm and wm.has_method("start_weather_event"):
		wm.start_weather_event("storm")


func _on_force_calm() -> void:
	var wm := _get_wind_manager()
	if wm and wm.has_method("start_weather_event"):
		wm.start_weather_event("calm")


func _on_force_fog() -> void:
	var wm := _get_wind_manager()
	if wm and wm.has_method("start_weather_event"):
		wm.start_weather_event("fog")


func _on_end_weather() -> void:
	var wm := _get_wind_manager()
	if wm and wm.has_method("end_weather_event"):
		wm.end_weather_event()


func _get_wind_manager() -> Node:
	return Engine.get_main_loop().root.get_node_or_null("WindManager") if Engine.get_main_loop() else null

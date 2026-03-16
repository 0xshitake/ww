extends DebugTab
## Signals tab — displays the last 50 GameEvents signals from DebugSignalLogger.

var _log_container: VBoxContainer
var _pause_button: Button


func _ready() -> void:
	super._ready()

	_add_section("Signal Log")
	_add_label_row("Count")
	_add_label_row("Status")
	_add_separator()

	_add_section("Controls")
	_add_button("Clear Log", _on_clear)
	_pause_button = _add_button("Pause", _on_toggle_pause)
	_add_separator()

	_add_section("Recent Signals")
	_log_container = VBoxContainer.new()
	_log_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_log_container)


func update_tab() -> void:
	var logger := _get_logger()
	if not logger:
		_labels["Count"].text = "N/A"
		_labels["Status"].text = "Logger unavailable"
		return

	var entries := logger.get_entries()
	_labels["Count"].text = str(entries.size())
	_labels["Status"].text = "PAUSED" if logger.is_paused() else "Recording"

	# Update pause button text
	if _pause_button:
		_pause_button.text = "Resume" if logger.is_paused() else "Pause"

	# Rebuild log display
	_rebuild_log(entries)


func _rebuild_log(entries: Array) -> void:
	for child in _log_container.get_children():
		child.queue_free()

	for entry in entries:
		var sig_name: String = entry.get("signal_name", "?")
		var args: String = entry.get("args", "")
		var time_val: float = entry.get("time", 0.0)

		var hbox := HBoxContainer.new()
		hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		# Timestamp
		var time_lbl := Label.new()
		time_lbl.text = "%.1f" % time_val
		time_lbl.add_theme_font_size_override("font_size", 10)
		time_lbl.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
		time_lbl.custom_minimum_size.x = 50
		hbox.add_child(time_lbl)

		# Signal name
		var name_lbl := Label.new()
		name_lbl.text = sig_name
		name_lbl.add_theme_font_size_override("font_size", 11)
		name_lbl.add_theme_color_override("font_color", Color(0.8, 0.7, 0.3))
		name_lbl.custom_minimum_size.x = 140
		hbox.add_child(name_lbl)

		# Args (if any)
		if not args.is_empty():
			var args_lbl := Label.new()
			args_lbl.text = args
			args_lbl.add_theme_font_size_override("font_size", 10)
			args_lbl.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
			args_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			args_lbl.clip_text = true
			hbox.add_child(args_lbl)

		_log_container.add_child(hbox)


func _on_clear() -> void:
	var logger := _get_logger()
	if logger:
		logger.clear()


func _on_toggle_pause() -> void:
	var logger := _get_logger()
	if logger:
		logger.toggle_pause()


func _get_logger() -> DebugSignalLogger:
	var dashboard: Node = Engine.get_main_loop().root.get_node_or_null("DebugDashboard") if Engine.get_main_loop() else null
	if dashboard and "signal_logger" in dashboard:
		return dashboard.signal_logger
	return null

extends Control
## Logbook UI — toggles with L key. Shows captain's journal entries.
## Scrollable list, newest at top. Filter buttons for entry types.

const PANEL_WIDTH: float = 500.0
const PANEL_HEIGHT: float = 600.0
const ENTRY_FONT_SIZE: int = 14
const TIMESTAMP_FONT_SIZE: int = 11
const TITLE_FONT_SIZE: int = 20

const COLOR_BG := Color(0.08, 0.07, 0.06, 0.95)
const COLOR_BORDER := Color(0.35, 0.30, 0.22)
const COLOR_TITLE := Color(0.85, 0.78, 0.6)
const COLOR_ENTRY_TEXT := Color(0.82, 0.78, 0.68)
const COLOR_TIMESTAMP := Color(0.5, 0.47, 0.4)
const COLOR_FILTER_ACTIVE := Color(0.85, 0.78, 0.6)
const COLOR_FILTER_INACTIVE := Color(0.45, 0.42, 0.38)
const COLOR_SEPARATOR := Color(0.25, 0.22, 0.18, 0.6)
const COLOR_BUTTON_BG := Color(0.15, 0.13, 0.11)
const COLOR_BUTTON_HOVER := Color(0.22, 0.20, 0.17)

## References.
var _exploration_mgr: Node
var _logbook: RefCounted  # Logbook

## UI elements.
var _panel: PanelContainer
var _entries_container: VBoxContainer
var _scroll: ScrollContainer
var _filter_buttons: Dictionary = {}
var _current_filter: String = ""  # Empty = all entries.

## Track entry count to detect new entries without per-frame rebuild.
var _last_entry_count: int = 0


func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	call_deferred("_connect_logbook")


var _connect_attempts: int = 0

func _connect_logbook() -> void:
	_exploration_mgr = get_node_or_null("/root/ExplorationManager")
	if _exploration_mgr:
		_logbook = _exploration_mgr.get("logbook")
		if _logbook and _logbook.has_signal("entry_added"):
			_logbook.entry_added.connect(_on_entry_added)
	else:
		_connect_attempts += 1
		if _connect_attempts < 120:
			call_deferred("_connect_logbook")
		else:
			push_warning("LogbookPanel: ExplorationManager not found after %d attempts" % _connect_attempts)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_L:
			_toggle_panel()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE and visible:
			visible = false
			get_viewport().set_input_as_handled()


func _toggle_panel() -> void:
	visible = not visible
	if visible:
		_rebuild_entries()


func _build_ui() -> void:
	# Centered panel.
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, PANEL_HEIGHT)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP

	# Style the panel background.
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_BG
	style.border_color = COLOR_BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(16)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_panel.add_child(vbox)

	# Title.
	var title := Label.new()
	title.text = "Captain's Logbook"
	title.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	title.add_theme_color_override("font_color", COLOR_TITLE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	# Separator.
	var sep := HSeparator.new()
	sep.add_theme_color_override("separator", COLOR_SEPARATOR)
	vbox.add_child(sep)

	# Filter buttons row.
	var filters_row := HBoxContainer.new()
	filters_row.add_theme_constant_override("separation", 6)
	filters_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(filters_row)

	var filter_types := {
		"": "All",
		"discovery": "Discovery",
		"trade": "Trade",
		"quest": "Quest",
		"weather": "Weather",
	}
	for type_key in filter_types:
		var btn := Button.new()
		btn.text = filter_types[type_key]
		btn.add_theme_font_size_override("font_size", 12)
		btn.custom_minimum_size = Vector2(70, 28)
		btn.pressed.connect(_on_filter_pressed.bind(type_key))
		filters_row.add_child(btn)
		_filter_buttons[type_key] = btn
	_update_filter_styles()

	# Scroll container for entries.
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(_scroll)

	_entries_container = VBoxContainer.new()
	_entries_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_entries_container.add_theme_constant_override("separation", 4)
	_scroll.add_child(_entries_container)

	# Close hint.
	var hint := Label.new()
	hint.text = "Press L or ESC to close"
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.4, 0.4, 0.4))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(hint)


func _on_filter_pressed(type_key: String) -> void:
	_current_filter = type_key
	_update_filter_styles()
	_rebuild_entries()


func _update_filter_styles() -> void:
	for key in _filter_buttons:
		var btn: Button = _filter_buttons[key]
		if key == _current_filter:
			btn.add_theme_color_override("font_color", COLOR_FILTER_ACTIVE)
		else:
			btn.add_theme_color_override("font_color", COLOR_FILTER_INACTIVE)


func _on_entry_added(_entry: Dictionary) -> void:
	if visible:
		_rebuild_entries()


func _rebuild_entries() -> void:
	if not _logbook:
		if _exploration_mgr:
			_logbook = _exploration_mgr.get("logbook")
		if not _logbook:
			return

	# Clear existing entry nodes.
	for child in _entries_container.get_children():
		child.queue_free()

	var entries: Array = _logbook.get_entries(_current_filter)
	_last_entry_count = entries.size()

	if entries.is_empty():
		var empty_label := Label.new()
		empty_label.text = "No entries yet. Explore the seas, Captain."
		empty_label.add_theme_font_size_override("font_size", ENTRY_FONT_SIZE)
		empty_label.add_theme_color_override("font_color", COLOR_TIMESTAMP)
		empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_entries_container.add_child(empty_label)
		return

	for entry in entries:
		_add_entry_widget(entry)


func _add_entry_widget(entry: Dictionary) -> void:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)

	# Timestamp — use elapsed minutes:seconds since game start.
	var ts: float = entry.get("timestamp", 0.0)
	var total_min := int(ts) / 60
	var secs := int(ts) % 60
	var ts_text := "%d min %02d sec" % [total_min, secs]

	var ts_label := Label.new()
	ts_label.text = ts_text
	ts_label.add_theme_font_size_override("font_size", TIMESTAMP_FONT_SIZE)
	ts_label.add_theme_color_override("font_color", COLOR_TIMESTAMP)
	vbox.add_child(ts_label)

	# Entry text.
	var text_label := Label.new()
	text_label.text = entry.get("text", "")
	text_label.add_theme_font_size_override("font_size", ENTRY_FONT_SIZE)
	text_label.add_theme_color_override("font_color", COLOR_ENTRY_TEXT)
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(text_label)

	# Thin separator.
	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 4)
	sep.add_theme_color_override("separator", COLOR_SEPARATOR)
	vbox.add_child(sep)

	_entries_container.add_child(vbox)

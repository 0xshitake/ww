class_name DebugTab
extends VBoxContainer
## Base class for all debug dashboard tabs.
## Provides helper methods for building label rows, sections, buttons, and sliders.

## Stores value labels keyed by label key string, for easy update.
var _labels: Dictionary = {}


func _ready() -> void:
	# Allow vertical scrolling by default — tabs can get long.
	size_flags_vertical = Control.SIZE_EXPAND_FILL


## Virtual method called every 0.1s when this tab is the active tab.
func update_tab() -> void:
	pass


## Adds a bold section header Label.
func _add_section(title: String) -> void:
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color(0.8, 0.7, 0.3))
	add_child(label)


## Adds a "Key: Value" row. Returns the value Label so it can be updated later.
## The value Label is also stored in _labels[key].
func _add_label_row(key: String) -> Label:
	var hbox := HBoxContainer.new()
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var key_label := Label.new()
	key_label.text = key + ":"
	key_label.add_theme_font_size_override("font_size", 11)
	key_label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
	key_label.custom_minimum_size.x = 130
	hbox.add_child(key_label)

	var value_label := Label.new()
	value_label.text = "—"
	value_label.add_theme_font_size_override("font_size", 13)
	value_label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(value_label)

	add_child(hbox)
	_labels[key] = value_label
	return value_label


## Adds an HSeparator.
func _add_separator() -> void:
	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 6)
	add_child(sep)


## Adds an interactive button and connects its pressed signal to the callback.
func _add_button(text: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.pressed.connect(callback)
	add_child(btn)
	return btn


## Adds a labeled HSlider. Returns the slider. Connects value_changed to callback.
func _add_slider(label_text: String, min_val: float, max_val: float, value: float, callback: Callable) -> HSlider:
	var hbox := HBoxContainer.new()
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
	lbl.custom_minimum_size.x = 100
	hbox.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = min_val
	slider.max_value = max_val
	slider.value = value
	slider.step = 0.1 if max_val <= 100.0 else 1.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size.x = 150
	slider.value_changed.connect(callback)
	hbox.add_child(slider)

	add_child(hbox)
	return slider

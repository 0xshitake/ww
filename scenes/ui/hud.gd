extends CanvasLayer

var port_panel: PanelContainer
var port_name_label: Label
var info_panel: VBoxContainer
var speed_label: Label
var coords_label: Label
var wind_label: Label

var _ship: CharacterBody2D
var _current_wind_dir: float = 0.0
var _current_wind_str: float = 10.0

func _ready() -> void:
	_create_ui()
	GameEvents.player_docked.connect(_on_player_docked)
	GameEvents.player_departed.connect(_on_player_departed)
	GameEvents.wind_changed.connect(_on_wind_changed)
	GameEvents.player_moved.connect(_on_player_moved)

func _process(_delta: float) -> void:
	if not _ship:
		_ship = get_tree().get_first_node_in_group("ship")
	if _ship:
		speed_label.text = "Speed: %.0f kn" % absf(_ship.current_speed)

func _on_wind_changed(direction: float, strength: float) -> void:
	_current_wind_dir = direction
	_current_wind_str = strength
	wind_label.text = "Wind: %.0f kt" % strength

func _on_player_moved(_position: Vector2, cell: Vector2i) -> void:
	coords_label.text = "Cell: %d, %d" % [cell.x, cell.y]

func _create_ui() -> void:
	# Info panel (top-left)
	info_panel = VBoxContainer.new()
	info_panel.position = Vector2(16, 16)
	add_child(info_panel)

	speed_label = Label.new()
	speed_label.text = "Speed: 0 kn"
	speed_label.add_theme_font_size_override("font_size", 16)
	info_panel.add_child(speed_label)

	coords_label = Label.new()
	coords_label.text = "Cell: 0, 0"
	coords_label.add_theme_font_size_override("font_size", 16)
	info_panel.add_child(coords_label)

	wind_label = Label.new()
	wind_label.text = "Wind: N 10 kt (stub)"
	wind_label.add_theme_font_size_override("font_size", 16)
	info_panel.add_child(wind_label)

	# Port panel (centered, hidden by default)
	port_panel = PanelContainer.new()
	port_panel.visible = false
	port_panel.custom_minimum_size = Vector2(300, 200)
	port_panel.anchors_preset = Control.PRESET_CENTER
	add_child(port_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	port_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	margin.add_child(vbox)

	port_name_label = Label.new()
	port_name_label.text = "Port Name"
	port_name_label.add_theme_font_size_override("font_size", 24)
	port_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(port_name_label)

	var separator := HSeparator.new()
	vbox.add_child(separator)

	var desc_label := Label.new()
	desc_label.text = "You are docked at this port."
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc_label)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 12)
	vbox.add_child(spacer)

	var placeholder := Label.new()
	placeholder.text = "[Trading & Quests — coming soon]"
	placeholder.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
	placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(placeholder)

func _on_player_docked(port_id: String) -> void:
	port_name_label.text = port_id.replace("_", " ").capitalize()
	port_panel.visible = true

func _on_player_departed(_port_id: String) -> void:
	port_panel.visible = false

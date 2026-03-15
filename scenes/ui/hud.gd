extends CanvasLayer

var info_panel: VBoxContainer
var speed_label: Label
var coords_label: Label
var wind_label: Label

var _ship: CharacterBody2D

func _ready() -> void:
	_create_ui()
	GameEvents.wind_changed.connect(_on_wind_changed)
	GameEvents.player_moved.connect(_on_player_moved)

func _process(_delta: float) -> void:
	if not _ship:
		_ship = get_tree().get_first_node_in_group("ship")
	if _ship:
		speed_label.text = "Speed: %.0f kn" % absf(_ship.current_speed)

func _on_wind_changed(_direction: float, strength: float) -> void:
	wind_label.text = "Wind: %.0f kt" % strength

func _on_player_moved(_position: Vector2, cell: Vector2i) -> void:
	coords_label.text = "Cell: %d, %d" % [cell.x, cell.y]

func _create_ui() -> void:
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
	wind_label.text = "Wind: -- kt"
	wind_label.add_theme_font_size_override("font_size", 16)
	info_panel.add_child(wind_label)

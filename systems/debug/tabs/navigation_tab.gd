extends DebugTab
## Navigation tab — live ship movement data: speed, heading, throttle, drag, position, cell.


func _ready() -> void:
	super._ready()

	_add_section("Ship Movement")
	_add_label_row("Speed")
	_add_label_row("Max Speed")
	_add_label_row("Heading")
	_add_label_row("Throttle")
	_add_label_row("Drag")
	_add_separator()

	_add_section("Position")
	_add_label_row("World Pos")
	_add_label_row("Cell")
	_add_separator()

	_add_section("Wind Interaction")
	_add_label_row("Speed Modifier")
	_add_label_row("Point of Sail")


func update_tab() -> void:
	var ship := _get_ship()
	if not ship:
		for key in _labels:
			_labels[key].text = "No ship"
		return

	# Speed
	var current_speed: float = ship.current_speed if "current_speed" in ship else 0.0
	var max_spd: float = ship.max_speed if "max_speed" in ship else 0.0
	_labels["Speed"].text = "%.1f" % current_speed
	_labels["Max Speed"].text = "%.1f" % max_spd

	# Heading in degrees
	var heading_deg: float = rad_to_deg(ship.rotation) if ship else 0.0
	heading_deg = fmod(heading_deg + 360.0, 360.0)
	_labels["Heading"].text = "%.1f deg" % heading_deg

	# Throttle (current input)
	var throttle := Input.get_axis("ui_down", "ui_up")
	_labels["Throttle"].text = "%.2f" % throttle

	# Drag
	var friction: float = ship.friction if "friction" in ship else 0.0
	var drag_coeff: float = ship.drag_coefficient if "drag_coefficient" in ship else 0.0
	_labels["Drag"].text = "fric=%.1f coeff=%.3f" % [friction, drag_coeff]

	# Position
	_labels["World Pos"].text = "(%.0f, %.0f)" % [ship.global_position.x, ship.global_position.y]

	# Cell
	var terrain := _get_terrain()
	if terrain:
		var cell := terrain.local_to_map(ship.global_position)
		_labels["Cell"].text = "(%d, %d)" % [cell.x, cell.y]
	else:
		_labels["Cell"].text = "N/A"

	# Speed modifier (points of sail)
	var speed_mod: float = ship.speed_modifier if "speed_modifier" in ship else 0.0
	_labels["Speed Modifier"].text = "%.2f" % speed_mod
	_labels["Point of Sail"].text = _get_point_of_sail_from_ship(ship)


func _get_ship() -> Node:
	var tree := get_tree()
	if not tree:
		return null
	return tree.get_first_node_in_group("ship")


func _get_terrain() -> TileMapLayer:
	var tree := get_tree()
	if not tree:
		return null
	var world := tree.current_scene
	if world:
		return world.get_node_or_null("Terrain") as TileMapLayer
	return null


func _get_point_of_sail_from_ship(ship_node: Node) -> String:
	var wind_dir: float = ship_node.wind_direction if "wind_direction" in ship_node else 0.0
	var heading: float = ship_node.rotation - PI / 2.0
	var relative_angle: float = absf(angle_difference(heading, wind_dir))
	var degrees: float = rad_to_deg(relative_angle)

	if degrees < 15.0:
		return "In Irons"
	elif degrees < 45.0:
		return "Close-Hauled"
	elif degrees < 90.0:
		return "Beam Reach"
	elif degrees < 135.0:
		return "Broad Reach"
	else:
		return "Running"

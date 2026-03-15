extends Control
## Full-screen world map overlay. Toggles with M key.
## Draws explored terrain, discovered ports with names, ship position.
## Unexplored areas shown as dark parchment-style background.

const MAP_SIZE: int = 256
const HALF_MAP: int = MAP_SIZE / 2
const TILE_SIZE: int = 64

## Terrain colours (same as world_generator).
const COLOR_DEEP_OCEAN := Color(0.06, 0.10, 0.28)
const COLOR_SHALLOW_WATER := Color(0.12, 0.25, 0.50)
const COLOR_COASTLINE := Color(0.76, 0.70, 0.50)
const COLOR_LAND := Color(0.20, 0.42, 0.15)
const COLOR_UNEXPLORED := Color(0.08, 0.06, 0.04)
const COLOR_SHIP := Color(1.0, 0.3, 0.2)
const COLOR_PORT := Color(1.0, 0.9, 0.2)
const COLOR_PORT_TEXT := Color(1.0, 0.95, 0.7)
const COLOR_BG := Color(0.06, 0.05, 0.04, 0.95)
const COLOR_BORDER := Color(0.35, 0.30, 0.22)
const COLOR_TITLE := Color(0.85, 0.78, 0.6)

## Padding around the map drawing area.
const MAP_PADDING: float = 40.0
const TITLE_HEIGHT: float = 36.0

var _ship: CharacterBody2D
var _terrain: TileMapLayer
var _fog: TileMapLayer
var _exploration_mgr: Node

## Pixels per tile — calculated from available screen space.
var _scale: float = 1.0
var _map_origin: Vector2 = Vector2.ZERO
var _map_draw_size: Vector2 = Vector2.ZERO

var _atlas_to_color: Dictionary = {
	Vector2i(0, 0): COLOR_DEEP_OCEAN,
	Vector2i(1, 0): COLOR_SHALLOW_WATER,
	Vector2i(2, 0): COLOR_COASTLINE,
	Vector2i(3, 0): COLOR_LAND,
}


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Fill the whole screen.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_M:
			_toggle_map()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE and visible:
			visible = false
			get_viewport().set_input_as_handled()


func _toggle_map() -> void:
	visible = not visible
	if visible:
		_resolve_refs()
		queue_redraw()


func _resolve_refs() -> void:
	if not _ship:
		_ship = get_tree().get_first_node_in_group("ship")
	if not _terrain:
		var world := get_tree().current_scene
		if world:
			_terrain = world.get_node_or_null("Terrain")
	if not _fog:
		var world := get_tree().current_scene
		if world:
			_fog = world.get_node_or_null("FogOfWar")
	if not _exploration_mgr:
		_exploration_mgr = get_node_or_null("/root/ExplorationManager")


func _draw() -> void:
	if not visible:
		return

	var vp_size := get_viewport_rect().size

	# Full-screen dark background.
	draw_rect(Rect2(Vector2.ZERO, vp_size), COLOR_BG)

	# Title.
	var title_pos := Vector2(vp_size.x / 2.0 - 60.0, MAP_PADDING - 4.0)
	draw_string(ThemeDB.fallback_font, title_pos, "SEA CHART", HORIZONTAL_ALIGNMENT_CENTER, -1, 20, COLOR_TITLE)

	# Calculate map drawing area.
	var available_w := vp_size.x - MAP_PADDING * 2.0
	var available_h := vp_size.y - MAP_PADDING * 2.0 - TITLE_HEIGHT
	_scale = minf(available_w / float(MAP_SIZE), available_h / float(MAP_SIZE))
	_map_draw_size = Vector2(MAP_SIZE * _scale, MAP_SIZE * _scale)
	_map_origin = Vector2(
		(vp_size.x - _map_draw_size.x) / 2.0,
		MAP_PADDING + TITLE_HEIGHT
	)

	# Border around map area.
	draw_rect(Rect2(_map_origin - Vector2(2, 2), _map_draw_size + Vector2(4, 4)), COLOR_BORDER, false, 2.0)

	# Fill unexplored background.
	draw_rect(Rect2(_map_origin, _map_draw_size), COLOR_UNEXPLORED)

	if not _terrain or not _fog:
		return

	# Draw revealed terrain.
	if _fog.has_method("get_fog_state"):
		var cell_states: Dictionary = _fog.get("cell_states")
		if cell_states != null:
			for cell in cell_states:
				var state: int = cell_states[cell]
				if state == 0:  # UNEXPLORED
					continue
				var atlas := _terrain.get_cell_atlas_coords(cell)
				var color: Color = _atlas_to_color.get(atlas, COLOR_UNEXPLORED)
				if state == 1:  # EXPLORED — dim slightly.
					color = color.darkened(0.2)
				var px := float(cell.x + HALF_MAP) * _scale
				var py := float(cell.y + HALF_MAP) * _scale
				var sz := maxf(_scale, 1.0)
				draw_rect(Rect2(_map_origin + Vector2(px, py), Vector2(sz, sz)), color)

	# Draw discovered ports.
	if _exploration_mgr:
		var ports_node: Node2D
		var world := get_tree().current_scene
		if world:
			ports_node = world.get_node_or_null("Ports")
		if ports_node:
			var disc: Dictionary = _exploration_mgr.get("discovered_ports")
			if disc:
				for port in ports_node.get_children():
					var pid: String = port.get("port_id") if port.get("port_id") else ""
					if pid.is_empty() or not disc.has(pid):
						continue
					var port_cell := _terrain.local_to_map(port.global_position)
					var px := float(port_cell.x + HALF_MAP) * _scale
					var py := float(port_cell.y + HALF_MAP) * _scale
					# Port dot.
					var port_pos := _map_origin + Vector2(px, py)
					draw_rect(Rect2(port_pos - Vector2(2.5, 2.5), Vector2(5.0, 5.0)), COLOR_PORT)
					# Port name.
					var pname: String = port.get("port_name") if port.get("port_name") else pid
					draw_string(ThemeDB.fallback_font, port_pos + Vector2(6, 4), pname, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COLOR_PORT_TEXT)

	# Draw ship position.
	if _ship and _terrain:
		var ship_cell := _terrain.local_to_map(_ship.global_position)
		var sx := float(ship_cell.x + HALF_MAP) * _scale
		var sy := float(ship_cell.y + HALF_MAP) * _scale
		var center := _map_origin + Vector2(sx, sy)
		# Ship triangle.
		var tri := PackedVector2Array([
			center + Vector2(0, -5),
			center + Vector2(-4, 4),
			center + Vector2(4, 4),
		])
		draw_colored_polygon(tri, COLOR_SHIP)

	# Instructions at bottom.
	var instr_pos := Vector2(vp_size.x / 2.0 - 80.0, vp_size.y - 16.0)
	draw_string(ThemeDB.fallback_font, instr_pos, "Press M or ESC to close", HORIZONTAL_ALIGNMENT_CENTER, -1, 14, Color(0.5, 0.5, 0.5))

extends Control
## Minimap — small 200x200 panel in the bottom-right corner.
## Draws explored terrain, ship position, and discovered ports using _draw().
## Updates every UPDATE_INTERVAL frames for performance.

const MAP_SIZE: int = 256
const MINIMAP_SIZE: int = 200
const HALF_MAP: int = MAP_SIZE / 2
const PIXELS_PER_TILE: float = float(MINIMAP_SIZE) / float(MAP_SIZE)
const UPDATE_INTERVAL: int = 6  # Redraw every N frames.
const TILE_SIZE: int = 64

## Terrain tile colours (matching world_generator.gd).
const COLOR_DEEP_OCEAN := Color(0.06, 0.10, 0.28)
const COLOR_SHALLOW_WATER := Color(0.12, 0.25, 0.50)
const COLOR_COASTLINE := Color(0.76, 0.70, 0.50)
const COLOR_LAND := Color(0.20, 0.42, 0.15)
const COLOR_UNEXPLORED := Color(0.02, 0.02, 0.04)
const COLOR_SHIP := Color(1.0, 0.3, 0.2)
const COLOR_PORT := Color(1.0, 0.9, 0.2)
const COLOR_BORDER := Color(0.35, 0.30, 0.22)
const COLOR_BG := Color(0.05, 0.05, 0.08, 0.85)

var _frame_counter: int = 0
var _ship: CharacterBody2D
var _terrain: TileMapLayer
var _fog: TileMapLayer
var _exploration_mgr: Node

## Atlas coords → colour lookup.
var _atlas_to_color: Dictionary = {
	Vector2i(0, 0): COLOR_DEEP_OCEAN,
	Vector2i(1, 0): COLOR_SHALLOW_WATER,
	Vector2i(2, 0): COLOR_COASTLINE,
	Vector2i(3, 0): COLOR_LAND,
}


func _ready() -> void:
	# Size and anchor to bottom-right.
	custom_minimum_size = Vector2(MINIMAP_SIZE + 4, MINIMAP_SIZE + 4)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	_frame_counter += 1
	if _frame_counter >= UPDATE_INTERVAL:
		_frame_counter = 0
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
	# Background and border.
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BG)
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BORDER, false, 2.0)

	# Offset for the 2px border.
	var offset := Vector2(2, 2)

	if not _terrain or not _fog:
		return

	# Draw terrain — only revealed cells.
	# For performance, we iterate the fog cell_states dictionary
	# (which only contains revealed cells) instead of the full 256x256 map.
	if _fog.has_method("get_fog_state"):
		var cell_states: Dictionary = _fog.get("cell_states")
		if cell_states != null:
			for cell in cell_states:
				var state: int = cell_states[cell]
				if state == 0:  # UNEXPLORED
					continue
				var atlas := _terrain.get_cell_atlas_coords(cell)
				var color: Color = _atlas_to_color.get(atlas, COLOR_UNEXPLORED)
				if state == 1:  # EXPLORED — dim it slightly.
					color = color.darkened(0.3)
				var px := float(cell.x + HALF_MAP) * PIXELS_PER_TILE
				var py := float(cell.y + HALF_MAP) * PIXELS_PER_TILE
				var sz := maxf(PIXELS_PER_TILE, 1.0)
				draw_rect(Rect2(offset + Vector2(px, py), Vector2(sz, sz)), color)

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
					var px := float(port_cell.x + HALF_MAP) * PIXELS_PER_TILE
					var py := float(port_cell.y + HALF_MAP) * PIXELS_PER_TILE
					draw_rect(Rect2(offset + Vector2(px - 1.5, py - 1.5), Vector2(3.0, 3.0)), COLOR_PORT)

	# Draw ship position.
	if _ship and _terrain:
		var ship_cell := _terrain.local_to_map(_ship.global_position)
		var sx := float(ship_cell.x + HALF_MAP) * PIXELS_PER_TILE
		var sy := float(ship_cell.y + HALF_MAP) * PIXELS_PER_TILE
		# Draw a small triangle for the ship.
		var center := offset + Vector2(sx, sy)
		var tri := PackedVector2Array([
			center + Vector2(0, -3),
			center + Vector2(-2.5, 2.5),
			center + Vector2(2.5, 2.5),
		])
		draw_colored_polygon(tri, COLOR_SHIP)

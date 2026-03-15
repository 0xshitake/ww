extends Node2D
## Procedural world generation. Attached to the World root node.
## Creates terrain tileset, generates noise-based map, places ports, positions ship.

@export var world_seed: int = 0  # 0 = random
@export var map_size: int = 256
@export var tile_size: int = 64

const DEEP_OCEAN := Vector2i(0, 0)
const SHALLOW_WATER := Vector2i(1, 0)
const COASTLINE := Vector2i(2, 0)
const LAND := Vector2i(3, 0)

const PORT_NAMES: Array[String] = [
	"San Miguel", "Port Royal", "Nassau", "Havana",
	"Cartagena", "Tortuga", "Bridgetown", "Maracaibo"
]
const MIN_PORT_DISTANCE: float = 30.0  # tiles
## Note: dock zone radius is defined in scenes/port/port.tscn (CircleShape2D = 80px).

var _tileset: TileSet
var _source_id: int = 0
var _port_cells: Array[Vector2i] = []

@onready var terrain_layer: TileMapLayer = $Terrain
@onready var ports_node: Node2D = $Ports
@onready var ship: CharacterBody2D = $Ship

func _ready() -> void:
	if world_seed == 0:
		world_seed = randi()
	seed(world_seed)
	print("World seed: %d" % world_seed)

	_tileset = _create_tileset()
	terrain_layer.tile_set = _tileset
	_generate_terrain()
	_place_ports()
	_position_ship()
	_configure_camera()

# --- TileSet Creation ---

func _create_tileset() -> TileSet:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(tile_size, tile_size)

	# Physics layer for land collision
	ts.add_physics_layer()
	ts.set_physics_layer_collision_layer(0, 2)
	ts.set_physics_layer_collision_mask(0, 0)

	# Custom data layers
	ts.add_custom_data_layer()
	ts.set_custom_data_layer_name(0, "navigable")
	ts.set_custom_data_layer_type(0, TYPE_BOOL)

	ts.add_custom_data_layer()
	ts.set_custom_data_layer_name(1, "water_depth")
	ts.set_custom_data_layer_type(1, TYPE_INT)

	# Create texture atlas (4 colored tiles in a row)
	var half := tile_size / 2
	var img := Image.create(tile_size * 4, tile_size, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(0, 0, tile_size, tile_size), Color(0.06, 0.10, 0.28))               # deep ocean
	img.fill_rect(Rect2i(tile_size, 0, tile_size, tile_size), Color(0.12, 0.25, 0.50))        # shallow water
	img.fill_rect(Rect2i(tile_size * 2, 0, tile_size, tile_size), Color(0.76, 0.70, 0.50))    # coastline
	img.fill_rect(Rect2i(tile_size * 3, 0, tile_size, tile_size), Color(0.20, 0.42, 0.15))    # land

	var tex := ImageTexture.create_from_image(img)
	var source := TileSetAtlasSource.new()
	source.texture = tex
	source.texture_region_size = Vector2i(tile_size, tile_size)
	_source_id = ts.add_source(source)

	# Create 4 tile entries
	for i in 4:
		source.create_tile(Vector2i(i, 0))

	# Collision polygon (full tile square)
	var collision_poly := PackedVector2Array([
		Vector2(-half, -half), Vector2(half, -half),
		Vector2(half, half), Vector2(-half, half)
	])

	# Deep ocean — navigable, depth 2, no collision
	var deep := source.get_tile_data(DEEP_OCEAN, 0)
	deep.set_custom_data("navigable", true)
	deep.set_custom_data("water_depth", 2)

	# Shallow water — navigable, depth 1, no collision
	var shallow := source.get_tile_data(SHALLOW_WATER, 0)
	shallow.set_custom_data("navigable", true)
	shallow.set_custom_data("water_depth", 1)

	# Coastline — not navigable, depth 0, has collision
	var coast := source.get_tile_data(COASTLINE, 0)
	coast.set_custom_data("navigable", false)
	coast.set_custom_data("water_depth", 0)
	coast.add_collision_polygon(0)
	coast.set_collision_polygon_points(0, 0, collision_poly)

	# Land — not navigable, depth 0, has collision
	var land := source.get_tile_data(LAND, 0)
	land.set_custom_data("navigable", false)
	land.set_custom_data("water_depth", 0)
	land.add_collision_polygon(0)
	land.set_collision_polygon_points(0, 0, collision_poly)

	return ts

# --- Terrain Generation ---

func _generate_terrain() -> void:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves = 5
	noise.frequency = 0.008
	noise.seed = world_seed

	# Domain warp noise for organic coastlines
	var warp_noise := FastNoiseLite.new()
	warp_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	warp_noise.frequency = 0.005
	warp_noise.seed = world_seed + 1

	var half_map := map_size / 2

	for x in range(map_size):
		for y in range(map_size):
			var wx := x - half_map
			var wy := y - half_map

			# Domain warping
			var warp_x := warp_noise.get_noise_2d(float(x), float(y)) * 18.0
			var warp_y := warp_noise.get_noise_2d(float(x) + 100.0, float(y) + 100.0) * 18.0
			var elevation := (noise.get_noise_2d(float(x) + warp_x, float(y) + warp_y) + 1.0) / 2.0

			# Edge gradient: push edges toward ocean to create surrounded islands
			var dx := float(wx) / float(half_map)
			var dy := float(wy) / float(half_map)
			var edge_dist := sqrt(dx * dx + dy * dy)
			elevation -= edge_dist * 0.35

			var cell := Vector2i(wx, wy)
			var atlas_coords: Vector2i

			if elevation < 0.35:
				atlas_coords = DEEP_OCEAN
			elif elevation < 0.48:
				atlas_coords = SHALLOW_WATER
			elif elevation < 0.53:
				atlas_coords = COASTLINE
			else:
				atlas_coords = LAND

			terrain_layer.set_cell(cell, _source_id, atlas_coords)

# --- Port Placement ---

func _place_ports() -> void:
	var candidates := _find_port_candidates()
	candidates.shuffle()

	_port_cells.clear()
	var max_ports := mini(PORT_NAMES.size(), 8)

	for cell in candidates:
		if _port_cells.size() >= max_ports:
			break
		var too_close := false
		for existing in _port_cells:
			if Vector2(cell).distance_to(Vector2(existing)) < MIN_PORT_DISTANCE:
				too_close = true
				break
		if not too_close:
			_port_cells.append(cell)

	# Instantiate port scenes
	var port_scene := preload("res://scenes/port/port.tscn")
	for i in _port_cells.size():
		var port := port_scene.instantiate()
		port.port_id = PORT_NAMES[i].to_lower().replace(" ", "_")
		port.port_name = PORT_NAMES[i]
		port.position = terrain_layer.map_to_local(_port_cells[i])
		ports_node.add_child(port)

	print("Placed %d ports" % _port_cells.size())

func _find_port_candidates() -> Array[Vector2i]:
	var candidates: Array[Vector2i] = []
	var half_map := map_size / 2

	for x in range(map_size):
		for y in range(map_size):
			var cell := Vector2i(x - half_map, y - half_map)
			var atlas := terrain_layer.get_cell_atlas_coords(cell)

			# Look for coastline tiles adjacent to navigable water
			if atlas != COASTLINE:
				continue

			var has_water := false
			for neighbor in terrain_layer.get_surrounding_cells(cell):
				var n_atlas := terrain_layer.get_cell_atlas_coords(neighbor)
				if n_atlas == DEEP_OCEAN or n_atlas == SHALLOW_WATER:
					has_water = true
					break

			if has_water:
				candidates.append(cell)

	return candidates

# --- Ship Positioning ---

func _position_ship() -> void:
	if _port_cells.is_empty():
		# Fallback: find any water near center
		ship.global_position = _find_water_near(Vector2i.ZERO)
		return

	# Start near the first port — find adjacent water tile
	var port_cell := _port_cells[0]
	for neighbor in terrain_layer.get_surrounding_cells(port_cell):
		var tile_data := terrain_layer.get_cell_tile_data(neighbor)
		if tile_data and tile_data.get_custom_data("navigable"):
			ship.global_position = terrain_layer.map_to_local(neighbor)
			return

	# Fallback
	ship.global_position = _find_water_near(port_cell)

func _find_water_near(center: Vector2i) -> Vector2:
	for r in range(1, map_size / 4):
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				if absi(dx) < r and absi(dy) < r:
					continue
				var cell := center + Vector2i(dx, dy)
				var tile_data := terrain_layer.get_cell_tile_data(cell)
				if tile_data and tile_data.get_custom_data("navigable"):
					return terrain_layer.map_to_local(cell)
	return Vector2.ZERO

# --- Camera Configuration ---

func _configure_camera() -> void:
	var cam := ship.get_node_or_null("Camera2D") as Camera2D
	if not cam:
		return
	var bound := (map_size / 2) * tile_size
	cam.limit_left = -bound
	cam.limit_right = bound
	cam.limit_top = -bound
	cam.limit_bottom = bound
	# Sync ship boundary with the computed map bound
	ship.map_bound = float(bound)

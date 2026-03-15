extends TileMapLayer
## Fog of War overlay. Sits above terrain at z_index 20.
## Three tiers: unexplored (opaque black), explored (semi-transparent), visible (no tile).
##
## The fog uses its own TileSet with 2 atlas tiles:
##   (0,0) = fully opaque black (unexplored)
##   (1,0) = semi-transparent dark (explored, ~60% opacity)
## Visible cells have no fog tile set.

## Exploration states.
enum FogState { UNEXPLORED = 0, EXPLORED = 1, VISIBLE = 2 }

const VISION_RADIUS: int = 8
const MAP_SIZE: int = 256
const TILE_SIZE: int = 64

const FOG_UNEXPLORED := Vector2i(0, 0)
const FOG_EXPLORED := Vector2i(1, 0)

## Dictionary[Vector2i, int] tracking the state of every revealed cell.
## Cells not present are implicitly UNEXPLORED.
var cell_states: Dictionary = {}

## Cells currently in the "visible" ring. Tracked so we can demote them
## to "explored" when they leave the vision radius.
var _visible_cells: Array[Vector2i] = []

var _fog_source_id: int = 0
var _initialized: bool = false


func _ready() -> void:
	z_index = 20
	_create_fog_tileset()
	_fill_unexplored()
	_initialized = true


## Build a minimal TileSet with two colored tiles for the fog overlay.
func _create_fog_tileset() -> void:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TILE_SIZE, TILE_SIZE)

	# Create a 2-tile atlas image (opaque black + semi-transparent black).
	var img := Image.create(TILE_SIZE * 2, TILE_SIZE, false, Image.FORMAT_RGBA8)
	# Tile (0,0): fully opaque black — unexplored.
	img.fill_rect(Rect2i(0, 0, TILE_SIZE, TILE_SIZE), Color(0, 0, 0, 1.0))
	# Tile (1,0): semi-transparent dark — explored but not currently visible.
	img.fill_rect(Rect2i(TILE_SIZE, 0, TILE_SIZE, TILE_SIZE), Color(0, 0, 0, 0.6))

	var tex := ImageTexture.create_from_image(img)
	var source := TileSetAtlasSource.new()
	source.texture = tex
	source.texture_region_size = Vector2i(TILE_SIZE, TILE_SIZE)
	_fog_source_id = ts.add_source(source)

	# Register the two tile entries.
	source.create_tile(FOG_UNEXPLORED)
	source.create_tile(FOG_EXPLORED)

	tile_set = ts


## Fill the entire 256x256 map with unexplored fog tiles.
func _fill_unexplored() -> void:
	var half := MAP_SIZE / 2
	for x in range(MAP_SIZE):
		for y in range(MAP_SIZE):
			var cell := Vector2i(x - half, y - half)
			set_cell(cell, _fog_source_id, FOG_UNEXPLORED)


## Called each time the ship enters a new cell. Updates the fog around
## the given center within VISION_RADIUS.
func update_vision(center_cell: Vector2i) -> void:
	if not _initialized:
		return

	# Demote previously visible cells to explored.
	for cell in _visible_cells:
		_set_fog_state(cell, FogState.EXPLORED)
	_visible_cells.clear()

	# Reveal cells within the vision radius (simple circle check).
	var r_sq := VISION_RADIUS * VISION_RADIUS
	for dx in range(-VISION_RADIUS, VISION_RADIUS + 1):
		for dy in range(-VISION_RADIUS, VISION_RADIUS + 1):
			if dx * dx + dy * dy > r_sq:
				continue
			var cell := center_cell + Vector2i(dx, dy)
			_set_fog_state(cell, FogState.VISIBLE)
			_visible_cells.append(cell)


## Apply a fog state to a single cell. Only upgrades state (never re-fog
## a cell that was already explored/visible unless demoting from VISIBLE
## to EXPLORED on vision-ring exit).
func _set_fog_state(cell: Vector2i, state: int) -> void:
	var current: int = cell_states.get(cell, FogState.UNEXPLORED)

	if state == FogState.VISIBLE:
		if current != FogState.VISIBLE:
			cell_states[cell] = FogState.VISIBLE
			# Remove fog tile entirely — terrain shows through.
			erase_cell(cell)
			if current == FogState.UNEXPLORED:
				GameEvents.tile_revealed.emit(cell)
	elif state == FogState.EXPLORED:
		if current == FogState.VISIBLE:
			cell_states[cell] = FogState.EXPLORED
			set_cell(cell, _fog_source_id, FOG_EXPLORED)
		# If already explored or unexplored, do nothing (never downgrade explored → unexplored).


## Returns the fog state for a given cell.
func get_fog_state(cell: Vector2i) -> int:
	return cell_states.get(cell, FogState.UNEXPLORED)


## Returns true if the cell has ever been revealed (explored or visible).
func is_revealed(cell: Vector2i) -> bool:
	return cell_states.get(cell, FogState.UNEXPLORED) != FogState.UNEXPLORED

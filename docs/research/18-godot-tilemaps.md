# Godot 4 TileMap for Top-Down Naval World

> Updated: switched from isometric to top-down. Square tiles simplify everything.

## TileSet Configuration
```
tile_shape = TILE_SHAPE_SQUARE (default)
tile_size = Vector2i(64, 64)  # or 128x128 for more detail
```

No special layout, offset, or shape settings needed.

## Layer Architecture

| Layer | Z-Index | Quadrant Size | Notes |
|-------|---------|---------------|-------|
| deep_ocean | -4 | 32 | Static background |
| shallow_water | -3 | 32 | Animated tiles |
| waves/foam | -2 | 16 | Animated surface detail |
| coastline | -1 | 16 | Terrain autotile transitions |
| land | 0 | 16 | Base terrain |
| land_features | 1 | 16 | Rocks, vegetation |
| port_structures | 2 | 16 | Buildings (or scene tiles) |
| routes_overlay | 5 | 16 | Trade route visualization |
| fog_of_war | 20 | 8 | Frequently updated |

**Key advantage over isometric:** ALL layers use quadrant batching (no Y-sort needed). Better GPU performance across the board.

## Terrain Autotiling for Coastlines
```
Terrain Set 0 — Mode: TERRAIN_MODE_MATCH_CORNERS_AND_SIDES
  Terrain 0: Deep Ocean
  Terrain 1: Shallow Water
  Terrain 2: Beach/Sand
  Terrain 3: Grassland
  Terrain 4: Mountain/Rock
```

For square tiles, you need up to 47 blob autotile variants per terrain type (same as isometric). In practice 15-20 covers common cases.

## Custom Data Layers

| Name | Type | Purpose |
|------|------|---------|
| navigable | bool | Can ships traverse |
| water_depth | int | 0=land, 1=shallow, 2=deep, 3=abyssal |
| wind_zone | int | 0=none, 1=trade, 2=doldrums, 3=westerlies |
| danger_level | float | Piracy/storm risk (0.0-1.0) |
| movement_cost | float | Speed multiplier |
| port_id | int | -1 or port database ID |
| resource_type | String | "fish", "whale", "coral", "" |

```gdscript
var tile_data = layer.get_cell_tile_data(cell)
var is_water = tile_data.get_custom_data("navigable")
```

## Coordinate Conversion (Simplified)
```gdscript
# Square tiles — straightforward
var cell = layer.local_to_map(world_pos)
var world_pos = layer.map_to_local(cell)
var neighbors = layer.get_surrounding_cells(cell)
```

No iso rotation needed. Mouse clicks map directly to tile coordinates.

## Animated Tiles
```gdscript
# 6-frame water animation
atlas.set_tile_animation_frames_count(coords, 6)
atlas.set_tile_animation_speed(coords, 1.0)
# CRITICAL: randomize start times
atlas.set_tile_animation_mode(coords,
    TileSetAtlasSource.TILE_ANIMATION_MODE_RANDOM_START_TIMES)
```

## Scene Tiles (Major Ports)
Use `TileSetScenesCollectionSource` for ports that need complex visuals/animation. Sparingly — each is a full node instance.

## Chunk Streaming (Large Maps)
```gdscript
const CHUNK_SIZE = 32
const LOAD_RADIUS = 3

func update_chunks(camera_cell: Vector2i):
    var cam_chunk = camera_cell / CHUNK_SIZE
    for dx in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
        for dy in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
            var chunk = cam_chunk + Vector2i(dx, dy)
            if chunk not in loaded_chunks:
                load_chunk(chunk)
    unload_distant_chunks(cam_chunk)
```

## Procedural Generation
```gdscript
var noise = FastNoiseLite.new()
noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
noise.fractal_octaves = 5
noise.frequency = 0.005

for x in width:
    for y in height:
        var v = (noise.get_noise_2d(x, y) + 1.0) / 2.0
        var cell = Vector2i(x - width/2, y - height/2)
        if v < 0.45: ocean_cells.append(cell)
        elif v < 0.55: shallow_cells.append(cell)
        else: land_cells.append(cell)

# Terrain connect auto-generates coastline tiles
layer.set_cells_terrain_connect(ocean_cells, 0, TERRAIN_OCEAN)
layer.set_cells_terrain_connect(land_cells, 0, TERRAIN_GRASS)
```

## Key Decisions

| Decision | Recommendation |
|----------|---------------|
| Tile size | 64x64 (clean, performant) or 128x128 (more detail) |
| Quadrant size | 32 for static layers, 8 for fog of war |
| Chunk size | 32x32 tiles for streaming |
| Art tool | Aseprite for pixel art, LDtk for map design |
| Map editor plugin | LDtk with importer-ldtk |

# 01 -- World Generation

## 1. Purpose and Design Intent

The world generator creates a procedural island-archipelago map at startup. It uses layered Simplex noise with domain warping to produce organic coastlines surrounded by ocean, ensuring every playthrough has a unique geography while maintaining the same structural feel: islands in the center, deep ocean at the edges. The system runs once during `_ready()` and produces a fully populated `TileMapLayer` that all other systems (navigation, exploration, economy) read from.

## 2. Source Files

| File | Role |
|---|---|
| `systems/world_generator.gd` | Main generation script; attached to the World root node |
| `scenes/world.tscn` | Scene tree containing the World node, Terrain TileMapLayer, Ports node, and Ship instance |

## 3. State Variables

| Name | Type | Range | Default | Declared | Notes |
|---|---|---|---|---|---|
| `world_seed` | `int` | `0` = random, else any int | `0` | `world_generator.gd:5` | `@export`; if `0`, replaced with `randi()` in `_ready()` |
| `map_size` | `int` | Positive int (designed for 256) | `256` | `world_generator.gd:6` | `@export`; width and height in tiles |
| `tile_size` | `int` | Positive int (designed for 64) | `64` | `world_generator.gd:7` | `@export`; pixels per tile side |
| `_tileset` | `TileSet` | -- | `null` | `world_generator.gd:21` | Created at runtime by `_create_tileset()` |
| `_source_id` | `int` | -- | `0` | `world_generator.gd:22` | Atlas source ID inside the TileSet |
| `_port_cells` | `Array[Vector2i]` | 0..8 entries | `[]` | `world_generator.gd:23` | Tile coords of placed ports |
| `terrain_layer` | `TileMapLayer` | -- | `@onready $Terrain` | `world_generator.gd:25` | The TileMapLayer node receiving generated tiles |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Source | Rationale |
|---|---|---|---|---|
| `DEEP_OCEAN` | `Vector2i(0, 0)` | atlas coords | `world_generator.gd:9` | First tile in the 4-tile atlas strip |
| `SHALLOW_WATER` | `Vector2i(1, 0)` | atlas coords | `world_generator.gd:10` | Second tile |
| `COASTLINE` | `Vector2i(2, 0)` | atlas coords | `world_generator.gd:11` | Third tile |
| `LAND` | `Vector2i(3, 0)` | atlas coords | `world_generator.gd:12` | Fourth tile |
| Noise type | `TYPE_SIMPLEX_SMOOTH` | -- | `world_generator.gd:116` | Smooth gradients; avoids harsh grid artifacts |
| Fractal octaves | `5` | -- | `world_generator.gd:117` | Five octaves balance detail vs. performance on a 256x256 grid |
| Noise frequency | `0.008` | 1/tile | `world_generator.gd:118` | Low frequency produces continent-scale features (~125-tile wavelength) |
| Warp noise type | `TYPE_SIMPLEX_SMOOTH` | -- | `world_generator.gd:123` | Matches main noise for consistency |
| Warp frequency | `0.005` | 1/tile | `world_generator.gd:124` | Even lower than main noise so warp offsets are slowly varying |
| Warp seed offset | `+1` | -- | `world_generator.gd:125` | `world_seed + 1`; decouples warp from elevation so coastlines don't correlate trivially |
| Warp amount | `18.0` | tiles | `world_generator.gd:135-136` | Multiplier on warp noise output; shifts sample coords up to 18 tiles |
| Edge gradient factor | `0.35` | unitless | `world_generator.gd:143` | Subtracted from elevation proportional to distance from center; forces ocean at map edges |
| Elevation threshold: deep ocean | `< 0.35` | normalized 0..1 | `world_generator.gd:148` | Lowest band |
| Elevation threshold: shallow water | `< 0.48` | normalized 0..1 | `world_generator.gd:150` | Mid-low band |
| Elevation threshold: coastline | `< 0.53` | normalized 0..1 | `world_generator.gd:152` | Narrow band (0.48--0.53) creating a thin coastal fringe |
| Elevation threshold: land | `>= 0.53` | normalized 0..1 | `world_generator.gd:154` | Everything above coastline |
| Noise offset for warp Y | `100.0` | tiles | `world_generator.gd:136` | Offsets the second warp sample so X-warp and Y-warp are independent |

## 5. Formulas and Algorithms

### 5.1 Noise Initialization

Two `FastNoiseLite` instances are created:

- **Main noise** (`noise`): TYPE_SIMPLEX_SMOOTH, 5 octaves, frequency 0.008, seeded with `world_seed`.
- **Warp noise** (`warp_noise`): TYPE_SIMPLEX_SMOOTH, default octaves, frequency 0.005, seeded with `world_seed + 1`.

### 5.2 Elevation Calculation

For each tile at iteration indices `(x, y)` where `x, y in [0, map_size)`:

```
wx = x - half_map          # centered world coordinate
wy = y - half_map

warp_x = warp_noise.get_noise_2d(x, y) * 18.0
warp_y = warp_noise.get_noise_2d(x + 100.0, y + 100.0) * 18.0

raw_noise = noise.get_noise_2d(x + warp_x, y + warp_y)   # range [-1, 1]
elevation = (raw_noise + 1.0) / 2.0                        # remap to [0, 1]
```

### 5.3 Edge Gradient

```
dx = wx / half_map          # normalized [-1, 1]
dy = wy / half_map
edge_dist = sqrt(dx^2 + dy^2)   # 0 at center, ~1.41 at corners
elevation -= edge_dist * 0.35
```

### 5.4 Threshold Classification

```
if elevation < 0.35  -> DEEP_OCEAN
elif elevation < 0.48 -> SHALLOW_WATER
elif elevation < 0.53 -> COASTLINE
else                  -> LAND
```

### 5.5 Worked Example

Consider a tile at iteration `(x=128, y=128)` (center of map):

```
wx = 128 - 128 = 0
wy = 128 - 128 = 0

# Warp noise at (128, 128) might return, say, 0.23
warp_x = 0.23 * 18.0 = 4.14
# Warp noise at (228, 228) might return -0.11
warp_y = -0.11 * 18.0 = -1.98

# Main noise at (132.14, 126.02) might return 0.42
elevation = (0.42 + 1.0) / 2.0 = 0.71

# Edge gradient at center:
dx = 0/128 = 0.0
dy = 0/128 = 0.0
edge_dist = 0.0
elevation -= 0.0 * 0.35 = 0.0
# Final elevation = 0.71  ->  LAND (>= 0.53)
```

Now consider a corner tile at iteration `(x=0, y=0)`:

```
wx = 0 - 128 = -128
wy = 0 - 128 = -128

# Suppose warp gives warp_x=3.6, warp_y=-5.4
# Suppose main noise at (3.6, -5.4) returns -0.15
elevation = (-0.15 + 1.0) / 2.0 = 0.425

# Edge gradient at corner:
dx = -128/128 = -1.0
dy = -128/128 = -1.0
edge_dist = sqrt(1.0 + 1.0) = 1.414
elevation -= 1.414 * 0.35 = 0.495
# Final elevation = 0.425 - 0.495 = -0.07  ->  DEEP_OCEAN (< 0.35)
```

This confirms the edge gradient forces corners to deep ocean regardless of noise value.

### 5.6 Tile Placement

Each computed tile is set via:
```
terrain_layer.set_cell(Vector2i(wx, wy), _source_id, atlas_coords)
```

The cell coordinates are in the centered range `(-half_map .. half_map-1)`.

## 6. Signal Contract

### Emits

None directly. World generation is a synchronous one-shot in `_ready()`. Port scenes instantiated during generation emit docking signals (see spec 03).

### Subscribes

None. The generator runs before other systems are initialized.

### Downstream Consumers

| Signal | Emitter | Consumer | Notes |
|---|---|---|---|
| `GameEvents.player_moved` | Ship (`ship.gd:93`) | Multiple systems | Ship reads the TileMapLayer produced by this generator |

## 7. State Machines and Transitions

Not applicable. World generation is a single-pass procedure that runs once during `_ready()`.

### Execution Order

```
_ready()
  |
  +-> seed(world_seed)       # if 0, replaced with randi()
  +-> _create_tileset()      # builds TileSet with 4 tiles, physics, custom data
  +-> _generate_terrain()    # 256x256 noise pass, sets all cells
  +-> _place_ports()         # finds coastline candidates, places up to 8 ports
  +-> _position_ship()       # puts ship on water near first port
  +-> _configure_camera()    # sets camera limits to map bounds
```

## 8. Edge Cases and Boundary Behavior

| Condition | Behavior | Source |
|---|---|---|
| `world_seed == 0` | Replaced with `randi()` before use | `world_generator.gd:30-31` |
| Elevation below 0 after edge gradient | Still classified as DEEP_OCEAN (threshold is `< 0.35`, not `< 0.0`) | `world_generator.gd:148` |
| Corner tiles (edge_dist ~1.41) | `elevation -= 0.495`; virtually guaranteed deep ocean | Formula 5.5 |
| Warp noise output range | `FastNoiseLite` returns `[-1, 1]`; multiplied by 18 gives warp in `[-18, 18]` tiles | `world_generator.gd:135-136` |
| Map size not 256 | `half_map` recalculates; all formulas scale, but thresholds are tuned for 256 | `world_generator.gd:127` |
| No ports placed | Ship falls back to `_find_water_near(Vector2i.ZERO)` spiral search | `world_generator.gd:219-220` |
| No water found in spiral search | Returns `Vector2.ZERO`; ship spawns at origin (may overlap land) | `world_generator.gd:244` |

## 9. Data Format

### Runtime TileSet Structure

The TileSet is created procedurally (not stored as `.tres`). It contains:

- **1 atlas source** (`TileSetAtlasSource`) with a 256x64 pixel image (4 tiles x 1 row).
- **1 physics layer** (index 0): `collision_layer=2`, `collision_mask=0`.
- **2 custom data layers**:
  - Index 0: `"navigable"` (TYPE_BOOL)
  - Index 1: `"water_depth"` (TYPE_INT)

### Tile Atlas Layout

| Atlas Coord | Tile Name | RGB Color | navigable | water_depth | Collision |
|---|---|---|---|---|---|
| `(0,0)` | Deep Ocean | `(0.06, 0.10, 0.28)` | `true` | `2` | None |
| `(1,0)` | Shallow Water | `(0.12, 0.25, 0.50)` | `true` | `1` | None |
| `(2,0)` | Coastline | `(0.76, 0.70, 0.50)` | `false` | `0` | Full-tile square |
| `(3,0)` | Land | `(0.20, 0.42, 0.15)` | `false` | `0` | Full-tile square |

### World Scene Tree (from `world.tscn`)

```
World (Node2D)                    # script: world_generator.gd
  +-- Terrain (TileMapLayer)       # receives generated tiles
  +-- Ports (Node2D, z_index=2)   # container for instantiated port scenes
  +-- Ship (CharacterBody2D)      # instanced from ship.tscn
  +-- [UI nodes: HUD, WindHUD, MarketScreen, etc.]
```

## 10. Configuration and Tuning Guide

| Parameter | Where | Effect of Increase | Effect of Decrease |
|---|---|---|---|
| `world_seed` | Export on World node | Different map layout | Different map layout |
| `map_size` | Export on World node | Larger world; O(n^2) generation time | Smaller world; faster gen |
| `tile_size` | Export on World node | Bigger pixels-per-tile; must update MAP_BOUND in ship.gd | Finer visual resolution |
| `noise.frequency` (0.008) | `world_generator.gd:118` | Smaller islands, more fragmented | Larger landmasses, more continental |
| `noise.fractal_octaves` (5) | `world_generator.gd:117` | More micro-detail in coastlines; slower | Smoother coastlines; faster |
| `warp_noise.frequency` (0.005) | `world_generator.gd:124` | Coastlines warp on a shorter spatial scale | Warp is more uniform / slowly varying |
| Warp amount (18.0) | `world_generator.gd:135-136` | More distorted, irregular coastlines | Straighter, noise-grid-aligned coastlines |
| Edge gradient factor (0.35) | `world_generator.gd:143` | Smaller islands pushed to center; more ocean | Islands can extend closer to map edges |
| Deep threshold (0.35) | `world_generator.gd:148` | Less deep ocean, more shallow | More deep ocean |
| Shallow threshold (0.48) | `world_generator.gd:150` | Narrower shallow band | Wider shallow band |
| Coast threshold (0.53) | `world_generator.gd:152` | Wider coast fringe | Narrower coast; more abrupt land/water boundary |

## 11. Dependencies

| Dependency | Type | Notes |
|---|---|---|
| Godot `FastNoiseLite` | Engine class | Provides `TYPE_SIMPLEX_SMOOTH` noise |
| `TileMapLayer` node | Scene tree | Must exist as child named `Terrain` |
| `Node2D` Ports node | Scene tree | Must exist as child named `Ports` |
| `CharacterBody2D` Ship | Scene tree | Must exist as child named `Ship` |
| `port.tscn` | Preloaded scene | `preload("res://scenes/port/port.tscn")` at line 180 |
| `Camera2D` on Ship | Node tree | Optional; checked with `get_node_or_null` at line 249 |

## 12. Known Limitations and Future Work

- **Single noise layer.** There is no separate moisture or temperature noise to create biome variation within land tiles. Future work could add biomes (jungle, desert, grassland) using a second noise layer.
- **Fixed 4-tile palette.** The tileset is procedurally generated with solid-color rectangles. A future art pass should replace these with hand-drawn or autotiled terrain sprites.
- **Coastline width is narrow.** The threshold window (0.48--0.53) is only 0.05 wide. On some seeds this may produce very thin or absent coastline strips, leaving land tiles directly adjacent to shallow water with no coast buffer.
- **No river or lake generation.** All non-ocean water is part of the same noise-derived elevation surface.
- **O(n^2) generation.** The 256x256 double loop (65,536 iterations) is fast enough for current map sizes but would need chunking or threading for larger maps.
- **Port placement after terrain.** Ports are placed in a separate pass that re-scans the entire map. This could be combined with terrain generation for efficiency.
- **No persistence.** The generated world is not saved to disk. Reloading the scene regenerates from the same seed, but any runtime modifications (e.g., destroyed ports) are lost.

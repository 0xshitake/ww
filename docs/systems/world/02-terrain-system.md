# 02 -- Terrain System

## 1. Purpose and Design Intent

The terrain system defines the physical properties of every tile on the map. It establishes which tiles ships can sail through, which block movement, and what visual representation each tile has. The system is the foundation for collision, navigation, and exploration -- every other system that cares about "what is at this location" reads from the custom data layers and physics configuration defined here.

The design uses exactly four tile types arranged by elevation, creating a natural progression from deep water through shallow water and a coastal fringe to solid land. Physics collisions are only on non-navigable tiles (coastline and land), ensuring the ship cannot beach itself while still sliding smoothly along coastlines.

## 2. Source Files

| File | Role |
|---|---|
| `systems/world_generator.gd` | `_create_tileset()` method (lines 44--110) builds the TileSet, atlas, physics, and custom data |
| `scenes/world.tscn` | Declares the `Terrain` TileMapLayer node that receives the tileset |

## 3. State Variables

The terrain system itself does not maintain mutable state at runtime. The TileSet and its tile data are created once during `_create_tileset()` and assigned to the `TileMapLayer`. Once assigned, tile data is read-only from the perspective of other systems.

| Name | Type | Range | Default | Declared | Notes |
|---|---|---|---|---|---|
| `_tileset` | `TileSet` | -- | `null` | `world_generator.gd:21` | Built programmatically; assigned to `terrain_layer.tile_set` |
| `_source_id` | `int` | -- | `0` | `world_generator.gd:22` | Atlas source index returned by `ts.add_source()` |

## 4. Constants and Magic Numbers

### 4.1 Atlas Coordinates

| Name | Value | Source | Notes |
|---|---|---|---|
| `DEEP_OCEAN` | `Vector2i(0, 0)` | `world_generator.gd:9` | First column in 4-tile strip |
| `SHALLOW_WATER` | `Vector2i(1, 0)` | `world_generator.gd:10` | Second column |
| `COASTLINE` | `Vector2i(2, 0)` | `world_generator.gd:11` | Third column |
| `LAND` | `Vector2i(3, 0)` | `world_generator.gd:12` | Fourth column |

### 4.2 Tile Colors (RGB)

| Tile | Color | RGB Tuple | Source |
|---|---|---|---|
| Deep Ocean | Dark navy | `(0.06, 0.10, 0.28, 1.0)` | `world_generator.gd:65` |
| Shallow Water | Medium blue | `(0.12, 0.25, 0.50, 1.0)` | `world_generator.gd:66` |
| Coastline | Sandy tan | `(0.76, 0.70, 0.50, 1.0)` | `world_generator.gd:67` |
| Land | Forest green | `(0.20, 0.42, 0.15, 1.0)` | `world_generator.gd:68` |

### 4.3 Physics Layer

| Property | Value | Source | Notes |
|---|---|---|---|
| Physics layer index | `0` | `world_generator.gd:49` | Only one physics layer |
| `collision_layer` | `2` (bit 2) | `world_generator.gd:50` | Terrain occupies layer 2 |
| `collision_mask` | `0` | `world_generator.gd:51` | Terrain does not detect collisions itself |

### 4.4 Tile Size

| Property | Value | Unit | Source |
|---|---|---|---|
| `tile_size` | `64` | pixels | `world_generator.gd:7` (default export value) |
| Atlas image dimensions | `256 x 64` | pixels | Computed: `tile_size * 4` x `tile_size` at `world_generator.gd:64` |
| Collision polygon half-extent | `32` | pixels | `tile_size / 2` at `world_generator.gd:63` |

## 5. Formulas and Algorithms

### 5.1 Atlas Texture Construction

A single `Image` of size `(tile_size * 4, tile_size)` is created and filled with four solid-color rectangles:

```
img = Image.create(256, 64, false, FORMAT_RGBA8)
img.fill_rect(Rect2i(  0, 0, 64, 64), deep_ocean_color)
img.fill_rect(Rect2i( 64, 0, 64, 64), shallow_water_color)
img.fill_rect(Rect2i(128, 0, 64, 64), coastline_color)
img.fill_rect(Rect2i(192, 0, 64, 64), land_color)
```

This image is wrapped in an `ImageTexture` and assigned to a `TileSetAtlasSource` with `texture_region_size = Vector2i(64, 64)`.

### 5.2 Collision Polygon

A full-tile square polygon is defined from the tile center:

```
half = tile_size / 2 = 32
collision_poly = [
    Vector2(-32, -32),   # top-left
    Vector2( 32, -32),   # top-right
    Vector2( 32,  32),   # bottom-right
    Vector2(-32,  32)    # bottom-left
]
```

This polygon is added only to **Coastline** and **Land** tiles (lines 100-101, 107-108). Deep Ocean and Shallow Water tiles have no collision polygon, allowing free ship passage.

### 5.3 Custom Data Assignment

Each tile gets two custom data values:

| Tile | `navigable` (bool) | `water_depth` (int) |
|---|---|---|
| Deep Ocean | `true` | `2` |
| Shallow Water | `true` | `1` |
| Coastline | `false` | `0` |
| Land | `false` | `0` |

### 5.4 Worked Example: Querying Tile Data at Runtime

Given a world position `Vector2(500, -300)`, another system can query terrain:

```gdscript
var cell = terrain_layer.local_to_map(Vector2(500, -300))
# With tile_size=64: cell = Vector2i(7, -5) (approx, depends on rounding)

var tile_data = terrain_layer.get_cell_tile_data(cell)
var can_sail = tile_data.get_custom_data("navigable")   # true or false
var depth = tile_data.get_custom_data("water_depth")     # 0, 1, or 2
```

The ship uses this exact pattern in `ship.gd:88-93` to detect cell changes and emit `player_moved`.

## 6. Signal Contract

### Emits

The terrain system emits no signals. It is passive data.

### Subscribes

The terrain system subscribes to no signals.

### Read By

| System | How | Purpose |
|---|---|---|
| Ship (`ship.gd`) | `terrain_layer.local_to_map()` + `get_cell_tile_data()` | Detect cell changes, emit `player_moved` |
| Port placement (`world_generator.gd`) | `terrain_layer.get_cell_atlas_coords()` | Find coastline candidates |
| Ship positioning (`world_generator.gd`) | `get_cell_tile_data().get_custom_data("navigable")` | Find safe spawn location |
| CharacterBody2D physics | Automatic via physics layer | Collision detection and sliding |

## 7. State Machines and Transitions

Not applicable. Tile data is immutable after generation.

## 8. Edge Cases and Boundary Behavior

| Condition | Behavior | Source |
|---|---|---|
| Querying cell outside generated range | `get_cell_tile_data()` returns `null`; callers must null-check | Used in `world_generator.gd:227`, `world_generator.gd:240` |
| Ship on tile boundary | `CharacterBody2D.move_and_slide()` handles collision with `safe_margin=2.0` to prevent tunneling at seams | `ship.tscn:13` |
| Coastline tile with no adjacent water | Valid tile; just not a port candidate. The tile still has collision and is non-navigable | `world_generator.gd:200-211` |
| `tile_size` changed from 64 | Atlas image, collision polygon, and all pixel-dependent calculations scale automatically since they use `tile_size` variable | `world_generator.gd:63-64` |
| `collision_mask=0` on physics layer | Terrain never initiates collision detection; it is purely passive. Only objects with `collision_mask` bit 2 set (i.e., the ship) will collide with terrain | `world_generator.gd:51` |

## 9. Data Format

### Custom Data Layer Schema

```
Layer 0: "navigable"
  Type: TYPE_BOOL
  Values: true (water tiles), false (land/coast tiles)

Layer 1: "water_depth"
  Type: TYPE_INT
  Values: 0 (coast/land), 1 (shallow), 2 (deep)
```

### TileSet Structure (Procedural)

```
TileSet
  tile_size: Vector2i(64, 64)
  physics_layers: 1
    [0]: collision_layer=2, collision_mask=0
  custom_data_layers: 2
    [0]: "navigable" (TYPE_BOOL)
    [1]: "water_depth" (TYPE_INT)
  sources: 1
    [0]: TileSetAtlasSource
      texture: ImageTexture (256x64)
      texture_region_size: Vector2i(64, 64)
      tiles:
        (0,0): deep ocean   - navigable=true,  water_depth=2, no collision
        (1,0): shallow water - navigable=true,  water_depth=1, no collision
        (2,0): coastline     - navigable=false, water_depth=0, collision polygon
        (3,0): land          - navigable=false, water_depth=0, collision polygon
```

## 10. Configuration and Tuning Guide

| Parameter | Where | Effect of Increase | Effect of Decrease |
|---|---|---|---|
| `tile_size` | `world_generator.gd:7` | Larger visual tiles; must also adjust `MAP_BOUND` in `ship.gd` and `PORT_DOCK_RADIUS` | Finer-grained terrain; more tiles visible on screen |
| Deep Ocean color | `world_generator.gd:65` | Lighter deep water | Darker deep water |
| Shallow Water color | `world_generator.gd:66` | Brighter mid-depth water | Darker mid-depth water |
| Coastline color | `world_generator.gd:67` | Lighter sand | Darker sand |
| Land color | `world_generator.gd:68` | Brighter vegetation | Darker vegetation |
| `collision_layer` (currently 2) | `world_generator.gd:50` | Different physics layer bit | Must match ship's `collision_mask` |
| `water_depth` values | `world_generator.gd:89,95` | Higher depth values available for future mechanics (speed penalties, sea monsters) | Fewer depth distinctions |
| Collision polygon shape | `world_generator.gd:81-84` | Could use smaller polygon for partial-tile collision (e.g., diagonal coastlines) | Current full-tile square is the simplest option |

**Important coupling:** The ship's `collision_mask` (bit 2, set in `ship.tscn:12`) must match the terrain's `collision_layer` (bit 2). Changing one without the other breaks collision entirely.

## 11. Dependencies

| Dependency | Type | Notes |
|---|---|---|
| Godot `TileSet` / `TileSetAtlasSource` API | Engine | Used to build tileset programmatically |
| Godot `Image` / `ImageTexture` | Engine | Used to create the atlas texture at runtime |
| `TileMapLayer` node | Scene tree | Must exist as `$Terrain` child of World |
| `world_generator.gd` | Script | Terrain is created as part of world generation, not independently |

## 12. Known Limitations and Future Work

- **Solid-color tiles.** No texture variation, no autotiling. A future art pass should add sprite-based tiles with autotile rules for natural-looking coastline transitions.
- **Binary navigability.** Tiles are either fully navigable or fully blocked. There is no concept of "difficult terrain" (e.g., shoals that slow the ship but allow passage). The `water_depth` custom data layer is present for this purpose but not yet consumed.
- **Full-tile collision polygons.** Coastline collision uses a full square, making shores feel blocky. Diagonal or curved collision shapes would improve the feel of sailing along coastlines.
- **No terrain modification.** Tiles cannot be changed after generation (e.g., building a dock, clearing a channel). The TileMapLayer API supports runtime `set_cell()` calls, but no system currently uses them.
- **Single atlas source.** All four tiles are in one 4x1 atlas row. Adding more tile variants (e.g., reef, sand, rock) requires expanding the atlas or adding additional sources.

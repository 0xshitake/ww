# 04 -- Map Boundaries

## 1. Purpose and Design Intent

The map boundary system ensures the player, camera, and all world content stay within the generated map area. It operates at three levels: tile coordinate boundaries (defining the valid range of tile cells), pixel-space position clamping (preventing the ship from sailing off the edge), and camera limits (preventing the viewport from showing void beyond the map). Together these create a seamless bounded world where the player can sail to the edges but never beyond.

## 2. Source Files

| File | Role |
|---|---|
| `systems/world_generator.gd` | Defines `map_size` and `tile_size`; computes `half_map`; sets camera limits in `_configure_camera()`; sets `ship.map_bound` dynamically |
| `scenes/ship/ship.gd` | Defines `map_bound` variable (set by WorldGenerator); clamps ship position every physics frame |
| `scenes/ship/ship.tscn` | Contains the Camera2D node whose limits are configured |

## 3. State Variables

| Name | Type | Range | Default | Declared | Notes |
|---|---|---|---|---|---|
| `map_size` | `int` | Positive int | `256` | `world_generator.gd:6` | Width and height of map in tiles |
| `tile_size` | `int` | Positive int | `64` | `world_generator.gd:7` | Pixels per tile side |
| `map_bound` | `float` | -- | `8192.0` | `ship.gd:28` | Variable; max absolute pixel coordinate for ship position. Dynamically set by WorldGenerator in `_configure_camera()`. |

Derived values (not stored as variables but computed inline):

| Name | Formula | Value (defaults) | Where Used |
|---|---|---|---|
| `half_map` | `map_size / 2` | `128` | `world_generator.gd:127,192` |
| `bound` | `(map_size / 2) * tile_size` | `8192` | `world_generator.gd:252` |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Source | Rationale |
|---|---|---|---|---|
| `map_bound` (default) | `8192.0` | pixels | `ship.gd:28` | Default value; overwritten at runtime by WorldGenerator to match `(map_size / 2) * tile_size` |
| `map_size` | `256` | tiles | `world_generator.gd:6` | Default export value |
| `tile_size` | `64` | pixels | `world_generator.gd:7` | Default export value |
| Camera `limit_left` | `-bound` = `-8192` | pixels | `world_generator.gd:253` | Computed dynamically |
| Camera `limit_right` | `bound` = `8192` | pixels | `world_generator.gd:254` | Computed dynamically |
| Camera `limit_top` | `-bound` = `-8192` | pixels | `world_generator.gd:255` | Computed dynamically |
| Camera `limit_bottom` | `bound` = `8192` | pixels | `world_generator.gd:256` | Computed dynamically |

## 5. Formulas and Algorithms

### 5.1 Coordinate System

The map uses a **centered** coordinate system. The origin `(0, 0)` is at the center of the map.

**Tile coordinates:**
```
Range: [-half_map, half_map - 1]
       = [-128, 127]
Total tiles per axis: 256
```

**Pixel coordinates:**
```
Range: [-half_map * tile_size, half_map * tile_size]
       = [-8192, 8192]
Total pixels per axis: 16384
```

### 5.2 Tile-to-Pixel Relationship

```
pixel_x = tile_x * tile_size + tile_size/2    (tile center)
pixel_y = tile_y * tile_size + tile_size/2
```

For tile `(-128, -128)` (top-left corner):
```
pixel_x = -128 * 64 + 32 = -8160   (center of that tile)
pixel_y = -128 * 64 + 32 = -8160
```

For tile `(127, 127)` (bottom-right corner):
```
pixel_x = 127 * 64 + 32 = 8160
pixel_y = 127 * 64 + 32 = 8160
```

The edges of the outermost tiles extend to:
```
left edge:   -128 * 64        = -8192
right edge:  127 * 64 + 64    =  8192
top edge:    -128 * 64        = -8192
bottom edge: 127 * 64 + 64    =  8192
```

### 5.3 Ship Position Clamping

Every physics frame, after `move_and_slide()`:

```gdscript
global_position.x = clampf(global_position.x, -map_bound, map_bound)
global_position.y = clampf(global_position.y, -map_bound, map_bound)
```

The value of `map_bound` is set dynamically by WorldGenerator in `_configure_camera()`:

```gdscript
ship.map_bound = float(bound)   # bound = (map_size / 2) * tile_size
```

With default settings, this creates a hard boundary at `(-8192, -8192)` to `(8192, 8192)`.

### 5.4 Camera Limit Configuration

In `_configure_camera()`:

```gdscript
var bound := (map_size / 2) * tile_size    # = 128 * 64 = 8192
cam.limit_left = -bound      # -8192
cam.limit_right = bound      #  8192
cam.limit_top = -bound       # -8192
cam.limit_bottom = bound     #  8192
# Sync ship boundary with the computed map bound
ship.map_bound = float(bound)
```

Camera limits prevent the viewport from scrolling beyond the map edges. The ship's `map_bound` variable is also set here, ensuring it always matches the computed camera limits. The Camera2D node respects these limits even when the ship (its parent) is near the boundary, so the viewport stops scrolling before showing void.

### 5.5 Worked Example: Ship at Map Edge

Ship is at `global_position = Vector2(8100, -300)` moving east at 200 px/s. After one frame (delta = 0.016s):

```
# move_and_slide() would produce something like:
unclamped_x = 8100 + 200 * 0.016 = 8103.2

# Position clamping:
global_position.x = clampf(8103.2, -8192, 8192)
# 8103.2 < 8192, so no clamping yet

# Several frames later, ship reaches 8200:
global_position.x = clampf(8200, -8192, 8192) = 8192
# Ship stops at map boundary
```

### 5.6 Worked Example: Camera at Edge

Ship is at `(8192, 0)`. Camera zoom is `Vector2(2, 2)`, viewport is `1280x720`. Visible area at zoom 2:

```
visible_width = 1280 / 2.0 = 640 pixels
visible_height = 720 / 2.0 = 360 pixels

# Camera would want to center on (8192, 0):
desired_left = 8192 - 320 = 7872
desired_right = 8192 + 320 = 8512

# But limit_right = 8192, so camera shifts left:
actual_right = 8192
actual_left = 8192 - 640 = 7552

# The ship appears right-of-center on screen
```

### 5.7 Half-Map Calculation

`half_map` is used in terrain generation to convert from iteration indices `[0, map_size)` to centered tile coordinates `[-half_map, half_map-1]`:

```
half_map = map_size / 2 = 256 / 2 = 128

# Iteration (x=0, y=0) -> cell (-128, -128)    top-left
# Iteration (x=128, y=128) -> cell (0, 0)       center
# Iteration (x=255, y=255) -> cell (127, 127)   bottom-right
```

## 6. Signal Contract

### Emits

None. Map boundaries are enforced passively through clamping and camera limits.

### Subscribes

None.

### Indirect Dependencies

| System | Interaction | Notes |
|---|---|---|
| Ship physics | Position clamping reads `map_bound` | `ship.gd:74-75` |
| Camera2D | Limit properties set by `_configure_camera()` | `world_generator.gd:248-258` |
| WorldGenerator | Sets `ship.map_bound` in `_configure_camera()` | `world_generator.gd:258` |
| Terrain generation | Uses `half_map` for coordinate centering | `world_generator.gd:127` |

## 7. State Machines and Transitions

Not applicable. Boundaries are static constraints, not state-driven.

## 8. Edge Cases and Boundary Behavior

| Condition | Behavior | Source |
|---|---|---|
| Ship reaches map corner `(8192, 8192)` | Position clamped on both axes simultaneously; ship stops completely at corner | `ship.gd:74-75` |
| Ship velocity points off-map | `move_and_slide()` executes normally, then clamp overrides position. No velocity zeroing -- ship retains its speed but position is stuck | `ship.gd:71,74-75` |
| Camera at corner with high zoom-out | Camera limits constrain all four edges; if viewport is larger than map, camera centers on map | Godot Camera2D behavior |
| `map_size` or `tile_size` changed | Both camera limits and `ship.map_bound` are computed dynamically from `(map_size / 2) * tile_size` in `_configure_camera()`, so they stay in sync automatically | `world_generator.gd:252-258` |
| WorldGenerator absent (ship not parented under World) | `map_bound` retains its default value of `8192.0`. Ship clamps to the default boundary, which may not match the actual map extent | `ship.gd:28` |
| Negative map_size | Integer division `map_size / 2` produces negative `half_map`; all coordinates invert. Not a supported configuration | -- |
| Ship exactly at map_bound | `clampf(8192.0, -8192.0, 8192.0)` returns `8192.0`; ship sits on boundary | `ship.gd:74` |

## 9. Data Format

Not applicable. Map boundaries do not have a data file or resource format. All values are either constants in scripts or computed at runtime.

### Coordinate Reference

```
Tile Space:
  Origin: (0, 0) = center of map
  X axis: positive = east
  Y axis: positive = south (Godot 2D convention)
  Range: [-128, 127] on each axis (for map_size=256)

Pixel Space:
  Origin: (0, 0) = center of map
  X axis: positive = east
  Y axis: positive = south
  Range: [-8192, 8192] on each axis (for map_size=256, tile_size=64)

Camera Limits:
  left:   -8192
  right:   8192
  top:    -8192
  bottom:  8192
```

## 10. Configuration and Tuning Guide

| Parameter | Where | Effect of Increase | Effect of Decrease |
|---|---|---|---|
| `map_size` | `world_generator.gd:6` | Larger map; camera limits and `ship.map_bound` scale automatically | Smaller map; both boundaries shrink automatically |
| `tile_size` | `world_generator.gd:7` | Each tile covers more pixels; map pixel extent grows; boundaries scale automatically | Finer tiles; smaller pixel extent |
| `map_bound` (default) | `ship.gd:28` | Only matters if WorldGenerator does not run (e.g., test scenes). Overwritten at runtime by WorldGenerator. | Same caveat |

**Dynamic coupling:** `map_bound` in `ship.gd` defaults to `8192.0` but is overwritten by WorldGenerator in `_configure_camera()` via `ship.map_bound = float(bound)`. This ensures the ship boundary always matches the camera limits derived from `(map_size / 2) * tile_size`, regardless of export value changes.

## 11. Dependencies

| Dependency | Type | Notes |
|---|---|---|
| `map_size` and `tile_size` exports | World generator | Define the world extent |
| Camera2D node | Scene tree | Must be a child of Ship named `Camera2D` |
| `CharacterBody2D.global_position` | Engine | Position clamping modifies this directly |
| Godot Camera2D limits | Engine | Built-in limit_left/right/top/bottom properties |

## 12. Known Limitations and Future Work

- **Default map_bound only used without WorldGenerator.** The `map_bound` variable defaults to `8192.0` but is overwritten at runtime by WorldGenerator. If the ship is used in a test scene without WorldGenerator, the default applies and may not match the actual map extent.
- **Hard stop at boundary.** The ship hits an invisible wall at the map edge. A more polished approach would use a visual indicator (fog, wind resistance, sea monsters) to signal the boundary before the clamp kicks in.
- **No wrapping.** The map does not wrap east-west (cylindrical projection). This is intentional for the current island-in-ocean design but limits future expansion to a global map.
- **Square map only.** `map_size` is used for both width and height. Rectangular maps would require separate `map_width` and `map_height` variables.
- **Camera limits are set once.** If the map were to resize at runtime (e.g., discovering new regions), camera limits would need to be updated dynamically.
- **Position clamp after move_and_slide.** Clamping after physics means the ship can briefly overlap the boundary for one frame before being corrected. In practice this is imperceptible at 60fps, but it means collision response from `move_and_slide` may be calculated against an off-map position.

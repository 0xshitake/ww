# 08 -- Camera System

## 1. Purpose and Design Intent

The camera system provides a smooth, player-following viewport with scroll-wheel zoom and velocity-based lookahead. It is implemented as a `Camera2D` node that is a direct child of the Ship node, inheriting the ship's position automatically through the scene tree. Position smoothing creates a slight lag that makes movement feel fluid rather than rigid. The lookahead offset shifts the camera in the ship's direction of travel so the player can see more of what is ahead. Camera limits, set by the world generator, prevent the viewport from scrolling beyond the map edges.

## 2. Source Files

| File | Role |
|---|---|
| `scenes/ship/ship.tscn` | Camera2D node definition: zoom, position_smoothing_enabled, position_smoothing_speed |
| `scenes/ship/ship.gd` | Lookahead offset calculation (lines 78-81); scroll wheel zoom (lines 192-203) |
| `systems/world_generator.gd` | Camera limit configuration in `_configure_camera()` (lines 248-256) |

## 3. State Variables

| Name | Type | Range | Default | Declared | Notes |
|---|---|---|---|---|---|
| `zoom` | `Vector2` | `(0.5, 0.5)` to `(4.0, 4.0)` | `Vector2(2, 2)` | `ship.tscn:25` | Camera zoom level; higher = zoomed in |
| `offset` | `Vector2` | varies | `Vector2(0, 0)` | Camera2D built-in | Lookahead offset, updated each frame |
| `position_smoothing_enabled` | `bool` | -- | `true` | `ship.tscn:26` | Enables position interpolation |
| `position_smoothing_speed` | `float` | > 0 | `6.0` | `ship.tscn:27` | How quickly camera catches up to target position |
| `limit_left` | `int` | any | `-8192` | Set in `world_generator.gd:253` | Left edge of camera bounds |
| `limit_right` | `int` | any | `8192` | Set in `world_generator.gd:254` | Right edge of camera bounds |
| `limit_top` | `int` | any | `-8192` | Set in `world_generator.gd:255` | Top edge of camera bounds |
| `limit_bottom` | `int` | any | `8192` | Set in `world_generator.gd:256` | Bottom edge of camera bounds |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Source | Rationale |
|---|---|---|---|---|
| Default zoom | `Vector2(2, 2)` | multiplier | `ship.tscn:25` | 2x zoom shows a focused view of the ship and nearby terrain |
| Zoom minimum | `0.5` | multiplier | `ship.gd:198,200` | Most zoomed out; shows 4x more area than default |
| Zoom maximum | `4.0` | multiplier | `ship.gd:198,200` | Most zoomed in; shows 4x less area than default |
| Zoom in factor | `1.1` | multiplier per scroll tick | `ship.gd:198` | `zoom.x * 1.1` per wheel-up event |
| Zoom out factor | `0.9` | multiplier per scroll tick | `ship.gd:200` | `zoom.x * 0.9` per wheel-down event; `1/1.1 ≈ 0.909`, so `0.9` is close to symmetric |
| Position smoothing speed | `6.0` | units/s | `ship.tscn:27` | How quickly camera interpolates to target; higher = snappier |
| Lookahead distance | `40.0` | pixels | `ship.gd:80` | Maximum offset ahead of ship in velocity direction |
| Lookahead lerp speed | `2.0` | blend factor /s | `ship.gd:81` | How quickly the offset transitions |
| Camera limit bound | `(map_size/2) * tile_size` | pixels | `world_generator.gd:252` | Default: `128 * 64 = 8192` |
| Viewport width | `1280` | pixels | `project.godot` | Display/window/size/viewport_width |
| Viewport height | `720` | pixels | `project.godot` | Display/window/size/viewport_height |

## 5. Formulas and Algorithms

### 5.1 Scroll Wheel Zoom

```gdscript
func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseButton:
        var cam := $Camera2D as Camera2D
        if not cam:
            return
        if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
            var z := clampf(cam.zoom.x * 1.1, 0.5, 4.0)
            cam.zoom = Vector2(z, z)
        elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
            var z := clampf(cam.zoom.x * 0.9, 0.5, 4.0)
            cam.zoom = Vector2(z, z)
```

Zoom is multiplicative: each scroll tick multiplies the current zoom by 1.1 (in) or 0.9 (out), then clamps to `[0.5, 4.0]`.

**Worked example -- zoom in from default:**

```
Start: zoom = 2.0
Scroll up: 2.0 * 1.1 = 2.2 -> clamp(2.2, 0.5, 4.0) = 2.2
Scroll up: 2.2 * 1.1 = 2.42
Scroll up: 2.42 * 1.1 = 2.662
...
After 7 scrolls: 2.0 * 1.1^7 = 2.0 * 1.949 = 3.897
After 8 scrolls: 3.897 * 1.1 = 4.287 -> clamped to 4.0
```

**Worked example -- zoom out from default:**

```
Start: zoom = 2.0
Scroll down: 2.0 * 0.9 = 1.8
Scroll down: 1.8 * 0.9 = 1.62
...
After 13 scrolls: 2.0 * 0.9^13 = 2.0 * 0.254 = 0.508
After 14 scrolls: 0.508 * 0.9 = 0.457 -> clamped to 0.5
```

### 5.2 Visible Area at Different Zoom Levels

```
visible_width = viewport_width / zoom.x
visible_height = viewport_height / zoom.y
```

| Zoom | Visible Width | Visible Height | Tiles Visible (w) | Tiles Visible (h) |
|---|---|---|---|---|
| 0.5 | 2560 px | 1440 px | 40 | 22.5 |
| 1.0 | 1280 px | 720 px | 20 | 11.25 |
| 2.0 (default) | 640 px | 360 px | 10 | 5.625 |
| 4.0 | 320 px | 180 px | 5 | 2.8125 |

### 5.3 Lookahead Offset

Each physics frame:

```gdscript
var lookahead := velocity.normalized() * 40.0
cam.offset = cam.offset.lerp(lookahead, 2.0 * delta)
```

- `velocity.normalized()` gives the unit direction of travel.
- Multiplied by `40.0` gives a target offset of 40 pixels ahead.
- `lerp` with factor `2.0 * delta` smoothly transitions the current offset toward the target.

**Worked example -- ship moving north at 150 px/s:**

```
velocity = (0, -150)
velocity.normalized() = (0, -1)
lookahead = (0, -1) * 40 = (0, -40)

# Frame 1 (offset starts at (0,0)):
offset = lerp((0,0), (0,-40), 2.0 * 0.016) = lerp((0,0), (0,-40), 0.032)
       = (0, -1.28)

# Frame 2:
offset = lerp((0,-1.28), (0,-40), 0.032)
       = (0, -1.28 + 0.032 * (-40 - (-1.28)))
       = (0, -1.28 + 0.032 * (-38.72))
       = (0, -1.28 - 1.239)
       = (0, -2.519)

# After ~1 second (62 frames), offset ≈ (0, -31.8)
# After ~2 seconds, offset ≈ (0, -38.6)
# Asymptotically approaches (0, -40) but never quite reaches it
```

**Worked example -- ship stops (velocity goes to zero):**

```
velocity = (0, 0)
lookahead = (0, 0).normalized() * 40 = (0, 0)  # normalized of zero is zero

# Offset lerps back toward (0, 0):
# If current offset is (0, -35):
offset = lerp((0,-35), (0,0), 0.032)
       = (0, -35 + 0.032 * 35)
       = (0, -33.88)
# Slowly returns to center over ~2 seconds
```

### 5.4 Camera Limits

Set once during world generation:

```gdscript
var bound := (map_size / 2) * tile_size    # 128 * 64 = 8192
cam.limit_left = -bound      # -8192
cam.limit_right = bound      #  8192
cam.limit_top = -bound       # -8192
cam.limit_bottom = bound     #  8192
```

When the camera would show area beyond these limits, Godot shifts the viewport to keep within bounds. This means the ship may not always be centered on screen when near map edges.

### 5.5 Worked Example: Camera Near Edge

Ship at `(8000, 0)`, zoom = 2.0:

```
visible_half_width = 1280 / 2.0 / 2 = 320 px
camera_left_edge = 8000 - 320 = 7680
camera_right_edge = 8000 + 320 = 8320

limit_right = 8192
8320 > 8192 -> camera shifts left by (8320 - 8192) = 128 pixels

Actual camera view: 7552 to 8192
Ship appears at (8000 - 7552) / (8192 - 7552) = 448/640 = 70% from left edge
```

## 6. Signal Contract

### Emits

None. The camera is purely visual and does not communicate with other systems via signals.

### Subscribes

None directly. The camera reads from:
- Ship's `velocity` (for lookahead calculation)
- Mouse input events (for zoom)
- Camera limit values (set once by world generator)

## 7. State Machines and Transitions

Not applicable. The camera updates smoothly every frame without discrete states.

## 8. Edge Cases and Boundary Behavior

| Condition | Behavior | Source |
|---|---|---|
| Camera2D is null | Lookahead and zoom code check `if cam` / `if not cam: return` before accessing | `ship.gd:78-79`, `ship.gd:195-196` |
| Zoom at minimum (0.5) | Further scroll-down has no effect; `clampf` returns 0.5 | `ship.gd:200` |
| Zoom at maximum (4.0) | Further scroll-up has no effect; `clampf` returns 4.0 | `ship.gd:198` |
| Ship velocity is zero | `velocity.normalized()` returns `Vector2.ZERO`; lookahead target is `(0,0)`; offset lerps back to center | `ship.gd:80` |
| Ship at map corner | Camera limits constrain on two axes simultaneously; ship appears in corner of viewport | Godot Camera2D behavior |
| Viewport larger than map at extreme zoom-out | At zoom 0.5, visible area is 2560x1440 px. Map is 16384x16384 px. No issue -- viewport is always much smaller than map | -- |
| Very fast lookahead changes (ship turns quickly) | Lerp factor `2.0 * delta ≈ 0.032` per frame provides smooth transition; no jerky camera | `ship.gd:81` |
| `position_smoothing_speed` = 6.0 | Higher values make camera follow more tightly; lower values add more lag. At 6.0, there is noticeable but comfortable smoothing | `ship.tscn:27` |

## 9. Data Format

### Camera2D Node Configuration (`ship.tscn`)

```
[node name="Camera2D" type="Camera2D" parent="."]
zoom = Vector2(2, 2)
position_smoothing_enabled = true
position_smoothing_speed = 6.0
```

Camera limits are not set in the `.tscn` file; they are configured at runtime by `world_generator.gd:248-256`.

## 10. Configuration and Tuning Guide

| Parameter | Where | Effect of Increase | Effect of Decrease |
|---|---|---|---|
| Default zoom (2.0) | `ship.tscn:25` | Start more zoomed in; see less area | Start more zoomed out; see more area |
| Zoom min (0.5) | `ship.gd:198,200` | Allow further zoom out (lower value = more zoom out); may expose map edge void at extremes | Restrict zoom out |
| Zoom max (4.0) | `ship.gd:198,200` | Allow further zoom in (higher value = more zoom in); pixelation at extreme zoom | Restrict zoom in |
| Zoom factor (1.1 / 0.9) | `ship.gd:198,200` | Faster zoom per scroll tick (e.g., 1.2/0.8 = 20% per tick) | Slower, more precise zoom control |
| `position_smoothing_speed` (6.0) | `ship.tscn:27` | Snappier camera follow; less perceived lag | More floaty; greater separation between ship and camera center |
| Lookahead distance (40.0) | `ship.gd:80` | Camera looks further ahead; more anticipation | Camera stays closer to center; less preview of upcoming terrain |
| Lookahead lerp speed (2.0) | `ship.gd:81` | Offset changes more quickly when turning; more responsive but slightly jerky | Offset changes slowly; smoother transitions but less responsive |

### Recommended Tuning Process

1. Set `position_smoothing_speed` first. Values 4-8 feel natural; below 3 feels disconnected, above 10 feels rigid.
2. Adjust lookahead distance based on default zoom level. At zoom 2.0, the viewport is 640px wide, so a 40px offset is about 6% of screen width -- subtle but helpful.
3. Zoom range should match map detail level. If tiles are 64px solid colors, extreme zoom-in (4.0) shows large colored blocks which may look poor.

## 11. Dependencies

| Dependency | Type | Notes |
|---|---|---|
| Camera2D node | Scene tree | Must be child of Ship named `Camera2D` |
| Ship velocity | Ship state | Read each frame for lookahead calculation |
| World generator | Startup | Calls `_configure_camera()` to set limits |
| `InputEventMouseButton` | Engine | Zoom input via `_unhandled_input` |

## 12. Known Limitations and Future Work

- **No zoom smoothing.** Zoom changes are instant (one step per scroll tick). A smooth zoom interpolation (lerping `zoom` toward a target over multiple frames) would feel more polished.
- **No zoom-dependent lookahead.** The lookahead distance is fixed at 40 pixels regardless of zoom level. When zoomed out, 40px is a tiny fraction of the viewport; when zoomed in, it is a large fraction. Scaling lookahead by zoom would maintain consistent feel.
- **No camera shake.** There is no support for screen shake (e.g., on collision, during storms). A camera shake system would need to add temporary offset noise.
- **Lookahead uses velocity direction, not heading.** When the ship is sliding along a wall, `velocity` may point along the wall surface rather than the ship's heading. This could cause the camera to look sideways during wall contact.
- **Fixed viewport size.** The camera assumes 1280x720. If the window is resized, visible area calculations change. Godot handles this automatically for the camera, but the zoom range may need adjustment for very different resolutions.
- **No cinematic camera modes.** There is no support for panning to a point of interest, cutscene cameras, or orbit modes. Future quest and event systems may need these.
- **Zoom state not persisted.** Zoom resets to 2.0 on scene reload. Saving and restoring zoom level would improve UX.

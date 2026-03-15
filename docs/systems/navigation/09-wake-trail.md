# 09 -- Wake Trail

## 1. Purpose and Design Intent

The wake trail is a visual-only effect that draws a fading line behind the ship as it moves through water. It creates a sense of speed, direction, and history -- the player can glance behind and see the path they just sailed. The trail uses a `Line2D` node with a width curve that tapers from full width near the ship to nothing at the tail, combined with a color gradient that fades from semi-transparent to fully transparent. The wake is set to `top_level = true` so it renders in world space rather than rotating with the ship, and points are only added when the ship is moving above a minimum speed threshold.

## 2. Source Files

| File | Role |
|---|---|
| `scenes/ship/ship.gd` | `_setup_wake_trail()` (lines 149--173), `_update_wake_trail()` (lines 176--189), constants (lines 25--26) |

## 3. State Variables

| Name | Type | Range | Default | Declared | Notes |
|---|---|---|---|---|---|
| `_wake_trail` | `Line2D` | -- | Created in `_setup_wake_trail()` | `ship.gd:23` | The Line2D node instance |
| `_last_wake_pos` | `Vector2` | any | `Vector2.ZERO` (then ship's initial `global_position`) | `ship.gd:24` | Position of last point added; used for distance check |
| `current_speed` | `float` | `[-60, ~260]` | `0.0` | `ship.gd:9` | Read (not owned) by wake system; used in speed threshold check |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Source | Rationale |
|---|---|---|---|---|
| `WAKE_MIN_DISTANCE` | `8.0` | pixels | `ship.gd:25` | Minimum distance between consecutive wake points; prevents overdense point clusters |
| `WAKE_MAX_POINTS` | `40` | count | `ship.gd:26` | Maximum points in the trail; oldest points removed when exceeded |
| Wake speed threshold | `5.0` | px/s | `ship.gd:182` | `absf(current_speed) > 5.0`; no wake when nearly stopped |
| `z_index` | `3` | -- | `ship.gd:152` | Below ship (5) and above terrain (0) and ports (2) |
| `width` | `6.0` | pixels | `ship.gd:153` | Base width of the Line2D (before width_curve) |
| `default_color` | `Color(0.6, 0.75, 0.9, 0.5)` | RGBA | `ship.gd:154` | Light blue, 50% opacity |
| `top_level` | `true` | bool | `ship.gd:151` | Line2D renders in world space, not ship-local space |
| `joint_mode` | `LINE_JOINT_ROUND` | enum | `ship.gd:155` | Smooth joints between line segments |
| `begin_cap_mode` | `LINE_CAP_ROUND` | enum | `ship.gd:156` | Rounded start cap |
| `end_cap_mode` | `LINE_CAP_ROUND` | enum | `ship.gd:157` | Rounded end cap |

### Width Curve Control Points

| Position (0..1) | Width Factor | Source |
|---|---|---|
| `0.0` | `1.0` | `ship.gd:161` | Newest point (near ship): full width = 6.0 px |
| `0.5` | `0.5` | `ship.gd:162` | Midway: half width = 3.0 px |
| `1.0` | `0.0` | `ship.gd:163` | Oldest point: zero width (tapers to nothing) |

### Gradient Color Stops

| Offset | Color | Alpha | Source |
|---|---|---|---|
| `0` (newest) | `(0.6, 0.75, 0.9)` | `0.5` | `ship.gd:168` |
| `1` (oldest) | `(0.6, 0.75, 0.9)` | `0.0` | `ship.gd:169` |

## 5. Formulas and Algorithms

### 5.1 Wake Point Addition

Each physics frame, `_update_wake_trail()` is called:

```gdscript
var dist := global_position.distance_to(_last_wake_pos)
if dist >= WAKE_MIN_DISTANCE and absf(current_speed) > 5.0:
    _wake_trail.add_point(global_position, 0)    # insert at index 0 (newest)
    _last_wake_pos = global_position

    while _wake_trail.get_point_count() > WAKE_MAX_POINTS:
        _wake_trail.remove_point(_wake_trail.get_point_count() - 1)    # remove oldest
```

Points are inserted at index 0, making index 0 always the newest point (near the ship) and the highest index the oldest (farthest behind). The width_curve and gradient both map position 0 = newest to position 1 = oldest.

### 5.2 Point Addition Rate

At maximum speed (200 px/s) with `WAKE_MIN_DISTANCE = 8.0`:

```
points_per_second = speed / WAKE_MIN_DISTANCE = 200 / 8.0 = 25 points/s
```

At half speed (100 px/s):
```
points_per_second = 100 / 8.0 = 12.5 points/s
```

### 5.3 Trail Length (in Pixels and Time)

Maximum trail length with 40 points spaced 8 pixels apart:

```
max_trail_length = WAKE_MAX_POINTS * WAKE_MIN_DISTANCE = 40 * 8 = 320 pixels
```

At 200 px/s, the trail covers:
```
time_span = 320 / 200 = 1.6 seconds of history
```

At 100 px/s:
```
time_span = 320 / 100 = 3.2 seconds of history
```

Note: points are added based on distance, not time, so the trail covers a fixed spatial length but a variable temporal length.

### 5.4 Worked Example: Ship Accelerating from Stop

Frame 0: `current_speed = 0`, `_last_wake_pos = (100, 200)`, ship at `(100, 200)`.

```
dist = 0.0
0.0 < 8.0 -> no point added (distance check fails)
Also abs(0) > 5.0 is false -> speed check also fails
```

Frame 100 (~1.67s later): Ship has accelerated to 80 px/s, now at `(100, 67)` (moved 133 px north).

```
dist = distance((100, 67), (100, 200)) = 133.0
133.0 >= 8.0 -> distance check passes
abs(80) > 5.0 -> speed check passes
Point added at (100, 67), _last_wake_pos = (100, 67)
```

Subsequent frames: as the ship continues at 80 px/s, a new point is added every `8.0 / 80.0 = 0.1 seconds` (every 6 frames at 60fps).

### 5.5 Worked Example: Ship Turning

Ship is sailing east at 150 px/s, then turns north. Wake points trace the curved path:

```
Point 0 (newest): (800, -300)   <- current position, heading north
Point 1:          (795, -293)   <- 8px ago
Point 2:          (788, -287)   <- 16px ago, during the turn
Point 3:          (778, -285)   <- 24px ago, still turning
...
Point 10:         (720, -285)   <- before the turn, heading east
```

The Line2D connects these points with smooth joints (`LINE_JOINT_ROUND`), creating a visible curved wake through the turn.

### 5.6 Width Tapering

The width_curve maps the point index to a width factor:

```
For a trail with 30 points:
  Point 0 (newest):  curve position 0.0  -> factor 1.0 -> width = 6.0 * 1.0 = 6.0 px
  Point 15 (middle): curve position 0.5  -> factor 0.5 -> width = 6.0 * 0.5 = 3.0 px
  Point 29 (oldest): curve position 0.97 -> factor ~0.03 -> width = 6.0 * 0.03 ≈ 0.2 px
```

### 5.7 Alpha Fading

The gradient maps similarly:

```
Point 0 (newest):  gradient offset 0.0 -> alpha 0.5
Point 15 (middle): gradient offset 0.5 -> alpha 0.25 (linear interpolation)
Point 29 (oldest): gradient offset 0.97 -> alpha ~0.015 (nearly invisible)
```

## 6. Signal Contract

### Emits

None. The wake trail is a purely visual effect.

### Subscribes

None. It reads `global_position` and `current_speed` from its parent (the Ship node) each frame.

## 7. State Machines and Transitions

Not applicable. The wake trail operates on a simple conditional each frame: if distance and speed thresholds are met, add a point and trim.

### Point Lifecycle

```
Point created (inserted at index 0)
   |
   +-- Each new point pushes older points to higher indices
   |
   +-- When point_count > WAKE_MAX_POINTS, oldest point (highest index) removed
   |
Point destroyed (removed from tail)
```

## 8. Edge Cases and Boundary Behavior

| Condition | Behavior | Source |
|---|---|---|
| `_wake_trail` is null | `_update_wake_trail()` returns immediately | `ship.gd:177-178` |
| Ship speed <= 5.0 px/s | No new points added; existing trail remains static until ship accelerates again | `ship.gd:182` |
| Ship speed exactly 5.0 | `absf(5.0) > 5.0` is `false`; no point added (threshold is exclusive) | `ship.gd:182` |
| Ship teleported (e.g., repositioned by world gen) | First distance check after teleport passes (distance > 8.0); a single long segment may appear, then normal trailing resumes | `ship.gd:181` |
| Ship oscillating in place (speed > 5 but not moving 8px) | No new points added because distance threshold not met | `ship.gd:182` |
| Trail at max points (40) | Oldest point removed for each new point added; trail length stays constant | `ship.gd:188-189` |
| Ship reverses direction | Wake points still added at current `global_position`; trail curves back showing the reversal path | Normal behavior |
| `top_level = true` | Line2D position/rotation not inherited from Ship. Points use global coordinates | `ship.gd:151` |
| Ship at map boundary (clamped) | If ship position is clamped (not actually moving), `dist` stays small; no new points | `ship.gd:74-75, 181` |

## 9. Data Format

### Line2D Node Properties (Created Programmatically)

```
Line2D:
    top_level: true
    z_index: 3
    width: 6.0
    default_color: Color(0.6, 0.75, 0.9, 0.5)
    joint_mode: LINE_JOINT_ROUND
    begin_cap_mode: LINE_CAP_ROUND
    end_cap_mode: LINE_CAP_ROUND
    width_curve: Curve
        points: [(0.0, 1.0), (0.5, 0.5), (1.0, 0.0)]
    gradient: Gradient
        colors: [Color(0.6, 0.75, 0.9, 0.5), Color(0.6, 0.75, 0.9, 0.0)]
```

### Point Storage

Points are stored as a `PackedVector2Array` inside the Line2D node. Each point is a world-space `Vector2` position.

```
Index 0:  newest (near ship)
Index N:  oldest (farthest behind)
```

## 10. Configuration and Tuning Guide

| Parameter | Where | Effect of Increase | Effect of Decrease |
|---|---|---|---|
| `WAKE_MIN_DISTANCE` (8.0) | `ship.gd:25` | Fewer, more spread points; longer spatial trail (with same point count); lower performance cost | Denser points; smoother-looking trail; more CPU/GPU cost |
| `WAKE_MAX_POINTS` (40) | `ship.gd:26` | Longer trail; more history visible; higher render cost | Shorter trail; less visual feedback |
| Speed threshold (5.0) | `ship.gd:182` | Wake only appears at higher speeds; cleaner look when drifting | Wake appears even when barely moving; may look odd |
| `width` (6.0) | `ship.gd:153` | Thicker wake; more visible from zoom-out | Thinner; more subtle |
| `z_index` (3) | `ship.gd:152` | Wake renders above more layers | Wake renders below more layers |
| `default_color` alpha (0.5) | `ship.gd:154` | More opaque wake; more visible | More transparent; subtler |
| Width curve midpoint (0.5, 0.5) | `ship.gd:162` | Changing the Y value adjusts midway width. `(0.5, 0.8)` makes trail wider overall; `(0.5, 0.2)` makes it taper faster | -- |
| Gradient end alpha (0.0) | `ship.gd:169` | Increasing end alpha (e.g., 0.2) makes trail tail visible longer; decreasing is already at 0 | -- |

### Visual Tuning Tips

- **Trail too short:** Increase `WAKE_MAX_POINTS` or decrease `WAKE_MIN_DISTANCE`.
- **Trail too performance-heavy:** Decrease `WAKE_MAX_POINTS` or increase `WAKE_MIN_DISTANCE`.
- **Trail looks choppy:** Decrease `WAKE_MIN_DISTANCE` (more points, smoother curves).
- **Trail too prominent:** Decrease `width`, decrease alpha values, or set `z_index` lower.
- **Trail color wrong for water:** Adjust the RGB values in `default_color` and gradient to match the shallow/deep ocean tile colors.

### Spatial Coverage at Different Speeds

| Speed (px/s) | Points/Second | Trail Length (px) | Trail Duration (s) |
|---|---|---|---|
| 10 | 1.25 | 320 | 32.0 |
| 50 | 6.25 | 320 | 6.4 |
| 100 | 12.5 | 320 | 3.2 |
| 150 | 18.75 | 320 | 2.13 |
| 200 | 25.0 | 320 | 1.6 |
| 260 | 32.5 | 320 | 1.23 |

Trail pixel length is constant (`40 * 8 = 320 px`). Duration covered varies inversely with speed.

## 11. Dependencies

| Dependency | Type | Notes |
|---|---|---|
| `Line2D` | Engine class | Godot's built-in 2D line renderer |
| `Curve` | Engine class | Width tapering |
| `Gradient` | Engine class | Color/alpha fading |
| Ship `global_position` | Parent node | Read each frame for point placement |
| Ship `current_speed` | Parent state | Read each frame for speed threshold |
| Ship `_setup_wake_trail()` called in `_ready()` | Initialization | Must be called after `add_to_group` and before first `_physics_process` |

## 12. Known Limitations and Future Work

- **No wake width based on speed.** The wake is always the same base width regardless of speed. A speed-proportional width (wider at higher speeds) would be more realistic.
- **No dual wake lines.** Real ships produce two wake lines (one from each side of the bow) forming a V-shape. The current single center-line is a simplification.
- **No wave interaction.** The wake does not interact with or overlay on the ocean tile colors. It is a flat Line2D drawn at z_index 3.
- **No particle effects.** There is no spray, foam, or bubble effect at the ship's bow or along the wake. Particle effects would add visual polish.
- **Trail persists when ship stops.** When the ship decelerates below 5.0 px/s, no new points are added but existing points remain. The trail slowly becomes disconnected from the ship. A gradual fade-out (removing oldest points over time even when stopped) would be cleaner.
- **No wake on reverse.** When the ship moves in reverse (current_speed < 0), `absf(current_speed) > 5.0` still triggers wake addition, which looks odd -- a reversing ship should produce a bow wave at the stern, not a trailing wake.
- **Global position used for all points.** If the ship were to be reparented or the world origin shifted, existing wake points would be in the wrong position. This is not currently an issue.
- **No LOD.** At extreme zoom-out (zoom 0.5), 40 points on a 320px trail is dense. Reducing point count at low zoom would improve performance without visual loss.

# 05 -- Ship Movement Physics

## 1. Purpose and Design Intent

The ship movement system translates player input into realistic-feeling naval motion. It uses Godot's `CharacterBody2D` physics with `MOTION_MODE_FLOATING` to simulate a ship that accelerates and decelerates through water with momentum, turns more responsively at speed, and is affected by wind through a points-of-sail modifier. The result is a ship that feels heavy and nautical -- it cannot stop on a dime, it drifts when throttle is cut, and it handles differently depending on its angle to the wind.

## 2. Source Files

| File | Role |
|---|---|
| `scenes/ship/ship.gd` | All movement logic: throttle, drag, turning, velocity application, position clamping |
| `scenes/ship/ship.tscn` | CharacterBody2D configuration: collision layers, safe_margin, motion_mode, visual polygon, collision shape, Camera2D |

## 3. State Variables

| Name | Type | Range | Default | Declared | Notes |
|---|---|---|---|---|---|
| `max_speed` | `float` | > 0 | `200.0` | `ship.gd:3` | `@export`; maximum forward speed in px/s |
| `acceleration` | `float` | > 0 | `80.0` | `ship.gd:4` | `@export`; base acceleration in px/s^2 |
| `friction` | `float` | > 0 | `40.0` | `ship.gd:5` | `@export`; constant drag component in px/s^2 |
| `drag_coefficient` | `float` | > 0 | `0.02` | `ship.gd:6` | `@export`; velocity-proportional drag coefficient |
| `turn_speed` | `float` | > 0 | `1.2` | `ship.gd:7` | `@export`; max angular velocity in rad/s |
| `current_speed` | `float` | `[-max_speed*0.3, effective_max]` | `0.0` | `ship.gd:9` | Current forward speed along ship's axis |
| `angular_velocity` | `float` | varies | `0.0` | `ship.gd:10` | Current rotational rate in rad/s |
| `wind_direction` | `float` | `[-PI, PI]` | `0.0` | `ship.gd:13` | Current wind direction in radians (0 = East) |
| `wind_strength` | `float` | `[0, 30]` | `10.0` | `ship.gd:14` | Current wind speed in knots |
| `speed_modifier` | `float` | `[0.0, 1.3]` | `1.0` | `ship.gd:17` | Points-of-sail multiplier from `_calculate_point_of_sail()` |
| `_last_cell` | `Vector2i` | any | `Vector2i(999999, 999999)` | `ship.gd:19` | Last tile cell for change detection |
| `_terrain` | `TileMapLayer` | -- | `null` | `ship.gd:20` | Lazily resolved reference to Terrain node |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Source | Rationale |
|---|---|---|---|---|
| `MAP_BOUND` | `8192.0` | pixels | `ship.gd:28` | Half the map pixel extent; used for position clamping |
| `MOTION_MODE_FLOATING` | `1` (enum) | -- | `ship.gd:32` / `ship.tscn:14` | Disables floor/wall/ceiling snap; appropriate for top-down 2D |
| `collision_layer` | `1` (bit 1) | -- | `ship.tscn:11` | Ship occupies physics layer 1 |
| `collision_mask` | `2` (bit 2) | -- | `ship.tscn:12` | Ship collides with physics layer 2 (terrain) |
| `safe_margin` | `2.0` | pixels | `ship.tscn:13` | Extra margin for collision detection; prevents tunneling at tile seams |
| `z_index` | `5` | -- | `ship.tscn:10` | Ship renders above terrain (0), ports (2), wake (3) |
| Reverse speed cap | `max_speed * 0.3` | px/s | `ship.gd:57` | Ship reverses at 30% of max forward speed |
| Min effective modifier | `0.1` | unitless | `ship.gd:49` | Even in irons, 10% thrust when throttle > 0 |
| Angular lerp factor | `3.0` | 1/s | `ship.gd:66` | How quickly angular_velocity approaches target |
| Speed factor min | `0.05` | unitless | `ship.gd:64` | Minimum turning responsiveness at near-zero speed |
| Speed factor max | `1.0` | unitless | `ship.gd:64` | Full turning at max speed |
| Collision shape radius | `9.0` | pixels | `ship.tscn:6` | CapsuleShape2D radius |
| Collision shape height | `34.0` | pixels | `ship.tscn:7` | CapsuleShape2D total height (center-to-center + 2*radius) |
| Ship visual color | `(0.85, 0.72, 0.50, 1.0)` | RGBA | `ship.tscn:18` | Warm wood tone |

## 5. Formulas and Algorithms

### 5.1 Input Reading

```gdscript
var throttle := Input.get_axis("ui_down", "ui_up")    # -1 to 1
var steer := Input.get_axis("ui_left", "ui_right")     # -1 to 1
```

- `throttle > 0`: forward thrust
- `throttle < 0`: reverse thrust
- `steer > 0`: turn clockwise (right)
- `steer < 0`: turn counter-clockwise (left)

### 5.2 Effective Modifier

```
speed_modifier = _calculate_point_of_sail()    # 0.0 to 1.3, see spec 06

if throttle > 0:
    effective_modifier = max(speed_modifier, 0.1)     # minimum 10% when pushing forward
else:
    effective_modifier = speed_modifier                # full penalty when reversing or idle
```

### 5.3 Acceleration

```
wind_accel = acceleration * effective_modifier
current_speed += throttle * wind_accel * delta
```

**Worked example -- full throttle, beam reach (modifier = 0.9):**

```
wind_accel = 80.0 * 0.9 = 72.0 px/s^2
current_speed += 1.0 * 72.0 * 0.016 = +1.152 px/s per frame (at 60fps)
```

**Worked example -- full throttle, in irons (modifier = 0.0, effective = 0.1):**

```
wind_accel = 80.0 * 0.1 = 8.0 px/s^2
current_speed += 1.0 * 8.0 * 0.016 = +0.128 px/s per frame
```

### 5.4 Effective Maximum Speed

```
wind_speed_bonus = remap(wind_strength, 0.0, 30.0, 0.3, 1.0)
effective_max = max_speed * effective_modifier * wind_speed_bonus
effective_max = clamp(effective_max, max_speed * 0.08, max_speed * 1.3)
```

**Worked example -- moderate wind (15 knots), broad reach (modifier = 1.3):**

```
wind_speed_bonus = remap(15, 0, 30, 0.3, 1.0) = 0.65
effective_max = 200 * 1.3 * 0.65 = 169.0
clamp(169.0, 16.0, 260.0) = 169.0 px/s
```

**Worked example -- strong wind (28 knots), broad reach (modifier = 1.3):**

```
wind_speed_bonus = remap(28, 0, 30, 0.3, 1.0) = 0.953
effective_max = 200 * 1.3 * 0.953 = 247.8
clamp(247.8, 16.0, 260.0) = 247.8 px/s
```

**Worked example -- dead calm (0 knots), close-hauled (modifier = 0.4):**

```
wind_speed_bonus = remap(0, 0, 30, 0.3, 1.0) = 0.3
effective_max = 200 * 0.4 * 0.3 = 24.0
clamp(24.0, 16.0, 260.0) = 24.0 px/s
```

Speed is then clamped:
```
current_speed = clamp(current_speed, -max_speed * 0.3, effective_max)
# = clamp(current_speed, -60.0, effective_max)
```

### 5.5 Drag Model (Linear + Quadratic)

```
drag = (friction + drag_coefficient * abs(current_speed)) * delta
current_speed = move_toward(current_speed, 0.0, drag)
```

This combines two drag terms:
- **Linear drag (friction):** constant deceleration regardless of speed; dominates at low speeds.
- **Quadratic drag (drag_coefficient * |speed|):** grows with speed; dominates at high speeds and creates a terminal velocity.

**Worked example -- coasting at 150 px/s:**

```
drag = (40.0 + 0.02 * 150.0) * 0.016
     = (40.0 + 3.0) * 0.016
     = 43.0 * 0.016
     = 0.688 px/s deceleration per frame
```

**Worked example -- coasting at 10 px/s:**

```
drag = (40.0 + 0.02 * 10.0) * 0.016
     = (40.0 + 0.2) * 0.016
     = 40.2 * 0.016
     = 0.643 px/s deceleration per frame
```

At low speeds, friction dominates and brings the ship to a stop quickly. At high speeds, the quadratic term adds ~7% extra drag (at 150 px/s).

### 5.6 Turning

```
speed_factor = clamp(abs(current_speed) / max_speed, 0.05, 1.0)
effective_turn = turn_speed * speed_factor
angular_velocity = lerp(angular_velocity, steer * effective_turn, 3.0 * delta)
rotation += angular_velocity * delta
```

**Worked example -- full right turn at half speed (100 px/s):**

```
speed_factor = clamp(100 / 200, 0.05, 1.0) = 0.5
effective_turn = 1.2 * 0.5 = 0.6 rad/s
angular_velocity = lerp(0.0, 1.0 * 0.6, 3.0 * 0.016) = lerp(0, 0.6, 0.048) = 0.0288 rad/s
rotation += 0.0288 * 0.016 = 0.000461 rad (0.026 degrees)
```

At steady state (after ~1 second of continuous turning):
```
angular_velocity ≈ 0.6 rad/s = 34.4 deg/s
```

**Worked example -- attempting to turn while nearly stopped (speed = 5 px/s):**

```
speed_factor = clamp(5 / 200, 0.05, 1.0) = 0.05  (clamped to minimum)
effective_turn = 1.2 * 0.05 = 0.06 rad/s
# Ship turns 20x slower than at full speed
```

### 5.7 Velocity Application

```
velocity = -transform.y * current_speed
move_and_slide()
```

In Godot 2D, `transform.y` is the local Y-axis direction. The ship's forward direction is `-transform.y` (the ship faces "up" in local space, toward -Y). Multiplying by `current_speed` produces a velocity vector pointing in the ship's forward direction.

`move_and_slide()` handles collision response, sliding along walls (terrain tiles).

### 5.8 Position Clamping

After `move_and_slide()`:

```
global_position.x = clamp(global_position.x, -8192.0, 8192.0)
global_position.y = clamp(global_position.y, -8192.0, 8192.0)
```

### 5.9 Cell Change Detection and Signal Emission

```
if _terrain == null:
    _terrain = get_node_or_null("../Terrain")

if _terrain:
    cell = _terrain.local_to_map(global_position)
    if cell != _last_cell:
        _last_cell = cell
        GameEvents.player_moved.emit(global_position, cell)
```

This emits `player_moved` only when the ship crosses into a new tile, not every frame.

## 6. Signal Contract

### Emits

| Signal | Parameters | Trigger | Source |
|---|---|---|---|
| `GameEvents.player_moved` | `position: Vector2, cell: Vector2i` | Ship enters a new tile cell | `ship.gd:93` |

### Subscribes

| Signal | Handler | Source |
|---|---|---|
| `GameEvents.wind_changed` | `_on_wind_changed(direction, strength)` | `ship.gd:35` |

### Handler Implementation

```gdscript
func _on_wind_changed(direction: float, strength: float) -> void:
    wind_direction = direction
    wind_strength = strength
```

Simply stores the latest wind values for use in `_physics_process`.

## 7. State Machines and Transitions

The movement system does not use a formal state machine. Speed and direction are continuous variables updated every frame. However, conceptual states exist:

| State | Condition | Behavior |
|---|---|---|
| Stopped | `abs(current_speed) < ~0.5` and no throttle | Drag brings speed to exactly 0 via `move_toward` |
| Accelerating | `throttle != 0` and `abs(current_speed) < effective_max` | Speed increases toward effective max |
| At max speed | `abs(current_speed) >= effective_max` | Speed clamped; acceleration balanced by drag |
| Coasting | `throttle == 0` and `abs(current_speed) > 0` | Drag decelerates toward 0 |
| Reversing | `throttle < 0` and `current_speed < 0` | Speed capped at `-max_speed * 0.3 = -60` |
| At boundary | `global_position.x/y` at `MAP_BOUND` | Position clamped; speed maintained but ineffective |

## 8. Edge Cases and Boundary Behavior

| Condition | Behavior | Source |
|---|---|---|
| `throttle == 0` | No acceleration applied; drag decelerates ship to 0 | `ship.gd:51` (throttle * wind_accel * delta = 0) |
| Speed exactly 0, no input | Drag via `move_toward(0, 0, drag) = 0`; no movement | -- |
| Reverse speed capping | `current_speed` clamped to `>= -60.0` (at default max_speed) | `ship.gd:57` |
| `_terrain` is null | No `player_moved` signal emitted; movement still works | `ship.gd:87-88` |
| `wind_strength = 0` | `wind_speed_bonus = 0.3`; effective_max still positive (at least `max_speed * 0.08 = 16.0`) | `ship.gd:54-56` |
| Speed modifier = 0 (in irons) with throttle > 0 | `effective_modifier = max(0, 0.1) = 0.1`; ship can still move at 10% power | `ship.gd:49` |
| Collision with terrain | `move_and_slide()` handles response; `safe_margin=2.0` prevents getting stuck at tile seams | `ship.tscn:13` |
| `_last_cell` initialized to `(999999, 999999)` | Guarantees first cell check always triggers `player_moved` | `ship.gd:19` |

## 9. Data Format

### Ship Scene Tree (`ship.tscn`)

```
Ship (CharacterBody2D)
  z_index = 5
  collision_layer = 1
  collision_mask = 2
  safe_margin = 2.0
  motion_mode = 1 (FLOATING)
  script = ship.gd
  +-- Visual (Polygon2D)
  |     color = (0.85, 0.72, 0.50, 1.0)
  |     polygon = [0,-18], [-8,0], [-10,14], [-4,16], [4,16], [10,14], [8,0]
  +-- CollisionShape (CollisionShape2D)
  |     shape = CapsuleShape2D (radius=9.0, height=34.0)
  +-- Camera2D
        zoom = (2, 2)
        position_smoothing_enabled = true
        position_smoothing_speed = 6.0
```

### Collision Shape Details

The CapsuleShape2D has:
- **radius:** 9 pixels (width of the capsule ends)
- **height:** 34 pixels (total height from top cap center to bottom cap center + 2*radius = 34)
- Oriented along the ship's local Y axis (matching the ship polygon that extends from y=-18 to y=16)

## 10. Configuration and Tuning Guide

| Parameter | Where | Effect of Increase | Effect of Decrease |
|---|---|---|---|
| `max_speed` (200) | `ship.gd:3` | Faster top speed; also affects reverse cap, turning speed factor, and effective_max clamp range | Slower ship; tighter control |
| `acceleration` (80) | `ship.gd:4` | Quicker to reach speed; more responsive throttle | Slower to get moving; more ponderous feel |
| `friction` (40) | `ship.gd:5` | Ship stops faster when coasting; harder to maintain speed | Ship coasts longer; more momentum feel |
| `drag_coefficient` (0.02) | `ship.gd:6` | More drag at high speeds; lower effective top speed | Less speed-dependent drag; closer to linear friction |
| `turn_speed` (1.2) | `ship.gd:7` | Faster turning; more maneuverable | Slower turning; more realistic large-vessel feel |
| `safe_margin` (2.0) | `ship.tscn:13` | More forgiving collision; less likely to clip through seams but may push ship further from walls | Tighter collision; risk of getting stuck at tile boundaries |
| Angular lerp (3.0) | `ship.gd:66` | Angular velocity responds faster to input (snappier turns) | Sluggish turn response; more rotational inertia |
| Speed factor min (0.05) | `ship.gd:64` | More turning ability when stopped | Less; ship cannot turn at all when stopped (use 0.0 for full realism) |
| Reverse speed ratio (0.3) | `ship.gd:57` | Ship reverses faster | Ship can barely reverse |

### Tuning Relationships

- **Terminal velocity** (steady state with full throttle, no wind penalty) is approximately where `throttle * acceleration * modifier = friction + drag_coefficient * speed`. For defaults with modifier=1.0: solving `80 = 40 + 0.02*v` gives `v = 2000 px/s`, but speed is clamped to `effective_max` well before this, so the clamp is the practical limiter.
- **Time to stop** from 200 px/s with no throttle: initial drag rate is `(40 + 0.02*200)*dt = 44*dt`. At 60fps that is 0.733 px/s per frame. Rough estimate: 200 / 0.733 = ~273 frames = ~4.5 seconds (actual time is slightly less due to decreasing speed).

## 11. Dependencies

| Dependency | Type | Notes |
|---|---|---|
| `CharacterBody2D` | Engine | Base node type for physics-based movement |
| `GameEvents` autoload | Signal bus | Emits `player_moved`; receives `wind_changed` |
| `Terrain` TileMapLayer | Scene tree sibling | Accessed via `get_node_or_null("../Terrain")` for cell detection |
| Camera2D | Child node | Used for lookahead offset (spec 08) and zoom (spec 08) |
| Points-of-sail calculation | Internal method | `_calculate_point_of_sail()` (spec 06) |
| Wake trail | Internal method | `_setup_wake_trail()` / `_update_wake_trail()` (spec 09) |
| Wind system | External autoload | WindManager emits `wind_changed`; ship subscribes |

## 12. Known Limitations and Future Work

- **No lateral drift.** Real sailing ships experience leeway (sideways drift) when sailing close to the wind. The current model only has forward/reverse speed along the ship's axis.
- **No current or wave effects.** Ocean currents and wave action could add environmental forces independent of wind.
- **Instant throttle response.** The throttle input directly modifies acceleration with no spool-up time. Sail trim/deployment is not modeled.
- **Speed retained at boundary.** When the ship hits the MAP_BOUND clamp, `current_speed` is not zeroed. The ship retains its speed value even though position is stuck. Releasing throttle and sailing away works, but the UX is odd -- the ship appears to "bounce" off an invisible wall.
- **No collision damage.** Hitting coastline or land at high speed has no consequence. Future integration with the ship damage system (via `GameEvents.ship_damaged`) would add risk to reckless sailing.
- **Single collision shape.** The CapsuleShape2D is a rough approximation of the ship polygon. A more precise ConvexPolygonShape2D matching the visual hull would improve collision fidelity.
- **Reverse speed not wind-affected.** The reverse speed cap is a flat `max_speed * 0.3` regardless of wind angle. Real ships do not reverse under sail at all.

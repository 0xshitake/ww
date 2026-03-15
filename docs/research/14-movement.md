# Ship Movement & Pathfinding (Top-Down 2D)

> Updated: switched from isometric to top-down. This simplifies input handling
> significantly — arrow keys map directly to screen axes, no coordinate transform needed.

## Ship Node: CharacterBody2D + MOTION_MODE_FLOATING

```gdscript
extends CharacterBody2D

@export var max_speed: float = 200.0
@export var acceleration: float = 80.0
@export var friction: float = 40.0
@export var drag_coefficient: float = 0.02
@export var turn_speed: float = 1.2

var current_speed: float = 0.0
var angular_velocity: float = 0.0

func _ready():
    motion_mode = CharacterBody2D.MOTION_MODE_FLOATING

func _physics_process(delta):
    var throttle = Input.get_axis("ui_down", "ui_up")
    var steer = Input.get_axis("ui_left", "ui_right")

    # Speed along ship's forward axis
    current_speed += throttle * acceleration * delta
    current_speed = clamp(current_speed, -max_speed * 0.4, max_speed)

    # Water drag: linear + quadratic
    var drag = (friction + drag_coefficient * abs(current_speed)) * delta
    current_speed = move_toward(current_speed, 0.0, drag)

    # Turning: faster at speed, sluggish when slow
    var speed_factor = abs(current_speed) / max_speed
    var effective_turn = turn_speed * speed_factor
    angular_velocity = lerpf(angular_velocity, steer * effective_turn, 3.0 * delta)
    rotation += angular_velocity * delta

    # Velocity along forward axis (ships don't strafe)
    velocity = -transform.y * current_speed
    move_and_slide()
```

## Top-Down Advantages Over Isometric
- **No input rotation** — up arrow moves ship up on screen (then ship rotation handles facing)
- **No Y-sort complexity** — z_index alone handles draw order
- **No coordinate transforms** — mouse position maps directly to world position
- **Simpler collision shapes** — no diamond footprints needed
- **Cheaper art** — one angle per asset, rotation handled by engine

## Ship Feel Tuning

| Param | Sloop | Galleon |
|-------|-------|---------|
| max_speed | 250 | 120 |
| acceleration | 120 | 40 |
| friction | 30 | 20 |
| turn_speed | 2.0 | 0.8 |

## Rotation & Facing

### Option A: Continuous Rotation (recommended for top-down)
Ship sprite rotates smoothly with the `rotation` property. Works naturally in top-down since all angles look correct from above.

### Option B: 8/16 Direction Sprites
Pre-rendered ship at 8 or 16 angles, snap to nearest:
```gdscript
var frame = wrapi(int(snappedf(rotation, PI/8.0) / (PI/8.0)), 0, 16)
$Sprite2D.frame = frame
```

## Collision Setup
- Ship: `CharacterBody2D`, collision_layer = 1, collision_mask = 2|4
- Coastline: `StaticBody2D` tracing land perimeter, layer = 2
- Hazards: layer = 4
- `move_and_slide()` handles gliding along coasts naturally

In top-down, collision shapes are straightforward rectangles or capsules aligned to the ship's hull — no diamond footprints.

## Pathfinding: AStarGrid2D (AI Ships)
```gdscript
var astar = AStarGrid2D.new()
astar.region = Rect2i(Vector2i.ZERO, map_size)
astar.cell_size = Vector2(tile_size, tile_size)  # square tiles in top-down
astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_AT_LEAST_ONE_WALKABLE
astar.update()

# Mark land cells as solid
for cell in land_layer.get_used_cells():
    astar.set_point_solid(cell, true)
```

Top-down uses square grid cells — no `CELL_SHAPE_ISOMETRIC` needed.

### Proximity Weights (prefer open water)
```gdscript
for cell in all_water_cells:
    var adjacent_land = count_adjacent_land(cell)
    if adjacent_land > 0:
        astar.set_point_weight_scale(cell, 1.0 + adjacent_land * 0.5)
```

### NavigationRegion2D Alternative
For free-movement AI: NavigationPolygon covering water surface, islands as holes. NavigationAgent2D on each AI ship.

## Hybrid Approach (Recommended)
- **Free movement** (CharacterBody2D) for player ship — visceral feel
- **AStarGrid2D** for AI pathfinding — reliable, cheap
- Grid can be 2-4x coarser than tile size for AI routing

## Wake Trail (Line2D)
```gdscript
# Sibling node (not child — doesn't rotate with ship)
func _process(_delta):
    var ship_pos = get_parent().global_position
    if ship_pos.distance_to(last_pos) >= 8.0:
        trail.add_point(to_local(ship_pos), 0)
        last_pos = ship_pos
    while trail.get_point_count() > 40:
        trail.remove_point(trail.get_point_count() - 1)
```
Width curve + gradient for taper and fade. GPUParticles2D for bow spray.

## Camera: Lookahead
```gdscript
var target_lookahead = ship.velocity.normalized() * 80.0
lookahead_offset = lookahead_offset.lerp(target_lookahead, 4.0 * delta)
global_position = global_position.lerp(
    ship.global_position + lookahead_offset, 6.0 * delta)
```

Camera2D with position_smoothing, drag margins, world limits.

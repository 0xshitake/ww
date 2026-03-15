# 07 -- Collision and Sliding

## 1. Purpose and Design Intent

The collision system prevents the ship from sailing through solid terrain (coastline and land tiles) while allowing smooth sliding along walls. Using Godot's built-in `CharacterBody2D.move_and_slide()`, the ship deflects off terrain surfaces rather than stopping dead, creating a natural feel where the player can sail along a coastline without getting stuck. The physics layer configuration ensures one-way detection: terrain blocks the ship, but terrain does not react to the ship (it is static). A generous `safe_margin` of 2.0 pixels prevents the ship from getting trapped at tile collision seams -- a specific bug that was fixed early in development.

## 2. Source Files

| File | Role |
|---|---|
| `scenes/ship/ship.gd` | Sets `motion_mode = MOTION_MODE_FLOATING` in `_ready()`; calls `move_and_slide()` in `_physics_process()` |
| `scenes/ship/ship.tscn` | Defines collision_layer, collision_mask, safe_margin, CapsuleShape2D |
| `systems/world_generator.gd` | `_create_tileset()` creates physics layer and collision polygons on coastline/land tiles |

## 3. State Variables

| Name | Type | Range | Default | Declared | Notes |
|---|---|---|---|---|---|
| `velocity` | `Vector2` | any | `Vector2.ZERO` | Inherited from CharacterBody2D | Set each frame before `move_and_slide()` |
| `motion_mode` | `int` | enum | `MOTION_MODE_FLOATING` (1) | `ship.gd:32`, `ship.tscn:14` | Disables floor/wall/ceiling snap; top-down mode |

Note: `velocity` is a built-in property of `CharacterBody2D`. The ship script sets it each frame at `ship.gd:70` before calling `move_and_slide()`.

## 4. Constants and Magic Numbers

### Ship (Collision Detector)

| Property | Value | Unit | Source | Rationale |
|---|---|---|---|---|
| `collision_layer` | `1` (bit 1) | bitmask | `ship.tscn:11` | Ship exists on layer 1 |
| `collision_mask` | `2` (bit 2) | bitmask | `ship.tscn:12` | Ship checks for collisions against layer 2 (terrain) |
| `safe_margin` | `2.0` | pixels | `ship.tscn:13` | Extra padding for collision detection; prevents tunneling at tile seams |
| `motion_mode` | `1` (FLOATING) | enum | `ship.tscn:14` | Top-down physics; no gravity, no floor detection |
| Collision shape type | CapsuleShape2D | -- | `ship.tscn:5-7` | Rounded ends prevent catching on tile corners |
| Collision shape radius | `9.0` | pixels | `ship.tscn:6` | Half the width of the ship |
| Collision shape height | `34.0` | pixels | `ship.tscn:7` | Covers the ship's visual length (y=-18 to y=16) |

### Terrain Tiles (Collision Walls)

| Property | Value | Unit | Source | Rationale |
|---|---|---|---|---|
| Physics layer index | `0` | -- | `world_generator.gd:49` | Only one physics layer on the tileset |
| `collision_layer` | `2` (bit 2) | bitmask | `world_generator.gd:50` | Terrain exists on layer 2 |
| `collision_mask` | `0` | bitmask | `world_generator.gd:51` | Terrain never detects collisions (passive) |
| Collision polygon | Full-tile square | -- | `world_generator.gd:81-84` | Covers the entire 64x64 tile area |
| Polygon vertices | `(-32,-32), (32,-32), (32,32), (-32,32)` | pixels | `world_generator.gd:81-84` | Relative to tile center |
| Tiles with collision | Coastline `(2,0)`, Land `(3,0)` | atlas coords | `world_generator.gd:100-101, 107-108` | Only non-navigable tiles block movement |
| Tiles without collision | Deep Ocean `(0,0)`, Shallow Water `(1,0)` | atlas coords | `world_generator.gd:87-95` | Navigable tiles have no collision polygon |

### Port (Area2D -- Does Not Block)

| Property | Value | Source | Notes |
|---|---|---|---|
| `collision_layer` | `4` (bit 3) | `port.tscn:9` | Ports exist on layer 4 |
| `collision_mask` | `1` (bit 1) | `port.tscn:10` | Ports detect ship (layer 1) for docking, but Area2D does not block CharacterBody2D |

## 5. Formulas and Algorithms

### 5.1 Collision Layer Matrix

```
           Detects →     Layer 1 (ship)   Layer 2 (terrain)   Layer 4 (port)
Exists on ↓
Layer 1 (ship)             --              YES (mask=2)         --
Layer 2 (terrain)          -- (mask=0)      --                   --
Layer 4 (port Area2D)      YES (mask=1)     --                   --
```

- Ship detects terrain: ship's `collision_mask` (bit 2) intersects terrain's `collision_layer` (bit 2). **Result: ship collides with terrain.**
- Terrain detects ship: terrain's `collision_mask` (bit 0 = none) does not intersect ship's `collision_layer` (bit 1). **Result: terrain is passive.**
- Port detects ship: port's `collision_mask` (bit 1) intersects ship's `collision_layer` (bit 1). **Result: port's Area2D detects ship entry/exit for docking signals.** But Area2D does not physically block CharacterBody2D.

### 5.2 Move-and-Slide Algorithm

Each physics frame:

```gdscript
velocity = -transform.y * current_speed     # ship.gd:70
move_and_slide()                             # ship.gd:71
```

`move_and_slide()` performs the following (simplified):

1. Attempt to move the body by `velocity * delta`.
2. If the body would overlap a collision shape (terrain tile polygon), find the collision normal.
3. Project the remaining velocity onto the collision surface (slide).
4. Repeat for remaining slides (up to `max_slides`, default 6).
5. Update `velocity` to reflect the post-collision velocity.
6. Update `global_position` to the final resolved position.

### 5.3 Safe Margin Behavior

`safe_margin = 2.0` means the collision detection query is expanded by 2 pixels in all directions. This handles the case where the ship is exactly on the boundary between two adjacent collision tiles. Without margin, the body could slip between the two polygons at the seam. With 2.0 pixels of margin, the body detects both polygons even when at the exact boundary.

### 5.4 Worked Example: Sliding Along Coastline

Ship is at position `(500, -200)` moving southeast at 150 px/s. A coastline tile at cell `(8, -3)` has its collision polygon covering pixels `(480, -224)` to `(544, -160)`.

```
velocity = (106, 106)    # 150 * cos(45°), 150 * sin(45°)
delta = 0.016

# Attempted move: (106*0.016, 106*0.016) = (1.7, 1.7) pixels
# New position would be (501.7, -198.3)

# If this overlaps the coastline tile on the north edge:
# Collision normal = (0, -1) (pushing ship north, away from coast)
# Slide: project velocity onto surface tangent (1, 0)
# Remaining velocity = (106, 0) — ship slides east along coast

# Final position: approximately (501.7, -200) — moved east, not south
```

### 5.5 CapsuleShape2D Geometry

```
     ╭───╮        radius = 9px
     │   │
     │   │        height = 34px (includes both caps)
     │   │        straight section = 34 - 2*9 = 16px
     ╰───╯

Total bounding box: 18px wide, 34px tall
```

The capsule is aligned with the ship's local Y axis. The rounded ends prevent the ship from catching on tile corners when sliding along diagonal paths.

## 6. Signal Contract

### Emits

None. The collision system is part of the physics engine's automatic processing. No signals are emitted on collision.

### Subscribes

None.

### Related Signals

| Signal | Emitter | Notes |
|---|---|---|
| `Area2D.body_entered` | Port dock zone | Triggered when ship's CharacterBody2D enters port's Area2D; not a collision response, but an overlap detection |
| `Area2D.body_exited` | Port dock zone | Triggered when ship leaves port's Area2D |

## 7. State Machines and Transitions

Not applicable. Collision response is handled per-frame by `move_and_slide()`. There is no state machine for collision states.

### Collision Response Summary

```
Ship moving freely
   |
   +-- No collision detected -> position updated normally
   |
   +-- Collision detected -> slide along surface
          |
          +-- Additional collision during slide -> slide again (up to max_slides)
          |
          +-- No further collision -> final position set
```

## 8. Edge Cases and Boundary Behavior

| Condition | Behavior | Source |
|---|---|---|
| Ship exactly at tile seam between two collision tiles | `safe_margin=2.0` ensures both tiles are detected; ship slides along the seam rather than passing through | `ship.tscn:13`; this was a specific bug fix (commit `5db71bd`) |
| Ship pushed into corner between two coast tiles | `move_and_slide()` handles multiple collisions per frame; ship may stop if cornered with no slide direction | Godot engine default behavior |
| Ship velocity perpendicular to wall | Full stop (all velocity absorbed by collision); no slide component | Godot `move_and_slide()` |
| Ship velocity parallel to wall | No collision; full speed maintained | -- |
| Ship at map boundary + collision | Position clamping (`ship.gd:74-75`) happens after `move_and_slide()`, so both constraints are applied | `ship.gd:71-75` |
| Very high speed tunneling | CapsuleShape2D + safe_margin should prevent at normal speeds (200 px/s max * 0.016s delta = 3.2 px/frame, well within margin) | -- |
| `MOTION_MODE_FLOATING` | No gravity, no floor snap, no wall snap. Ship floats freely in 2D space. Essential for top-down perspective | `ship.gd:32` |
| Port Area2D overlap | Area2D does not block CharacterBody2D. Ship sails through ports freely; only docking signals fire | Godot engine: Area2D vs CharacterBody2D |

## 9. Data Format

### Collision Polygon Definition

Each collision polygon is defined as a `PackedVector2Array` of 4 vertices forming a square centered on the tile:

```
PackedVector2Array([
    Vector2(-half, -half),     # top-left
    Vector2( half, -half),     # top-right
    Vector2( half,  half),     # bottom-right
    Vector2(-half,  half)      # bottom-left
])
```

Where `half = tile_size / 2 = 32`.

This polygon is assigned to physics layer 0 on coastline and land tiles:

```gdscript
tile_data.add_collision_polygon(0)                          # physics layer index 0
tile_data.set_collision_polygon_points(0, 0, collision_poly)  # layer 0, polygon 0
```

### Physics Layer Configuration

```
TileSet Physics Layer 0:
    collision_layer = 2    (binary: 10)
    collision_mask  = 0    (binary: 00)
```

## 10. Configuration and Tuning Guide

| Parameter | Where | Effect of Increase | Effect of Decrease |
|---|---|---|---|
| `safe_margin` (2.0) | `ship.tscn:13` | More forgiving collision; ship pushed further from walls; prevents seam issues | Tighter collision; risk of getting stuck at tile seams; risk of tunneling |
| `collision_mask` (2) | `ship.tscn:12` | Including more bits would make ship collide with additional layers | Removing bit 2 disables terrain collision entirely |
| Collision polygon size | `world_generator.gd:81-84` | Larger polygons extend beyond tile visual (odd); smaller polygons allow ship to partially enter tile | Currently matches tile size exactly |
| CapsuleShape2D radius (9) | `ship.tscn:6` | Wider collision hull; ship kept further from walls | Narrower; ship can fit through tighter spaces |
| CapsuleShape2D height (34) | `ship.tscn:7` | Longer collision hull; bow/stern collision extends further | Shorter; less accurate to visual |

### Why CapsuleShape2D Instead of ConvexPolygonShape2D

The capsule shape was chosen for its rounded ends, which prevent the ship from catching on tile corners. A polygon shape matching the visual hull would have sharp vertices at the bow that could snag on tile collision polygon edges. The capsule approximation trades geometric fidelity for smoother gameplay feel.

### Safe Margin Tuning

The value `2.0` was chosen to fix a specific bug where the ship would get stuck at the seam between two adjacent collision tiles. Values below 1.0 may reintroduce this bug. Values above 4.0 may cause the ship to be pushed noticeably far from walls on visual inspection.

## 11. Dependencies

| Dependency | Type | Notes |
|---|---|---|
| `CharacterBody2D` | Engine | Provides `move_and_slide()`, `velocity`, `safe_margin`, `motion_mode` |
| `CapsuleShape2D` | Engine | Ship's collision shape |
| TileSet physics layer | World generator | Must be set up with collision_layer=2 for terrain tiles |
| Collision polygons on tiles | World generator | Coastline and Land tiles must have full-tile collision polygons |
| Ship movement system (spec 05) | Caller | Sets `velocity` before calling `move_and_slide()` |

## 12. Known Limitations and Future Work

- **Full-tile collision polygons are blocky.** Coastlines feel like sailing along a staircase. Future work could use smaller, shaped collision polygons (half-tile triangles, rounded corners) to create smoother coastal sliding.
- **No collision damage.** Hitting land at full speed has no gameplay consequence. Integrating with `GameEvents.ship_damaged` would add risk to poor navigation.
- **No collision sound effects.** There is no audio feedback when the ship scrapes along a coastline.
- **No speed reduction on collision.** `move_and_slide()` deflects velocity direction but does not reduce `current_speed`. After collision, the ship can immediately accelerate along the wall at full speed. A friction-on-contact system would be more realistic.
- **Port Area2D does not block.** The ship sails freely through port visual markers. If ports should have physical docks the player collides with, a separate StaticBody2D would be needed.
- **No collision with other ships.** The collision_mask only includes layer 2 (terrain). Future multiplayer or AI ships on layer 1 would not collide with the player unless the mask is updated.
- **Single collision shape.** The ship uses one CapsuleShape2D for the entire hull. More complex ships could use multiple shapes (hull, mast, bowsprit) for finer collision response.

# 03 -- Port Placement

## 1. Purpose and Design Intent

Port placement selects valid coastal locations for dockable ports after terrain generation. Ports are the primary interaction points in the game -- where the player trades, accepts quests, repairs the ship, and learns about the world. The placement algorithm ensures ports sit on coastline tiles adjacent to navigable water (so the player can actually reach them by ship) and are spread apart with a minimum distance to prevent clustering. Each placed port gets a unique name from a fixed list and a dock zone that detects when the ship enters or exits.

## 2. Source Files

| File | Role |
|---|---|
| `systems/world_generator.gd` | `_place_ports()` (lines 161--188) and `_find_port_candidates()` (lines 190--213) |
| `scenes/port/port.gd` | Port runtime script; handles dock entry/exit signals |
| `scenes/port/port.tscn` | Port scene: Area2D with CircleShape2D dock zone, visual polygon, label |
| `scenes/world.tscn` | Declares `Ports` (Node2D, z_index=2) as container for instantiated ports |

## 3. State Variables

| Name | Type | Range | Default | Declared | Notes |
|---|---|---|---|---|---|
| `_port_cells` | `Array[Vector2i]` | 0..8 entries | `[]` | `world_generator.gd:23` | Tile coordinates of all placed ports |
| `port_id` | `String` | -- | `""` | `port.gd:3` | `@export`; lowercase, underscore-separated identifier |
| `port_name` | `String` | -- | `"Unknown Port"` | `port.gd:4` | `@export`; display name |
| `_ship_inside` | `bool` | `true`/`false` | `false` | `port.gd:6` | Tracks whether ship is currently inside dock zone |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Source | Rationale |
|---|---|---|---|---|
| `PORT_NAMES` | `["San Miguel", "Port Royal", "Nassau", "Havana", "Cartagena", "Tortuga", "Bridgetown", "Maracaibo"]` | -- | `world_generator.gd:14-17` | 8 historically inspired Caribbean port names |
| `MIN_PORT_DISTANCE` | `30.0` | tiles | `world_generator.gd:18` | Minimum tile distance between any two ports; prevents clustering |
| (dock zone radius) | `80.0` | pixels | `port.tscn` (CircleShape2D) | Radius of the dock zone. Defined only in the port scene; `world_generator.gd` has a comment noting this (line 19) but no longer declares a constant. |
| `max_ports` | `8` | count | `world_generator.gd:166` | `mini(PORT_NAMES.size(), 8)` -- capped at name list size |
| Port collision_layer | `4` (bit 3) | -- | `port.tscn:9` | Port Area2D occupies physics layer 4 |
| Port collision_mask | `1` (bit 1) | -- | `port.tscn:10` | Port detects objects on layer 1 (the ship) |
| Port visual polygon | octagon, radius ~12px | pixels | `port.tscn:18` | Small diamond/octagon marker |
| Port visual color | `(0.92, 0.80, 0.30, 1.0)` | RGBA | `port.tscn:17` | Gold color for visibility |
| Port label font_size | `10` | points | `port.tscn:26` | Small text below port marker |
| Port label outline_size | `3` | pixels | `port.tscn:28` | Black outline for readability over terrain |
| Ports container z_index | `2` | -- | `world.tscn:22` | Above terrain (0), below ship (5) |

## 5. Formulas and Algorithms

### 5.1 Candidate Identification (`_find_port_candidates`)

The algorithm scans every tile on the map:

```
for each tile (x, y) in [0, map_size):
    cell = Vector2i(x - half_map, y - half_map)
    atlas = terrain_layer.get_cell_atlas_coords(cell)

    if atlas != COASTLINE:
        skip

    for each neighbor in terrain_layer.get_surrounding_cells(cell):
        neighbor_atlas = terrain_layer.get_cell_atlas_coords(neighbor)
        if neighbor_atlas == DEEP_OCEAN or neighbor_atlas == SHALLOW_WATER:
            candidates.append(cell)
            break
```

A tile is a valid port candidate if and only if:
1. It is a **COASTLINE** tile (atlas coords `(2, 0)`).
2. At least one of its neighbors (using `get_surrounding_cells()`, which returns up to 4 orthogonal neighbors for square grids) is **navigable water** (DEEP_OCEAN or SHALLOW_WATER).

### 5.2 Port Selection (`_place_ports`)

After candidate identification:

```
candidates.shuffle()    # randomize order using seeded RNG
port_cells = []

for each candidate cell:
    if port_cells.size() >= max_ports:
        break

    too_close = false
    for each existing_cell in port_cells:
        if Vector2(cell).distance_to(Vector2(existing_cell)) < MIN_PORT_DISTANCE:
            too_close = true
            break

    if not too_close:
        port_cells.append(cell)
```

The distance check uses Euclidean distance in **tile coordinates** (not pixels):

```
distance = sqrt((cell.x - existing.x)^2 + (cell.y - existing.y)^2)
```

### 5.3 Port ID Generation

```
port_id = PORT_NAMES[i].to_lower().replace(" ", "_")
```

| Port Name | Generated port_id |
|---|---|
| San Miguel | `san_miguel` |
| Port Royal | `port_royal` |
| Nassau | `nassau` |
| Havana | `havana` |
| Cartagena | `cartagena` |
| Tortuga | `tortuga` |
| Bridgetown | `bridgetown` |
| Maracaibo | `maracaibo` |

### 5.4 Port Positioning

Each port is positioned at the **local pixel coordinates** of its tile cell:

```
port.position = terrain_layer.map_to_local(port_cell)
```

For a cell `(10, -5)` with `tile_size=64`:
```
pixel_x = 10 * 64 + 32 = 672     # map_to_local returns tile center
pixel_y = -5 * 64 + 32 = -288
position = Vector2(672, -288)
```

(Exact formula depends on Godot's `map_to_local` implementation, which centers the coordinate in the tile.)

### 5.5 Worked Example: Distance Check

Suppose two candidate cells are at `(15, 20)` and `(40, 25)`:

```
distance = sqrt((40-15)^2 + (25-20)^2) = sqrt(625 + 25) = sqrt(650) = 25.5
MIN_PORT_DISTANCE = 30.0
25.5 < 30.0  ->  too close, second port rejected
```

Now consider `(15, 20)` and `(50, 30)`:

```
distance = sqrt((50-15)^2 + (30-20)^2) = sqrt(1225 + 100) = sqrt(1325) = 36.4
36.4 >= 30.0  ->  acceptable, second port placed
```

### 5.6 Dock Zone Detection

The port scene (`port.tscn`) contains an `Area2D` with a `CircleShape2D` of radius 80 pixels. The port script connects to `body_entered` and `body_exited` signals:

```
body_entered -> _on_body_entered(body):
    if body.is_in_group("ship") and not _ship_inside:
        _ship_inside = true
        GameEvents.player_docked.emit(port_id)

body_exited -> _on_body_exited(body):
    if body.is_in_group("ship") and _ship_inside:
        _ship_inside = false
        GameEvents.player_departed.emit(port_id)
```

The `_ship_inside` flag prevents duplicate docking signals if multiple collision shapes on the ship trigger entry.

## 6. Signal Contract

### Emits

| Signal | Parameters | Emitter | Trigger | Source |
|---|---|---|---|---|
| `GameEvents.player_docked` | `port_id: String` | `port.gd:16` | Ship's CharacterBody2D enters dock zone Area2D | `port.gd:13-16` |
| `GameEvents.player_departed` | `port_id: String` | `port.gd:21` | Ship's CharacterBody2D exits dock zone Area2D | `port.gd:18-21` |

### Subscribes

| Signal | Handler | Source |
|---|---|---|
| `Area2D.body_entered` | `_on_body_entered` | `port.gd:9` (connected in `_ready`) |
| `Area2D.body_exited` | `_on_body_exited` | `port.gd:10` (connected in `_ready`) |

### Downstream Consumers

| Signal | Consumer | Purpose |
|---|---|---|
| `player_docked` | EconomyManager | Open trade screen, refresh market prices |
| `player_docked` | QuestManager | Check for available quests at port |
| `player_docked` | ExplorationManager | Mark port as discovered |
| `player_departed` | EconomyManager | Close trade screen |

## 7. State Machines and Transitions

### Port Dock State

```
    body_entered (ship)              body_exited (ship)
        |                                |
        v                                v
  [ UNDOCKED ] -----> [ DOCKED ] -----> [ UNDOCKED ]
                emit                  emit
           player_docked         player_departed
```

The `_ship_inside` boolean is the state variable. Transitions only fire when the body is in the `"ship"` group.

## 8. Edge Cases and Boundary Behavior

| Condition | Behavior | Source |
|---|---|---|
| Fewer candidates than `max_ports` | Fewer ports placed; no error. `_port_cells.size()` may be 0..7 | `world_generator.gd:168-177` |
| Zero candidates (no coastline with adjacent water) | No ports placed; `_port_cells` remains empty; ship uses fallback positioning | `world_generator.gd:218-220` |
| All candidates too close to each other | First candidate always accepted (no existing ports to compare against); subsequent candidates filtered | `world_generator.gd:172-176` |
| `PORT_NAMES` has fewer than 8 entries | `max_ports = mini(PORT_NAMES.size(), 8)` caps the count | `world_generator.gd:166` |
| Ship enters dock zone at high speed and immediately exits | Both `player_docked` and `player_departed` fire in quick succession; UI systems should handle rapid transitions | `port.gd:13-21` |
| Multiple ships (future multiplayer) | Only bodies in group `"ship"` trigger signals; `_ship_inside` is per-port instance, not per-ship | `port.gd:14,19` |
| Port on map edge | Valid if placement algorithm selects it; dock zone extends beyond map bounds but ship is clamped to `map_bound` (set by WorldGenerator in `_configure_camera()` via `ship.map_bound = float(bound)`) | `world_generator.gd:258`, `ship.gd` |
| Same body entering twice without exiting | `_ship_inside` flag prevents duplicate `player_docked` emit | `port.gd:14` |

## 9. Data Format

### Port Scene Tree (`port.tscn`)

```
Port (Area2D)                         # collision_layer=4, collision_mask=1
  +-- DockZone (CollisionShape2D)     # CircleShape2D, radius=80.0
  +-- Visual (Polygon2D)              # Gold octagon, color=(0.92, 0.80, 0.30)
  +-- Label (Label)                   # Port name, font_size=10, outline=3
```

### Port Runtime Properties

```json
{
  "port_id": "port_royal",
  "port_name": "Port Royal",
  "position": { "x": 672, "y": -288 },
  "dock_radius": 80.0,
  "tile_cell": { "x": 10, "y": -5 }
}
```

### Port Names Array (Fixed Order)

```
Index  Name          port_id
0      San Miguel    san_miguel
1      Port Royal    port_royal
2      Nassau        nassau
3      Havana        havana
4      Cartagena     cartagena
5      Tortuga       tortuga
6      Bridgetown    bridgetown
7      Maracaibo     maracaibo
```

Port names are assigned sequentially from this array based on placement order. The first valid candidate gets index 0, the second gets index 1, and so on.

## 10. Configuration and Tuning Guide

| Parameter | Where | Effect of Increase | Effect of Decrease |
|---|---|---|---|
| `MIN_PORT_DISTANCE` (30.0) | `world_generator.gd:18` | Ports spread further apart; may result in fewer ports if map is small | Ports allowed to cluster; more ports likely placed |
| Dock zone radius (80.0) | `port.tscn` (CircleShape2D only) | Larger docking zone; player docks from further away. Only one location to change. | Tighter docking; player must be closer to shore |
| `max_ports` (8) | `world_generator.gd:166` | More ports (if names available); increases trading options | Fewer ports; more scarcity-driven gameplay |
| `PORT_NAMES` array | `world_generator.gd:14-17` | Add names to allow more ports (also increase `max_ports` or remove `mini()` cap) | Fewer possible ports |
| Port `collision_layer` (4) | `port.tscn:9` | Different physics layer for area detection | Must match whatever consumers expect |
| Port `collision_mask` (1) | `port.tscn:10` | Detects different physics layers | Must include the ship's `collision_layer` (currently 1) |
| Label `font_size` (10) | `port.tscn:26` | Larger port names on screen | Smaller, less visible names |
| Ports node `z_index` (2) | `world.tscn:22` | Port markers render higher in draw order | Port markers render below other elements |

## 11. Dependencies

| Dependency | Type | Notes |
|---|---|---|
| Terrain generation (spec 01, 02) | Must complete first | Port candidates require finished TileMapLayer with atlas coords |
| `port.tscn` scene | Preloaded | `preload("res://scenes/port/port.tscn")` at `world_generator.gd:180` |
| `GameEvents` autoload | Signal bus | `player_docked` and `player_departed` signals |
| Ship in group `"ship"` | Runtime | `body.is_in_group("ship")` check in port.gd |
| Ports node in scene tree | Scene | `@onready var ports_node: Node2D = $Ports` at `world_generator.gd:26` |

## 12. Known Limitations and Future Work

- **Fixed name list.** There are exactly 8 port names. Adding procedural name generation would allow arbitrary port counts.
- **No port types or specialization.** All ports are identical. Future work should differentiate ports by size, available goods, faction alignment, and services offered.
- **Greedy placement.** The shuffle + first-fit algorithm does not optimize for port distribution. A Poisson disk or Lloyd relaxation pass would produce more even spacing.
- **No port persistence.** Port state (reputation, visited flag, trade history) is not saved. Each port is a fresh instance on every world generation.
- **Single dock zone shape.** The CircleShape2D is centered on the port marker, which sits on a coastline tile. Part of the dock zone overlaps land tiles. The ship cannot reach the land portion, so the effective docking arc is only the water-facing semicircle.
- **No dock indicator.** There is no visual or audio feedback when the player enters or leaves a dock zone beyond system-level signal emission.
- **Port label does not update.** The label text is set once in `_ready()` from the initial `port_name` export value. If `port_name` changes at runtime, the label will be stale.

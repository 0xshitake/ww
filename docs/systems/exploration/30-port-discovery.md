# 30 — Port Discovery

## 1. Purpose and Design Intent

Port discovery is the mechanism by which ports transition from hidden to visible as the player explores the world. At game start, all ports exist in the scene tree but their visual representations (sprite and name label) are invisible. When the player's ship moves within the fog-of-war vision radius of a port, the port is "discovered" — its visuals are revealed, a GameEvents signal is emitted, and a logbook entry is recorded.

This system serves the game's core pillar of "exploration is its own reward." Discovering a port should feel meaningful: the port's name and icon appear on screen, a signal broadcasts the event to any interested system (economy could unlock trade routes, quests could become available), and the captain's logbook records the moment in first-person prose.

Port discovery is orchestrated by `ExplorationManager`, which acts as the central coordinator for all exploration subsystems. It delegates visual state to the port scene nodes, fog state to FogOfWar, and journal recording to Logbook.

## 2. Source Files

| File | Role |
|------|------|
| `systems/exploration/exploration_manager.gd` | Autoload singleton that orchestrates port discovery, hides ports on startup, checks distance on movement, reveals ports when in range |
| `systems/exploration/fog_of_war.gd` | Provides `VISION_RADIUS` constant used for the discovery distance check |
| `systems/exploration/logbook.gd` | Records discovery entries via `record_port_discovery()` |
| `systems/game_events.gd` | Declares `port_discovered(port_id)` and `player_moved(position, cell)` signals |
| `scenes/port/port.gd` | Port scene script (expected to export `port_id` and `port_name` variables, and contain `Visual` and `Label` child nodes) |

## 3. State Variables

| Name | Type | Range | Default |
|------|------|-------|---------|
| `discovered_ports` | `Dictionary[String, bool]` | Keys are port_id strings, values are always `true`. Grows monotonically — entries are never removed. | `{}` (empty) |
| `_port_id_to_node` | `Dictionary[String, Node]` | Maps port_id to the corresponding port scene node. Populated once during `_setup_world()`. | `{}` (empty) |
| `_terrain` | `TileMapLayer` | Cached reference to the `World/Terrain` TileMapLayer. Set once in `_setup_world()`. Used by `_check_port_discovery()` for `local_to_map()` calls. | `null` |
| `_ports_node` | `Node2D` | Reference to the `World/Ports` container node. `null` if not found. | `null` |
| `_world_ready` | `bool` | `true` after `_setup_world()` completes successfully. | `false` |
| `fog_of_war` | `TileMapLayer` | Reference to the injected FogOfWar node. | `null` |
| `logbook` | `RefCounted` (Logbook) | The logbook data instance. Created in `_ready()`. | Created in `_ready()` |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|------|-------|------|-----------|
| `VISION_RADIUS` | `8` (from FogOfWar) | tiles | Reused for port discovery range. The same circle that reveals fog also discovers ports, ensuring visual and mechanical consistency — a port is discovered exactly when its tile becomes visible. |
| Vision distance squared threshold | `64` | tiles squared | `VISION_RADIUS * VISION_RADIUS = 8 * 8 = 64`. Used for the squared-distance check to avoid square root computation. |

No constants are defined directly in ExplorationManager for discovery — it delegates to FogOfWar's VISION_RADIUS.

## 5. Formulas and Algorithms

### 5.1 World Setup — Port Hiding (`_setup_world`)

Run once via `call_deferred` after `_ready()`:

1. Find the World root node (must be named "World" and be `current_scene`).
2. If not found, retry next frame via `call_deferred("_setup_world")`.
3. Create and inject a FogOfWar TileMapLayer into the World scene tree, positioned after Terrain.
4. Cache `_terrain` reference from `World/Terrain` (used by `_check_port_discovery()` for `local_to_map()` calls, replacing the previous per-call `_find_terrain()` helper).
5. Find the `Ports` container node under World.
6. For each child port node:
   - Hide `Visual` and `Label` child nodes (`visible = false`) regardless of whether the port has a valid `port_id`. This ensures all port visuals start hidden, even if a port node is misconfigured.
   - If the port has a non-empty `port_id`, cache the mapping `_port_id_to_node[port_id] = port` for discovery tracking.
7. Set `_world_ready = true`.
8. If a ship already exists, perform an initial vision update at the ship's current cell.

### 5.2 Port Discovery Check (`_check_port_discovery`)

Called on every `player_moved` signal, after `fog_of_war.update_vision()`:

```
if not _ports_node or not _terrain:
    return                                       # Guard: need both references

vision_r_sq = VISION_RADIUS * VISION_RADIUS    # 64

for each port in Ports.get_children():
    pid = port.port_id
    if pid is empty OR discovered_ports.has(pid):
        continue                                 # Skip empty IDs and already discovered

    port_cell = _terrain.local_to_map(port.global_position)
    diff = port_cell - ship_cell
    dist_sq = diff.x * diff.x + diff.y * diff.y

    if dist_sq <= vision_r_sq:
        _discover_port(port, pid)
```

`_terrain` is the cached `TileMapLayer` reference set once in `_setup_world()`. The guard at the top ensures the check is skipped if the terrain reference was not resolved.

**Worked example:**

Ship at cell `(20, 15)`, port at global_position that maps to cell `(25, 18)`:
- `diff = (25 - 20, 18 - 15) = (5, 3)`
- `dist_sq = 5*5 + 3*3 = 25 + 9 = 34`
- `34 <= 64` — Port discovered.

Ship at cell `(20, 15)`, port at cell `(28, 22)`:
- `diff = (28 - 20, 22 - 15) = (8, 7)`
- `dist_sq = 8*8 + 7*7 = 64 + 49 = 113`
- `113 > 64` — Not discovered yet.

Ship at cell `(20, 15)`, port at cell `(28, 15)`:
- `diff = (28 - 20, 15 - 15) = (8, 0)`
- `dist_sq = 8*8 + 0*0 = 64`
- `64 <= 64` — Port discovered (exactly on the boundary).

### 5.3 Port Reveal (`_discover_port`)

```
1. discovered_ports[port_id] = true           # Mark as discovered (dedup)
2. port.Visual.visible = true                 # Show the port sprite
3. port.Label.visible = true                  # Show the port name
4. GameEvents.port_discovered.emit(port_id)   # Broadcast to all systems
5. port_name = port.port_name or port_id      # Fallback to ID if no name
6. logbook.record_port_discovery(port_name, port_id)   # Captain's journal entry
```

### 5.4 Port Name Lookup (`_get_port_name`)

Used by trade and quest logbook entries to resolve a port_id into a display name:

```
if _port_id_to_node.has(port_id):
    port = _port_id_to_node[port_id]
    name = port.port_name
    if not name.is_empty():
        return name
return port_id.replace("_", " ").capitalize()
```

Fallback converts `"santa_cruz"` to `"Santa Cruz"`.

## 6. Signal Contract

### Subscribes

| Signal | Bus | Handler | Purpose |
|--------|-----|---------|---------|
| `player_moved(position, cell)` | `GameEvents` | `_on_player_moved` | Triggers fog update and port discovery check |
| `player_docked(port_id)` | `GameEvents` | `_on_player_docked` | Currently no-op (docking handled by port.gd) |
| `trade_completed(port_id, good_id, quantity, is_buy)` | `GameEvents` | `_on_trade_completed` | Records trade in logbook |
| `quest_accepted(quest_id)` | `GameEvents` | `_on_quest_accepted` | Records quest acceptance in logbook |
| `quest_completed(quest_id)` | `GameEvents` | `_on_quest_completed` | Records quest completion in logbook |
| `weather_event_started(event_type)` | `GameEvents` | `_on_weather_event_started` | Records weather event in logbook |
| `region_entered(region_id)` | `GameEvents` | `_on_region_entered` | Records region entry in logbook |

### Emits

| Signal | Bus | Payload | When |
|--------|-----|---------|------|
| `port_discovered` | `GameEvents` | `port_id: String` | When a port is first discovered (passes the distance check for the first time) |

Note: `tile_revealed` is emitted by `FogOfWar._set_fog_state()`, not by ExplorationManager directly.

## 7. State Machines and Transitions

### Port Visibility State Machine (per port)

```
    ┌─────────────┐
    │   HIDDEN    │   Visual.visible = false
    │             │   Label.visible = false
    │             │   port_id NOT in discovered_ports
    └──────┬──────┘
           │
           │  dist_sq <= vision_r_sq
           │  (player moves within range)
           │
           ▼
    ┌─────────────┐
    │ DISCOVERED  │   Visual.visible = true
    │             │   Label.visible = true
    │             │   discovered_ports[pid] = true
    │             │   GameEvents.port_discovered emitted
    │             │   Logbook entry created
    └─────────────┘
```

This is a one-way transition. Once discovered, a port remains visible for the rest of the session. There is no mechanism to re-hide a discovered port.

### ExplorationManager Initialization State Machine

```
    _ready()
       │
       ├── Create Logbook instance
       ├── Connect GameEvents signals
       └── call_deferred("_setup_world")
              │
              ▼
         _setup_world()
              │
              ├── World not found? ──► call_deferred("_setup_world") (retry)
              │
              ├── World found:
              │   ├── Create FogOfWar TileMapLayer
              │   ├── Inject into World scene tree
              │   ├── Cache Ports references
              │   ├── Hide all port visuals
              │   └── _world_ready = true
              │
              └── Ship exists? ──► Initial _on_player_moved() call
```

## 8. Edge Cases and Boundary Behavior

| Edge Case | Behavior |
|-----------|----------|
| Port has no `port_id` property | The port's Visual and Label children are still hidden during `_setup_world()` (all ports are hidden unconditionally). The port_id is read via `port.get("port_id")` which returns `null` for missing properties; the null-coalescing fallback produces an empty string. Such ports are not added to `_port_id_to_node` and are skipped during discovery checks (never discovered, never revealed). |
| Port has `port_id` but no `port_name` | `_get_port_name()` falls back to converting the port_id string: underscores become spaces, each word capitalized. `_discover_port()` similarly falls back to port_id for the logbook entry. |
| Port has no Visual or Label child | `get_node_or_null()` returns null; the visibility setter is skipped. The port is still marked as discovered in the dictionary and the signal is still emitted. |
| World node not found on first attempt | `_setup_world()` retries on the next frame via `call_deferred`. This repeats indefinitely until the World node appears in the scene tree. |
| Multiple ports at the same cell | Each is checked independently. All ports within range are discovered simultaneously. |
| Port exactly at VISION_RADIUS distance | The check uses `<=` (not `<`), so a port exactly 8 tiles away (dist_sq = 64) IS discovered. |
| Ship teleports (moves multiple cells in one frame) | Only the final cell position triggers discovery check. Ports near intermediate positions may not be discovered until the ship returns to that area. |
| `_check_port_discovery()` called before `_world_ready` | The handler `_on_player_moved()` returns early if `!_world_ready` or `!fog_of_war`. |
| Port discovery with no Terrain node | `_terrain` is null (not resolved in `_setup_world()`), causing `_check_port_discovery()` to return early via the `not _terrain` guard. No ports can be discovered without terrain (since cell coordinates require terrain's `local_to_map`). |
| Duplicate port_ids in the scene | `_port_id_to_node` maps to the last port encountered during iteration. Discovery marks the port_id as discovered, so only the first port with that ID triggers the discovery flow. The second port with the same ID is skipped because `discovered_ports.has(pid)` is already true. |

## 9. Data Format

### discovered_ports Dictionary

```
# Keys: port_id strings
# Values: always boolean true
# Example after discovering three ports:
{
    "havana": true,
    "nassau": true,
    "port_royal": true,
}
```

### _port_id_to_node Dictionary

```
# Keys: port_id strings
# Values: Node references to port scene instances
# Populated once during _setup_world()
{
    "havana": <Port node reference>,
    "nassau": <Port node reference>,
    "port_royal": <Port node reference>,
    "santa_cruz": <Port node reference>,
    ...
}
```

### Expected Port Node Structure

```
Port (Node2D)
  ├── port_id: String (exported)     # e.g., "havana"
  ├── port_name: String (exported)   # e.g., "Havana"
  ├── Visual (Sprite2D or similar)   # The port's graphical representation
  └── Label (Label)                  # The port's name text
```

### Signal Payload

```
# GameEvents.port_discovered
port_id: String    # The unique identifier of the discovered port
                   # e.g., "havana"
```

## 10. Configuration and Tuning Guide

### Discovery Radius

Port discovery radius is tied to `FogOfWar.VISION_RADIUS`. These cannot be tuned independently without code changes. If you want ports to be discoverable at a different range than fog visibility:
- Add a `DISCOVERY_RADIUS` constant to ExplorationManager.
- Replace `fog_of_war.VISION_RADIUS` with `DISCOVERY_RADIUS` in `_check_port_discovery()`.
- A larger discovery radius (e.g., 12) would let the player "hear rumors" of a port before the fog fully clears.
- A smaller discovery radius (e.g., 5) would require the player to get closer, creating a "surprise" moment when the port appears in already-cleared terrain.

### Port Hiding Strategy

Currently, ports are hidden by setting `Visual.visible` and `Label.visible` to false. The port node itself remains in the scene tree and is still checked every frame during discovery. Alternative approaches:
- **Remove from tree:** Would improve iteration performance but complicate re-adding.
- **Use groups:** Add undiscovered ports to an "undiscovered" group, remove on discovery. Then only iterate the group.
- **Collision-based:** Use Area2D overlap instead of distance check. Would be more Godot-idiomatic but harder to tie to exact tile radius.

### Logbook Templates

Discovery templates are defined in `logbook.gd` (see spec 33). To change the tone or add variety, edit the `templates` array in `record_port_discovery()`. The current set provides 3 captain's-voice variations selected at random.

### Performance Considerations

The `_check_port_discovery()` method iterates ALL port children every time the player moves to a new cell. With a small number of ports (10-30), this is negligible. For worlds with hundreds of ports:
- Pre-filter ports into spatial buckets (e.g., quadtree or grid hash).
- Skip ports that are far from the current chunk.
- Use the `discovered_ports` dictionary size vs total ports as an early exit: if all ports are discovered, skip the entire check.

## 11. Dependencies

### Upstream (this system depends on)

| Dependency | Type | Used For |
|------------|------|----------|
| `GameEvents` (autoload) | Signal bus | Receiving `player_moved`, `trade_completed`, `quest_accepted`, `quest_completed`, `weather_event_started`, `region_entered`; emitting `port_discovered` |
| `FogOfWar` (created by this system) | Child node | `VISION_RADIUS` constant for discovery range, `update_vision()` for fog updates |
| `Logbook` (created by this system) | RefCounted instance | `record_port_discovery()` and other recording methods |
| `World` scene | Scene tree | Expected to contain `Terrain` (TileMapLayer) and `Ports` (Node2D with port children) |
| Port scene nodes | Node structure | Expected to have `port_id`, `port_name` properties and `Visual`, `Label` children |

### Downstream (depends on this system)

| Consumer | Relationship |
|----------|-------------|
| Minimap | Reads `discovered_ports` dictionary to decide which port dots to draw |
| World Map | Reads `discovered_ports` dictionary to draw port markers and labels |
| LogbookPanel | Reads `logbook` property to display entries |
| Economy system | May subscribe to `GameEvents.port_discovered` to unlock trade routes |
| Quest system | May subscribe to `GameEvents.port_discovered` to trigger location-based quests |

## 12. Known Limitations and Future Work

| Limitation | Impact | Potential Fix |
|------------|--------|---------------|
| No save/load for discovered ports | Restarting the game resets all discovery state. | Serialize `discovered_ports` keys to save data alongside `FogOfWar.cell_states`. |
| Linear port iteration | Every player move iterates all ports, even those far away. O(n) per move where n = total ports. | Spatial indexing (grid hash or quadtree). Or maintain a "remaining undiscovered" list that shrinks over time. |
| Discovery is purely distance-based | Ports behind land masses can be "discovered" if they're within the radius, even if line-of-sight is blocked. | Integrate with a visibility/raycasting system to require clear sight lines. |
| No discovery animation | Ports appear instantly — no fade-in, particle effect, or audio cue. | Add a tween to fade in Visual and Label over 0.5s. Play a discovery sound effect. Emit a separate signal for UI celebration. |
| No "undiscovery" mechanism | Once discovered, a port is permanently visible. This is intentional for the current design but prevents scenarios like ports being destroyed or hidden by events. | Add a `hide_port(port_id)` method that removes from `discovered_ports` and sets visuals to invisible. |
| FogOfWar and Logbook are created as dependencies | ExplorationManager both creates these objects and uses them, coupling creation and usage. | Consider using Godot's autoload system for each, or a dependency injection pattern. Current approach is pragmatic for the project's scale. |
| Retry loop for World node has no upper bound | `_setup_world` retries every frame forever until the World node is found. | Add a maximum retry count with a warning, similar to LogbookPanel's 120-attempt limit. |

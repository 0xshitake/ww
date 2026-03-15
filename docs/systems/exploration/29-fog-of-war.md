# 29 — Fog of War

## 1. Purpose and Design Intent

The Fog of War system provides progressive map revelation as the player explores the game world. It implements a three-tier visibility model common in strategy and exploration games: areas the player has never seen are completely obscured, areas the player has visited but moved away from are dimly visible, and the area immediately around the player's ship is fully revealed.

The system uses a TileMapLayer overlay rendered at z_index 20, placing it above terrain but below the ship sprite, so that fog tiles visually cover unexplored and explored terrain. Two procedurally generated atlas tiles (opaque black and semi-transparent black) provide the visual coverage. Fully visible cells have their fog tile erased entirely, allowing the terrain beneath to show through at full colour.

This approach was chosen over shader-based fog for simplicity and compatibility with the existing tile-based world. The TileMapLayer integrates naturally with Godot's tile coordinate system, making vision-radius checks a direct integer-space calculation with no coordinate conversion needed.

## 2. Source Files

| File | Role |
|------|------|
| `systems/exploration/fog_of_war.gd` | TileMapLayer script implementing the fog overlay, state tracking, and vision update algorithm |
| `systems/exploration/exploration_manager.gd` | Autoload orchestrator that creates and injects the FogOfWar node, calls `update_vision()` on player movement |
| `systems/game_events.gd` | Signal bus declaring `tile_revealed(cell)` |

## 3. State Variables

| Name | Type | Range | Default |
|------|------|-------|---------|
| `cell_states` | `Dictionary[Vector2i, int]` | Values: 0 (UNEXPLORED), 1 (EXPLORED), 2 (VISIBLE). Keys span from (-128, -128) to (127, 127). Cells absent from the dictionary are implicitly UNEXPLORED. | `{}` (empty) |
| `_visible_cells` | `Array[Vector2i]` | 0 to ~201 entries (all cells within the vision circle at any given moment) | `[]` (empty) |
| `_fog_source_id` | `int` | Set by `TileSet.add_source()`, typically 0 | `0` |
| `_initialized` | `bool` | `true` / `false` | `false` |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|------|-------|------|-----------|
| `VISION_RADIUS` | `8` | tiles | Determines how far the player can "see" in each direction. At 64 px/tile this gives 512 px of clear sight — roughly 1/3 of a 1080p viewport width, ensuring the player can see meaningful terrain ahead without trivializing exploration. |
| `MAP_SIZE` | `256` | tiles per side | The world grid is 256x256 tiles. Coordinate range is -128..+127 using half-offset. Yields 65,536 total cells. |
| `TILE_SIZE` | `64` | pixels | Matches the terrain tilemap's tile size so fog cells align 1:1 with terrain cells. |
| `FOG_UNEXPLORED` | `Vector2i(0, 0)` | atlas coords | Points to the opaque black tile in the procedural atlas. |
| `FOG_EXPLORED` | `Vector2i(1, 0)` | atlas coords | Points to the semi-transparent tile (alpha 0.6) in the procedural atlas. |
| Unexplored alpha | `1.0` | opacity | Fully opaque — terrain is completely hidden. |
| Explored alpha | `0.6` | opacity | Semi-transparent — terrain is dimly visible, communicating "you've been here before but it's not in your current line of sight." |

## 5. Formulas and Algorithms

### 5.1 Procedural TileSet Creation (`_create_fog_tileset`)

The system generates a 2-tile atlas at runtime rather than loading an external asset:

1. Create a `TileSet` with `tile_size = Vector2i(64, 64)`.
2. Create an `Image` of size 128x64 (2 tiles wide, 1 tile tall), format RGBA8.
3. Fill the left half `(0,0)-(63,63)` with `Color(0, 0, 0, 1.0)` — fully opaque black.
4. Fill the right half `(64,0)-(127,63)` with `Color(0, 0, 0, 0.6)` — semi-transparent black.
5. Convert to `ImageTexture`, create a `TileSetAtlasSource` from it.
6. Register atlas tiles at coordinates `(0,0)` and `(1,0)`.
7. Assign the TileSet to `self.tile_set`.

### 5.2 Initial Fill (`_fill_unexplored`)

Covers the entire 256x256 grid with opaque fog tiles:

```
half = MAP_SIZE / 2 = 128

for x in range(256):
    for y in range(256):
        cell = Vector2i(x - 128, y - 128)
        set_cell(cell, source_id, FOG_UNEXPLORED)
```

This places fog tiles from `(-128, -128)` to `(127, 127)`, covering all 65,536 cells. The operation runs once during `_ready()` and takes a single frame.

### 5.3 Vision Update Algorithm (`update_vision`)

Called each time the ship enters a new tile cell. Two-phase process:

**Phase 1 — Demote old visible cells:**
```
for cell in _visible_cells:
    _set_fog_state(cell, EXPLORED)
_visible_cells.clear()
```

**Phase 2 — Reveal new vision circle:**
```
r_sq = VISION_RADIUS * VISION_RADIUS = 64

for dx in range(-8, 9):       # -8 to +8 inclusive = 17 values
    for dy in range(-8, 9):
        if dx*dx + dy*dy > 64:
            continue
        cell = center_cell + Vector2i(dx, dy)
        _set_fog_state(cell, VISIBLE)
        _visible_cells.append(cell)
```

**Worked example:** Ship at cell (10, 5), checking dx=6, dy=6:
- `6*6 + 6*6 = 36 + 36 = 72 > 64` — SKIP (outside circle).

Checking dx=5, dy=5:
- `5*5 + 5*5 = 25 + 25 = 50 <= 64` — REVEAL cell (15, 10).

**Iteration count:** The outer loop iterates 17 x 17 = 289 cells. Of these, approximately 201 pass the circle check (pi * 8^2 = 201.06), so ~201 cells are revealed per update.

### 5.4 State Transition Logic (`_set_fog_state`)

The function enforces directional state transitions with one exception:

```
current = cell_states.get(cell, UNEXPLORED)

if target == VISIBLE:
    if current != VISIBLE:
        cell_states[cell] = VISIBLE
        erase_cell(cell)                    # Remove fog tile — terrain shows
        if current == UNEXPLORED:
            GameEvents.tile_revealed.emit(cell)

elif target == EXPLORED:
    if current == VISIBLE or current == UNEXPLORED:
        cell_states[cell] = EXPLORED
        set_cell(cell, source_id, FOG_EXPLORED)  # Semi-transparent tile
```

**State transition table:**

| Current State | Target State | Result | Tile Action |
|---------------|-------------|--------|-------------|
| UNEXPLORED | VISIBLE | Upgrade to VISIBLE | erase_cell + emit tile_revealed |
| UNEXPLORED | EXPLORED | Upgrade to EXPLORED | set_cell to FOG_EXPLORED |
| EXPLORED | VISIBLE | Upgrade to VISIBLE | erase_cell (no signal — already revealed) |
| EXPLORED | EXPLORED | No change | — |
| VISIBLE | EXPLORED | Demote to EXPLORED | set_cell to FOG_EXPLORED |
| VISIBLE | VISIBLE | No change | — |
| EXPLORED | UNEXPLORED | Blocked | — (never re-fog explored cells) |
| VISIBLE | UNEXPLORED | Blocked | — (never called) |

The critical invariant: a cell that has been EXPLORED can never return to UNEXPLORED. The only "downgrade" allowed is VISIBLE to EXPLORED, which happens when the ship moves away and the cell leaves the vision radius.

## 6. Signal Contract

### Emits

| Signal | Bus | Payload | When |
|--------|-----|---------|------|
| `tile_revealed` | `GameEvents` | `cell: Vector2i` | First time a cell transitions from UNEXPLORED to VISIBLE. Not emitted when an already-EXPLORED cell re-enters the vision radius. |

### Subscribes

None directly. FogOfWar is a passive component — `ExplorationManager` calls `update_vision()` imperatively.

## 7. State Machines and Transitions

### Per-Cell Fog State Machine

```
                    update_vision (in radius)
    ┌─────────────┐ ──────────────────────────── ┌─────────────┐
    │  UNEXPLORED │                              │   VISIBLE   │
    │    (0)       │ ◄── never ──────────────── │    (2)       │
    └──────┬──────┘                              └──────┬──────┘
           │                                            │
           │ _set_fog_state(EXPLORED)                   │ ship moves away
           │ (only during demotion phase                │ (_set_fog_state EXPLORED)
           │  if cell was UNEXPLORED→VISIBLE            │
           │  then immediately VISIBLE→EXPLORED         │
           │  — rare edge case)                         │
           ▼                                            ▼
    ┌──────────────────────────────────────────────────────┐
    │                    EXPLORED (1)                       │
    │          update_vision (re-enter radius)             │
    │          ──────────────────────────────►  VISIBLE     │
    └──────────────────────────────────────────────────────┘
```

In the normal case:
1. Cell starts as UNEXPLORED (not in dictionary).
2. Ship arrives nearby: UNEXPLORED -> VISIBLE (tile erased, signal emitted).
3. Ship moves away: VISIBLE -> EXPLORED (semi-transparent tile placed).
4. Ship returns: EXPLORED -> VISIBLE (tile erased again, no signal).
5. Ship moves away again: VISIBLE -> EXPLORED.

Steps 4-5 repeat indefinitely. A cell never returns to UNEXPLORED.

### System Initialization State Machine

```
    _ready()
       │
       ▼
    _create_fog_tileset()
       │
       ▼
    _fill_unexplored()    ← 65,536 set_cell calls
       │
       ▼
    _initialized = true   ← update_vision() now allowed
```

## 8. Edge Cases and Boundary Behavior

| Edge Case | Behavior |
|-----------|----------|
| Ship at map edge (e.g., cell (-128, -128)) | Vision circle extends to cells like (-136, -136). `set_cell` / `erase_cell` on out-of-range cells is harmless — Godot TileMapLayer silently ignores them. The fog fill only covers -128..+127, so cells outside that range have no fog tile to erase. |
| `update_vision()` called before `_initialized` | Early return — no-op. Prevents crashes if `ExplorationManager` calls before `_ready()` completes. |
| Rapid movement (ship crosses multiple cells per frame) | Only the latest cell is used for vision. If the ship "jumps" from cell A to cell C, cells near B may never become VISIBLE (they may go directly UNEXPLORED -> EXPLORED on a later pass, or remain UNEXPLORED). The exploration feel is preserved because the vision radius is generous. |
| Dictionary growth | `cell_states` only records cells that have been touched (EXPLORED or VISIBLE). In the worst case (entire map explored), it holds 65,536 entries. In practice, a typical play session might reveal 5,000-10,000 cells. |
| Re-entering a previously visible cell | The cell is already EXPLORED. `_set_fog_state(VISIBLE)` upgrades it (erase_cell), but does NOT emit `tile_revealed` since `current != UNEXPLORED`. |
| Two `update_vision()` calls with same cell | Phase 1 demotes current visible cells to EXPLORED, Phase 2 immediately re-promotes them to VISIBLE. Net effect: no visual change, but ~402 unnecessary state writes. The `ExplorationManager` mitigates this by only calling on cell changes. |

## 9. Data Format

### cell_states Dictionary

```
# Key: Vector2i tile coordinate in map space
# Value: int matching FogState enum
#
# Example after ship has visited cells near origin:
{
    Vector2i(-3, -2): 1,   # EXPLORED
    Vector2i(-2, -1): 1,   # EXPLORED
    Vector2i(0, 0): 2,     # VISIBLE (ship is here now)
    Vector2i(1, 0): 2,     # VISIBLE
    Vector2i(2, 1): 2,     # VISIBLE
    ...
}
# Cells not present → implicitly UNEXPLORED (0)
```

### TileSet Atlas Layout

```
Image: 128 x 64 pixels, RGBA8

┌────────────────────┬────────────────────┐
│   Tile (0,0)       │   Tile (1,0)       │
│   64x64 px         │   64x64 px         │
│   Color(0,0,0,1.0) │   Color(0,0,0,0.6) │
│   UNEXPLORED       │   EXPLORED         │
└────────────────────┴────────────────────┘
```

### _visible_cells Array

```
# Ordered list of all cells currently in the VISIBLE state.
# Rebuilt from scratch each update_vision() call.
# Example with ship at (10, 5):
[
    Vector2i(2, -3),
    Vector2i(2, -2),
    ...
    Vector2i(10, 5),   # center
    ...
    Vector2i(18, 13),
]
# ~201 entries (pi * 8^2)
```

## 10. Configuration and Tuning Guide

### VISION_RADIUS (currently 8)

- **Increase to 10-12:** More generous exploration; the player sees further, revealing more terrain per move. Iteration count rises to ~317-453 cells per update. Port discovery range also increases proportionally since ExplorationManager uses this value.
- **Decrease to 5-6:** Tighter, more suspenseful exploration. Fewer cells per update (~79-113). The player must navigate more carefully. Good for horror or survival modes.
- **Performance note:** The algorithm iterates `(2R+1)^2` cells per update. At R=8 this is 289 iterations; at R=16 it would be 1,089. The circle check discards ~30% of iterations, but the cost grows quadratically. Values above 20 should be profiled.

### MAP_SIZE (currently 256)

- The initial fill writes `MAP_SIZE^2 = 65,536` tiles. Increasing to 512 would write 262,144 tiles, which may cause a noticeable startup hitch. Consider chunked initialization for larger maps.
- The minimap and world map both hardcode MAP_SIZE=256. Changing this value requires updating those systems.

### TILE_SIZE (currently 64)

- Must match the terrain TileMapLayer's tile size exactly. A mismatch causes fog tiles to be offset from terrain.

### Fog Opacity

- Explored alpha is set in `_create_fog_tileset` as `Color(0, 0, 0, 0.6)`. To make explored areas more visible, lower this (e.g., 0.4). To make them darker, raise it (e.g., 0.8). Requires a code change — not exposed as a constant.

### z_index (currently 20)

- Must be higher than terrain (z_index 0) and lower than the ship sprite. If other overlay systems are added (weather effects, territory borders), their z_index values should be coordinated with this.

## 11. Dependencies

### Upstream (this system depends on)

| Dependency | Type | Used For |
|------------|------|----------|
| `GameEvents` (autoload) | Signal bus | Emitting `tile_revealed` signal |
| Godot `TileMapLayer` | Engine class | Base class — provides `set_cell`, `erase_cell`, `tile_set` |
| Godot `TileSet` / `TileSetAtlasSource` | Engine class | Procedural tileset creation |
| Godot `Image` / `ImageTexture` | Engine class | Generating the 2-tile fog atlas at runtime |

### Downstream (depends on this system)

| Consumer | Relationship |
|----------|-------------|
| `ExplorationManager` | Creates FogOfWar node, calls `update_vision()`, reads `VISION_RADIUS` for port discovery range |
| Minimap (`scenes/ui/minimap.gd`) | Reads `cell_states` dictionary and `get_fog_state()` to draw revealed terrain |
| World Map (`scenes/ui/world_map.gd`) | Reads `cell_states` dictionary and `get_fog_state()` to draw explored areas |
| Any system listening to `GameEvents.tile_revealed` | Consumes the signal for tile-level discovery tracking |

## 12. Known Limitations and Future Work

| Limitation | Impact | Potential Fix |
|------------|--------|---------------|
| Circular vision only | Vision doesn't account for terrain features. The player can "see through" tall land tiles. | Add line-of-sight raycasting that blocks vision behind land tiles. Would require iterating from center outward and checking terrain type. |
| No gradual reveal at edges | The vision circle has a hard boundary — cells are either fully visible or not. No soft gradient. | Add a 4th ring of "partially visible" cells at the edge with a lower-alpha tile (e.g., 0.3). Or use a shader for smooth falloff. |
| Full-map fill at startup | Writing 65,536 tiles in `_fill_unexplored()` is a one-time cost but may cause a frame spike on slower hardware. | Chunk the fill over multiple frames, or use a different approach where unexplored cells are assumed to have fog (check-before-set pattern). |
| No save/load support | `cell_states` dictionary is not persisted. Quitting and reloading loses all exploration progress. | Serialize `cell_states` to a compressed byte array or run-length encoded format in save data. The dictionary can also be rebuilt from a BitMap. |
| No partial exploration from other sources | Only the ship's position reveals fog. There's no mechanism for items, quests, or NPC information to reveal map areas. | Add a `reveal_area(center, radius)` public method that other systems can call through GameEvents. |
| Square iteration over circular area | ~30% of per-update iterations are wasted on cells outside the circle. | Use a precomputed list of offsets within the circle, or iterate by row with calculated x-bounds for each y. Marginal benefit at R=8. |

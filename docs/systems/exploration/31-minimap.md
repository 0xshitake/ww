# 31 — Minimap

## 1. Purpose and Design Intent

The minimap provides a persistent, at-a-glance view of the explored world in the bottom-right corner of the screen. It gives the player spatial awareness without interrupting gameplay — they can see where they've been, where ports are, and roughly where they are in the world, all while continuing to sail.

The minimap uses Godot's custom `_draw()` method rather than a sub-viewport or separate scene. This is a deliberate performance choice: instead of rendering a scaled-down copy of the world, it reads the fog-of-war `cell_states` dictionary and paints colored rectangles for each revealed tile. Since the dictionary only contains cells the player has actually explored, the draw call scales with exploration progress rather than world size. A fresh game with 200 revealed cells draws 200 rectangles; a fully explored map draws 65,536.

The minimap updates every 6 frames to further reduce drawing cost. At 60 FPS, this gives ~10 visual updates per second — fast enough that ship movement appears smooth on the minimap.

## 2. Source Files

| File | Role |
|------|------|
| `scenes/ui/minimap.gd` | The minimap Control script with all drawing logic |
| `systems/exploration/fog_of_war.gd` | Provides `cell_states` dictionary and `get_fog_state()` method, read by minimap |
| `systems/exploration/exploration_manager.gd` | Provides `discovered_ports` dictionary, read by minimap for port dot rendering |

## 3. State Variables

| Name | Type | Range | Default |
|------|------|-------|---------|
| `_frame_counter` | `int` | 0 to `UPDATE_INTERVAL - 1` (0 to 5) | `0` |
| `_ship` | `CharacterBody2D` | Reference to the player ship node, or `null` if not yet resolved | `null` |
| `_terrain` | `TileMapLayer` | Reference to `World/Terrain`, or `null` | `null` |
| `_fog` | `TileMapLayer` | Reference to `World/FogOfWar`, or `null` | `null` |
| `_exploration_mgr` | `Node` | Reference to `ExplorationManager` autoload, or `null` | `null` |
| `_atlas_to_color` | `Dictionary[Vector2i, Color]` | 4 entries mapping terrain atlas coordinates to display colours | Initialized inline (see Constants) |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|------|-------|------|-----------|
| `MAP_SIZE` | `256` | tiles | Matches the world grid size. The minimap represents the full 256x256 world. |
| `MINIMAP_SIZE` | `200` | pixels | Chosen to be large enough to be useful but small enough to not occlude gameplay. 200px is roughly 10-15% of a 1080p screen width. |
| `HALF_MAP` | `128` | tiles | `MAP_SIZE / 2`. Used to convert tile coordinates (range -128..+127) to minimap pixel coordinates (range 0..200). |
| `PIXELS_PER_TILE` | `0.78125` | px/tile | `200.0 / 256.0 = 0.78125`. Each tile is less than 1 pixel on the minimap, so tiles appear as sub-pixel dots that blend together at small scale. |
| `UPDATE_INTERVAL` | `6` | frames | Redraw every 6th frame. At 60 FPS this is ~10 redraws/sec. Trades visual smoothness for CPU savings — the minimap doesn't need 60 FPS updates. |
| `TILE_SIZE` | `64` | pixels | Matches world tile size. Not directly used in drawing (minimap uses PIXELS_PER_TILE), but available for coordinate math. |
| `COLOR_DEEP_OCEAN` | `Color(0.06, 0.10, 0.28)` | RGBA | Dark blue for atlas (0,0) — deep water tiles. |
| `COLOR_SHALLOW_WATER` | `Color(0.12, 0.25, 0.50)` | RGBA | Medium blue for atlas (1,0) — shallow water tiles. |
| `COLOR_COASTLINE` | `Color(0.76, 0.70, 0.50)` | RGBA | Sandy beige for atlas (2,0) — coastline tiles. |
| `COLOR_LAND` | `Color(0.20, 0.42, 0.15)` | RGBA | Green for atlas (3,0) — land tiles. |
| `COLOR_UNEXPLORED` | `Color(0.02, 0.02, 0.04)` | RGBA | Near-black. Used as fallback when a terrain atlas coord is not in the lookup table. |
| `COLOR_SHIP` | `Color(1.0, 0.3, 0.2)` | RGBA | Bright red-orange. High contrast against all terrain colours for visibility. |
| `COLOR_PORT` | `Color(1.0, 0.9, 0.2)` | RGBA | Yellow. Distinct from ship color and terrain colours. |
| `COLOR_BORDER` | `Color(0.35, 0.30, 0.22)` | RGBA | Warm brown border evoking aged parchment/wood frame. |
| `COLOR_BG` | `Color(0.05, 0.05, 0.08, 0.85)` | RGBA | Near-black with 85% opacity. Background shows through slightly, preventing the minimap from being a fully opaque block. |
| Port dot size | `3.0 x 3.0` | pixels | `Rect2(px - 1.5, py - 1.5, 3.0, 3.0)`. Small enough to not cover terrain detail, large enough to be visible. |
| Ship triangle size | 5 x 5.5 | pixels | Triangle vertices at `(0, -3), (-2.5, 2.5), (2.5, 2.5)` relative to center. Points upward. |
| Border width | `2.0` | pixels | Frame around the minimap drawn with `draw_rect(..., false, 2.0)`. |

## 5. Formulas and Algorithms

### 5.1 Cell-to-Pixel Mapping

Converting a tile cell coordinate to a minimap pixel position:

```
px = (cell.x + HALF_MAP) * PIXELS_PER_TILE
py = (cell.y + HALF_MAP) * PIXELS_PER_TILE
```

**Worked example:** Cell `(-50, 30)`:
- `px = (-50 + 128) * 0.78125 = 78 * 0.78125 = 60.9375`
- `py = (30 + 128) * 0.78125 = 158 * 0.78125 = 123.4375`
- Drawn at minimap pixel ~(60.9, 123.4) with offset (2, 2) for border.

Cell `(0, 0)` (center of map):
- `px = (0 + 128) * 0.78125 = 100.0`
- `py = (0 + 128) * 0.78125 = 100.0`
- Drawn at minimap center (102, 102) including border offset.

### 5.2 Terrain Drawing Algorithm

```
for each cell in fog.cell_states:
    state = cell_states[cell]
    if state == UNEXPLORED (0):
        continue                           # Skip unexplored

    atlas = terrain.get_cell_atlas_coords(cell)
    color = _atlas_to_color.get(atlas, COLOR_UNEXPLORED)

    if state == EXPLORED (1):
        color = color.darkened(0.3)        # Dim explored-but-not-visible cells

    px = (cell.x + HALF_MAP) * PIXELS_PER_TILE
    py = (cell.y + HALF_MAP) * PIXELS_PER_TILE
    sz = max(PIXELS_PER_TILE, 1.0)         # At least 1 pixel

    draw_rect(Rect2(offset + Vector2(px, py), Vector2(sz, sz)), color)
```

**Color darkening example:** `COLOR_SHALLOW_WATER = (0.12, 0.25, 0.50)` darkened by 0.3:
- Each channel: `channel * (1.0 - 0.3) = channel * 0.7`
- Result: `(0.084, 0.175, 0.35)` — noticeably dimmer blue.

**Performance note:** The key optimization is iterating `cell_states` (only revealed cells) rather than the full 256x256 grid. Early in the game with ~500 revealed cells, this draws ~500 rectangles. The full grid would draw 65,536 rectangles every frame — a 130x cost increase.

### 5.3 Port Drawing

```
for each port in Ports.get_children():
    if port.port_id not in discovered_ports:
        continue

    port_cell = terrain.local_to_map(port.global_position)
    px = (port_cell.x + HALF_MAP) * PIXELS_PER_TILE
    py = (port_cell.y + HALF_MAP) * PIXELS_PER_TILE

    draw_rect(Rect2(offset + Vector2(px - 1.5, py - 1.5), Vector2(3, 3)), COLOR_PORT)
```

Port dots are 3x3 pixel yellow squares, centered on the port's tile position.

### 5.4 Ship Triangle Drawing

```
ship_cell = terrain.local_to_map(ship.global_position)
sx = (ship_cell.x + HALF_MAP) * PIXELS_PER_TILE
sy = (ship_cell.y + HALF_MAP) * PIXELS_PER_TILE

center = offset + Vector2(sx, sy)
triangle = [
    center + Vector2(0, -3),        # Top point
    center + Vector2(-2.5, 2.5),    # Bottom-left
    center + Vector2(2.5, 2.5),     # Bottom-right
]
draw_colored_polygon(triangle, COLOR_SHIP)
```

The triangle always points upward. It does not rotate with the ship's heading (ship rotation is not tracked by the minimap).

### 5.5 Reference Resolution (`_resolve_refs`)

Called every `UPDATE_INTERVAL` frames. Uses lazy resolution to handle scene tree timing:

```
if not _ship:
    _ship = get_tree().get_first_node_in_group("ship")
if not _terrain:
    _terrain = World.get_node_or_null("Terrain")
if not _fog:
    _fog = World.get_node_or_null("FogOfWar")
if not _exploration_mgr:
    _exploration_mgr = get_node_or_null("/root/ExplorationManager")
```

Once each reference is resolved, it's cached and not re-queried.

## 6. Signal Contract

### Emits

None. The minimap is a pure display component.

### Subscribes

None directly. The minimap reads state by polling references every `UPDATE_INTERVAL` frames rather than reacting to signals. This is simpler and avoids the need to track signal connection timing.

### Data Read (polling)

| Source | Property | Access Pattern |
|--------|----------|----------------|
| `FogOfWar` | `cell_states` (Dictionary) | `_fog.get("cell_states")` — read every draw call |
| `FogOfWar` | `get_fog_state()` method | Checked via `has_method()` to confirm correct node type |
| `ExplorationManager` | `discovered_ports` (Dictionary) | `_exploration_mgr.get("discovered_ports")` — read every draw call |
| `Terrain` (TileMapLayer) | `get_cell_atlas_coords(cell)` | Called per revealed cell to determine terrain type |
| Ship (CharacterBody2D) | `global_position` | Read to compute ship's tile cell for triangle placement |
| Ports (Node2D children) | `port_id`, `global_position` | Read per port per draw call |

## 7. State Machines and Transitions

### Frame Update Cycle

```
    _process()
       │
       ├── _frame_counter += 1
       │
       └── _frame_counter >= UPDATE_INTERVAL?
              │
              ├── No ──► return (skip this frame)
              │
              └── Yes:
                    ├── _frame_counter = 0
                    ├── _resolve_refs()     # Lazy-cache node references
                    └── queue_redraw()       # Schedules _draw() for this frame
```

### Draw Sequence

```
    _draw()
       │
       ├── Draw background rectangle (COLOR_BG, full size)
       ├── Draw border rectangle (COLOR_BORDER, 2px stroke)
       │
       ├── _terrain or _fog missing? ──► return (nothing to draw)
       │
       ├── Draw terrain cells
       │   └── For each cell in fog.cell_states (skip UNEXPLORED)
       │       └── draw_rect with terrain color (darkened if EXPLORED)
       │
       ├── Draw port dots
       │   └── For each discovered port
       │       └── draw_rect 3x3 yellow square
       │
       └── Draw ship triangle
           └── draw_colored_polygon (red-orange triangle)
```

## 8. Edge Cases and Boundary Behavior

| Edge Case | Behavior |
|-----------|----------|
| Scene loads before World/Terrain/FogOfWar exist | `_resolve_refs()` gracefully handles null. Each reference is checked with `if not _ref` and re-queried. The draw method early-returns if `_terrain` or `_fog` is null, showing only the background and border. |
| Ship not yet in scene | `_ship` stays null. Ship triangle is not drawn. Terrain and ports still render. |
| No ports discovered yet | The port-drawing block iterates discovered_ports, which is empty. No port dots are drawn. |
| ExplorationManager autoload not ready | `_exploration_mgr` is null. Port dots are skipped entirely but terrain cells still draw. |
| Cell has terrain atlas coords not in `_atlas_to_color` | Falls back to `COLOR_UNEXPLORED` (near-black). This handles any custom tile types added to the terrain tileset. |
| Minimap at 200px when `PIXELS_PER_TILE < 1` | Each tile is ~0.78 pixels. `maxf(PIXELS_PER_TILE, 1.0)` ensures each rectangle is at least 1px, causing slight overlap between adjacent tiles. This is visually acceptable and prevents invisible cells. |
| Very large cell_states dictionary (full map explored) | Drawing 65,536 rectangles per update (10x/sec) is feasible on modern hardware but is the most expensive scenario. The 6-frame interval mitigates this. |
| Ship at map edge | The triangle is drawn at the corresponding pixel position near the edge of the minimap. No clamping is applied — if the ship somehow went beyond the map bounds, the triangle would be outside the minimap rect. |

## 9. Data Format

### Atlas-to-Color Mapping

```
_atlas_to_color = {
    Vector2i(0, 0): Color(0.06, 0.10, 0.28),   # Deep ocean
    Vector2i(1, 0): Color(0.12, 0.25, 0.50),   # Shallow water
    Vector2i(2, 0): Color(0.76, 0.70, 0.50),   # Coastline
    Vector2i(3, 0): Color(0.20, 0.42, 0.15),   # Land
}
```

This mapping must stay synchronized with `world_generator.gd`. If new terrain types are added to the world generator's tileset, corresponding entries must be added here.

### Minimap Layout (pixel coordinates)

```
┌──────────────────────────────────────┐
│ Border (2px, COLOR_BORDER)           │
│  ┌──────────────────────────────────┐│
│  │ Background (COLOR_BG, 0.85 alpha)││
│  │                                  ││
│  │   Terrain cells (colored rects)  ││
│  │   Port dots (3x3 yellow)        ││
│  │   Ship triangle (red-orange)    ││
│  │                                  ││
│  │                                  ││
│  └──────────────────────────────────┘│
└──────────────────────────────────────┘

Total size: 204 x 204 pixels (200 + 4 for border)
Drawing offset: (2, 2) from top-left corner
```

## 10. Configuration and Tuning Guide

### MINIMAP_SIZE (currently 200)

- **Increase to 250-300:** Larger minimap with more detail. Each tile gets closer to 1 pixel, reducing overlap. Takes more screen space.
- **Decrease to 150:** More compact. Tiles overlap more and the map is harder to read, but less gameplay is occluded.
- **Note:** The custom_minimum_size is set to `MINIMAP_SIZE + 4` to accommodate the 2px border on each side.

### UPDATE_INTERVAL (currently 6)

- **Set to 1:** Redraws every frame. Smoothest animation but highest cost. Appropriate if performance profiling shows the minimap is not a bottleneck.
- **Set to 10-15:** Less frequent updates. Ship position may appear to "jump" on the minimap. Good for very large explored areas.
- **Adaptive approach (future):** Scale the interval based on `cell_states.size()`. Few cells = update every frame. Many cells = update less often.

### Color Palette

All colours are constants at the top of the file. To match a different art style:
- Terrain colours should remain distinct from each other at minimap scale, where cells are sub-pixel.
- Ship and port colours should have high contrast against all terrain types. Red/orange and yellow work well because the terrain palette is blues, greens, and beiges.
- Background alpha (0.85) can be lowered for more transparency or raised to 1.0 for full opacity.

### Darkening Factor for EXPLORED Cells

Currently `color.darkened(0.3)` — each RGB channel is multiplied by 0.7. To make the distinction between VISIBLE and EXPLORED more pronounced, increase to 0.5. To make it subtler, decrease to 0.15.

### Port Dot and Ship Triangle Sizes

Port dots (3x3) and ship triangle (5x5.5) are appropriate for a 200px minimap. If MINIMAP_SIZE changes significantly, these should scale proportionally. Consider defining them as fractions of MINIMAP_SIZE.

## 11. Dependencies

### Upstream (this system depends on)

| Dependency | Type | Used For |
|------------|------|----------|
| `FogOfWar` node | Scene tree reference | Reading `cell_states` dictionary to know which cells to draw and in what state |
| `Terrain` TileMapLayer | Scene tree reference | `get_cell_atlas_coords()` to determine terrain type for color mapping; `local_to_map()` to convert port/ship positions to tile cells |
| `ExplorationManager` (autoload) | Autoload reference | Reading `discovered_ports` dictionary to know which ports to draw |
| Ship (CharacterBody2D, "ship" group) | Scene tree reference | `global_position` for ship triangle placement |
| Ports container (Node2D) | Scene tree reference | Port children with `port_id` and `global_position` for port dot placement |

### Downstream (depends on this system)

None. The minimap is a leaf node in the dependency graph — it only reads data and draws.

### Implicit Coupling

| Source | Data | Synchronization Risk |
|--------|------|---------------------|
| `world_generator.gd` | Atlas coord to terrain type mapping | If world generator changes its tile atlas layout, `_atlas_to_color` must be updated. |
| `FogOfWar.MAP_SIZE` | Map dimensions | Minimap hardcodes `MAP_SIZE = 256`. Must match FogOfWar's constant. |

## 12. Known Limitations and Future Work

| Limitation | Impact | Potential Fix |
|------------|--------|---------------|
| No ship heading indicator | The triangle always points up regardless of ship direction. Player cannot tell which way they're facing from the minimap alone. | Read ship rotation and rotate the triangle vertices accordingly. |
| No zoom or pan | The minimap always shows the full 256x256 world. For large maps, local detail is minimal. | Add a zoom toggle (e.g., right-click minimap to toggle between full-world and local-area views). |
| No route/path display | Discovered routes between ports are not shown. | Draw lines between connected discovered ports using route data. |
| Sub-pixel rendering artifacts | At 0.78 px/tile, Godot's rectangle rendering may produce Moire patterns or uneven coverage. | Use a pre-rendered Image/ImageTexture instead of draw_rect for each cell. Update the image on fog state changes rather than every draw call. |
| No click interaction | The minimap has `mouse_filter = IGNORE`. Clicking on it does nothing. | Add click-to-ping or click-to-set-waypoint functionality. |
| No port names on minimap | Only 3x3 dots are shown. The player must open the full world map (M key) to see port names. | Add tiny labels or tooltip on hover (would require enabling mouse filter). |
| Atlas-to-color mapping is hardcoded | Adding new terrain types requires editing the minimap script. | Load terrain colour definitions from a shared resource file. |
| CanvasLayer not explicitly set in script | The minimap is expected to be placed in a CanvasLayer at layer 10 by its parent scene, but does not enforce this in code. | Add a CanvasLayer wrapper in `_ready()` or document the requirement clearly. |

# 32 — World Map (Sea Chart)

## 1. Purpose and Design Intent

The world map provides a full-screen "Sea Chart" overlay that the player can open at any time by pressing `M`. It shows a scaled-up view of the entire explored world, with labelled ports, ship position, and a parchment-style presentation. This complements the minimap (spec 31) by offering detail and context that the 200px minimap cannot provide — primarily port names and finer terrain detail.

The design evokes the look of a period-appropriate nautical chart. The background is dark parchment, unexplored areas are shown as flat dark fill, explored terrain is drawn in muted colours, and the title "SEA CHART" is displayed in golden text. This reinforces the game's Age of Sail setting and the exploration-as-reward design pillar: the chart fills in as the player explores, making progress visually tangible.

Like the minimap, the world map uses Godot's `_draw()` method with direct shape drawing calls. It reads from the same `cell_states` dictionary on FogOfWar and the `discovered_ports` dictionary on ExplorationManager. The world map only redraws when toggled visible, not every frame — it is a static snapshot of the current exploration state.

## 2. Source Files

| File | Role |
|------|------|
| `scenes/ui/world_map.gd` | Full-screen Control script with toggle handling, scale calculation, and all drawing logic |
| `systems/exploration/fog_of_war.gd` | Provides `cell_states` dictionary for terrain rendering |
| `systems/exploration/exploration_manager.gd` | Provides `discovered_ports` dictionary for port markers |

## 3. State Variables

| Name | Type | Range | Default |
|------|------|-------|---------|
| `_ship` | `CharacterBody2D` | Player ship reference or `null` | `null` |
| `_terrain` | `TileMapLayer` | `World/Terrain` reference or `null` | `null` |
| `_fog` | `TileMapLayer` | `World/FogOfWar` reference or `null` | `null` |
| `_exploration_mgr` | `Node` | `ExplorationManager` autoload reference or `null` | `null` |
| `_scale` | `float` | Computed each draw; value depends on viewport size. E.g., at 1920x1080: `min(1840/256, 1004/256) = min(7.19, 3.92) = 3.92` | `1.0` |
| `_map_origin` | `Vector2` | Top-left corner of the drawn map area, centered in the viewport | `Vector2.ZERO` |
| `_map_draw_size` | `Vector2` | Total pixel size of the drawn map area | `Vector2.ZERO` |
| `_atlas_to_color` | `Dictionary[Vector2i, Color]` | 4 entries mapping terrain atlas coords to colours | Initialized inline |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|------|-------|------|-----------|
| `MAP_SIZE` | `256` | tiles | Full world grid width/height. Must match FogOfWar and Minimap. |
| `HALF_MAP` | `128` | tiles | `MAP_SIZE / 2`. Converts tile coords to positive pixel space. |
| `TILE_SIZE` | `64` | pixels | World tile size. Used only for reference — the world map uses `_scale` instead. |
| `MAP_PADDING` | `40.0` | pixels | Margin around the map drawing area on all sides. Prevents the chart from touching viewport edges. |
| `TITLE_HEIGHT` | `36.0` | pixels | Vertical space reserved for the "SEA CHART" title between the top padding and the map area. |
| `COLOR_DEEP_OCEAN` | `Color(0.06, 0.10, 0.28)` | RGBA | Deep water. Same as minimap for consistency. |
| `COLOR_SHALLOW_WATER` | `Color(0.12, 0.25, 0.50)` | RGBA | Shallow water. |
| `COLOR_COASTLINE` | `Color(0.76, 0.70, 0.50)` | RGBA | Sandy coast. |
| `COLOR_LAND` | `Color(0.20, 0.42, 0.15)` | RGBA | Green land. |
| `COLOR_UNEXPLORED` | `Color(0.08, 0.06, 0.04)` | RGBA | Dark brown parchment for unexplored areas. Differs from minimap's near-black to match the warmer parchment aesthetic. |
| `COLOR_SHIP` | `Color(1.0, 0.3, 0.2)` | RGBA | Bright red-orange ship marker. |
| `COLOR_PORT` | `Color(1.0, 0.9, 0.2)` | RGBA | Yellow port dot. |
| `COLOR_PORT_TEXT` | `Color(1.0, 0.95, 0.7)` | RGBA | Pale cream port label text. Lighter than the port dot for readability. |
| `COLOR_BG` | `Color(0.06, 0.05, 0.04, 0.95)` | RGBA | Near-black with 95% opacity. Full-screen overlay that nearly blocks the game view. |
| `COLOR_BORDER` | `Color(0.35, 0.30, 0.22)` | RGBA | Warm brown map border, matching minimap. |
| `COLOR_TITLE` | `Color(0.85, 0.78, 0.6)` | RGBA | Warm gold title text. |
| Title font size | `20` | points | "SEA CHART" title size. |
| Port label font size | `12` | points | Port name labels. Small enough to not overlap at typical port density. |
| Instructions font size | `14` | points | Bottom-of-screen close instructions. |
| Port dot size | `5.0 x 5.0` | pixels | Larger than minimap dots (3x3) since the world map has more space. |
| Ship triangle size | `5 x 9` | pixels | Vertices at `(0, -5), (-4, 4), (4, 4)`. Larger than minimap triangle. |
| Border width | `2.0` | pixels | Drawn around the map area. |

## 5. Formulas and Algorithms

### 5.1 Map Scale and Origin Calculation

The map is scaled to fit the available viewport space while maintaining a 1:1 aspect ratio:

```
vp_size = get_viewport_rect().size

available_w = vp_size.x - MAP_PADDING * 2        # e.g., 1920 - 80 = 1840
available_h = vp_size.y - MAP_PADDING * 2 - TITLE_HEIGHT  # e.g., 1080 - 80 - 36 = 964

_scale = min(available_w / MAP_SIZE, available_h / MAP_SIZE)
       = min(1840 / 256, 964 / 256)
       = min(7.1875, 3.765625)
       = 3.765625

_map_draw_size = Vector2(256 * 3.765625, 256 * 3.765625)
               = Vector2(964.0, 964.0)

_map_origin = Vector2(
    (1920 - 964) / 2,              # Center horizontally
    MAP_PADDING + TITLE_HEIGHT      # Top-aligned below title
)
= Vector2(478.0, 76.0)
```

**At 1280x720 resolution:**
```
available_w = 1280 - 80 = 1200
available_h = 720 - 80 - 36 = 604
_scale = min(4.6875, 2.359375) = 2.359375
_map_draw_size = Vector2(604, 604)
_map_origin = Vector2(338, 76)
```

### 5.2 Terrain Drawing

Identical structure to minimap, but using the computed `_scale` instead of fixed `PIXELS_PER_TILE`:

```
for each cell in fog.cell_states:
    state = cell_states[cell]
    if state == UNEXPLORED:
        continue

    atlas = terrain.get_cell_atlas_coords(cell)
    color = _atlas_to_color.get(atlas, COLOR_UNEXPLORED)

    if state == EXPLORED:
        color = color.darkened(0.2)     # Note: 0.2 here vs minimap's 0.3

    px = (cell.x + HALF_MAP) * _scale
    py = (cell.y + HALF_MAP) * _scale
    sz = max(_scale, 1.0)

    draw_rect(Rect2(_map_origin + Vector2(px, py), Vector2(sz, sz)), color)
```

**Worked example at 1080p:** Cell `(10, -20)`:
- `px = (10 + 128) * 3.766 = 138 * 3.766 = 519.7`
- `py = (-20 + 128) * 3.766 = 108 * 3.766 = 406.7`
- `sz = max(3.766, 1.0) = 3.766`
- Rectangle drawn at `(478 + 519.7, 76 + 406.7) = (997.7, 482.7)` with size `(3.766, 3.766)`.

Compared to the minimap, each tile is now ~3.8 pixels instead of ~0.78 pixels, giving significantly more terrain detail.

### 5.3 Port Label Drawing

```
for each discovered port:
    port_cell = terrain.local_to_map(port.global_position)
    px = (port_cell.x + HALF_MAP) * _scale
    py = (port_cell.y + HALF_MAP) * _scale
    port_pos = _map_origin + Vector2(px, py)

    # Yellow dot (5x5)
    draw_rect(Rect2(port_pos - Vector2(2.5, 2.5), Vector2(5, 5)), COLOR_PORT)

    # Name label offset to the right
    port_name = port.port_name or port.port_id
    draw_string(ThemeDB.fallback_font, port_pos + Vector2(6, 4), port_name,
                HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COLOR_PORT_TEXT)
```

The label is offset `(6, 4)` pixels from the port dot center — 6px right to clear the dot, 4px down for vertical alignment with the font baseline.

### 5.4 Ship Triangle Drawing

```
ship_cell = terrain.local_to_map(ship.global_position)
sx = (ship_cell.x + HALF_MAP) * _scale
sy = (ship_cell.y + HALF_MAP) * _scale
center = _map_origin + Vector2(sx, sy)

triangle = [
    center + Vector2(0, -5),     # Top (apex)
    center + Vector2(-4, 4),     # Bottom-left
    center + Vector2(4, 4),      # Bottom-right
]
draw_colored_polygon(triangle, COLOR_SHIP)
```

### 5.5 Title and Instructions Drawing

```
# Title: "SEA CHART" centered near top
title_pos = Vector2(vp_size.x / 2.0 - 60.0, MAP_PADDING - 4.0)
draw_string(ThemeDB.fallback_font, title_pos, "SEA CHART", CENTER, -1, 20, COLOR_TITLE)

# Instructions: "Press M or ESC to close" centered near bottom
instr_pos = Vector2(vp_size.x / 2.0 - 80.0, vp_size.y - 16.0)
draw_string(ThemeDB.fallback_font, instr_pos, "Press M or ESC to close", CENTER, -1, 14, Color(0.5, 0.5, 0.5))
```

The title x-position has a manual -60px offset to approximate centering (since `draw_string` with `HORIZONTAL_ALIGNMENT_CENTER` and width=-1 does not auto-center). Similarly, instructions have a -80px offset.

## 6. Signal Contract

### Emits

None. The world map is a pure display component.

### Subscribes

None via signals. The world map reads state by polling references when toggled visible.

### Input Handling

| Input | Handler | Action |
|-------|---------|--------|
| `KEY_M` (press, no echo) | `_unhandled_input` | Toggle map visibility. If becoming visible, resolve references and queue redraw. |
| `KEY_ESCAPE` (press, no echo, when visible) | `_unhandled_input` | Close map (set `visible = false`). |

Both inputs call `get_viewport().set_input_as_handled()` to prevent propagation to other systems.

### Data Read (on toggle)

| Source | Property | Access Pattern |
|--------|----------|----------------|
| `FogOfWar` | `cell_states` (Dictionary) | `_fog.get("cell_states")` |
| `ExplorationManager` | `discovered_ports` (Dictionary) | `_exploration_mgr.get("discovered_ports")` |
| `Terrain` (TileMapLayer) | `get_cell_atlas_coords(cell)` | Per revealed cell |
| Ship (CharacterBody2D) | `global_position` | For ship marker |
| Ports (Node2D children) | `port_id`, `port_name`, `global_position` | For port labels |

## 7. State Machines and Transitions

### Visibility State Machine

```
    ┌─────────────┐                  ┌─────────────┐
    │   HIDDEN    │ ── M key ──────► │   VISIBLE   │
    │ visible=false│ ◄── M key ───── │ visible=true │
    │             │ ◄── ESC ──────── │             │
    └─────────────┘                  └─────────────┘
```

When transitioning to VISIBLE:
1. `_resolve_refs()` — cache node references.
2. `queue_redraw()` — schedule the `_draw()` call.

When transitioning to HIDDEN:
1. `visible = false` — Godot stops rendering the Control.
2. No cleanup needed — cached references persist.

### Initialization

```
    _ready()
       │
       ├── visible = false
       ├── mouse_filter = MOUSE_FILTER_STOP     # Block clicks through map
       └── set_anchors_and_offsets_preset(FULL_RECT)  # Fill viewport
```

The world map does NOT process every frame. It has no `_process()` method. Drawing only happens when `queue_redraw()` is called during toggle.

## 8. Edge Cases and Boundary Behavior

| Edge Case | Behavior |
|-----------|----------|
| Map opened before FogOfWar or Terrain exist | `_resolve_refs()` leaves null references. `_draw()` renders the background, title, and instructions but skips terrain/port/ship drawing. |
| Viewport resized while map is open | The map does not automatically redraw. The scale and origin values from the previous draw are stale. Closing and reopening the map recalculates them. |
| No ports discovered | Port iteration finds no matching IDs in `discovered_ports`. Only terrain and ship are drawn. |
| Ship not in scene | Ship triangle is not drawn. All other elements render normally. |
| Port labels overlap | At high port density, labels can overlap since they're always drawn at a fixed `(+6, +4)` offset. No collision avoidance is implemented. |
| Title centering approximation | The title position uses a manual `-60` pixel offset rather than true text width calculation. On very wide viewports or with different fonts, the title may appear slightly off-center. |
| Very small viewport (e.g., 640x480) | `available_h = 480 - 80 - 36 = 364`, `_scale = 364/256 = 1.42`. Map is small but functional. Port labels may be crowded. |
| `_draw()` called when not visible | Early return on `if not visible`. No unnecessary drawing. |
| Map toggled rapidly (M key spam) | Each toggle resolves refs and queues redraw. No debouncing, but since `_draw()` is synchronous and runs at most once per frame, this is harmless. |
| ESC pressed when map is not visible | The ESC handler checks `visible` before acting, so nothing happens. |
| Input echo (key held down) | The handler checks `not event.echo` to ignore key repeat events. Only the initial press is registered. |

## 9. Data Format

### Scale Calculation Summary

| Viewport | available_w | available_h | _scale | _map_draw_size | _map_origin |
|----------|-------------|-------------|--------|---------------|-------------|
| 1920x1080 | 1840 | 964 | 3.77 | 964x964 | (478, 76) |
| 1280x720 | 1200 | 604 | 2.36 | 604x604 | (338, 76) |
| 2560x1440 | 2480 | 1324 | 5.17 | 1324x1324 | (618, 76) |
| 640x480 | 560 | 364 | 1.42 | 364x364 | (138, 76) |

### Drawing Layer Order (back to front)

```
1. Full-screen background (COLOR_BG, 0.95 alpha)
2. "SEA CHART" title text
3. Map border (2px stroke)
4. Unexplored fill (COLOR_UNEXPLORED rectangle covering map area)
5. Revealed terrain cells (coloured rectangles)
6. Port dots (5x5 yellow squares)
7. Port name labels (12pt cream text)
8. Ship triangle (red-orange polygon)
9. Close instructions text
```

### Atlas-to-Color Mapping

```
_atlas_to_color = {
    Vector2i(0, 0): COLOR_DEEP_OCEAN,     # (0.06, 0.10, 0.28)
    Vector2i(1, 0): COLOR_SHALLOW_WATER,   # (0.12, 0.25, 0.50)
    Vector2i(2, 0): COLOR_COASTLINE,       # (0.76, 0.70, 0.50)
    Vector2i(3, 0): COLOR_LAND,            # (0.20, 0.42, 0.15)
}
```

## 10. Configuration and Tuning Guide

### MAP_PADDING (currently 40)

- **Increase to 60-80:** More breathing room around the chart. Good for ultrawide monitors where the map would otherwise stretch.
- **Decrease to 20:** Map fills more of the screen. Better for small displays.
- **Set to 0:** Map extends to viewport edges. Looks less polished but maximizes visible area.

### TITLE_HEIGHT (currently 36)

- Controls vertical space between the top padding and the map area. Increase if using a larger title font. Decrease if the title is removed.

### Explored Darkening (currently 0.2)

- The world map darkens explored cells by 0.2 (multiplies RGB by 0.8), less than the minimap's 0.3. This is intentional — the world map is the primary reference tool, so explored areas should be more legible.
- Set to 0 to show explored cells at full brightness. Set to 0.4+ for a more dramatic visible/explored distinction.

### Port Label Font Size (currently 12)

- Appropriate for 8-15 ports. With 30+ ports, labels will overlap. Consider:
  - Reducing to 10pt.
  - Adding label collision avoidance.
  - Only showing labels for nearby ports.

### Ship Triangle Size

- Current vertices define an 8x9 pixel triangle. Scale up for larger viewports or down for smaller ones. Consider making this proportional to `_scale`.

### Color Palette

- The world map uses a warmer, more parchment-toned palette than the minimap. `COLOR_UNEXPLORED` is dark brown (`0.08, 0.06, 0.04`) rather than the minimap's near-black. This is deliberate to match the sea chart aesthetic.
- `COLOR_BG` at 95% opacity means 5% of the game world shows through. Set to 1.0 for full opacity if the bleed-through is distracting.

### Input Bindings

- Currently hardcoded to `KEY_M` (open/close) and `KEY_ESCAPE` (close only). To make these configurable, replace the keycode checks with Godot's InputMap actions.

## 11. Dependencies

### Upstream (this system depends on)

| Dependency | Type | Used For |
|------------|------|----------|
| `FogOfWar` node | Scene tree reference | `cell_states` dictionary for drawing revealed terrain |
| `Terrain` TileMapLayer | Scene tree reference | `get_cell_atlas_coords()` for terrain type; `local_to_map()` for coordinate conversion |
| `ExplorationManager` (autoload) | Autoload reference | `discovered_ports` dictionary for port filtering |
| Ship (CharacterBody2D, "ship" group) | Scene tree reference | `global_position` for ship marker |
| Ports container (Node2D) | Scene tree reference | Port children with `port_id`, `port_name`, `global_position` |
| `ThemeDB.fallback_font` | Godot singleton | Font for all text rendering (title, port labels, instructions) |

### Downstream (depends on this system)

None. The world map is a pure display component with no outputs.

## 12. Known Limitations and Future Work

| Limitation | Impact | Potential Fix |
|------------|--------|---------------|
| No redraw on viewport resize | If the window is resized while the map is open, the scale and layout become stale until the map is closed and reopened. | Connect to `get_viewport().size_changed` signal and call `queue_redraw()`. |
| Port labels can overlap | Ports near each other produce overlapping text. No label placement algorithm. | Implement a simple collision avoidance: check label bounding boxes and offset overlapping labels vertically. |
| Title centering is approximate | Manual `-60` pixel offset does not account for actual text width. | Use `ThemeDB.fallback_font.get_string_size()` to compute true width and center accordingly. |
| Instructions centering is approximate | Same issue with the `-80` offset for close instructions. | Same fix — compute string width. |
| No route display | Known routes between ports are not drawn. | Draw lines between connected ports using route data, with dashed lines for undiscovered routes the player has heard rumors about. |
| No pan or zoom | The full 256x256 map is always shown. Large maps have small tiles. | Add mouse wheel zoom and click-drag pan. Would require tracking a viewport transform. |
| Static snapshot | The map shows the state at toggle time. If the player could somehow explore while the map is open (autopilot), it wouldn't update. | Add a `_process` that calls `queue_redraw()` if the map is visible and exploration state has changed. |
| No fog-of-war border visualization | Explored areas have a hard edge against unexplored areas. Real nautical charts would have faded edges. | Draw a 1-tile-wide border ring around explored areas in a transitional color. |
| Mouse filter blocks all clicks | `MOUSE_FILTER_STOP` prevents clicking through to the game, but also prevents any future map interaction (clicking ports for info, setting waypoints). | Add click detection on port dots to show port details. |
| No legend or compass rose | The chart lacks navigational elements common in sea charts. | Add a decorative compass rose and a legend showing terrain type colors. |

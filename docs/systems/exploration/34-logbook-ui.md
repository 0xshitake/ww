# 34 — Logbook UI (LogbookPanel)

## 1. Purpose and Design Intent

The LogbookPanel is the visual presentation of the captain's journal. It renders logbook entries in a scrollable, filterable panel styled to evoke parchment and aged paper. The panel overlays the game screen when the player presses `L` and dismisses with `L` or `ESC`.

The UI is built entirely in code — no `.tscn` scene file. This is consistent with the other exploration UI components (minimap, world map) which also construct their visuals programmatically. The panel uses Godot's Control node hierarchy: a styled PanelContainer holds a VBoxContainer with title, filter buttons, scrollable entry list, and close hint.

Design goals:
- **Parchment aesthetic:** Dark warm browns and creamy golds match the Age of Sail theme.
- **Quick scanning:** Timestamps are small and muted, entry text is larger and brighter.
- **Filtering:** Five buttons (All, Discovery, Trade, Quest, Weather) let the player focus on specific event types.
- **Non-intrusive:** The panel is centered and doesn't fill the entire screen, leaving peripheral game world visible.

## 2. Source Files

| File | Role |
|------|------|
| `scenes/ui/logbook_panel.gd` | The full LogbookPanel Control: UI construction, filtering, entry rendering, toggle handling |
| `systems/exploration/logbook.gd` | Data source: provides entries and emits `entry_added` signal |
| `systems/exploration/exploration_manager.gd` | Holds the Logbook instance that LogbookPanel reads |

## 3. State Variables

| Name | Type | Range | Default |
|------|------|-------|---------|
| `_exploration_mgr` | `Node` | Reference to ExplorationManager autoload, or `null` | `null` |
| `_logbook` | `RefCounted` (Logbook) | Reference to the Logbook data instance, or `null` | `null` |
| `_panel` | `PanelContainer` | The styled main panel container | Created in `_build_ui()` |
| `_entries_container` | `VBoxContainer` | Container for entry widgets inside the scroll area | Created in `_build_ui()` |
| `_scroll` | `ScrollContainer` | Scrollable wrapper for entries | Created in `_build_ui()` |
| `_filter_buttons` | `Dictionary[String, Button]` | Maps filter type key to Button node. Keys: `""`, `"discovery"`, `"trade"`, `"quest"`, `"weather"` | `{}`, populated in `_build_ui()` |
| `_current_filter` | `String` | Active filter type. Empty string means "all entries". | `""` (all) |
| `_last_entry_count` | `int` | Number of entries at last rebuild. Used to detect changes. | `0` |
| `_connect_attempts` | `int` | Number of deferred connection retries so far. | `0` |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|------|-------|------|-----------|
| `PANEL_WIDTH` | `500.0` | pixels | Wide enough for comfortable reading of 1-2 sentence entries with autowrap. Not so wide that it dominates the screen. |
| `PANEL_HEIGHT` | `600.0` | pixels | Tall enough for ~8-10 visible entries before scrolling. |
| `ENTRY_FONT_SIZE` | `14` | points | Body text size. Readable without squinting, compact enough for many entries. |
| `TIMESTAMP_FONT_SIZE` | `11` | points | Small timestamp above each entry. Visually subordinate to entry text. |
| `TITLE_FONT_SIZE` | `20` | points | "Captain's Logbook" header. |
| `COLOR_BG` | `Color(0.08, 0.07, 0.06, 0.95)` | RGBA | Very dark brown, near-opaque. Parchment-style backdrop. |
| `COLOR_BORDER` | `Color(0.35, 0.30, 0.22)` | RGBA | Warm brown border matching minimap/world map frame. |
| `COLOR_TITLE` | `Color(0.85, 0.78, 0.6)` | RGBA | Warm gold title text. |
| `COLOR_ENTRY_TEXT` | `Color(0.82, 0.78, 0.68)` | RGBA | Pale cream-beige for entry body text. Evokes aged ink on parchment. |
| `COLOR_TIMESTAMP` | `Color(0.5, 0.47, 0.4)` | RGBA | Muted brown-grey for timestamps. Visually recedes. |
| `COLOR_FILTER_ACTIVE` | `Color(0.85, 0.78, 0.6)` | RGBA | Same gold as title. Indicates the currently selected filter. |
| `COLOR_FILTER_INACTIVE` | `Color(0.45, 0.42, 0.38)` | RGBA | Dimmed brown-grey for unselected filter buttons. |
| `COLOR_SEPARATOR` | `Color(0.25, 0.22, 0.18, 0.6)` | RGBA | Semi-transparent dark line between entries. |
| `COLOR_BUTTON_BG` | `Color(0.15, 0.13, 0.11)` | RGBA | Button background (defined but applied via Godot's default button theming). |
| `COLOR_BUTTON_HOVER` | `Color(0.22, 0.20, 0.17)` | RGBA | Button hover state (defined but applied via Godot's default button theming). |
| Filter button min size | `70 x 28` | pixels | Minimum size for each filter button. Ensures consistent click targets. |
| Filter button font size | `12` | points | Compact text for the filter row. |
| VBox separation (main) | `8` | pixels | Vertical spacing between title, filter row, scroll area, and hint. |
| VBox separation (entries) | `4` | pixels | Tighter spacing between individual entry widgets. |
| Entry VBox separation | `2` | pixels | Spacing between timestamp, text, and separator within a single entry. |
| Panel corner radius | `4` | pixels | Subtle rounded corners on the panel. |
| Panel border width | `2` | pixels | All sides. |
| Panel content margin | `16` | pixels | All sides. Inner padding. |
| Close hint font size | `11` | points | "Press L or ESC to close" — small and unobtrusive. |
| Close hint color | `Color(0.4, 0.4, 0.4)` | RGBA | Neutral grey, even more muted than timestamps. |
| Max connect attempts | `120` | count | Deferred retries for finding ExplorationManager. At one attempt per deferred call, this is roughly 120 frames (~2 seconds at 60 FPS). |
| Separator constant override | `4` | pixels | HSeparator between entries uses this as its `separation` constant override. |

## 5. Formulas and Algorithms

### 5.1 Deferred Logbook Connection (`_connect_logbook`)

The LogbookPanel may be ready before ExplorationManager (autoload ordering). A retry mechanism ensures the connection is established:

```
func _connect_logbook():
    _exploration_mgr = get_node_or_null("/root/ExplorationManager")

    if _exploration_mgr:
        _logbook = _exploration_mgr.get("logbook")
        if _logbook and _logbook.has_signal("entry_added"):
            _logbook.entry_added.connect(_on_entry_added)
            # Connected successfully — done.
    else:
        _connect_attempts += 1
        if _connect_attempts < 120:
            call_deferred("_connect_logbook")     # Retry next frame
        else:
            push_warning("LogbookPanel: ExplorationManager not found after 120 attempts")
```

**Timing analysis:** Each `call_deferred` runs once per frame. At 60 FPS, 120 attempts spans 2 seconds. If ExplorationManager is an autoload (loaded before scene tree), the connection typically succeeds on the first or second attempt. The 120-attempt limit is a safety net against infinite loops if ExplorationManager is missing from the project.

### 5.2 Timestamp Formatting

Each entry's timestamp (seconds since engine start) is formatted as elapsed game time:

```
ts = entry.get("timestamp", 0.0)    # e.g., 150.5
total_min = int(ts) / 60             # e.g., int(150.5) / 60 = 150 / 60 = 2
secs = int(ts) % 60                  # e.g., 150 % 60 = 30
ts_text = "%d min %02d sec" % [total_min, secs]   # "2 min 30 sec"
```

**Worked examples:**

| Engine Time (sec) | `int(ts)` | `total_min` | `secs` | Formatted |
|-------------------|-----------|-------------|--------|-----------|
| 0.0 | 0 | 0 | 0 | `"0 min 00 sec"` |
| 45.7 | 45 | 0 | 45 | `"0 min 45 sec"` |
| 150.5 | 150 | 2 | 30 | `"2 min 30 sec"` |
| 3661.0 | 3661 | 61 | 1 | `"61 min 01 sec"` |
| 7200.0 | 7200 | 120 | 0 | `"120 min 00 sec"` |

Note: The format does not roll over to hours. A 2-hour session would show "120 min 00 sec". This is intentional — it avoids the complexity of hour/minute/second formatting and keeps the display compact.

### 5.3 Entry Widget Construction (`_add_entry_widget`)

Each entry is rendered as a VBoxContainer with three children:

```
VBoxContainer (separation=2)
  ├── Label (timestamp)
  │     text: "2 min 30 sec"
  │     font_size: 11
  │     color: COLOR_TIMESTAMP
  │
  ├── Label (entry text)
  │     text: "Land ahead! The port of Havana emerged from the mist."
  │     font_size: 14
  │     color: COLOR_ENTRY_TEXT
  │     autowrap: AUTOWRAP_WORD_SMART
  │
  └── HSeparator
        separation: 4
        color: COLOR_SEPARATOR
```

### 5.4 Entry Rebuild Algorithm (`_rebuild_entries`)

Called when the panel is toggled visible, a filter changes, or a new entry arrives while visible:

```
1. If _logbook is null, try to re-acquire from _exploration_mgr.
2. If still null, return (nothing to display).
3. Free all children of _entries_container (queue_free).
4. Call _logbook.get_entries(_current_filter).
5. If entries is empty:
   - Add a placeholder label: "No entries yet. Explore the seas, Captain."
   - Return.
6. For each entry in the array (already newest-first):
   - Call _add_entry_widget(entry).
```

**Performance note:** Every rebuild destroys all existing entry widgets and recreates them from scratch. This is simple and correct but has O(n) widget creation cost. With 100 entries, this creates ~300 nodes (3 per entry). Godot handles this efficiently for typical logbook sizes.

### 5.5 Filter Button Styling

```
for each button in _filter_buttons:
    if button's type_key == _current_filter:
        button.font_color = COLOR_FILTER_ACTIVE (gold)
    else:
        button.font_color = COLOR_FILTER_INACTIVE (muted grey)
```

The styling uses `add_theme_color_override("font_color", ...)` which takes priority over the button's default theme.

## 6. Signal Contract

### Subscribes

| Signal | Source | Handler | Purpose |
|--------|--------|---------|---------|
| `entry_added(entry)` | `Logbook` instance (not GameEvents) | `_on_entry_added` | Triggers entry rebuild if panel is currently visible |
| Filter button `pressed` | Each Button node | `_on_filter_pressed(type_key)` | Changes active filter and rebuilds entries |

### Emits

None. LogbookPanel is a pure display component.

### Input Handling

| Input | Handler | Action |
|-------|---------|--------|
| `KEY_L` (press, no echo) | `_unhandled_input` | Toggle panel visibility. If becoming visible, rebuild entries. |
| `KEY_ESCAPE` (press, no echo, when visible) | `_unhandled_input` | Close panel (set `visible = false`). |

Both inputs call `get_viewport().set_input_as_handled()` to prevent propagation.

## 7. State Machines and Transitions

### Panel Visibility

```
    ┌─────────────┐                  ┌─────────────┐
    │   HIDDEN    │ ── L key ──────► │   VISIBLE   │
    │ visible=false│ ◄── L key ───── │ visible=true │
    │             │ ◄── ESC ──────── │             │
    └─────────────┘                  └─────────────┘
```

When transitioning to VISIBLE:
1. `_rebuild_entries()` — refresh entry widgets from Logbook data.

When VISIBLE and new entry arrives:
1. `_on_entry_added()` checks `if visible` and calls `_rebuild_entries()`.

When HIDDEN and new entry arrives:
1. `_on_entry_added()` checks `if visible` — false, so no rebuild. Entries will be rebuilt on next toggle.

### Connection State Machine

```
    _ready()
       │
       └── call_deferred("_connect_logbook")
              │
              ▼
         _connect_logbook()
              │
              ├── ExplorationManager found?
              │   ├── Yes → logbook found?
              │   │           ├── Yes → Connect entry_added signal ──► CONNECTED
              │   │           └── No → (logbook not yet created; unlikely)
              │   │
              │   └── No → _connect_attempts < 120?
              │              ├── Yes → call_deferred("_connect_logbook") (retry)
              │              └── No → push_warning ──► FAILED
```

### Filter State

```
    _current_filter = "" (All)
           │
           │  Button pressed with type_key
           ▼
    _current_filter = type_key
    _update_filter_styles()     # Recolor all buttons
    _rebuild_entries()          # Refresh entry list with new filter
```

The filter state can cycle freely between any of the 5 values: `""`, `"discovery"`, `"trade"`, `"quest"`, `"weather"`.

## 8. Edge Cases and Boundary Behavior

| Edge Case | Behavior |
|-----------|----------|
| Panel opened before ExplorationManager exists | `_logbook` is null. `_rebuild_entries()` tries to re-acquire from `_exploration_mgr`. If still null, returns immediately. Panel shows empty (no crash). |
| Panel opened before any entries exist | `entries.is_empty()` is true. Placeholder text displayed: "No entries yet. Explore the seas, Captain." |
| ExplorationManager never loaded (missing autoload) | `_connect_logbook` retries 120 times, then prints a warning. Panel continues to function but always shows empty. |
| Filter selected with no matching entries | `get_entries(filter)` returns empty array. Placeholder label shown. |
| New entry added while panel is hidden | `_on_entry_added` checks `if visible` — false, so no rebuild. Entries accumulate and are shown on next toggle. |
| New entry added while panel is visible | `_on_entry_added` calls `_rebuild_entries()`, immediately recreating all entry widgets. The new entry appears at the top. |
| Rapid new entries (multiple per frame) | Each `entry_added` emission triggers a full `_rebuild_entries()`. If 3 entries are added in one frame, the panel rebuilds 3 times. The last rebuild shows the correct final state. |
| Very long entry text | The entry Label has `autowrap_mode = AUTOWRAP_WORD_SMART`. Text wraps within the panel width. Very long entries push subsequent entries down, potentially requiring scrolling. |
| Panel toggled while rebuild is in progress | `queue_free()` on existing children is deferred. Toggling rapidly may cause visual flicker as old widgets fade and new ones appear. |
| `_logbook.entry_added` signal connected multiple times | This can only happen if `_connect_logbook` successfully connects more than once. The code structure prevents this — once `_exploration_mgr` is found, the deferred retry loop stops. |
| Filter button pressed while no logbook | `_rebuild_entries()` tries to acquire logbook. If unavailable, returns. Filter state updates (button colors change) but no entries are shown. |
| Scroll position after rebuild | `_rebuild_entries()` destroys and recreates all children. The ScrollContainer's scroll position resets to top (offset 0). This is desirable since entries are newest-first. |

## 9. Data Format

### UI Node Hierarchy

```
LogbookPanel (Control, PRESET_FULL_RECT, mouse_filter=IGNORE)
  └── PanelContainer (_panel, centered, 500x600, styled with StyleBoxFlat)
        └── VBoxContainer (separation=8)
              ├── Label ("Captain's Logbook", font_size=20, COLOR_TITLE, centered)
              ├── HSeparator (COLOR_SEPARATOR)
              ├── HBoxContainer (filter row, separation=6, centered)
              │     ├── Button ("All", type_key="")
              │     ├── Button ("Discovery", type_key="discovery")
              │     ├── Button ("Trade", type_key="trade")
              │     ├── Button ("Quest", type_key="quest")
              │     └── Button ("Weather", type_key="weather")
              ├── ScrollContainer (_scroll, EXPAND_FILL vertical, h-scroll disabled)
              │     └── VBoxContainer (_entries_container, EXPAND_FILL horizontal, separation=4)
              │           ├── Entry Widget 0 (newest)
              │           │     ├── Label (timestamp, "2 min 30 sec")
              │           │     ├── Label (entry text, autowrap)
              │           │     └── HSeparator
              │           ├── Entry Widget 1
              │           │     ├── ...
              │           │     └── ...
              │           └── ... (more entries)
              └── Label ("Press L or ESC to close", font_size=11, grey, centered)
```

### PanelContainer StyleBoxFlat

```
StyleBoxFlat:
    bg_color: Color(0.08, 0.07, 0.06, 0.95)
    border_color: Color(0.35, 0.30, 0.22)
    border_width: 2 (all sides)
    corner_radius: 4 (all corners)
    content_margin: 16 (all sides)
```

### Filter Button Mapping

```
_filter_buttons = {
    "":          Button("All"),
    "discovery": Button("Discovery"),
    "trade":     Button("Trade"),
    "quest":     Button("Quest"),
    "weather":   Button("Weather"),
}
```

Note: The "region" entry type exists in Logbook but has no filter button in the UI. Region entries are visible under the "All" filter but cannot be isolated.

### Entry Widget Data Flow

```
Entry Dictionary from Logbook:
{
    "timestamp": 150.5,
    "text": "Land ahead! The port of Havana emerged from the mist.",
    "type": "discovery"
}

Rendered as:
┌────────────────────────────────────────────────┐
│ 2 min 30 sec                                   │  (timestamp, 11pt, muted)
│ Land ahead! The port of Havana emerged from    │  (text, 14pt, cream)
│ the mist.                                      │  (autowrap)
│────────────────────────────────────────────────│  (separator, muted)
└────────────────────────────────────────────────┘
```

## 10. Configuration and Tuning Guide

### Panel Size (PANEL_WIDTH=500, PANEL_HEIGHT=600)

- **Larger (600x700):** More entries visible without scrolling. Better for players who want to review history. May feel obtrusive on smaller displays.
- **Smaller (400x500):** More compact overlay. Fewer entries visible, more scrolling needed.
- **Fullscreen:** Change from `PRESET_CENTER` to `PRESET_FULL_RECT` on the PanelContainer. Would require different layout approach.

### Font Sizes

| Element | Current | Larger | Smaller |
|---------|---------|--------|---------|
| Title | 20 | 24 (more prominent) | 16 (more compact) |
| Entry text | 14 | 16 (easier to read) | 12 (more entries visible) |
| Timestamp | 11 | 13 (more visible) | 10 (minimal) |
| Hint | 11 | 13 | 10 |

### Color Palette

The parchment-style palette can be adjusted:
- **Warmer:** Increase red channel in background colors. `COLOR_BG → (0.10, 0.07, 0.05, 0.95)`.
- **Cooler:** Decrease red, increase blue. Shifts from parchment to slate.
- **Higher contrast:** Brighten `COLOR_ENTRY_TEXT` toward `(0.9, 0.87, 0.78)`.
- **Lower contrast:** Darken entry text toward `(0.6, 0.56, 0.48)` for a faded ink look.

### Filter Configuration

Currently hardcoded as 5 buttons. To add a "Region" filter:
1. Add `"region": "Region"` to the `filter_types` dictionary in `_build_ui()`.
2. The button will automatically be created and wired to the filter logic.
3. Consider increasing `PANEL_WIDTH` if 6 buttons don't fit at 70px each (420px total, fits within 500px with 80px to spare).

### Connection Retry Limit (120 attempts)

- **Increase to 300:** More tolerance for slow-loading projects. Adds ~3 more seconds of retry window.
- **Decrease to 30:** Fail faster if ExplorationManager is genuinely missing. ~0.5 seconds.
- **Set to 0:** No retry — connection must succeed on the first deferred call or never.

### Scroll Behavior

The ScrollContainer uses default Godot scroll settings:
- `horizontal_scroll_mode = SCROLL_MODE_DISABLED` — no horizontal scrolling, text wraps instead.
- Vertical scroll is enabled by default.
- Adding `_scroll.scroll_vertical = 0` after rebuild would explicitly reset scroll position (currently happens implicitly).

## 11. Dependencies

### Upstream (this system depends on)

| Dependency | Type | Used For |
|------------|------|----------|
| `ExplorationManager` (autoload at `/root/ExplorationManager`) | Autoload reference | Accessing `logbook` property |
| `Logbook` instance | RefCounted reference | `get_entries()` for entry data, `entry_added` signal for live updates |
| Godot Control nodes | Engine classes | PanelContainer, VBoxContainer, HBoxContainer, ScrollContainer, Label, Button, HSeparator |
| Godot StyleBoxFlat | Engine class | Panel background styling |
| Godot TextServer | Engine class | `AUTOWRAP_WORD_SMART` for entry text wrapping |

### Downstream (depends on this system)

None. LogbookPanel is a leaf UI component with no outputs.

### Implicit Coupling

| Source | Coupling | Risk |
|--------|----------|------|
| Logbook entry types | Filter buttons must match Logbook's `TYPE_*` constants | Adding a new type to Logbook without updating the filter list means entries of that type are only visible under "All" |
| Entry dictionary keys | Expects `timestamp`, `text`, `type` keys | If Logbook's entry format changes, the widget construction breaks |
| ExplorationManager autoload name | Hardcoded path `/root/ExplorationManager` | If the autoload is renamed, connection fails silently (after 120 retries) |

## 12. Known Limitations and Future Work

| Limitation | Impact | Potential Fix |
|------------|--------|---------------|
| Full rebuild on every change | Adding one entry destroys and recreates all entry widgets. O(n) node creation. | Append new entries to the top of the existing container instead of full rebuild. Track entry count to detect additions. |
| No "Region" filter button | Region entries exist in the Logbook but cannot be filtered in the UI. | Add a 6th filter button for "Region" in `_build_ui()`. |
| No search functionality | Players cannot search for specific entries (e.g., "Havana"). | Add a search bar that filters entries by text content using `String.containsn()`. |
| No entry grouping or date headers | Entries are a flat list with no visual grouping by session, day, or region. | Insert date/region headers between entry groups. |
| Scroll position resets on rebuild | Toggling the panel or receiving a new entry scrolls to the top. | Store `_scroll.scroll_vertical` before rebuild and restore after. |
| No animation or transition | Panel appears and disappears instantly. | Add a tween for fade-in/slide-in on show and fade-out on hide. |
| Button styling is limited | Only font color changes between active/inactive. No background color change. `COLOR_BUTTON_BG` and `COLOR_BUTTON_HOVER` are defined but not applied. | Create custom StyleBoxFlat overrides for button normal, hover, and pressed states. |
| No tooltip or detail view | Clicking an entry does nothing. No way to get more context. | Add click handler per entry that shows metadata (port location, trade details, quest status). |
| No keyboard navigation | Only mouse interaction for filter buttons and scrolling. | Add keyboard shortcuts for filter cycling (e.g., Tab) and scroll (arrow keys) when panel is visible. |
| Panel does not pause the game | The game continues running behind the panel. Entries may be added while reading. | Optionally pause the scene tree when the panel is open. Or use `get_tree().paused = true` with the panel set to `process_mode = ALWAYS`. |

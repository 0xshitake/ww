# 13 -- Weather Visuals

## 1. Purpose and Design Intent

The weather visual system provides full-screen color overlays that communicate the current weather state to the player. When a storm hits, the screen darkens with a blue-black tint. When fog rolls in, the screen washes out with a light grey haze. When weather clears, the overlay disappears entirely.

Design goals:

- **Immediate player feedback.** The overlay is the primary visual cue that a weather event is active. Combined with the wind HUD changes, the player instantly understands what is happening.
- **Minimal implementation.** A single `ColorRect` on a high `CanvasLayer` provides the overlay. No particle systems, no shader effects, no animated transitions. This is a functional placeholder that could be enhanced later.
- **Non-interactive.** The overlay uses `MOUSE_FILTER_IGNORE` so it never intercepts clicks or other input. The player can continue interacting with the game normally.
- **Layer ordering.** The overlay sits at CanvasLayer 90 -- above all game rendering but below the wind HUD (CanvasLayer 100). This ensures the HUD remains readable during weather events.

## 2. Source Files

| File | Role |
|------|------|
| `systems/wind/wind_manager.gd` | Creates the overlay in `_setup_weather_overlay()` (lines 159-174). Sets overlay color/visibility in `start_weather_event()` (lines 229-237) and `end_weather_event()` (lines 277-278). |
| `scenes/ui/wind_hud.gd` | The wind HUD at CanvasLayer 100, which sits above the weather overlay. References the overlay indirectly via weather event signals. |
| `systems/game_events.gd` | Declares `weather_event_started` and `weather_event_ended` signals that the HUD subscribes to for its own visual updates (text color changes). |

## 3. State Variables

| Name | Type | Range | Default | Source | Description |
|------|------|-------|---------|--------|-------------|
| `_canvas_layer` | `CanvasLayer` | N/A | Created in `_setup_weather_overlay` | `wind_manager.gd:47` | Container layer for the overlay. Layer index = 90. |
| `_weather_overlay` | `ColorRect` | N/A | Created in `_setup_weather_overlay` | `wind_manager.gd:46` | Full-screen rectangle whose color represents the current weather. |
| `_weather_overlay.color` | `Color` | RGBA, each channel `0.0`--`1.0` | `Color(0, 0, 0, 0)` (transparent) | `wind_manager.gd:172` | Current overlay tint. Set to event-specific color on start, transparent on end. |
| `_weather_overlay.visible` | `bool` | `true`/`false` | `false` | `wind_manager.gd:173` | Whether the overlay is drawn. Set to `true` on event start (storm/fog), `false` on end. |
| `_weather_overlay.mouse_filter` | `Control.MouseFilter` | Enum | `MOUSE_FILTER_IGNORE` | `wind_manager.gd:166` | Overlay ignores all mouse input. |
| `_weather_overlay.size` | `Vector2` | Viewport dimensions | `Vector2(1280, 720)` (from ProjectSettings) | `wind_manager.gd:168-171` | Covers the full viewport. |

### Wind HUD Weather-Related State

| Name | Type | Range | Default | Source | Description |
|------|------|-------|---------|--------|-------------|
| `_weather_label` | `Label` | N/A | Created in `_create_compass_ui` | `wind_hud.gd:10` | Displays the active weather event name. Empty when clear. |
| `_weather_label.text` | `String` | `""`, `"Storm"`, `"Calm"`, `"Fog"` | `""` | `wind_hud.gd:126` | Updated on `weather_event_started` / `weather_event_ended`. |

## 4. Constants and Magic Numbers

### Overlay Setup

| Constant | Value | Unit | Source | Rationale |
|----------|-------|------|--------|-----------|
| CanvasLayer index | `90` | layer | `wind_manager.gd:162` | Above game world rendering (default layers 0-10) and game UI elements, but below the wind HUD (layer 100). Allows the overlay to tint the game without obscuring critical navigation information. |
| Mouse filter | `MOUSE_FILTER_IGNORE` | enum | `wind_manager.gd:166` | Prevents the overlay from consuming click/hover events. Essential since the overlay covers the entire viewport. |
| Anchors preset | `PRESET_FULL_RECT` | enum | `wind_manager.gd:167` | Stretches the ColorRect to fill its parent. Combined with explicit `size` for reliability. |
| Viewport width | `1280` | pixels | `wind_manager.gd:169` | Read from `ProjectSettings.get_setting("display/window/size/viewport_width", 1280)`. Fallback default is 1280. |
| Viewport height | `720` | pixels | `wind_manager.gd:170` | Read from `ProjectSettings.get_setting("display/window/size/viewport_height", 720)`. Fallback default is 720. |
| Default color | `Color(0, 0, 0, 0)` | RGBA | `wind_manager.gd:172` | Fully transparent black. Invisible when no event active. |
| Default visible | `false` | bool | `wind_manager.gd:173` | Hidden at startup. Enabled only during storm/fog events. |

### Per-Event Overlay Colors

| Event Type | Color | RGBA Components | Visual Effect | Source |
|------------|-------|-----------------|---------------|--------|
| Storm | `Color(0.05, 0.05, 0.1, 0.4)` | R=0.05, G=0.05, B=0.1, A=0.4 | Dark blue-black tint at 40% opacity. Simulates darkened storm skies. | `wind_manager.gd:231` |
| Fog | `Color(0.7, 0.7, 0.7, 0.5)` | R=0.7, G=0.7, B=0.7, A=0.5 | Light grey wash at 50% opacity. Simulates reduced visibility. | `wind_manager.gd:236` |
| Calm | No overlay change | N/A | `visible` remains at its current state from `_setup_weather_overlay` (`false`) or a prior event. No visual overlay for calm -- the absence of wind is the only indicator. | `wind_manager.gd:233-234` |
| Clear (event end) | `Color(0, 0, 0, 0)` | R=0, G=0, B=0, A=0 | Fully transparent. `visible` set to `false`. | `wind_manager.gd:277-278` |

### Wind HUD Weather Label Colors

| Event Type | Label Color | Source | Visual Meaning |
|------------|-------------|--------|----------------|
| Storm | `Color(1.0, 0.3, 0.3)` | `wind_hud.gd:52` | Red text -- danger. |
| Calm | `Color(0.5, 0.7, 1.0)` | `wind_hud.gd:54` | Light blue text -- stillness. |
| Fog | `Color(0.7, 0.7, 0.7)` | `wind_hud.gd:56` | Grey text -- obscured. |

### Wind HUD Layout Constants

| Constant | Value | Unit | Source | Rationale |
|----------|-------|------|--------|-----------|
| HUD CanvasLayer index | `100` | layer | `wind_hud.gd:21` | Above weather overlay (90). HUD is always readable. |
| `COMPASS_SIZE` | `60.0` | pixels | `wind_hud.gd:16` | Radius of the compass rose circle. |
| `COMPASS_MARGIN` | `16.0` | pixels | `wind_hud.gd:17` | Margin from screen edge. |
| Weather label font size | `13` | points | `wind_hud.gd:127` | Slightly smaller than strength label (14). |
| Weather label default color | `Color(1.0, 0.3, 0.3)` | RGB | `wind_hud.gd:128` | Red default, overridden per event type. |
| Weather label Y position | `COMPASS_SIZE * 2 + 40` = `160` | pixels (from container top) | `wind_hud.gd:130` | Below the zone label, at the bottom of the compass UI stack. |

## 5. Formulas and Algorithms

### 5.1 Overlay Setup Sequence

In `_setup_weather_overlay()` (`wind_manager.gd:159-174`):

1. Create `CanvasLayer` with `layer = 90`.
2. Add as child of WindManager node.
3. Create `ColorRect`.
4. Set `mouse_filter = MOUSE_FILTER_IGNORE`.
5. Set `anchors_preset = PRESET_FULL_RECT`.
6. Set `size` from ProjectSettings viewport dimensions (with fallbacks 1280x720).
7. Set `color = Color(0, 0, 0, 0)` (transparent).
8. Set `visible = false`.
9. Add `ColorRect` as child of `CanvasLayer`.

### 5.2 Overlay Activation (Event Start)

In `start_weather_event()` (`wind_manager.gd:229-237`):

```
match event_type:
    "storm":
        _weather_overlay.color = Color(0.05, 0.05, 0.1, 0.4)
        _weather_overlay.visible = true
    "calm":
        # No overlay changes -- calm has no visual overlay
        _target_strength = randf_range(0.0, 2.0)
    "fog":
        _weather_overlay.color = Color(0.7, 0.7, 0.7, 0.5)
        _weather_overlay.visible = true
```

The color and visibility are set instantly in the same frame. There is no fade-in or animation.

### 5.3 Overlay Deactivation (Event End)

In `end_weather_event()` (`wind_manager.gd:277-278`):

```
_weather_overlay.visible = false
_weather_overlay.color = Color(0, 0, 0, 0)
```

The overlay is hidden and reset to transparent instantly. There is no fade-out.

### 5.4 HUD Weather Label Update

In `wind_hud.gd`:

**On event start** (`_on_weather_started`, line 47-56):
```
_weather_label.text = event_type.capitalize()   # "storm" -> "Storm"
match event_type:
    "storm": font_color = Color(1.0, 0.3, 0.3)  # red
    "calm":  font_color = Color(0.5, 0.7, 1.0)  # blue
    "fog":   font_color = Color(0.7, 0.7, 0.7)  # grey
```

**On event end** (`_on_weather_ended`, line 59-60):
```
_weather_label.text = ""
```

The label becomes empty, effectively hiding it.

### 5.5 Wind Arrow Smoothing

The compass arrow direction is smoothed independently from the WindManager's wind direction:

```
_display_direction = lerp_angle(_display_direction, _current_direction, 4.0 * delta)
_wind_arrow.rotation = _display_direction + PI / 2.0
```

The `4.0` smoothing speed is faster than WindManager's `DIRECTION_SMOOTH_SPEED` (0.15), so the arrow tracks the wind direction closely but with a slight visual lag for polish. The `PI/2.0` offset compensates for Polygon2D's default orientation (up is -Y, but rotation 0 points right/east).

Source: `wind_hud.gd:28-33`.

**Worked example:**
- `_current_direction = 2.356 rad` (SW wind from NE), `_display_direction = 2.0 rad` (lagging behind)
- `delta = 0.0167` (60 FPS)
- `lerp_angle(2.0, 2.356, 4.0 * 0.0167) = lerp_angle(2.0, 2.356, 0.0668)`
- `= 2.0 + (2.356 - 2.0) * 0.0668 = 2.0 + 0.0238 = 2.024 rad`
- `_wind_arrow.rotation = 2.024 + 1.5708 = 3.595 rad`

## 6. Signal Contract

### Signals Subscribed (Wind HUD)

| Signal | Handler | Source |
|--------|---------|--------|
| `GameEvents.wind_changed` | `_on_wind_changed(direction, strength)` | `wind_hud.gd:23` |
| `GameEvents.weather_event_started` | `_on_weather_started(event_type)` | `wind_hud.gd:24` |
| `GameEvents.weather_event_ended` | `_on_weather_ended(event_type)` | `wind_hud.gd:25` |

### Signals Subscribed (Weather Overlay -- via WindManager)

The overlay itself does not subscribe to signals. WindManager directly manipulates the overlay's `color` and `visible` properties in `start_weather_event()` and `end_weather_event()`. There is no indirection through signals for the overlay.

### Signals Emitted

Neither the weather overlay nor the wind HUD emit any signals. They are pure consumers of wind and weather state.

## 7. State Machines and Transitions

### Overlay Visibility State

```
    [HIDDEN]                     [VISIBLE]
    visible=false                visible=true
    color=transparent            color=event-specific
        |                            |
        |  start_weather_event       |
        |  (storm or fog)            |
        +--------------------------->|
        |                            |
        |  end_weather_event         |
        |<---------------------------+
```

There are only two states: hidden and visible. Transitions are instantaneous (no fade). A calm event does not trigger a transition to VISIBLE -- the overlay stays in whatever state it was in before (typically HIDDEN).

### HUD Weather Label State

```
    [EMPTY]                      [SHOWING]
    text=""                      text="Storm"/"Calm"/"Fog"
    (no color)                   color=event-specific
        |                            |
        |  weather_event_started     |
        +--------------------------->|
        |                            |
        |  weather_event_ended       |
        |<---------------------------+
```

## 8. Edge Cases and Boundary Behavior

| Scenario | Behavior | Source |
|----------|----------|--------|
| Viewport size not set in ProjectSettings | Fallback defaults of 1280x720 used. | `wind_manager.gd:169-170` |
| Window resized at runtime | The overlay size is set once at setup. If the window is resized, the overlay may not cover the full viewport. The `PRESET_FULL_RECT` anchors should handle resizing if the overlay is in the scene tree properly, but the explicit `size` set on line 168-171 may override the anchor behavior. Potential gap or overflow. | `wind_manager.gd:167-171` |
| Storm immediately followed by fog (no clear gap) | `start_weather_event("fog")` while storm is active: `end_weather_event()` hides overlay and resets to transparent, then the fog branch sets fog color and `visible = true`. The player sees a single-frame flash of no overlay between events. | `wind_manager.gd:219-220, 231-237` |
| Calm event followed by storm | Calm did not show overlay. Storm shows overlay. No visual conflict. | -- |
| Multiple `end_weather_event()` calls | First call hides and resets. Subsequent calls hit the guard clause and return. No double-hide issue. | `wind_manager.gd:272-273` |
| HUD receives `weather_event_ended` for a type it did not display | `_weather_label.text` is set to `""` regardless of type. The `_event_type` parameter is unused (prefixed with underscore). | `wind_hud.gd:59` |
| Overlay CanvasLayer at 90 vs HUD at 100 | Overlay tints everything below layer 90. HUD at layer 100 is unaffected by the overlay tint. The compass, labels, and arrow remain at their original colors. | `wind_manager.gd:162`, `wind_hud.gd:21` |

## 9. Data Format

Not applicable. The visual system has no data files. All colors, sizes, and layer indices are hardcoded.

The `WeatherEvent` resource class (`weather_event.gd`) includes `overlay_color: Color` and `has_overlay: bool` fields that could drive the visual system if WindManager were refactored to use it.

## 10. Configuration and Tuning Guide

### Changing overlay colors

Overlay colors are set in `start_weather_event()` (`wind_manager.gd:231, 236`). To change the storm tint from dark blue to dark red:
```
# Before:
_weather_overlay.color = Color(0.05, 0.05, 0.1, 0.4)
# After:
_weather_overlay.color = Color(0.15, 0.02, 0.02, 0.4)
```

### Adjusting overlay opacity

The alpha channel (4th component) controls opacity:
- `0.0` = fully transparent (no visible overlay)
- `0.4` = current storm opacity (subtle but noticeable)
- `0.5` = current fog opacity (more opaque, heavier effect)
- `0.8` = very heavy overlay (screen nearly unreadable)
- `1.0` = fully opaque (screen completely covered -- avoid)

### Adding a calm overlay

Currently, calm has no visual overlay. To add one (e.g., a slight yellow haze for heat shimmer):
1. Add a color assignment in the `"calm"` match branch of `start_weather_event()`:
   ```
   "calm":
       _weather_overlay.color = Color(0.9, 0.85, 0.6, 0.2)
       _weather_overlay.visible = true
       _target_strength = randf_range(0.0, 2.0)
   ```

### Adding fade transitions

The current overlay appears/disappears instantly. To add a fade:
1. Use a `Tween` to animate `_weather_overlay.color.a` from 0 to the target alpha over a duration (e.g., 2 seconds) on event start.
2. On event end, tween alpha from current to 0, then set `visible = false` when complete.
3. This requires storing a reference to the active tween and handling the case where a new event starts during a fade.

### Changing layer ordering

- Overlay layer (`_canvas_layer.layer`): currently 90. Lower values move it behind more UI elements. Higher values move it in front of more elements.
- HUD layer (`wind_hud.gd` line 21): currently 100. Must always be above the overlay layer.
- The difference (100 - 90 = 10 layers) leaves room for other UI elements to be inserted between them.

### Moving overlay to a shader

For more sophisticated weather effects (rain streaks, fog particles, lightning flashes), the `ColorRect` could be replaced with a `TextureRect` using a `ShaderMaterial`. The shader could:
- Animate noise-based fog patterns
- Add rain line overlays
- Flash the screen white for lightning
- Distort the view for heat shimmer during calms

The current `color` property would be replaced by shader uniform parameters.

## 11. Dependencies

| Dependency | Type | Purpose |
|------------|------|---------|
| `CanvasLayer` | Godot built-in | Rendering layer for the overlay. |
| `ColorRect` | Godot built-in | Full-screen color rectangle. |
| `Control.MOUSE_FILTER_IGNORE` | Godot enum | Prevents input interception. |
| `Control.PRESET_FULL_RECT` | Godot enum | Anchors to fill parent. |
| `ProjectSettings` | Godot singleton | Reads viewport width and height. |
| `GameEvents.weather_event_started` | Signal | HUD subscribes for label updates. |
| `GameEvents.weather_event_ended` | Signal | HUD subscribes for label clearing. |
| `GameEvents.wind_changed` | Signal | HUD subscribes for compass and strength display. |

The overlay has no dependency on gameplay systems. It is a pure visual layer owned and controlled entirely by WindManager.

The wind HUD depends on GameEvents signals only. It never reads WindManager state directly.

## 12. Known Limitations and Future Work

1. **No fade transitions.** Overlay appears/disappears in a single frame. Adding a tween-based fade-in/fade-out (1-2 seconds) would significantly improve the feel.

2. **Static overlay.** The `ColorRect` is a flat color with no animation. Real weather visuals would include:
   - Storm: animated rain lines, occasional lightning flashes, screen shake
   - Fog: animated noise-based opacity variation, partial view occlusion
   - Calm: heat shimmer distortion, slightly yellowed light

3. **Overlay size set once.** The `size` property is read from `ProjectSettings` at startup. If the viewport is resized or the project settings change, the overlay may not cover the full screen. Using only `PRESET_FULL_RECT` without an explicit `size` override, or connecting to a viewport resize signal, would fix this.

4. **Single-frame gap between sequential events.** When one event ends and another immediately starts (via `start_weather_event` during an active event), the overlay flashes off then on. A transition system could blend directly from one event color to another.

5. **Calm has no visual feedback.** The only indicator of a calm is the wind speed dropping in the HUD. A subtle visual (e.g., sea surface becoming glassy, heat haze) would improve player awareness.

6. **No screen shake for storms.** Storms only tint the screen. Adding camera shake via the game camera would enhance the storm experience without modifying the overlay system.

7. **HUD weather label colors are hardcoded.** The label color per event type is defined in the HUD script, not shared with the overlay colors or the `WeatherEvent` resource. A central color palette for each event type would ensure consistency.

8. **No accessibility considerations.** Weather overlays reduce contrast and may be problematic for players with visual impairments. An option to disable overlays while keeping the HUD text indicators would improve accessibility.

9. **HUD duplicates Beaufort logic.** `wind_hud.gd` has its own `_get_beaufort_name()` and `_get_compass_from_name()` methods that duplicate `WindManager.get_beaufort_name()` and `get_compass_name()`. The HUD could call the WindManager API instead, but this would create a direct dependency. The duplication is a deliberate architectural tradeoff for signal-only communication.

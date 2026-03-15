# 12 -- Weather Events

## 1. Purpose and Design Intent

Weather events are bounded disruptions to normal wind behavior. They force the player to adapt: storms bring dangerous high winds with erratic direction, calms strand the ship in windless seas, and fog reduces wind while obscuring vision. Each event lasts 15-45 seconds, arrives at randomized intervals of 60-180 seconds, and then clears -- restoring normal zone-driven wind.

Design goals:

- **Gameplay variety.** Break up the steady-state sailing experience with periodic challenges that require different responses (ride out a storm, wait out a calm, navigate carefully in fog).
- **Bounded disruption.** Events are temporary by design. The player is never permanently stuck. Duration is capped at 45 seconds.
- **Simple state machine.** Clear -> Active -> Clear. No compound events, no stacking, no gradual buildup. One event at a time.
- **Testability.** Debug keys (F5-F8) allow instant triggering of any event type. The public API (`start_weather_event`, `end_weather_event`) supports scripted testing.

## 2. Source Files

| File | Role |
|------|------|
| `systems/wind/wind_manager.gd` | All weather event logic lives here: timing, state machine, wind overrides, overlay, debug keys. Lines 32-44 (state vars/constants), 209-285 (event logic), 342-368 (debug). |
| `systems/wind/weather_event.gd` | `WeatherEvent` resource class with static factory methods (`create_storm`, `create_calm`, `create_fog`). Defines archetype data but is **not currently used** by WindManager at runtime. |
| `systems/game_events.gd` | Declares `weather_event_started`, `weather_event_ended`, `weather_changed` signals. Lines 32-34. |

## 3. State Variables

### WindManager Weather State

| Name | Type | Range | Default | Source | Description |
|------|------|-------|---------|--------|-------------|
| `_active_weather` | `String` | `""`, `"storm"`, `"calm"`, `"fog"` | `""` | `wind_manager.gd:32` | Current event type. Empty string means clear weather. |
| `_weather_timer` | `float` | `0.0` -- `_weather_duration` | `0.0` | `wind_manager.gd:33` | Elapsed time within the current event. Counts up. |
| `_weather_duration` | `float` | `15.0` -- `45.0` | `0.0` | `wind_manager.gd:34` | Total duration of the current event. Set randomly at event start. |
| `_next_weather_timer` | `float` | `0.0` -- `180.0` | `randf_range(60, 180)` | `wind_manager.gd:35` | Countdown until the next random event. Only decrements during clear weather. |
| `_pre_event_strength` | `float` | `0.0` -- `30.0` | `12.0` | `wind_manager.gd:36` | Snapshot of `wind_strength` at event start. Stored but currently unused at event end. |
| `_pre_event_direction` | `float` | Any radian | `0.0` | `wind_manager.gd:37` | Snapshot of `wind_direction` at event start. Stored but currently unused at event end. |

### WeatherEvent Resource Properties

| Name | Type | Range | Default | Source | Description |
|------|------|-------|---------|--------|-------------|
| `event_type` | `String` | Any | `""` | `weather_event.gd:8` | Unique identifier (e.g., `"storm"`). |
| `display_name` | `String` | Any | `""` | `weather_event.gd:11` | Player-facing name (e.g., `"Storm"`). |
| `min_wind_strength` | `float` | `0.0` -- `30.0` | `0.0` | `weather_event.gd:14` | Minimum wind strength during event. |
| `max_wind_strength` | `float` | `0.0` -- `30.0` | `30.0` | `weather_event.gd:15` | Maximum wind strength during event. |
| `direction_instability` | `float` | `0.0` -- `PI` | `0.3` | `weather_event.gd:18` | Max direction shift in radians. |
| `min_duration` | `float` | `0.0` -- unbounded | `15.0` | `weather_event.gd:21` | Minimum event duration in seconds. |
| `max_duration` | `float` | `0.0` -- unbounded | `45.0` | `weather_event.gd:22` | Maximum event duration in seconds. |
| `overlay_color` | `Color` | RGBA 0-1 per channel | `Color(0, 0, 0, 0)` | `weather_event.gd:25` | Visual overlay color. |
| `has_overlay` | `bool` | `true`/`false` | `false` | `weather_event.gd:28` | Whether to show a visual overlay. |
| `description` | `String` | Any | `""` | `weather_event.gd:31` | Logbook text. |

## 4. Constants and Magic Numbers

### Timing Constants (WindManager)

| Name | Value | Unit | Source | Rationale |
|------|-------|------|--------|-----------|
| `MIN_EVENT_INTERVAL` | `60.0` | seconds | `wind_manager.gd:40` | At least 1 minute of clear weather between events. Prevents exhausting the player with constant disruptions. |
| `MAX_EVENT_INTERVAL` | `180.0` | seconds | `wind_manager.gd:41` | At most 3 minutes between events. Ensures weather remains a regular part of gameplay. |
| `MIN_EVENT_DURATION` | `15.0` | seconds | `wind_manager.gd:42` | Minimum event length. Short enough to not frustrate, long enough to matter. |
| `MAX_EVENT_DURATION` | `45.0` | seconds | `wind_manager.gd:43` | Maximum event length. At 45s, even a calm feels punishing but survivable. |

### Storm Parameters (Hardcoded in WindManager)

| Constant | Value | Unit | Source | Rationale |
|----------|-------|------|--------|-----------|
| Target wind base | `25.0` | knots | `wind_manager.gd:252` | Storm minimum wind. Beaufort 6 (Strong Breeze). |
| Target wind noise multiplier | `5.0` | knots | `wind_manager.gd:252` | `25 + noise * 5` gives 20-30 kt. Noise clamped by subsequent `clampf(25, 30)` on line 253, so effective range is 25-30 kt. |
| Wind strength clamp | `[25.0, 30.0]` | knots | `wind_manager.gd:253` | Storm winds never drop below 25 kt or exceed 30 kt. |
| Strength lerp speed | `2.0` | per second | `wind_manager.gd:252` | Fast convergence to storm strength (faster than normal `STRENGTH_SMOOTH_SPEED=1.5`). |
| Direction noise rate | `0.15` | dimensionless | `wind_manager.gd:255` | Faster noise sampling than normal (`NOISE_TIME_SCALE=0.02`) produces more erratic direction shifts. |
| Direction noise offset | `200.0` | noise units | `wind_manager.gd:255` | Separates storm direction noise from other channels. |
| Direction instability | `0.8` | radians (~45.8 deg) | `wind_manager.gd:255` | Maximum angular deviation from target during storms. |
| Direction lerp speed | `0.5` | per second | `wind_manager.gd:256` | Moderate tracking speed. Direction changes are noticeable but not instant. |
| Strength noise rate | `0.1` | dimensionless | `wind_manager.gd:251` | Rate for storm strength noise sampling. |
| Strength noise offset | `500.0` | noise units | `wind_manager.gd:251` | Separates storm strength noise from direction noise. |
| Overlay color | `Color(0.05, 0.05, 0.1, 0.4)` | RGBA | `wind_manager.gd:231` | Dark blue-black at 40% opacity. Visually darkens the screen. |

### Calm Parameters (Hardcoded in WindManager)

| Constant | Value | Unit | Source | Rationale |
|----------|-------|------|--------|-----------|
| Target strength range | `[0.0, 2.0]` | knots | `wind_manager.gd:234` | Set once via `randf_range(0.0, 2.0)` in `start_weather_event`. |
| Wind strength clamp | `[0.0, 2.0]` | knots | `wind_manager.gd:260` | Calm winds cannot exceed 2 kt. Beaufort 0-1 (Calm to Light Air). |
| Strength lerp speed | `1.5` | per second | `wind_manager.gd:259` | Same as `STRENGTH_SMOOTH_SPEED`. Wind drops at normal rate. |
| Has overlay | No | -- | `wind_manager.gd:233-234` | No color change. Only the absence of wind signals a calm. |

### Fog Parameters (Hardcoded in WindManager)

| Constant | Value | Unit | Source | Rationale |
|----------|-------|------|--------|-----------|
| Strength multiplier | `0.6` | dimensionless | `wind_manager.gd:263` | Wind reduced to 60% of zone target. E.g., trade wind 14 kt becomes ~8.4 kt target. |
| Strength lerp speed | `1.0` | per second | `wind_manager.gd:263` | Slightly slower than normal, giving a gradual wind reduction. |
| Direction lerp speed | `DIRECTION_SMOOTH_SPEED` (0.15) | rad/s | `wind_manager.gd:264` | Direction follows normal smoothing. Fog does not affect direction behavior. |
| Overlay color | `Color(0.7, 0.7, 0.7, 0.5)` | RGBA | `wind_manager.gd:236` | Light grey at 50% opacity. Washes out the screen. |

### WeatherEvent Resource Presets

| Preset | `min_wind_strength` | `max_wind_strength` | `direction_instability` | `overlay_color` | `has_overlay` | Source |
|--------|---------------------|---------------------|-------------------------|-----------------|---------------|--------|
| Storm | `25.0` | `30.0` | `0.8` | `Color(0.05, 0.05, 0.1, 0.4)` | `true` | `weather_event.gd:35-47` |
| Calm | `0.0` | `2.0` | `0.1` | `Color(0, 0, 0, 0)` | `false` | `weather_event.gd:50-62` |
| Fog | `4.0` | `10.0` | `0.2` | `Color(0.7, 0.7, 0.7, 0.5)` | `true` | `weather_event.gd:65-79` |

**Note:** These resource presets define the "ideal" parameters but WindManager does not currently read from them. The hardcoded values in WindManager's match statements are the runtime authority.

### Debug Key Bindings

| Key | Action | Source |
|-----|--------|--------|
| F5 | Trigger storm | `wind_manager.gd:361` |
| F6 | Trigger calm | `wind_manager.gd:363` |
| F7 | Trigger fog | `wind_manager.gd:365` |
| F8 | End current event | `wind_manager.gd:367` |

## 5. Formulas and Algorithms

### 5.1 Random Event Scheduling

When clear weather begins (at game start or after an event ends), a countdown is set:

```
_next_weather_timer = randf_range(MIN_EVENT_INTERVAL, MAX_EVENT_INTERVAL)
                    = randf_range(60.0, 180.0)
```

This timer decrements by `delta` each frame during clear weather only (not during active events). When it reaches zero, `_trigger_random_weather()` fires.

Source: `wind_manager.gd:63` (initial), `wind_manager.gd:281` (after event end), `wind_manager.gd:85-87` (countdown).

### 5.2 Random Event Type Selection

```
var event_types := ["storm", "calm", "fog"]
var chosen: String = event_types[randi() % event_types.size()]
```

Equal probability: 1/3 for each type. No weighting by zone, time, or previous events.

Source: `wind_manager.gd:212-213`.

### 5.3 Event Duration

```
_weather_duration = randf_range(MIN_EVENT_DURATION, MAX_EVENT_DURATION)
                  = randf_range(15.0, 45.0)
```

Uniform random. All event types use the same duration range.

Source: `wind_manager.gd:223`.

### 5.4 Storm Wind Processing

Each frame during a storm:

```
# Strength
storm_noise = noise.get_noise_1d(time_elapsed * 0.1 + 500.0)     # range [-1, 1]
wind_strength = lerpf(wind_strength, 25.0 + storm_noise * 5.0, 2.0 * delta)
wind_strength = clampf(wind_strength, 25.0, 30.0)

# Direction
dir_shift = noise.get_noise_1d(time_elapsed * 0.15 + 200.0) * 0.8  # range [-0.8, 0.8]
wind_direction = lerp_angle(wind_direction, target_direction + dir_shift, 0.5 * delta)
```

**Worked example (storm, single frame at 60 FPS):**
- `delta = 0.0167`
- `time_elapsed = 150.0`
- Current `wind_strength = 20.0` (hasn't reached storm levels yet)
- Suppose `noise.get_noise_1d(150 * 0.1 + 500) = noise.get_noise_1d(515.0) = 0.3`
- Target strength: `25.0 + 0.3 * 5.0 = 26.5`
- Lerp: `lerpf(20.0, 26.5, 2.0 * 0.0167) = lerpf(20.0, 26.5, 0.0334) = 20.0 + (26.5 - 20.0) * 0.0334 = 20.0 + 0.217 = 20.217`
- Clamp: `clampf(20.217, 25.0, 30.0) = 25.0` (clamped up to minimum storm strength)

After several frames, `wind_strength` converges to the 25-30 kt range and stays there.

- Current `wind_direction = 2.0 rad`, `_target_direction = 2.356 rad` (from zone)
- Suppose `noise.get_noise_1d(150 * 0.15 + 200) = noise.get_noise_1d(222.5) = -0.6`
- `dir_shift = -0.6 * 0.8 = -0.48`
- Modified target: `2.356 + (-0.48) = 1.876 rad`
- Lerp: `lerp_angle(2.0, 1.876, 0.5 * 0.0167) = lerp_angle(2.0, 1.876, 0.00835)`
- Result: `2.0 + (1.876 - 2.0) * 0.00835 = 2.0 - 0.00104 = 1.999 rad`

The direction shift is subtle per frame but accumulates, producing visible oscillation over seconds.

### 5.5 Calm Wind Processing

```
wind_strength = lerpf(wind_strength, _target_strength, 1.5 * delta)
wind_strength = clampf(wind_strength, 0.0, 2.0)
```

**Important note:** `_target_strength` is being overwritten every frame by `_update_wind_targets()` with zone-derived values (e.g., 14 kt in Trade Winds). The calm code lerps toward this high value, but the `clampf(0.0, 2.0)` prevents it from actually rising above 2 kt. The lerp effectively does nothing useful since the clamp dominates.

**Worked example:**
- In Trade Winds zone, `_target_strength` is approximately 14 kt (from noise + zone)
- Current `wind_strength = 5.0` (dropping into calm)
- `lerpf(5.0, 14.0, 1.5 * 0.0167) = lerpf(5.0, 14.0, 0.025) = 5.0 + 9.0 * 0.025 = 5.225`
- `clampf(5.225, 0.0, 2.0) = 2.0`
- Wind is immediately clamped to 2.0 kt

After the first frame where wind exceeds 2 kt via zone target, it stays clamped at 2.0.

### 5.6 Fog Wind Processing

```
wind_strength = lerpf(wind_strength, _target_strength * 0.6, 1.0 * delta)
wind_direction = lerp_angle(wind_direction, _target_direction, DIRECTION_SMOOTH_SPEED * delta)
```

**Worked example:**
- Trade Winds zone: `_target_strength = 14.0`, `_target_direction = 2.356`
- Fog target strength: `14.0 * 0.6 = 8.4 kt`
- Current `wind_strength = 14.0`, `wind_direction = 2.356`
- Strength: `lerpf(14.0, 8.4, 1.0 * 0.0167) = 14.0 + (8.4 - 14.0) * 0.0167 = 14.0 - 0.0934 = 13.907`
- Direction: normal smoothing, no special fog behavior
- Over ~5 seconds, wind drops from 14 to approximately 9-10 kt, eventually settling near 8.4 kt

### 5.7 Event End

```
_active_weather = ""
_weather_overlay.visible = false
_weather_overlay.color = Color(0, 0, 0, 0)
_next_weather_timer = randf_range(MIN_EVENT_INTERVAL, MAX_EVENT_INTERVAL)
```

After ending, the main `_process` loop resumes normal `_smooth_wind(delta)` behavior. Wind direction and strength are wherever the event left them and will smooth toward the current zone-derived targets.

Source: `wind_manager.gd:271-285`.

## 6. Signal Contract

### Signals Emitted

| Signal | Arguments | When | Source |
|--------|-----------|------|--------|
| `GameEvents.weather_event_started` | `event_type: String` | `start_weather_event()` call | `wind_manager.gd:239` |
| `GameEvents.weather_event_ended` | `event_type: String` | `end_weather_event()` call | `wind_manager.gd:283` |
| `GameEvents.weather_changed` | `weather_type: String, intensity: float` | Start: `(event_type, 1.0)`. End: `("clear", 0.0)`. | `wind_manager.gd:240, 284` |
| `GameEvents.wind_changed` | `direction: float, strength: float` | Every frame (carries event-modified values during active weather) | `wind_manager.gd:90` |

### Signals Subscribed

Weather events do not subscribe to any signals. They are triggered internally by the countdown timer or externally by public API calls / debug keys.

## 7. State Machines and Transitions

### Weather State Machine

```
                  _next_weather_timer <= 0
                  OR start_weather_event() called
    [CLEAR] ----------------------------------------> [ACTIVE]
       ^                                                  |
       |         _weather_timer >= _weather_duration      |
       |         OR end_weather_event() called            |
       +--------------------------------------------------+
```

### State Descriptions

**CLEAR** (`_active_weather == ""`)
- Normal zone-driven wind via `_smooth_wind(delta)`.
- `_next_weather_timer` decrements each frame.
- When timer reaches 0, `_trigger_random_weather()` transitions to ACTIVE.

**ACTIVE** (`_active_weather in ["storm", "calm", "fog"]`)
- `_process_active_weather(delta)` runs instead of `_smooth_wind(delta)`.
- `_next_weather_timer` does not decrement (no concurrent countdown).
- `_weather_timer` increments each frame.
- When `_weather_timer >= _weather_duration`, `end_weather_event()` transitions to CLEAR.
- Calling `start_weather_event()` during ACTIVE first ends the current event, then starts the new one.

### Transition Actions

| Transition | Actions |
|------------|---------|
| Clear -> Active | Save pre-event wind state. Set `_weather_duration` randomly. Reset `_weather_timer = 0`. Set overlay color/visibility (storm, fog). Set `_target_strength` (calm only). Emit `weather_event_started` and `weather_changed`. |
| Active -> Clear | Clear `_active_weather`. Hide overlay. Reset overlay color to transparent. Set `_next_weather_timer` for next event. Emit `weather_event_ended` and `weather_changed("clear", 0.0)`. |
| Active -> Active (re-entry) | End current event first (Active -> Clear), then immediately start new event (Clear -> Active). |

## 8. Edge Cases and Boundary Behavior

| Scenario | Behavior | Source |
|----------|----------|--------|
| `start_weather_event("")` called with empty string | `_active_weather` set to `""`, so the next frame treats it as clear. The match statement in `_process_active_weather` has no branch for `""`, so no wind modification occurs. The event ends immediately on the next frame check (`_weather_timer(0) >= _weather_duration(random)` is false, but since `_active_weather == ""`, `_process_active_weather` is never called). Effectively a no-op that emits signals. | `wind_manager.gd:79` |
| `start_weather_event("unknown_type")` with invalid type | `_active_weather` set to `"unknown_type"`. No match branch in `start_weather_event` (no overlay set). In `_process_active_weather`, no match branch (no wind modification). Event runs for its full duration doing nothing, then ends normally. | -- |
| Two events in rapid succession | Second `start_weather_event` call ends the first event, then starts the second. Both `weather_event_ended` and `weather_event_started` signals fire. | `wind_manager.gd:219-220` |
| `end_weather_event` called when already clear | Guard clause returns immediately. No signals emitted. | `wind_manager.gd:272-273` |
| Weather timer reaches exactly `_weather_duration` | `>=` check means the event ends when timer equals or exceeds duration. | `wind_manager.gd:267` |
| Very short delta (high frame rate) | Lerp factors become very small. Storm, calm, and fog wind effects converge more slowly in real time. No correctness issues. | -- |
| Very large delta (lag spike) | Lerp factors could exceed 1.0 (e.g., `2.0 * 0.6 = 1.2` for a 600ms frame during a storm). `lerpf` with factor > 1.0 overshoots the target. However, the subsequent `clampf` on strength prevents out-of-range values. Direction uses `lerp_angle` which handles factor > 1.0 by overshooting but wrapping correctly. | -- |
| Player changes zone during a weather event | `_update_wind_targets()` still runs, so `_target_direction` and `_target_strength` update based on the new zone. Storm direction shifts use the updated `_target_direction`. Fog uses the updated `_target_strength * 0.6`. Calm clamps regardless of target. | -- |
| Pre-event state saved but not restored | `_pre_event_strength` and `_pre_event_direction` are stored at event start but never referenced at event end. After an event, wind resumes smoothing toward current noise-derived targets rather than snapping back to pre-event values. | `wind_manager.gd:225-226, 271-285` |

## 9. Data Format

### WeatherEvent Resource Class

The `WeatherEvent` resource class (`weather_event.gd`) provides static factory methods for creating preset instances:

| Factory Method | Returns | Source |
|----------------|---------|--------|
| `WeatherEvent.create_storm()` | Storm preset | `weather_event.gd:35-47` |
| `WeatherEvent.create_calm()` | Calm preset (display_name: "Doldrums") | `weather_event.gd:50-62` |
| `WeatherEvent.create_fog()` | Fog preset | `weather_event.gd:65-79` |

These could be saved as `.tres` files or used directly in code. Currently, WindManager does not instantiate `WeatherEvent` objects at all -- all event parameters are hardcoded in match statements within `start_weather_event()` and `_process_active_weather()`.

### Event Type Strings

The system uses raw strings as event identifiers. The valid set is:

| String | Meaning |
|--------|---------|
| `""` | No active event (clear weather) |
| `"storm"` | Storm event active |
| `"calm"` | Calm event active |
| `"fog"` | Fog event active |
| `"clear"` | Used only in `weather_changed` signal emission at event end -- not an `_active_weather` value |

## 10. Configuration and Tuning Guide

### Adjusting event frequency

- `MIN_EVENT_INTERVAL`: lower values mean events can occur sooner after the previous one. Setting to `30.0` would allow events every 30 seconds minimum.
- `MAX_EVENT_INTERVAL`: lower values mean events are more frequent on average. Setting to `120.0` tightens the window.
- Expected average interval: `(MIN + MAX) / 2 + avg_event_duration/2`. With defaults: `(60 + 180)/2 + 30/2 = 120 + 15 = 135 seconds` between event starts.

### Adjusting event duration

- `MIN_EVENT_DURATION` and `MAX_EVENT_DURATION` apply uniformly to all event types. To make storms shorter and calms longer, these would need to be per-type (use the `WeatherEvent` resource for this).
- Duration is chosen uniformly at random in `[MIN, MAX]`. Average duration with defaults: 30 seconds.

### Tuning storm intensity

- Base strength target (`25.0` at `wind_manager.gd:252`): raising this makes storms stronger. Combined with the noise multiplier (`5.0`), the formula is `base + noise * multiplier`. Maximum storm wind = `base + multiplier` when noise = 1.0.
- Clamp range (`25.0, 30.0` at line 253): raising the upper bound allows fiercer storms. Raising the lower bound prevents "weak" storm moments.
- Direction instability (`0.8` at line 255): increasing makes direction more chaotic. Maximum value before wrapping issues: approximately `PI` (3.14 radians).
- Direction lerp speed (`0.5` at line 256): increasing makes direction respond faster to storm perturbations. At `2.0`, direction would whip around noticeably.

### Tuning calm behavior

- Target range (`0.0, 2.0` at line 234): set once at event start. Raising the max (e.g., to `5.0`) would make calms less punishing.
- Clamp (`0.0, 2.0` at line 260): this is the hard cap. Must match or encompass the target range.

### Tuning fog behavior

- Strength multiplier (`0.6` at line 263): `0.3` would reduce wind more aggressively. `0.9` would barely reduce it.
- Fog does not affect direction beyond normal smoothing. To add directional instability, add a noise perturbation similar to the storm branch.

### Adding a new event type

1. Add a new string identifier (e.g., `"squall"`).
2. Add it to the `event_types` array in `_trigger_random_weather()` (`wind_manager.gd:212`).
3. Add a match branch in `start_weather_event()` for overlay setup.
4. Add a match branch in `_process_active_weather()` for wind behavior.
5. Optionally add a static factory method to `WeatherEvent`.
6. Optionally add a debug key in `_unhandled_input()`.

### Using WeatherEvent resources instead of hardcoded values

To make events data-driven:
1. Create `WeatherEvent` instances (via factory methods or `.tres` files).
2. Store them in a dictionary keyed by `event_type`.
3. In `start_weather_event()`, look up the resource and read its properties instead of using match branches.
4. In `_process_active_weather()`, use the resource's `min_wind_strength`, `max_wind_strength`, and `direction_instability` instead of hardcoded constants.

## 11. Dependencies

| Dependency | Type | Purpose |
|------------|------|---------|
| `GameEvents` autoload | Signal bus | Emitting `weather_event_started`, `weather_event_ended`, `weather_changed`. |
| `FastNoiseLite` | Godot built-in | Storm wind strength and direction perturbation noise. |
| `ColorRect` / `CanvasLayer` | Godot built-in | Weather visual overlay (see spec 13). |
| `InputEventKey` | Godot built-in | Debug key handling for F5-F8. |
| `_update_wind_targets()` | Internal | Continues running during events. Provides `_target_direction` and `_target_strength` that storm and fog reference. |

Weather events do not depend on any external gameplay system. They modify the canonical `wind_direction` and `wind_strength` variables in WindManager, and all consumers receive the modified values via `wind_changed`.

## 12. Known Limitations and Future Work

1. **WeatherEvent resource class is unused at runtime.** The `WeatherEvent` class with its static factories and `@export` properties exists but WindManager hardcodes all event parameters in match statements. Refactoring to use the resource would enable data-driven event configuration.

2. **Equal probability for all event types.** Each type has a 1/3 chance regardless of context. Future work: weight by zone (storms in westerlies, calms in doldrums), season, or recent history (avoid repeating the same type).

3. **No gradual onset or fadeout.** Events start and end abruptly. The lerp-based wind changes provide some ramp-up, but the visual overlay appears/disappears instantly. Tweening the overlay alpha over 2-3 seconds would improve the feel.

4. **Pre-event state is dead code.** `_pre_event_strength` and `_pre_event_direction` are saved but never read. Either use them to restore wind after events or remove them.

5. **No event stacking or compound events.** Starting a new event while one is active ends the first. There is no concept of a storm-during-fog or a calm-after-storm transition.

6. **Duration is uniform across types.** All events use the same `[15, 45]` range. Storms might feel better at `[10, 30]` and calms at `[20, 60]`. The `WeatherEvent` resource already has per-type duration fields.

7. **No event warnings.** The player receives no advance notice before an event starts (e.g., darkening sky, wind picking up before a storm). Adding a "pre-event" state to the state machine would improve gameplay readability.

8. **Debug keys are always active.** F5-F8 are bound in `_unhandled_input` with no guard. In a release build, these should be disabled or gated behind a debug flag.

9. **Calm target overwrite interaction.** During a calm, `_update_wind_targets()` overwrites `_target_strength` with zone-derived values every frame. The calm branch lerps toward this high value but clamps to `[0, 2]`. This works but is architecturally confusing. A `_calm_target` variable set once at event start would be cleaner.

10. **No intensity variation within an event.** Storms are at full intensity for their entire duration. A bell-curve intensity (building up, peaking, fading) would feel more natural.

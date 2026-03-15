# 10 -- Wind System (WindManager)

## 1. Purpose and Design Intent

WindManager is the global wind state authority for the entire game. Registered as a Godot autoload singleton, it owns the two canonical values -- `wind_direction` and `wind_strength` -- that every other system reads to determine how wind affects the player's ship, sailing performance, and the broader game world.

The design goals are:

- **Continuous, organic variation.** Wind should never feel static. A SimplexSmooth noise function produces gradual drift in both direction and strength so the wind always feels alive without jarring jumps.
- **Latitude-based zones.** The map is divided into five horizontal wind bands inspired by real-world atmospheric circulation (westerlies, horse latitudes, trade winds, doldrums, southern trades). Sailing north or south means encountering meaningfully different wind regimes.
- **Smoothed transitions.** Raw noise targets are never applied directly. Direction and strength are separately smoothed toward their targets each frame using `lerp_angle` and `lerpf`, creating a lag that feels like real inertia in the atmosphere.
- **Weather event integration.** WindManager also owns the weather event lifecycle (storm, calm, fog) and the visual overlay system. Weather events override normal wind behavior for a bounded duration, then restore the previous regime.
- **Signal-only communication.** WindManager never calls another system's methods. It emits `wind_changed` every frame and weather signals at event boundaries. Other systems subscribe.

## 2. Source Files

| File | Role |
|------|------|
| `systems/wind/wind_manager.gd` | Autoload singleton. All wind state, noise, zones, weather, and overlay logic. |
| `systems/wind/wind_zone.gd` | Resource class (`WindZone`) defining a latitude band's wind parameters. |
| `systems/wind/weather_event.gd` | Resource class (`WeatherEvent`) defining a weather event archetype. |
| `systems/game_events.gd` | Signal bus. Declares `wind_changed`, `weather_changed`, `weather_event_started`, `weather_event_ended`, `player_moved`. |

## 3. State Variables

| Name | Type | Range | Default | Source | Description |
|------|------|-------|---------|--------|-------------|
| `wind_direction` | `float` | Any radian value (internally wraps via `lerp_angle`) | `0.0` (overwritten in `_ready`) | `wind_manager.gd:9` | Current global wind direction. 0 = East, PI/2 = South, PI = West. |
| `wind_strength` | `float` | `0.0` -- `30.0` knots | `12.0` (overwritten in `_ready`) | `wind_manager.gd:11` | Current global wind strength in knots. Clamped in `_smooth_wind` and `_process_active_weather`. |
| `wind_zones` | `Array[WindZone]` | 5 elements | `[]` (populated in `_setup_wind_zones`) | `wind_manager.gd:15` | Ordered list of latitude wind bands, index 0 = northernmost. |
| `_noise` | `FastNoiseLite` | N/A | Created in `_setup_noise` | `wind_manager.gd:18` | Noise generator for wind drift. |
| `_time_elapsed` | `float` | `0.0` -- unbounded | `0.0` | `wind_manager.gd:19` | Accumulated time in seconds, used as noise coordinate. |
| `_current_zone` | `WindZone` | One of `wind_zones[0..4]` | `wind_zones[2]` (Trade Winds) | `wind_manager.gd:20` | The wind zone matching the player's current latitude. |
| `_target_direction` | `float` | Any radian value | `0.0` | `wind_manager.gd:21` | Noise-derived direction target that `wind_direction` smooths toward. |
| `_target_strength` | `float` | `0.0` -- `30.0` | `12.0` | `wind_manager.gd:22` | Noise-derived strength target that `wind_strength` smooths toward. |
| `_active_weather` | `String` | `""`, `"storm"`, `"calm"`, `"fog"` | `""` | `wind_manager.gd:32` | Currently active weather event type, or empty string for clear. |
| `_weather_timer` | `float` | `0.0` -- `_weather_duration` | `0.0` | `wind_manager.gd:33` | Elapsed time within the current weather event. |
| `_weather_duration` | `float` | `15.0` -- `45.0` | `0.0` | `wind_manager.gd:34` | Total duration of the current weather event in seconds. |
| `_next_weather_timer` | `float` | `0.0` -- `180.0` | `randf_range(60, 180)` | `wind_manager.gd:35` | Countdown until the next random weather event triggers. |
| `_pre_event_strength` | `float` | `0.0` -- `30.0` | `12.0` | `wind_manager.gd:36` | Wind strength snapshot taken at event start, stored for reference. |
| `_pre_event_direction` | `float` | Any radian | `0.0` | `wind_manager.gd:37` | Wind direction snapshot taken at event start, stored for reference. |
| `_weather_overlay` | `ColorRect` | N/A | Created in `_setup_weather_overlay` | `wind_manager.gd:46` | Full-screen color overlay for weather visual effects. |
| `_canvas_layer` | `CanvasLayer` | N/A | Created in `_setup_weather_overlay` | `wind_manager.gd:47` | CanvasLayer (layer 90) hosting the overlay. |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Source | Rationale |
|------|-------|------|--------|-----------|
| `DIRECTION_SMOOTH_SPEED` | `0.15` | rad/s | `wind_manager.gd:25` | Low value creates slow, realistic directional drift. At 0.15 rad/s the wind direction takes roughly 7 seconds to cover 1 radian of change. |
| `STRENGTH_SMOOTH_SPEED` | `1.5` | knots/s | `wind_manager.gd:27` | Strength changes faster than direction. At 1.5 kt/s, a 10-knot change completes in roughly 7 seconds (exponential lerp, so initial response is faster). |
| `NOISE_TIME_SCALE` | `0.02` | dimensionless | `wind_manager.gd:29` | Controls how fast we move through noise space. At 0.02, one second of real time advances 0.02 noise units. This produces slow, weather-like variation. |
| `MIN_EVENT_INTERVAL` | `60.0` | seconds | `wind_manager.gd:40` | Minimum time between weather events. Prevents event spam. |
| `MAX_EVENT_INTERVAL` | `180.0` | seconds | `wind_manager.gd:41` | Maximum time between weather events. Ensures events happen regularly. |
| `MIN_EVENT_DURATION` | `15.0` | seconds | `wind_manager.gd:42` | Shortest possible weather event. |
| `MAX_EVENT_DURATION` | `45.0` | seconds | `wind_manager.gd:43` | Longest possible weather event. |
| Noise `frequency` | `0.5` | Hz | `wind_manager.gd:96` | How frequently noise features repeat. 0.5 produces medium-scale variation. |
| Noise `fractal_octaves` | `3` | count | `wind_manager.gd:97` | Three octaves of fractal detail layered onto the base noise. More octaves = more fine-grained variation. |
| Noise seed | `randi()` | integer | `wind_manager.gd:98` | Random seed per session so every playthrough has unique wind patterns. |
| Noise type | `TYPE_SIMPLEX_SMOOTH` | enum | `wind_manager.gd:95` | Smooth simplex noise. No harsh discontinuities. |
| Strength noise offset | `1000.0` | noise units | `wind_manager.gd:183` | Offset added to time coordinate when sampling strength noise, so direction and strength noise are uncorrelated. |
| Storm direction noise rate | `0.1` | dimensionless | `wind_manager.gd:251` | Faster noise sampling during storms for erratic direction shifts. |
| Storm direction noise offset | `500.0` | noise units | `wind_manager.gd:251` | Separates storm strength noise from other noise channels. |
| Storm direction shift noise rate | `0.15` | dimensionless | `wind_manager.gd:255` | Rate at which storm direction perturbation noise is sampled. |
| Storm direction shift offset | `200.0` | noise units | `wind_manager.gd:255` | Separates storm direction noise from other channels. |
| Storm direction instability | `0.8` | radians | `wind_manager.gd:255` | Maximum angular deviation from target during a storm. |
| Storm lerp speed | `2.0` | per second (exponential) | `wind_manager.gd:252` | How fast wind strength converges to storm target -- much faster than normal smoothing. |
| Storm direction lerp speed | `0.5` | per second (exponential) | `wind_manager.gd:256` | How fast direction follows storm-shifted target. |
| Calm lerp speed | `1.5` | per second (exponential) | `wind_manager.gd:259` | How fast wind drops to calm target. Matches `STRENGTH_SMOOTH_SPEED`. |
| Fog strength multiplier | `0.6` | dimensionless | `wind_manager.gd:263` | Fog reduces wind to 60% of the zone target. |
| Fog strength lerp speed | `1.0` | per second (exponential) | `wind_manager.gd:263` | How fast wind converges to fog-reduced target. |
| CanvasLayer layer | `90` | layer index | `wind_manager.gd:162` | Above game rendering, below UI layer (HUD is at 100). |
| Overlay default color | `Color(0, 0, 0, 0)` | RGBA | `wind_manager.gd:172` | Fully transparent when no event is active. |
| Compass directions array | `["E","SE","S","SW","W","NW","N","NE"]` | strings | `wind_manager.gd:332` | 8-point compass rose, starting at 0 degrees = East. |
| Compass sector width | `45.0` | degrees | `wind_manager.gd:333` | 360/8 = 45 degrees per compass direction. |

## 5. Formulas and Algorithms

### 5.1 Noise-Based Target Calculation

Each frame, `_update_wind_targets()` samples the noise function at the current elapsed time to compute direction and strength targets.

```
noise_dir = noise.get_noise_1d(time_elapsed * NOISE_TIME_SCALE)
noise_str = noise.get_noise_1d(time_elapsed * NOISE_TIME_SCALE + 1000.0)

target_direction = zone.base_direction + noise_dir * zone.direction_variance
target_strength  = clamp(zone.base_strength + noise_str * zone.strength_variance, 0.0, 30.0)
```

`FastNoiseLite.get_noise_1d()` returns values in `[-1.0, 1.0]`.

**Worked example -- Trade Winds zone (zone index 2):**
- `base_direction = PI * 0.75` (2.356 rad, blowing SW)
- `direction_variance = 0.3`
- `base_strength = 14.0` knots
- `strength_variance = 3.0` knots

At `_time_elapsed = 100.0`:
- Noise coordinate for direction: `100.0 * 0.02 = 2.0`
- Suppose `noise.get_noise_1d(2.0)` returns `0.42`
- Noise coordinate for strength: `2.0 + 1000.0 = 1002.0`
- Suppose `noise.get_noise_1d(1002.0)` returns `-0.65`

Then:
- `target_direction = 2.356 + 0.42 * 0.3 = 2.356 + 0.126 = 2.482 rad` (still roughly SW, slightly more westward)
- `target_strength = clamp(14.0 + (-0.65) * 3.0, 0.0, 30.0) = clamp(12.05, 0, 30) = 12.05 knots`

### 5.2 Smooth Interpolation

Direction and strength move toward their targets each frame using exponential interpolation:

```
wind_direction = lerp_angle(wind_direction, target_direction, DIRECTION_SMOOTH_SPEED * delta)
wind_strength  = clamp(lerpf(wind_strength, target_strength, STRENGTH_SMOOTH_SPEED * delta), 0.0, 30.0)
```

`lerp_angle` handles wrapping around the -PI/PI boundary. The lerp factor is `speed * delta`, which for a 60 FPS frame (`delta = 0.0167`):

- Direction lerp factor: `0.15 * 0.0167 = 0.0025` (very slow, about 0.25% per frame)
- Strength lerp factor: `1.5 * 0.0167 = 0.025` (about 2.5% per frame)

**Worked example -- direction smoothing:**
- Current `wind_direction = 2.0 rad`
- `target_direction = 2.482 rad`
- Gap = `0.482 rad`
- After one frame at 60 FPS: `2.0 + (2.482 - 2.0) * 0.0025 = 2.0 + 0.0012 = 2.0012 rad`
- After 1 second (60 frames of exponential lerp): approximately `2.0 + 0.482 * (1 - (1-0.0025)^60)` = `2.0 + 0.482 * 0.139 = 2.067 rad`

### 5.3 Compass Direction Conversion

Wind internally blows TO a direction (e.g., `wind_direction = PI` means wind blows westward). Nautical convention names wind by where it comes FROM. The conversion flips 180 degrees:

```
from_angle = fmod(wind_direction + PI, TAU)
if from_angle < 0:
    from_angle += TAU

degrees = rad_to_deg(from_angle)
if degrees < 0:
    degrees += 360.0

index = round(degrees / 45.0) % 8
name = ["E", "SE", "S", "SW", "W", "NW", "N", "NE"][index]
```

**Worked example:**
- `wind_direction = PI` (wind blows west)
- `from_angle = fmod(PI + PI, TAU) = fmod(2*PI, 2*PI) = 0.0` (comes from east)
- `degrees = 0.0`
- `index = round(0 / 45) % 8 = 0`
- Result: `"E"` -- an easterly wind (blowing from the east toward the west). Correct.

**Another example:**
- `wind_direction = PI * 0.75` (2.356 rad, blows SW)
- `from_angle = fmod(2.356 + 3.1416, 6.2832) = fmod(5.497, 6.283) = 5.497`
- `degrees = rad_to_deg(5.497) = 315.0`
- `index = round(315 / 45) % 8 = round(7.0) % 8 = 7`
- Result: `"NE"` -- a northeasterly wind (blowing from NE toward SW). Correct.

### 5.4 Beaufort Scale Mapping

`get_beaufort_name(knots)` maps wind speed to a simplified Beaufort scale:

| Knots Range | Beaufort Name | Approx. Beaufort Number |
|-------------|---------------|------------------------|
| `< 1.0` | Calm | 0 |
| `1.0 -- 3.99` | Light Air | 1 |
| `4.0 -- 6.99` | Light Breeze | 2 |
| `7.0 -- 10.99` | Gentle Breeze | 3 |
| `11.0 -- 16.99` | Moderate Breeze | 4 |
| `17.0 -- 21.99` | Fresh Breeze | 5 |
| `22.0 -- 27.99` | Strong Breeze | 6 |
| `>= 28.0` | Near Gale | 7+ |

Source: `wind_manager.gd:299-315`.

## 6. Signal Contract

### Signals Emitted

| Signal | Arguments | Frequency | Source |
|--------|-----------|-----------|--------|
| `GameEvents.wind_changed` | `direction: float, strength: float` | Every `_process` frame | `wind_manager.gd:90` (and once in `_ready` at line 69) |
| `GameEvents.weather_event_started` | `event_type: String` | On event start | `wind_manager.gd:239` |
| `GameEvents.weather_event_ended` | `event_type: String` | On event end | `wind_manager.gd:283` |
| `GameEvents.weather_changed` | `weather_type: String, intensity: float` | On event start (`intensity=1.0`) and end (`"clear", 0.0`) | `wind_manager.gd:240, 284` |

### Signals Subscribed

| Signal | Handler | Connected At | Source |
|--------|---------|--------------|--------|
| `GameEvents.player_moved` | `_on_player_moved(position, cell)` | `_ready()` | `wind_manager.gd:66` |

## 7. State Machines and Transitions

### Weather State Machine

```
                    timer expires
    [CLEAR] -----------------------> [ACTIVE]
       ^                                |
       |    _weather_timer >= duration  |
       +--------------------------------+
```

**States:**

| State | `_active_weather` Value | Behavior |
|-------|-------------------------|----------|
| Clear | `""` | Normal noise-driven wind. `_next_weather_timer` counts down. When it reaches 0, `_trigger_random_weather()` transitions to Active. |
| Active | `"storm"`, `"calm"`, or `"fog"` | Weather-specific wind override in `_process_active_weather()`. `_weather_timer` counts up. When it reaches `_weather_duration`, `end_weather_event()` transitions back to Clear. |

**Transition details:**

- **Clear -> Active:** `_trigger_random_weather()` picks a random event type from `["storm", "calm", "fog"]` and calls `start_weather_event(chosen)`.
- **Active -> Clear:** `end_weather_event()` resets `_active_weather` to `""`, hides overlay, schedules next event timer.
- **Active -> Active (different event):** If `start_weather_event()` is called while an event is already active, it first calls `end_weather_event()` before starting the new event (`wind_manager.gd:219-220`).

### Wind Zone Transitions

Not a formal state machine but a zone lookup. On each `player_moved` signal, the player's tile Y coordinate is checked against all zone boundaries. If the player has entered a new zone, `_current_zone` is updated. There is no transition animation -- the noise target calculation immediately uses the new zone's parameters, and the existing smoothing creates a gradual shift.

## 8. Edge Cases and Boundary Behavior

| Scenario | Behavior | Source |
|----------|----------|--------|
| Player is outside all zone ranges (Y < -128 or Y >= 128) | `_current_zone` retains its previous value. The `for` loop in `_on_player_moved` finds no match and returns without updating. | `wind_manager.gd:198-206` |
| `_current_zone` is null | `_update_wind_targets()` returns early without modifying targets. | `wind_manager.gd:178-179` |
| `wind_strength` exceeds 30 or drops below 0 | Clamped to `[0.0, 30.0]` in `_update_wind_targets` (line 187), `_smooth_wind` (line 195), and storm processing (line 253). | Multiple |
| `start_weather_event` called during active event | Current event is ended first via `end_weather_event()`, then new event starts. | `wind_manager.gd:219-220` |
| `end_weather_event` called when no event is active | Returns immediately (guard clause). | `wind_manager.gd:272-273` |
| `wind_direction` wraps around -PI/PI boundary | `lerp_angle` handles angular wrapping natively. | `wind_manager.gd:192` |
| `_time_elapsed` grows unbounded | No overflow risk in practice -- `float` can represent ~3.4e38. Even at 1 year of continuous play (31.5M seconds), `_time_elapsed * NOISE_TIME_SCALE = 630,000` which is well within range. | `wind_manager.gd:73` |
| Zone boundary is exclusive at max | Zones use `y >= min_latitude and y < max_latitude`, so boundaries never overlap. | `wind_manager.gd:202` |
| Calm event: `_target_strength` set once | During a calm, `_target_strength` is set to `randf_range(0.0, 2.0)` in `start_weather_event` but the normal `_update_wind_targets()` still runs each frame and overwrites it. However, `_process_active_weather` for calm uses `_target_strength` directly and clamps result to `[0.0, 2.0]`. The overwrite is effectively harmless because the calm branch does not read the zone-derived target -- it lerps toward `_target_strength` but clamps to 2.0. **Note:** This is a subtle interaction. The noise-updated `_target_strength` from the zone may exceed 2.0, but the clamp on line 260 ensures the actual wind stays in `[0.0, 2.0]`. |

## 9. Data Format

Not applicable. WindManager does not load or save data files. All configuration is hardcoded in `_setup_wind_zones()` and `_setup_noise()`.

## 10. Configuration and Tuning Guide

### Making wind feel more dynamic
- Increase `NOISE_TIME_SCALE` (e.g., to `0.05`) to make noise evolve faster, producing more frequent direction/strength shifts.
- Increase `DIRECTION_SMOOTH_SPEED` (e.g., to `0.3`) so direction tracks the target more tightly, making changes more abrupt.
- Increase zone `direction_variance` values to allow larger swings from the base direction.

### Making wind feel calmer/steadier
- Decrease `NOISE_TIME_SCALE` (e.g., to `0.005`) for slower noise evolution.
- Decrease `DIRECTION_SMOOTH_SPEED` (e.g., to `0.05`) for more sluggish direction response.
- Decrease `STRENGTH_SMOOTH_SPEED` (e.g., to `0.5`) so strength changes take longer.

### Adjusting weather event frequency
- Decrease `MIN_EVENT_INTERVAL` / `MAX_EVENT_INTERVAL` for more frequent events.
- Increase `MIN_EVENT_DURATION` / `MAX_EVENT_DURATION` for longer events.

### Noise tuning
- `frequency = 0.5`: higher values produce more fine-grained variation; lower values produce broader, smoother swells.
- `fractal_octaves = 3`: increasing adds detail; decreasing makes variation smoother.
- The noise seed is randomized each session (`randi()`). To make wind reproducible for testing, replace with a fixed integer.

### Strength clamping
Wind strength is clamped to `[0.0, 30.0]` in three places. To extend the range (e.g., for hurricanes), all three clamp calls must be updated: `_update_wind_targets` (line 187), `_smooth_wind` (line 195), and `_process_active_weather` storm branch (line 253).

## 11. Dependencies

| Dependency | Type | Purpose |
|------------|------|---------|
| `GameEvents` autoload | Signal bus | Emitting `wind_changed`, `weather_changed`, `weather_event_started`, `weather_event_ended`. Subscribing to `player_moved`. |
| `WindZone` resource class | Data | Defines per-zone wind parameters. |
| `FastNoiseLite` | Godot built-in | Noise generation for wind drift. |
| `ProjectSettings` | Godot built-in | Reading viewport width/height for overlay sizing. |

WindManager has no dependency on any gameplay system. It only reads the player's tile position (via `player_moved` signal) and publishes wind state. All consumers (ship movement, HUD, etc.) subscribe to `wind_changed` independently.

## 12. Known Limitations and Future Work

1. **Wind is globally uniform.** There is one wind direction and strength for the entire map at any given moment. There is no concept of local wind variation -- wind at tile (10, 10) is the same as at tile (200, 200) within the same zone. Future work could use 2D noise sampling at the player's position for local variation.

2. **Zone transitions are instantaneous in target.** When the player crosses a zone boundary, the target immediately snaps to the new zone's parameters. The smoothing hides this, but rapid north-south movement could produce noticeable oscillation. A blend region at zone boundaries would improve this.

3. **Weather events are purely random.** The event type is chosen with equal probability (`randi() % 3`). There is no weighting by zone (e.g., storms more likely in westerlies, calms more likely in doldrums). No seasonal variation.

4. **Calm event target interaction.** During a calm, `_update_wind_targets()` overwrites `_target_strength` with zone-derived values every frame. The calm branch in `_process_active_weather` lerps toward this overwritten target but clamps to `[0.0, 2.0]`, which works but is not the cleanest design. A dedicated `_calm_target` variable would be clearer.

5. **Pre-event state is stored but not restored.** `_pre_event_strength` and `_pre_event_direction` are saved at event start but never used in `end_weather_event()`. After an event ends, wind simply continues from wherever it was and smooths toward the current noise target. This is arguably fine behavior but the stored values are dead code.

6. **`wind_changed` fires every frame.** There is no dirty-checking; the signal emits even when direction and strength have not changed meaningfully. High-frequency listeners should be lightweight or add their own epsilon checks.

7. **No save/load support.** Wind state is not serialized. On load, wind starts fresh from the Trade Winds zone default. A future save system should persist `_time_elapsed`, `_current_zone`, `_active_weather`, `_weather_timer`, and `_next_weather_timer`.

8. **WeatherEvent resource class is defined but not used by WindManager.** WindManager hardcodes event parameters in `start_weather_event` and `_process_active_weather` rather than reading from `WeatherEvent` resource instances. The resource exists for potential future data-driven configuration.

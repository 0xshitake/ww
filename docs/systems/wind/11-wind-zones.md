# 11 -- Wind Zones

## 1. Purpose and Design Intent

Wind zones divide the game map into five horizontal latitude bands, each with distinct wind characteristics inspired by real-world atmospheric circulation patterns. The zones are the spatial backbone of the wind system: they determine the base direction and strength that the noise function modulates. Sailing into different latitudes means encountering different wind regimes, which directly affects route planning, travel time, and the player's strategic choices.

The five zones mirror the real-world pattern of global wind belts:
- Westerlies in the high latitudes (strong, reliable, blow eastward in reality but coded as blowing west)
- Horse latitudes in the subtropics (light and variable, historically feared by sailors)
- Trade winds in the tropics (steady and reliable, the highways of the Age of Sail)
- Doldrums near the equator (nearly windless, unpredictable)
- Southern trade winds mirroring the northern trades

Each zone is an instance of the `WindZone` resource class, created programmatically in `WindManager._setup_wind_zones()`.

## 2. Source Files

| File | Role |
|------|------|
| `systems/wind/wind_zone.gd` | `WindZone` resource class definition. Holds all per-zone parameters. |
| `systems/wind/wind_manager.gd` | Creates zone instances in `_setup_wind_zones()` (lines 101-156). Performs zone lookup in `_on_player_moved()` (lines 198-206). Uses zone parameters in `_update_wind_targets()` (lines 177-187). |
| `systems/game_events.gd` | Declares `player_moved(position, cell)` signal that triggers zone checks. |

## 3. State Variables

### WindZone Resource Properties

| Name | Type | Range | Default | Source | Description |
|------|------|-------|---------|--------|-------------|
| `zone_name` | `String` | Any | `""` | `wind_zone.gd:7` | Display name for the zone (e.g., "Trade Winds"). |
| `base_direction` | `float` | Any radian | `0.0` | `wind_zone.gd:10` | Base wind direction. 0=East, PI/2=South, PI=West, -PI/2=North. |
| `direction_variance` | `float` | `0.0` -- unbounded (practically `0.0` -- `PI`) | `0.3` | `wind_zone.gd:13` | Max deviation from `base_direction` in radians. Multiplied by noise output `[-1, 1]`. |
| `base_strength` | `float` | `0.0` -- `30.0` | `12.0` | `wind_zone.gd:16` | Base wind strength in knots. |
| `strength_variance` | `float` | `0.0` -- unbounded (practically `0.0` -- `5.0`) | `4.0` | `wind_zone.gd:19` | Max deviation from `base_strength` in knots. Multiplied by noise output `[-1, 1]`. |
| `min_latitude` | `int` | `-128` -- `127` | `-128` | `wind_zone.gd:23` | Top edge of zone (most negative Y = furthest north). Inclusive. |
| `max_latitude` | `int` | `-128` -- `128` | `127` | `wind_zone.gd:24` | Bottom edge of zone (most positive Y = furthest south). Exclusive. |

### WindManager Zone State

| Name | Type | Range | Default | Source | Description |
|------|------|-------|---------|--------|-------------|
| `wind_zones` | `Array[WindZone]` | 5 elements | `[]` | `wind_manager.gd:15` | All zones, ordered north to south (index 0 = northernmost). |
| `_current_zone` | `WindZone` | One of `wind_zones[0..4]` | `wind_zones[2]` (Trade Winds) | `wind_manager.gd:20` | The zone matching the player's current tile Y coordinate. |

## 4. Constants and Magic Numbers

### Zone 0: Northern Westerlies

| Property | Value | Unit | Source | Rationale |
|----------|-------|------|--------|-----------|
| `zone_name` | `"Westerlies"` | -- | `wind_manager.gd:108` | Real-world name for mid-latitude wind belt. |
| `base_direction` | `PI` (3.1416) | radians | `wind_manager.gd:109` | Wind blows westward (toward west). In nautical convention, this is an easterly wind. Represents the prevailing westerlies blowing from west to east -- but note the code comment says "blowing West (from East)" which is the wind's movement direction. |
| `direction_variance` | `0.5` | radians (~28.6 degrees) | `wind_manager.gd:110` | Moderate variability. Westerlies are reliable but not as steady as trades. |
| `base_strength` | `16.0` | knots | `wind_manager.gd:111` | Strong winds. Westerlies are the strongest common wind belt. Beaufort: "Moderate Breeze" to "Fresh Breeze". |
| `strength_variance` | `5.0` | knots | `wind_manager.gd:112` | Effective range: 11--21 knots. High variability reflects gusty mid-latitude weather. |
| `min_latitude` | `-128` | tile Y | `wind_manager.gd:113` | Top of the map. |
| `max_latitude` | `-52` | tile Y | `wind_manager.gd:114` | 76 tiles tall. |

### Zone 1: Horse Latitudes

| Property | Value | Unit | Source | Rationale |
|----------|-------|------|--------|-----------|
| `zone_name` | `"Horse Latitudes"` | -- | `wind_manager.gd:118` | Historical name for the subtropical high-pressure belt (~30 degrees latitude). |
| `base_direction` | `PI * 0.75` (2.356) | radians | `wind_manager.gd:119` | Blows toward southwest. Variable direction. |
| `direction_variance` | `1.0` | radians (~57.3 degrees) | `wind_manager.gd:120` | High variability. Horse latitudes are notoriously unpredictable in direction. |
| `base_strength` | `6.0` | knots | `wind_manager.gd:121` | Weak winds. Beaufort: "Light Breeze". |
| `strength_variance` | `4.0` | knots | `wind_manager.gd:122` | Effective range: 2--10 knots. Can occasionally pick up but often very light. |
| `min_latitude` | `-52` | tile Y | `wind_manager.gd:123` | Directly south of westerlies. |
| `max_latitude` | `-26` | tile Y | `wind_manager.gd:124` | 26 tiles tall. |

### Zone 2: Trade Winds

| Property | Value | Unit | Source | Rationale |
|----------|-------|------|--------|-----------|
| `zone_name` | `"Trade Winds"` | -- | `wind_manager.gd:128` | The reliable tropical wind belt that powered Age of Sail commerce. |
| `base_direction` | `PI * 0.75` (2.356) | radians | `wind_manager.gd:129` | Blows toward southwest (from NE). Classic NE trade wind direction. |
| `direction_variance` | `0.3` | radians (~17.2 degrees) | `wind_manager.gd:130` | Very steady. Trade winds are famous for their consistency. |
| `base_strength` | `14.0` | knots | `wind_manager.gd:131` | Solid reliable wind. Beaufort: "Moderate Breeze". |
| `strength_variance` | `3.0` | knots | `wind_manager.gd:132` | Effective range: 11--17 knots. Narrow band reflects reliability. |
| `min_latitude` | `-26` | tile Y | `wind_manager.gd:133` | Directly south of horse latitudes. |
| `max_latitude` | `26` | tile Y | `wind_manager.gd:134` | 52 tiles tall, centered on the map. (Westerlies at 76 tiles is the widest zone.) |

### Zone 3: Doldrums (ITCZ)

| Property | Value | Unit | Source | Rationale |
|----------|-------|------|--------|-----------|
| `zone_name` | `"Doldrums"` | -- | `wind_manager.gd:138` | The Intertropical Convergence Zone -- sailors' dread. |
| `base_direction` | `0.0` | radians | `wind_manager.gd:139` | Nominal eastward, but effectively meaningless because... |
| `direction_variance` | `PI` (3.1416) | radians (180 degrees) | `wind_manager.gd:140` | Fully variable. Wind can blow in any direction. The noise output `[-1, 1]` multiplied by PI covers the full circle. |
| `base_strength` | `3.0` | knots | `wind_manager.gd:141` | Very weak. Beaufort: "Light Air". |
| `strength_variance` | `2.0` | knots | `wind_manager.gd:142` | Effective range: 1--5 knots. Occasionally picks up briefly. |
| `min_latitude` | `26` | tile Y | `wind_manager.gd:143` | Below the trade winds. |
| `max_latitude` | `52` | tile Y | `wind_manager.gd:144` | 26 tiles tall. |

### Zone 4: Southern Trade Winds

| Property | Value | Unit | Source | Rationale |
|----------|-------|------|--------|-----------|
| `zone_name` | `"Southern Trades"` | -- | `wind_manager.gd:148` | Mirror of northern trades, with wind from the SE. |
| `base_direction` | `-PI * 0.75` (-2.356) | radians | `wind_manager.gd:149` | Blows toward northwest (from SE). Classic SE trade wind direction. |
| `direction_variance` | `0.3` | radians (~17.2 degrees) | `wind_manager.gd:150` | Same steadiness as northern trades. |
| `base_strength` | `14.0` | knots | `wind_manager.gd:151` | Same strength as northern trades. |
| `strength_variance` | `3.0` | knots | `wind_manager.gd:152` | Effective range: 11--17 knots. |
| `min_latitude` | `52` | tile Y | `wind_manager.gd:153` | Below the doldrums. |
| `max_latitude` | `128` | tile Y | `wind_manager.gd:154` | Bottom of the map. |

### Map Geometry

| Constant | Value | Unit | Source | Rationale |
|----------|-------|------|--------|-----------|
| Map size | 256 x 256 | tiles | `wind_manager.gd:102` | Y range from -128 to 127. |
| North is negative Y | Convention | -- | `wind_manager.gd:103` | Standard Godot convention (Y increases downward). |

## 5. Formulas and Algorithms

### 5.1 Zone Lookup

When `player_moved` fires with a tile `cell`, `_on_player_moved()` iterates through `wind_zones` (north to south) and checks if the cell's Y coordinate falls within each zone's range:

```
for zone in wind_zones:
    if y >= zone.min_latitude and y < zone.max_latitude:
        if zone != _current_zone:
            _current_zone = zone
        return
```

The check is `>=` on `min_latitude` (inclusive) and `<` on `max_latitude` (exclusive). This guarantees no overlap and no gap between adjacent zones.

Source: `wind_manager.gd:198-206`.

**Worked example:**
- Player is at tile `(40, -30)`
- `y = -30`
- Zone 0 (Westerlies): `-30 >= -128` is true, `-30 < -52` is false. No match.
- Zone 1 (Horse Latitudes): `-30 >= -52` is true, `-30 < -26` is true. Match. `_current_zone = wind_zones[1]`.

**Another example:**
- Player is at tile `(100, 0)`
- `y = 0`
- Zone 0: `0 >= -128` true, `0 < -52` false. No match.
- Zone 1: `0 >= -52` true, `0 < -26` false. No match.
- Zone 2: `0 >= -26` true, `0 < 26` true. Match. `_current_zone = wind_zones[2]` (Trade Winds).

### 5.2 Zone Parameters Applied to Wind Targets

Each frame, `_update_wind_targets()` uses the current zone's parameters:

```
target_direction = _current_zone.base_direction + noise_dir * _current_zone.direction_variance
target_strength  = clamp(_current_zone.base_strength + noise_str * _current_zone.strength_variance, 0.0, 30.0)
```

**Worked example -- Doldrums zone:**
- `base_direction = 0.0`, `direction_variance = PI`
- `base_strength = 3.0`, `strength_variance = 2.0`
- Suppose `noise_dir = -0.8`, `noise_str = 0.5`
- `target_direction = 0.0 + (-0.8) * PI = -2.513 rad` (blowing roughly NNW)
- `target_strength = clamp(3.0 + 0.5 * 2.0, 0, 30) = 4.0 knots`

This shows how the doldrums can produce wind from nearly any direction (variance covers +/- PI radians) at very low speeds.

**Worked example -- crossing from Trade Winds to Doldrums:**
- Player sails from Y=25 (Trade Winds) to Y=27 (Doldrums)
- At Y=25: zone is Trade Winds, `base_direction=2.356`, `base_strength=14.0`
- At Y=27: zone switches to Doldrums, `base_direction=0.0`, `base_strength=3.0`
- The noise target immediately recalculates with Doldrums parameters
- But `wind_direction` and `wind_strength` only change at `DIRECTION_SMOOTH_SPEED=0.15 rad/s` and `STRENGTH_SMOOTH_SPEED=1.5 kt/s`
- A strength drop from 14 to 3 knots (11 knot gap) at exponential lerp of 1.5/s takes roughly 5-7 seconds to feel significant

### 5.3 Effective Wind Ranges Per Zone

Given that noise returns values in `[-1.0, 1.0]`, each zone has theoretical min/max values for direction and strength:

| Zone | Direction Range (rad) | Strength Range (kt) |
|------|-----------------------|---------------------|
| Westerlies | `PI +/- 0.5` = `2.64 -- 3.64` | `16 +/- 5` = `11 -- 21` |
| Horse Latitudes | `0.75*PI +/- 1.0` = `1.36 -- 3.36` | `6 +/- 4` = `2 -- 10` |
| Trade Winds | `0.75*PI +/- 0.3` = `2.06 -- 2.66` | `14 +/- 3` = `11 -- 17` |
| Doldrums | `0.0 +/- PI` = `-3.14 -- 3.14` | `3 +/- 2` = `1 -- 5` |
| Southern Trades | `-0.75*PI +/- 0.3` = `-2.66 -- -2.06` | `14 +/- 3` = `11 -- 17` |

Note: Strength is clamped to `[0.0, 30.0]` after calculation. Direction is not clamped (angular wrapping via `lerp_angle`).

## 6. Signal Contract

### Signals That Affect Zones

| Signal | Role | Source |
|--------|------|--------|
| `GameEvents.player_moved(position: Vector2, cell: Vector2i)` | Triggers zone lookup from `cell.y`. | `wind_manager.gd:66` (subscription), `wind_manager.gd:198` (handler) |

### Signals Emitted as Consequence of Zone Changes

Zone changes do not emit their own signal. Instead, the altered zone parameters cause `_update_wind_targets()` to produce different targets, which in turn cause the already-emitting `wind_changed` signal to carry new values. There is no explicit "zone_changed" signal.

### Public API

| Method | Arguments | Returns | Source | Description |
|--------|-----------|---------|--------|-------------|
| `get_zone_name_at(tile_y)` | `tile_y: int` | `String` | `wind_manager.gd:291-295` | Returns the zone name for a given tile Y, or `"Unknown"` if out of range. |

## 7. State Machines and Transitions

Zone selection is not a state machine. It is a stateless lookup: given a Y coordinate, the matching zone is found by linear scan. The only stored state is `_current_zone`, which is updated only when the zone actually changes (identity check on line 203).

```
player_moved(cell) --> for each zone: check y in [min, max) --> if match != current: update
```

There are no intermediate states, no blending states, and no transition animations at the zone level.

## 8. Edge Cases and Boundary Behavior

| Scenario | Behavior | Source |
|----------|----------|--------|
| Player at Y = -52 (exact boundary between Westerlies and Horse Latitudes) | Zone 0 check: `-52 >= -128` true, `-52 < -52` false. Zone 1 check: `-52 >= -52` true, `-52 < -26` true. Player is in Horse Latitudes. The `<` on `max_latitude` means the boundary tile belongs to the next zone. | `wind_manager.gd:202` |
| Player at Y = -128 (top of map) | Zone 0: `-128 >= -128` true, `-128 < -52` true. Player is in Westerlies. | -- |
| Player at Y = 127 (bottom of map) | Zone 4: `127 >= 52` true, `127 < 128` true. Player is in Southern Trades. | -- |
| Player at Y = 128 (outside map) | No zone matches (Zone 4 max is 128, check is `< 128`). `_current_zone` retains previous value. | `wind_manager.gd:206` |
| Player at Y < -128 (above map) | No zone matches. `_current_zone` retains previous value. | -- |
| Player moves rapidly across multiple zones | Each `player_moved` signal triggers a fresh lookup. The zone updates immediately but wind only changes at smooth speed, so rapid crossing produces a lagged wind response. | -- |
| Game starts before any `player_moved` signal | `_current_zone` defaults to `wind_zones[2]` (Trade Winds) in `_ready()`. | `wind_manager.gd:56` |

## 9. Data Format

Wind zones are not loaded from data files. They are created programmatically in `_setup_wind_zones()` (`wind_manager.gd:101-156`). The `WindZone` class extends `Resource` and has `@export` annotations, so zones could be saved as `.tres` files in the future, but this is not currently implemented.

The `WindZone` class defines the following `@export` properties:

```
@export var zone_name: String = ""
@export var base_direction: float = 0.0
@export var direction_variance: float = 0.3
@export var base_strength: float = 12.0
@export var strength_variance: float = 4.0
@export var min_latitude: int = -128
@export var max_latitude: int = 127
```

Source: `wind_zone.gd:7-24`.

## 10. Configuration and Tuning Guide

### Adjusting zone boundaries

Zone boundaries are defined by `min_latitude` / `max_latitude` in tile coordinates. The map is 256 tiles tall (Y from -128 to 127). To resize zones:

1. Change the `min_latitude` and `max_latitude` values in `_setup_wind_zones()`.
2. Ensure adjacent zones share boundary values (Zone N's `max_latitude` = Zone N+1's `min_latitude`).
3. Ensure all 256 Y values are covered, or accept that out-of-range positions retain the previous zone.

### Making a zone more challenging

- Increase `direction_variance` to make heading planning harder (e.g., Doldrums already at PI for full chaos).
- Decrease `base_strength` to slow ship travel (e.g., Horse Latitudes at 6 kt are already punishing).
- Increase `strength_variance` to create more unpredictable gusts.

### Adding a new zone

1. Create a new `WindZone.new()` instance with desired parameters.
2. Split an existing zone's latitude range to make room.
3. Insert the new zone into the `wind_zones` array at the correct position (north-to-south order).
4. No other code changes required -- the lookup loop handles any number of zones.

### Making zones data-driven

The `WindZone` class already extends `Resource` with `@export` properties. To externalize:
1. Create `.tres` files for each zone using the Godot inspector.
2. Load them in `_setup_wind_zones()` via `load()` or `preload()` instead of creating instances programmatically.
3. This would allow designers to tweak zone parameters without editing code.

### Zone-specific weather weighting

Currently, weather events ignore zones. To make storms more common in the westerlies or calms more common in the doldrums, add a `weather_weights: Dictionary` property to `WindZone` mapping event type names to probability multipliers.

## 11. Dependencies

| Dependency | Type | Purpose |
|------------|------|---------|
| `GameEvents` autoload | Signal bus | `player_moved` signal triggers zone lookup. |
| `FastNoiseLite` | Godot built-in | Noise values are multiplied by zone `direction_variance` and `strength_variance`. |
| Map tile coordinate system | Convention | Zones are defined in tile Y coordinates. The map must use the -128 to 127 Y range. |

`WindZone` itself has no dependencies -- it is a pure data resource with no logic.

## 12. Known Limitations and Future Work

1. **No zone blending.** When crossing a zone boundary, the target snaps instantly to the new zone's parameters. The smoothing in `_smooth_wind()` hides this to some degree, but a proper blend (e.g., linear interpolation over 5-10 tiles at each boundary) would produce more realistic transitions.

2. **Hardcoded zone definitions.** All five zones are defined in code. Moving to `.tres` resource files would allow non-programmer tuning and easier experimentation.

3. **No zone-changed signal.** Other systems (e.g., HUD, logbook) have no way to know when the player enters a new zone without independently tracking the same Y coordinate logic. A `zone_changed(zone_name)` signal would be useful.

4. **Linear scan lookup.** Zone lookup iterates all 5 zones on every `player_moved` signal. This is trivially cheap for 5 zones but would not scale to hundreds. A binary search or direct Y-to-zone index formula could replace it if needed.

5. **Zones are latitude-only.** Wind zones are horizontal bands defined solely by Y coordinate. There is no longitude-based variation (e.g., monsoon regions, lee effects near coastlines). This is a deliberate simplification for the current scope.

6. **Trade Winds and Horse Latitudes share the same base_direction.** Both use `PI * 0.75` (blowing SW). In reality, horse latitude winds are more variable in direction and weaker, but the base direction overlap means the only differentiation is via variance and strength. This works for gameplay but is slightly historically inaccurate.

7. **Southern hemisphere is underrepresented.** The map has a Southern Trades zone but no southern westerlies or roaring forties. The current 5-zone model could be extended to 7 or 9 zones for deeper southern exploration.

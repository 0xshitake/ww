# 06 -- Points of Sail

## 1. Purpose and Design Intent

The points-of-sail system determines how efficiently the ship converts wind into forward motion based on the angle between the ship's heading and the wind direction. This is the core mechanic that distinguishes Windward World from a simple top-down movement game. Players must think about wind angle when choosing headings, making tacking and jibing tactically meaningful. The system models five historical sailing zones from "in irons" (stalled, heading directly into wind) to "running" (wind from behind), with "broad reach" as the fastest point of sail -- matching real-world sailing physics where ships are fastest with wind slightly behind the beam, not directly behind.

## 2. Source Files

| File | Role |
|---|---|
| `scenes/ship/ship.gd` | `_calculate_point_of_sail()` method (lines 99--139); called every `_physics_process` frame |

## 3. State Variables

| Name | Type | Range | Default | Declared | Notes |
|---|---|---|---|---|---|
| `speed_modifier` | `float` | `[0.0, 1.3]` | `1.0` | `ship.gd:17` | Output of `_calculate_point_of_sail()`; fed into acceleration and max speed formulas |
| `wind_direction` | `float` | radians | `0.0` | `ship.gd:13` | Current wind direction (0 = East); updated by `_on_wind_changed` |
| `wind_strength` | `float` | `[0, 30]` knots | `10.0` | `ship.gd:14` | Current wind speed; used in `wind_speed_bonus` but not in points-of-sail directly |
| `rotation` | `float` | radians | `0.0` | Inherited from `Node2D` | Ship's current rotation in world space |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Source | Rationale |
|---|---|---|---|---|
| Heading offset | `PI / 2.0` | radians | `ship.gd:102` | Godot 2D rotation 0 = right; ship faces -Y (up); heading = rotation - PI/2 |
| In-irons threshold | `15.0` | degrees | `ship.gd:118` | Historical: ~15 degrees is where sails can begin to fill |
| Close-hauled lower | `15.0` | degrees | `ship.gd:121` | Start of close-hauled zone |
| Close-hauled upper | `45.0` | degrees | `ship.gd:121` | End of close-hauled zone |
| Close/beam reach upper | `90.0` | degrees | `ship.gd:125` | End of reach zone |
| Broad reach upper | `135.0` | degrees | `ship.gd:129` | End of broad reach zone |
| Running upper | `180.0` | degrees | `ship.gd:137` | Maximum possible angle (wind from directly behind) |
| In-irons modifier | `0.0` | unitless | `ship.gd:120` | Stalled; no wind power |
| Close-hauled range | `0.3 -- 0.5` | unitless | `ship.gd:123` | Low efficiency; fighting the wind |
| Reach range | `0.6 -- 0.9` | unitless | `ship.gd:127` | Moderate efficiency |
| Broad reach range | `1.0 -- 1.3` | unitless | `ship.gd:133-135` | Peak efficiency; fastest point of sail |
| Broad reach peak angle | `110` | degrees | `ship.gd:131` | Corresponds to `peak_t = 0.44` within the 90--135 degree range |
| Running range | `0.9 -- 0.7` | unitless | `ship.gd:139` | Slower than broad reach; wind pushes but no lift effect |
| Minimum thrust modifier | `0.1` | unitless | `ship.gd:49` | Applied externally (not in this function) when throttle > 0 |
| Wind speed bonus range | `0.3 -- 1.0` | unitless | `ship.gd:54` | Remapped from wind_strength `[0, 30]`; multiplied into effective_max |

## 5. Formulas and Algorithms

### 5.1 Wind Angle Calculation

```gdscript
var heading := rotation - PI / 2.0
var relative_angle := absf(angle_difference(heading, wind_direction))
var degrees := rad_to_deg(relative_angle)
```

- `heading` converts Godot's rotation (0 = right, ship faces -Y) to a compass-style heading.
- `angle_difference()` returns the shortest signed angle between two directions, range `[-PI, PI]`.
- `absf()` makes it unsigned, giving `[0, PI]` (0 to 180 degrees).

**Worked example -- ship facing north, wind blowing east:**

```
rotation = -PI/2  (ship sprite points up)
heading = -PI/2 - PI/2 = -PI  (facing north in heading space)
wind_direction = 0.0  (east)

relative_angle = abs(angle_difference(-PI, 0.0))
               = abs(-PI)    # or abs(PI), same thing
               = PI
degrees = 180.0  ->  Running zone
```

**Worked example -- ship facing east (rotation=0), wind blowing east:**

```
heading = 0 - PI/2 = -PI/2
wind_direction = 0.0

relative_angle = abs(angle_difference(-PI/2, 0.0))
               = abs(-PI/2)
               = PI/2
degrees = 90.0  ->  Boundary of reach/broad reach zone
```

### 5.2 Five-Zone Modifier Curve

#### Zone 1: In Irons (0--15 degrees)

```
if degrees < 15.0:
    return 0.0
```

Ship is pointing too close to the wind source. Sails cannot fill. Completely stalled.

**Example: degrees = 10 -> modifier = 0.0**

#### Zone 2: Close-Hauled (15--45 degrees)

```
t = (degrees - 15.0) / 30.0      # 0.0 to 1.0 over 30-degree span
return lerp(0.3, 0.5, t)
```

Linear ramp from 0.3 to 0.5.

**Example: degrees = 30 -> t = (30-15)/30 = 0.5 -> modifier = lerp(0.3, 0.5, 0.5) = 0.4**

#### Zone 3: Close Reach / Beam Reach (45--90 degrees)

```
t = (degrees - 45.0) / 45.0      # 0.0 to 1.0 over 45-degree span
return lerp(0.6, 0.9, t)
```

Linear ramp from 0.6 to 0.9.

**Example: degrees = 67.5 -> t = (67.5-45)/45 = 0.5 -> modifier = lerp(0.6, 0.9, 0.5) = 0.75**

#### Zone 4: Broad Reach (90--135 degrees)

```
t = (degrees - 90.0) / 45.0       # 0.0 to 1.0 over 45-degree span
peak_t = 0.44                      # peak at ~110 degrees (90 + 0.44*45 = 109.8)
curve = 1.0 - ((t - peak_t)^2) / (peak_t^2 + (1.0 - peak_t)^2)
return lerp(1.0, 1.3, curve)
```

This is a quadratic curve that peaks at `t = 0.44` (approximately 110 degrees). The denominator `peak_t^2 + (1 - peak_t)^2 = 0.1936 + 0.3136 = 0.5072` normalizes the curve.

**Example: degrees = 110 -> t = (110-90)/45 = 0.444**

```
curve = 1.0 - ((0.444 - 0.44)^2) / 0.5072
       = 1.0 - (0.000016) / 0.5072
       = 1.0 - 0.0000315
       ≈ 1.0
modifier = lerp(1.0, 1.3, 1.0) = 1.3  (peak)
```

**Example: degrees = 90 -> t = 0.0**

```
curve = 1.0 - ((0.0 - 0.44)^2) / 0.5072
       = 1.0 - 0.1936 / 0.5072
       = 1.0 - 0.3816
       = 0.6184
modifier = lerp(1.0, 1.3, 0.6184) = 1.186
```

**Example: degrees = 135 -> t = 1.0**

```
curve = 1.0 - ((1.0 - 0.44)^2) / 0.5072
       = 1.0 - 0.3136 / 0.5072
       = 1.0 - 0.6182
       = 0.3818
modifier = lerp(1.0, 1.3, 0.3818) = 1.115
```

#### Zone 5: Running (135--180 degrees)

```
t = (degrees - 135.0) / 45.0      # 0.0 to 1.0 over 45-degree span
return lerp(0.9, 0.7, t)
```

Linear ramp down from 0.9 to 0.7. Running is slower than broad reach because the wind pushes the ship directly but cannot create aerodynamic lift across the sails.

**Example: degrees = 157.5 -> t = (157.5-135)/45 = 0.5 -> modifier = lerp(0.9, 0.7, 0.5) = 0.8**

**Example: degrees = 180 -> t = 1.0 -> modifier = lerp(0.9, 0.7, 1.0) = 0.7**

### 5.3 Complete Modifier Curve (Sampled Every 15 Degrees)

| Degrees | Zone | Modifier |
|---|---|---|
| 0 | In irons | 0.000 |
| 15 | Close-hauled (start) | 0.300 |
| 30 | Close-hauled | 0.400 |
| 45 | Reach (start) | 0.600 |
| 60 | Reach | 0.700 |
| 75 | Reach | 0.800 |
| 90 | Broad reach (start) | 1.186 |
| 105 | Broad reach | 1.293 |
| 110 | Broad reach (peak) | 1.300 |
| 120 | Broad reach | 1.266 |
| 135 | Running (start) | 0.900 |
| 150 | Running | 0.833 |
| 165 | Running | 0.767 |
| 180 | Running | 0.700 |

### 5.4 Wind Speed Bonus (Applied Externally)

The points-of-sail modifier is combined with wind strength in `_physics_process`:

```
wind_speed_bonus = remap(wind_strength, 0.0, 30.0, 0.3, 1.0)
effective_max = max_speed * effective_modifier * wind_speed_bonus
effective_max = clamp(effective_max, max_speed * 0.08, max_speed * 1.3)
```

**Worked example -- 110 degrees (modifier=1.3), 20 knots wind:**

```
wind_speed_bonus = remap(20, 0, 30, 0.3, 1.0) = 0.767
effective_max = 200 * 1.3 * 0.767 = 199.4 px/s
clamp(199.4, 16.0, 260.0) = 199.4
```

**Worked example -- 0 degrees (in irons, modifier=0.0), 20 knots wind, throttle > 0:**

```
effective_modifier = max(0.0, 0.1) = 0.1     # minimum thrust
wind_speed_bonus = 0.767
effective_max = 200 * 0.1 * 0.767 = 15.3
clamp(15.3, 16.0, 260.0) = 16.0              # clamped to minimum
```

## 6. Signal Contract

### Emits

None. `_calculate_point_of_sail()` is a pure function that returns a float. It does not emit signals.

### Subscribes

Indirectly depends on `GameEvents.wind_changed`, which updates `wind_direction` and `wind_strength` on the ship (via `_on_wind_changed` at `ship.gd:142-144`).

### Data Flow

```
WindManager._process()
   -> GameEvents.wind_changed.emit(direction, strength)
      -> ship._on_wind_changed(direction, strength)
         -> stores wind_direction, wind_strength

Ship._physics_process()
   -> speed_modifier = _calculate_point_of_sail()   [reads rotation, wind_direction]
   -> effective_modifier = max(speed_modifier, 0.1)  [if throttle > 0]
   -> acceleration and max speed use effective_modifier
```

## 7. State Machines and Transitions

The five sailing zones form a continuous modifier curve, not discrete states. The ship transitions smoothly between zones as the wind angle changes. However, the zones can be thought of as conceptual states:

```
                  0°
            [IN IRONS]
           /    0.0     \
         15°            15°
    [CLOSE-HAULED]  [CLOSE-HAULED]
    0.3 -- 0.5        0.3 -- 0.5
         45°            45°
     [REACH]          [REACH]
    0.6 -- 0.9        0.6 -- 0.9
         90°            90°
   [BROAD REACH]    [BROAD REACH]
   1.0 -- 1.3        1.0 -- 1.3
        135°           135°
     [RUNNING]        [RUNNING]
    0.9 -- 0.7        0.9 -- 0.7
                 180°
```

The curve is symmetric: port and starboard angles to the wind produce identical modifiers (due to `absf()`).

## 8. Edge Cases and Boundary Behavior

| Condition | Behavior | Source |
|---|---|---|
| Exactly 0 degrees (dead into wind) | Returns `0.0` (in irons) | `ship.gd:118-120` |
| Exactly 15 degrees | Falls into close-hauled zone (`degrees < 45`); `t=0.0`; returns `0.3` | `ship.gd:121-123` |
| Exactly 45 degrees | Falls into reach zone (`degrees < 90`); `t=0.0`; returns `0.6` | `ship.gd:125-127` |
| Exactly 90 degrees | Falls into broad reach zone (`degrees < 135`); returns `~1.186` | See 5.2 above |
| Exactly 135 degrees | Falls into running zone; `t=0.0`; returns `0.9` | `ship.gd:137-139` |
| Exactly 180 degrees | Running zone; `t=1.0`; returns `0.7` | `ship.gd:139` |
| `angle_difference` wrapping | `angle_difference()` handles wrapping around +-PI correctly; `absf()` ensures positive | `ship.gd:106` |
| Wind direction and heading identical | `relative_angle = 0`; in irons (sailing directly into wind); modifier = `0.0` | `ship.gd:118` |
| No wind (wind_strength=0) | `_calculate_point_of_sail()` still returns a modifier based on angle, but `wind_speed_bonus=0.3` makes effective_max very low | `ship.gd:54` |
| Throttle <= 0 while in irons | `effective_modifier = speed_modifier = 0.0`; no acceleration, no thrust minimum | `ship.gd:49` |

## 9. Data Format

Not applicable. The points-of-sail system has no data files. All parameters are hardcoded in the `_calculate_point_of_sail()` function.

### Conceptual Schema (for reference)

```json
{
  "zones": [
    { "name": "in_irons",     "min_deg": 0,   "max_deg": 15,  "modifier_range": [0.0, 0.0] },
    { "name": "close_hauled", "min_deg": 15,  "max_deg": 45,  "modifier_range": [0.3, 0.5] },
    { "name": "reach",        "min_deg": 45,  "max_deg": 90,  "modifier_range": [0.6, 0.9] },
    { "name": "broad_reach",  "min_deg": 90,  "max_deg": 135, "modifier_range": [1.0, 1.3], "peak_deg": 110 },
    { "name": "running",      "min_deg": 135, "max_deg": 180, "modifier_range": [0.9, 0.7] }
  ]
}
```

## 10. Configuration and Tuning Guide

| Parameter | Where | Effect of Increase | Effect of Decrease |
|---|---|---|---|
| In-irons threshold (15 deg) | `ship.gd:118` | Larger dead zone; harder to get out of irons | Easier to catch wind; less punishing |
| Close-hauled range (0.3--0.5) | `ship.gd:123` | More power when close-hauled; reduces need to tack | Harsher penalty for fighting the wind |
| Reach range (0.6--0.9) | `ship.gd:127` | Beam reach becomes nearly as fast as broad reach | Greater incentive to sail off the wind |
| Broad reach peak (1.3) | `ship.gd:135` | Faster peak speed; greater reward for optimal angle | Less speed advantage; flatter curve |
| Peak angle (110 deg / peak_t=0.44) | `ship.gd:133` | Peak shifts toward running; rewarding deeper downwind sailing | Peak shifts toward beam reach; closer to 90 degrees |
| Running range (0.9--0.7) | `ship.gd:139` | Running becomes faster relative to broad reach | Greater penalty for dead downwind sailing |
| Minimum thrust (0.1) | `ship.gd:49` | Easier to escape in-irons; less punishing | More realistic but frustrating; player can get truly stuck |
| Wind speed bonus range (0.3--1.0) | `ship.gd:54` | Calm wind has more effect (raise 0.3); strong wind has more effect (raise 1.0) | Less wind influence on max speed |

### Tuning Philosophy

The curve is designed so that:
1. Players are **never completely stuck** (minimum thrust 0.1 when throttle > 0).
2. **Tacking is rewarded** -- close-hauled sailing works but is slow, incentivizing zigzag upwind.
3. **Broad reach is king** -- matching real sailing, the fastest point is with wind ~110 degrees off the bow.
4. **Running is suboptimal** -- discourages simply pointing away from wind; players should aim for broad reach angles.

## 11. Dependencies

| Dependency | Type | Notes |
|---|---|---|
| `wind_direction` variable | Ship state | Updated by `_on_wind_changed` from WindManager |
| `rotation` property | Node2D inherited | Ship's current world-space rotation |
| `angle_difference()` | Godot built-in | Returns shortest signed angle between two directions |
| Ship movement system (spec 05) | Caller | `_physics_process` calls `_calculate_point_of_sail()` and uses the result |

## 12. Known Limitations and Future Work

- **No sail trim.** Real ships adjust sails for each point of sail. The modifier curve assumes optimal trim at all times. A sail trim mechanic could add depth where the player must adjust sails when changing course.
- **Symmetric curve.** Port and starboard tacks produce identical modifiers. Real ships may have slight asymmetries due to sail plan, but this simplification is intentional.
- **No apparent wind.** The system uses true wind angle. At high ship speeds, apparent wind (the wind the sails actually feel) shifts forward, which would change the optimal angle. This is a deliberate simplification.
- **Hardcoded curve.** The five-zone boundaries and modifier ranges are hardcoded in `_calculate_point_of_sail()`. Extracting these to a Resource or configuration file would allow tuning without code changes and support different ship types with different sailing characteristics.
- **No visual indicator of current zone.** The HUD does not display which point of sail the player is on. A sail trim indicator showing the current zone and modifier would help players learn the system.
- **Discontinuity at zone boundaries.** The modifier values at zone boundaries are not perfectly smooth (e.g., close-hauled ends at 0.5, reach starts at 0.6). This creates a small jump at 45 degrees. In practice the jump is small enough to be imperceptible during gameplay.

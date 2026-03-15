# 42 — Ship Speed Modifier Chain

## 1. Purpose and Design Intent

The speed modifier chain transforms a ship type's base statistics into frame-by-frame movement parameters applied to the ship node. Three base values (max_speed, acceleration, turn_speed) are each modified by a subset of factors (sail condition, morale tier, navigator skill), producing the final values that the ship.gd physics process uses.

The chain is intentionally simple and multiplicative: each factor is a scalar multiplier, and they compose by multiplication. This makes each factor's contribution proportional and independent -- 80% sails means 80% speed regardless of whether morale is Content or Mutinous. There are no additive bonuses, diminishing returns, or interaction effects between modifiers.

The modifier chain runs every frame in ShipManager._apply_modifiers(), writing directly to the ship node's exported properties. The ship node (ship.gd) then applies its own wind-based modifiers on top of these values, creating a two-layer system: ShipManager controls the "ship condition" layer, while ship.gd controls the "wind/environment" layer.

## 2. Source Files

| File | Role |
|------|------|
| `systems/ship/ship_manager.gd` | `_apply_modifiers()` -- reads all factors, writes to ship node |
| `systems/ship/crew_manager.gd` | `get_morale_speed_factor()` -- returns tier-based multiplier; `get_navigator_skill()` -- returns skill int |
| `systems/ship/ship_stats.gd` | Defines base values per ship type |
| `scenes/ship/ship.gd` | Receives modified values as `max_speed`, `acceleration`, `turn_speed` exports; applies wind modifiers on top |

## 3. State Variables

### Input variables (read by _apply_modifiers)

| Name | Type | Range | Source |
|------|------|-------|--------|
| `base_max_speed` | float | Ship type dependent | ShipManager, set by `switch_ship()` |
| `base_acceleration` | float | Ship type dependent | ShipManager, set by `switch_ship()` |
| `base_turn_speed` | float | Ship type dependent | ShipManager, set by `switch_ship()` |
| `sail_condition` | float | 0.0 to 100.0 | ShipManager |
| `crew.current_tier` | int (MoraleTier) | 0 to 3 | CrewManager |
| Navigator skill | int | 0 to 7 (0 if no Navigator) | CrewManager.get_navigator_skill() |

### Output variables (written to ship node)

| Name | Type | Range | Target |
|------|------|-------|--------|
| `_ship_node.max_speed` | float | 0.0 to base_max_speed | ship.gd @export |
| `_ship_node.acceleration` | float | 0.0 to base_acceleration | ship.gd @export |
| `_ship_node.turn_speed` | float | varies | ship.gd @export |

### Intermediate variables (computed each frame)

| Name | Type | Range | Formula |
|------|------|-------|---------|
| `sail_factor` | float | 0.0 to 1.0 | `sail_condition / 100.0` |
| `morale_factor` | float | 0.75, 0.90, or 1.0 | from `get_morale_speed_factor()` |
| `nav_skill` | int | 0 to 7 | from `get_navigator_skill()` |
| `nav_bonus` | float | 0.90 to 1.04 | `1.0 + (nav_skill - 5) * 0.02` |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|------|-------|------|-----------|
| Sail factor divisor | 100.0 | unitless | Converts percentage to 0-1 multiplier |
| Navigator skill neutral point | 5 | skill points | Skill 5 gives 0% bonus (nav_bonus = 1.0) |
| Navigator skill coefficient | 0.02 | per skill point | Each skill point above/below 5 adds/subtracts 2% turn speed |
| Mutinous speed factor | 0.75 | multiplier | 25% speed and acceleration penalty |
| Disgruntled speed factor | 0.90 | multiplier | 10% speed and acceleration penalty |
| Content speed factor | 1.00 | multiplier | No penalty or bonus |
| High Spirits speed factor | 1.00 | multiplier | Same as Content (no bonus for high morale) |

## 5. Formulas and Algorithms

### Complete modifier chain

```
sail_factor = sail_condition / 100.0
morale_factor = get_morale_speed_factor()    # 0.75, 0.90, or 1.0
nav_skill = get_navigator_skill()            # 0-7 (0 if no Navigator)
nav_bonus = 1.0 + (nav_skill - 5) * 0.02    # 0.90 to 1.04

max_speed    = base_max_speed    * sail_factor * morale_factor
acceleration = base_acceleration * morale_factor
turn_speed   = base_turn_speed   * nav_bonus
```

Key observations:
- **max_speed** is affected by both sail condition and morale. Damaged sails and unhappy crew both slow the ship.
- **acceleration** is affected only by morale. Sail condition does not affect how quickly the ship reaches top speed, only what that top speed is.
- **turn_speed** is affected only by navigator skill. Morale and sail condition do not affect turning.

### Modifier matrix

| Factor | Affects max_speed | Affects acceleration | Affects turn_speed |
|--------|:-:|:-:|:-:|
| sail_factor | Yes | No | No |
| morale_factor | Yes | No | No |
| morale_factor | No | Yes | No |
| nav_bonus | No | No | Yes |

(Note: morale_factor affects max_speed AND acceleration independently.)

### Worked example 1 -- Sloop at full condition

```
Ship type: Sloop
  base_max_speed = 250.0
  base_acceleration = 120.0
  base_turn_speed = 2.0

Conditions:
  sail_condition = 100.0 → sail_factor = 1.0
  morale = 60.0 (Content) → morale_factor = 1.0
  Navigator skill = 5 → nav_bonus = 1.0 + (5-5)*0.02 = 1.0

Results:
  max_speed    = 250.0 * 1.0 * 1.0 = 250.0 px/s
  acceleration = 120.0 * 1.0       = 120.0 px/s^2
  turn_speed   = 2.0 * 1.0         = 2.0 rad/s
```

### Worked example 2 -- Sloop, damaged sails, Content morale, skilled navigator

```
Ship type: Sloop
  base_max_speed = 250.0
  base_acceleration = 120.0
  base_turn_speed = 2.0

Conditions:
  sail_condition = 80.0 → sail_factor = 0.8
  morale = 60.0 (Content) → morale_factor = 1.0
  Navigator skill = 7 → nav_bonus = 1.0 + (7-5)*0.02 = 1.0 + 0.04 = 1.04

Results:
  max_speed    = 250.0 * 0.8 * 1.0 = 200.0 px/s
  acceleration = 120.0 * 1.0       = 120.0 px/s^2
  turn_speed   = 2.0 * 1.04        = 2.08 rad/s
```

### Worked example 3 -- Brigantine, heavy damage, Disgruntled morale, poor navigator

```
Ship type: Brigantine
  base_max_speed = 200.0
  base_acceleration = 80.0
  base_turn_speed = 1.2

Conditions:
  sail_condition = 45.0 → sail_factor = 0.45
  morale = 35.0 (Disgruntled) → morale_factor = 0.9
  Navigator skill = 3 → nav_bonus = 1.0 + (3-5)*0.02 = 1.0 - 0.04 = 0.96

Results:
  max_speed    = 200.0 * 0.45 * 0.9 = 81.0 px/s
  acceleration = 80.0 * 0.9         = 72.0 px/s^2
  turn_speed   = 1.2 * 0.96         = 1.152 rad/s
```

### Worked example 4 -- Frigate, Mutinous, 0% sails, no navigator

```
Ship type: Frigate
  base_max_speed = 160.0
  base_acceleration = 50.0
  base_turn_speed = 0.8

Conditions:
  sail_condition = 0.0 → sail_factor = 0.0
  morale = 10.0 (Mutinous) → morale_factor = 0.75
  Navigator skill = 0 (no navigator) → nav_bonus = 1.0 + (0-5)*0.02 = 0.90

Results:
  max_speed    = 160.0 * 0.0 * 0.75 = 0.0 px/s  (IMMOBILE)
  acceleration = 50.0 * 0.75         = 37.5 px/s^2
  turn_speed   = 0.8 * 0.90          = 0.72 rad/s
```

Note: With max_speed = 0.0, the ship cannot move regardless of acceleration. It can still turn in place.

### Worked example 5 -- Worst case vs. best case Sloop

```
Worst case (0% sails, Mutinous, no navigator):
  max_speed    = 250 * 0.0 * 0.75 = 0.0 px/s
  acceleration = 120 * 0.75       = 90.0 px/s^2
  turn_speed   = 2.0 * 0.90       = 1.8 rad/s

Best case (100% sails, High Spirits, skill 7 navigator):
  max_speed    = 250 * 1.0 * 1.0 = 250.0 px/s
  acceleration = 120 * 1.0       = 120.0 px/s^2
  turn_speed   = 2.0 * 1.04      = 2.08 rad/s

Speed range: 0.0 to 250.0 (infinite ratio)
Acceleration range: 90.0 to 120.0 (1.33x ratio)
Turn speed range: 1.8 to 2.08 (1.16x ratio)
```

The speed range is dominated by sail_factor (0-1 range), while acceleration and turn_speed have much narrower modifier ranges.

### How ship.gd applies further modifiers

After ShipManager sets `max_speed`, `acceleration`, and `turn_speed` on the ship node, `ship.gd._physics_process()` applies additional wind-based modifiers:

```
# Wind point-of-sail modifier (0.0 to 1.3 based on heading vs wind)
effective_modifier = max(speed_modifier, 0.1) if throttle > 0 else speed_modifier

# Wind strength bonus (0.3 to 1.0 based on wind_strength 0-30 knots)
wind_speed_bonus = remap(wind_strength, 0.0, 30.0, 0.3, 1.0)

# Final effective max speed
effective_max = max_speed * effective_modifier * wind_speed_bonus
effective_max = clamp(effective_max, max_speed * 0.08, max_speed * 1.3)
```

**Full chain example -- Sloop, 80% sails, Content, skill 7 nav, broad reach in 20-knot wind:**
```
ShipManager layer:
  max_speed = 250 * 0.8 * 1.0 = 200.0

ship.gd layer:
  speed_modifier = 1.3 (broad reach, optimal angle)
  effective_modifier = max(1.3, 0.1) = 1.3
  wind_speed_bonus = remap(20, 0, 30, 0.3, 1.0) = 0.767
  effective_max = 200.0 * 1.3 * 0.767 = 199.4
  clamped to [200*0.08, 200*1.3] = [16.0, 260.0] → 199.4 (within range)

Final max speed visible to player: ~199.4 px/s
```

## 6. Signal Contract

### Emits

The modifier chain itself does not emit any signals. It writes directly to the ship node's properties every frame.

### Subscribes

The modifier chain does not subscribe to signals. It reads current state from ShipManager, CrewManager, and Provisions on every `_process()` call.

### Indirect signal dependencies

The values that feed into the modifier chain are changed by signals:
- `sail_condition` changed by `weather_event_started` (storms) and `repair_sails()`
- `current_tier` changed by `_tick_morale()` (time-based) and `_tick_starvation()` (provisions)
- Navigator skill is static (set at `_generate_starting_officers()`)

## 7. State Machines and Transitions

The modifier chain is stateless -- it computes output from current input every frame. There are no transitions, hysteresis, or memory. If sail condition changes between two frames, the next frame's output immediately reflects the change.

### Effective speed states (by modifier combination)

```
                          Sail Condition
                  100%        50%         0%
              ┌──────────┬──────────┬──────────┐
High Spirits  │ 1.0x base│ 0.5x base│  0.0     │
Content       │ 1.0x base│ 0.5x base│  0.0     │  Morale
Disgruntled   │ 0.9x base│ 0.45x    │  0.0     │  Tier
Mutinous      │ 0.75x    │ 0.375x   │  0.0     │
              └──────────┴──────────┴──────────┘
```

Zero sails always produces zero max_speed, regardless of morale. This is the most extreme edge case.

## 8. Edge Cases and Boundary Behavior

| Scenario | Behavior |
|----------|----------|
| Ship node not found | `_apply_modifiers()` returns immediately (guard: `if not is_instance_valid(_ship_node): return`). Modifiers accumulate in state but are not applied until a ship node exists. |
| `sail_condition = 0.0` | `sail_factor = 0.0`, `max_speed = 0.0`. Ship is immobile. Acceleration is still nonzero (morale_factor only) but meaningless since speed is capped at 0. |
| No Navigator officer | `get_navigator_skill()` returns 0. `nav_bonus = 1.0 + (0-5)*0.02 = 0.90`. Turn speed reduced by 10%. |
| Navigator skill = 5 | `nav_bonus = 1.0`. Neutral point; no effect on turn speed. |
| Navigator skill = 7 (max) | `nav_bonus = 1.04`. 4% turn speed increase. |
| Navigator skill = 3 (min) | `nav_bonus = 0.96`. 4% turn speed decrease. |
| All factors at worst | `max_speed = 0.0`, `acceleration = base * 0.75`, `turn_speed = base * 0.90`. Ship cannot move but can turn. |
| Frame rate variation | Modifiers are applied every `_process()` frame. Since they write absolute values (not deltas), frame rate does not affect the result. |
| `base_max_speed = 0.0` (broken ship type) | `max_speed = 0.0` regardless of modifiers. |
| Morale changes mid-frame | Morale is adjusted in `_tick_morale()` which runs before `_apply_modifiers()` in the same `_process()` call. The speed change is applied in the same frame. |

## 9. Data Format

### _apply_modifiers() pseudocode

```gdscript
func _apply_modifiers() -> void:
    if not is_instance_valid(_ship_node):
        return

    var sail_factor := sail_condition / 100.0
    var morale_factor := crew.get_morale_speed_factor()
    var nav_skill := crew.get_navigator_skill()
    var nav_bonus := 1.0 + (nav_skill - 5) * 0.02

    _ship_node.max_speed = base_max_speed * sail_factor * morale_factor
    _ship_node.acceleration = base_acceleration * morale_factor
    _ship_node.turn_speed = base_turn_speed * nav_bonus
```

No intermediate state is stored. All values are recomputed from source each frame.

### Ship node properties written

| Property | Type | Written By |
|----------|------|------------|
| `max_speed` | float (@export) | ShipManager._apply_modifiers() |
| `acceleration` | float (@export) | ShipManager._apply_modifiers() |
| `turn_speed` | float (@export) | ShipManager._apply_modifiers() |

These are the same @export vars that ship.gd defines with defaults (200.0, 80.0, 1.2). ShipManager overwrites them every frame.

## 10. Configuration and Tuning Guide

| Parameter | Where to Change | Current Value | Effect of Change |
|-----------|-----------------|---------------|------------------|
| Sail factor formula | `_apply_modifiers()` | Linear: `sail_condition / 100.0` | Non-linear curves (sqrt, quadratic) change how early/late damage is felt |
| Morale speed factors | `get_morale_speed_factor()` | Mutinous=0.75, Disgruntled=0.9, Content/High=1.0 | Harsher penalties make morale more important to manage |
| Navigator skill coefficient | `_apply_modifiers()` hardcoded `0.02` | 2% per skill point | Higher coefficient makes navigator skill more impactful |
| Navigator neutral point | `_apply_modifiers()` hardcoded `5` | Skill 5 = no bonus | Lowering it (e.g., 3) makes most navigators give a bonus |
| Which factors affect which stats | `_apply_modifiers()` formula | See modifier matrix | Adding sail_factor to acceleration would make sail damage more punishing; adding morale to turn_speed would make morale matter for maneuvering |

### Modifier impact analysis

To understand relative impact, consider a Sloop at various conditions:

| Condition | max_speed | % of Base | acceleration | % of Base | turn_speed | % of Base |
|-----------|----------:|----------:|-------------:|----------:|-----------:|----------:|
| Perfect (100%, Content, skill 7) | 250.0 | 100% | 120.0 | 100% | 2.08 | 104% |
| Damaged sails (60%, Content, skill 5) | 150.0 | 60% | 120.0 | 100% | 2.00 | 100% |
| Low morale (100%, Mutinous, skill 5) | 187.5 | 75% | 90.0 | 75% | 2.00 | 100% |
| Poor navigator (100%, Content, skill 3) | 250.0 | 100% | 120.0 | 100% | 1.92 | 96% |
| All degraded (40%, Mutinous, skill 3) | 75.0 | 30% | 90.0 | 75% | 1.92 | 96% |

Sail damage has the largest impact on max_speed (up to 100% reduction). Morale has moderate impact (up to 25%). Navigator skill has minimal impact on turn_speed (up to 4%). This priority order is intentional: sails are the ship's primary propulsion, morale affects crew performance, and the navigator is a single person among many.

### Adding new modifiers

To add a new modifier (e.g., cargo load affecting speed):

1. Compute the factor (e.g., `cargo_factor = 1.0 - (current_cargo / cargo_capacity) * 0.3`)
2. Multiply it into the appropriate output in `_apply_modifiers()`
3. Document the factor in this spec
4. Ensure the factor's data source is available to ShipManager

## 11. Dependencies

| Dependency | Direction | Nature |
|------------|-----------|--------|
| ShipManager (self) | Contains `_apply_modifiers()` | Runs every `_process()` frame |
| CrewManager (RefCounted) | Provides `get_morale_speed_factor()` and `get_navigator_skill()` | Read-only access to crew state |
| ShipStats (Resource) | Provides base values via `switch_ship()` | Stored in `base_max_speed`, `base_acceleration`, `base_turn_speed` |
| ship.gd (CharacterBody2D) | Receives modified values | ShipManager writes to `max_speed`, `acceleration`, `turn_speed` every frame |
| ship.gd wind system | Applies additional multipliers | Wind modifiers compound on top of ShipManager's values |

### Execution order within _process()

```
1. _ensure_ship_reference()       # Find ship node if needed
2. _tick_morale(delta)            # May change morale tier
3. _tick_provisions(delta)        # May deplete provisions
4. _tick_starvation(delta)        # May change morale tier (starvation penalty)
5. _apply_modifiers()             # Reads current state, writes to ship node
6. _sync_provisions_weight()      # Updates EconomyManager
```

This order guarantees that morale changes from steps 2-4 are reflected in the modifiers applied at step 5 within the same frame.

## 12. Known Limitations and Future Work

- **No cargo weight modifier.** A loaded ship should be slower than an empty one. A `cargo_factor` based on current cargo vs. capacity would add depth to trade decisions.
- **No crew count modifier.** An undermanned ship (from starvation) should be slower. A `crew_factor = current_crew / max_crew` capped at 1.0 would make crew loss mechanically meaningful.
- **No hull condition modifier.** A ship at 10% hull should arguably handle worse. Currently hull damage has zero effect on speed or maneuverability.
- **Navigator skill range is very narrow.** The total turn_speed range from navigator skill is only 0.96 to 1.04 (8% span). This makes navigator quality feel insignificant. Increasing the coefficient from 0.02 to 0.05 would widen the range to 0.90-1.10.
- **High Spirits provides no speed bonus.** Content and High Spirits both give 1.0x. Adding 1.05x for High Spirits would reward active morale management.
- **No wind modifier from ShipManager side.** Wind modifiers are handled entirely by ship.gd. If future systems need to affect wind sensitivity (e.g., a "storm sails" upgrade), the modifier chain would need to expose a wind_factor.
- **Modifiers are applied every frame.** Since the input values change infrequently (morale ticks every 10s, sail damage only during storms), recomputing every frame is wasteful. A dirty-flag pattern would be more efficient but adds complexity.
- **No modifier visualization in UI.** The player sees final speed but not the breakdown of factors. A "speed factors" tooltip showing each multiplier would help players understand what is affecting their ship.
- **Acceleration is not affected by sails.** In reality, damaged sails reduce both top speed and acceleration. This is a deliberate simplification but could be revisited for realism.

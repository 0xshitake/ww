# 36 — Sail Condition System

## 1. Purpose and Design Intent

Sail condition is a scalar percentage (0-100%) representing the state of the ship's rigging and canvas. It directly modulates the ship's maximum speed via a `sail_factor` multiplier. Unlike the sectional hull model, sails are tracked as a single value because partial rigging failure affects overall propulsion uniformly -- a torn mainsail degrades top speed regardless of which side it tore on.

Sails degrade from storms and can only be repaired at port. This creates a meaningful cost for sailing through bad weather: even if hull damage is manageable, accumulated sail damage steadily reduces the ship's speed until repaired.

## 2. Source Files

| File | Role |
|------|------|
| `systems/ship/ship_manager.gd` | Owns `sail_condition`, `apply_sail_damage()`, `repair_sails()`, applies `sail_factor` in `_apply_modifiers()` |
| `systems/game_events.gd` | `ship_repaired` signal used for sail repair notification (section = "sails") |
| `scenes/ui/ship_status.gd` | Reads `sail_condition` for display |
| `scenes/ui/crew_panel.gd` | Hosts "Repair Sails" button, calculates and displays cost |

## 3. State Variables

| Name | Type | Range | Default | Location |
|------|------|-------|---------|----------|
| `sail_condition` | float | 0.0 to 100.0 | 100.0 | ShipManager |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|------|-------|------|-----------|
| Sail condition max | 100.0 | % | Percentage scale for intuitive display and math |
| Sail condition min | 0.0 | % | Fully destroyed sails; ship cannot gain speed from wind |
| Repair cost per percent | 3 | gold / % | More expensive than hull repair (2 gold/HP) because sail damage directly impacts speed, making it a higher-priority repair |
| Storm sail damage min | 5.0 | % | Low-end storm impact on sails |
| Storm sail damage max | 15.0 | % | High-end storm impact; roughly 7-10 storms to fully destroy sails from 100% |

## 5. Formulas and Algorithms

### Sail factor (speed multiplier)

```
sail_factor = sail_condition / 100.0
```

This is a linear relationship: 80% sail condition gives 0.8x max speed.

**Worked example -- Brigantine at 65% sails:**
```
sail_factor = 65.0 / 100.0 = 0.65
base_max_speed = 200.0
max_speed (before other modifiers) = 200.0 * 0.65 = 130.0 px/s
```

**Worked example -- Sloop at 100% sails:**
```
sail_factor = 100.0 / 100.0 = 1.0
base_max_speed = 250.0
max_speed = 250.0 * 1.0 = 250.0 px/s  (no penalty)
```

### apply_sail_damage(amount)

```
sail_condition = clamp(sail_condition - amount, 0.0, 100.0)
```

No signal is emitted for sail damage specifically. Sail damage from storms is always paired with hull damage, so the `ship_damaged` signal from the hull hit serves as the general "ship took damage" notification.

**Worked example -- two consecutive storms:**
```
sail_condition = 100.0

Storm 1: sail_damage = 11.2
sail_condition = clamp(100.0 - 11.2, 0.0, 100.0) = 88.8

Storm 2: sail_damage = 13.7
sail_condition = clamp(88.8 - 13.7, 0.0, 100.0) = 75.1
```

### Repair sails (repair_sails)

```
missing = 100.0 - sail_condition
cost = ceil(missing) * 3                    # 3 gold per percentage point

if gold >= cost:
    sail_condition = 100.0
    gold -= cost
else:
    affordable_pct = floor(gold / 3.0)      # how many % points we can afford
    if affordable_pct <= 0:
        return 0                             # cannot afford any repair
    cost = int(affordable_pct) * 3
    sail_condition = min(sail_condition + affordable_pct, 100.0)
    gold -= cost

emit ship_repaired("sails", repaired_amount)
return cost
```

**Worked example -- full repair with sufficient gold:**
```
sail_condition = 72.0
gold = 500

missing = 100.0 - 72.0 = 28.0
cost = ceil(28.0) * 3 = 28 * 3 = 84 gold
gold >= 84 → full repair

sail_condition = 100.0
gold = 500 - 84 = 416
emit ship_repaired("sails", 28.0)
return 84
```

**Worked example -- partial repair with insufficient gold:**
```
sail_condition = 40.0
gold = 50

missing = 100.0 - 40.0 = 60.0
cost = ceil(60.0) * 3 = 60 * 3 = 180 gold
gold < 180 → partial repair

affordable_pct = floor(50.0 / 3.0) = floor(16.67) = 16.0
cost = 16 * 3 = 48 gold
sail_condition = min(40.0 + 16.0, 100.0) = 56.0
gold = 50 - 48 = 2

emit ship_repaired("sails", 16.0)
return 48
```

**Worked example -- cannot afford even 1%:**
```
sail_condition = 85.0
gold = 2

missing = 15.0
cost = 15 * 3 = 45
gold < 45 → partial repair

affordable_pct = floor(2.0 / 3.0) = floor(0.67) = 0.0
affordable_pct <= 0 → return 0 (no repair performed)
```

## 6. Signal Contract

### Emits

| Signal | Parameters | When |
|--------|------------|------|
| `GameEvents.ship_repaired` | `section: "sails", amount: float` | After `repair_sails()` successfully restores some sail condition. `amount` is the percentage points restored. |

### Subscribes

The sail condition system does not subscribe to any signals directly. Sail damage is applied by ShipManager's storm handler (`_on_weather_event_started`), which subscribes to `weather_event_started`.

## 7. State Machines and Transitions

Sail condition is a continuous scalar, not a state machine. However, the speed chain applies it multiplicatively:

```
                 sail_condition
                      |
  100% ───────────────┤──── Full speed
                      |
   50% ───────────────┤──── Half speed
                      |
    0% ───────────────┤──── Zero contribution from sails
                      |
```

At 0% sail condition, `sail_factor = 0.0`, which means `max_speed = base_max_speed * 0.0 * morale_factor = 0.0`. The ship cannot move at all (the `ship.gd` effective_modifier has a floor of 0.1 for throttle > 0 based on wind point-of-sail, but that multiplies the wind-modified speed, not the ShipManager-set max_speed -- so 0.0 max_speed means 0.0 effective_max).

## 8. Edge Cases and Boundary Behavior

| Scenario | Behavior |
|----------|----------|
| Sail damage exceeds remaining condition | `clampf` ensures condition bottoms at 0.0. No underflow. |
| Sail damage when already at 0% | `clampf(0.0 - amount, 0.0, 100.0) = 0.0`. No-op effectively. |
| Repair when sails are at 100% | `missing = 0.0`, method returns 0 immediately, no gold spent. |
| Repair when not docked | `is_docked` check returns 0 immediately. |
| `apply_sail_damage` with negative amount | `clampf(condition - (-amount)) = condition + amount`. Would heal sails. Not possible through current code paths (storm damage is always positive), but no explicit guard exists. |
| Fractional sail_condition (e.g., 72.3%) | Works correctly. `ceil(missing)` rounds up for cost calculation, so the player pays for the full percentage point. The condition itself is set to exactly 100.0 on full repair. |

## 9. Data Format

Sail condition is a single float stored as an instance variable on ShipManager. No persistence or serialization is currently implemented.

```gdscript
sail_condition: float  # 0.0 to 100.0, unitless percentage
```

When emitting `ship_repaired` for sails, the section parameter is the string `"sails"` (not a hull section name).

## 10. Configuration and Tuning Guide

| Parameter | Where to Change | Effect of Increase | Effect of Decrease |
|-----------|-----------------|--------------------|--------------------|
| Repair cost (3 gold/%) | `repair_sails()` in ship_manager.gd, line `* 3` | Sail repair becomes more expensive; players may sail at reduced speed longer. | Sail repair is cheap; storms have less economic consequence. |
| Storm sail damage range (5-15%) | `_on_weather_event_started()` hardcoded | Storms degrade speed faster; forces more frequent port visits. | Storms barely affect speed; sail repair becomes a low priority. |
| Sail condition max (100.0) | Hardcoded in `repair_sails()` and `apply_sail_damage()` | Would require proportional changes to cost math and display. Not recommended to change from 100.0. | Same concerns apply. |
| `sail_factor` formula | `_apply_modifiers()` in ship_manager.gd | Changing from linear to quadratic (e.g., `(sail_condition / 100.0) ^ 0.5`) would make early damage less punishing and late damage more severe. | A steeper curve (e.g., `^ 2.0`) would make any sail damage severely punishing. |

**Tuning tip:** The current linear sail_factor means every 1% of sail damage costs exactly 1% of max speed. If playtesting shows that players ignore sail damage because 10-15% speed loss feels trivial, consider a non-linear curve or adding a "shredded sails" threshold below which turn speed is also penalized.

## 11. Dependencies

| Dependency | Direction | Nature |
|------------|-----------|--------|
| ShipManager (self) | Owns `sail_condition` | Internal state management |
| `_apply_modifiers()` | Reads `sail_condition` | Converts to `sail_factor` and multiplies into `max_speed` |
| EconomyManager (autoload) | ShipManager reads/writes `gold` | Repair cost payment |
| ship_status.gd (UI) | Reads `ShipManager.sail_condition` | Displays "Sails: X%" label |
| crew_panel.gd (UI) | Reads `ShipManager.sail_condition` | Calculates repair cost, enables/disables repair button |
| Storm system (WeatherManager) | Emits `weather_event_started` | Triggers `apply_sail_damage()` indirectly |

## 12. Known Limitations and Future Work

- **No separate signal for sail damage.** Sail damage during storms piggybacks on the hull damage path. A dedicated `sails_damaged` signal would allow the UI to flash the sails label independently.
- **No sail_condition effect on turning.** Only max speed is affected. Historically, damaged rigging also reduced maneuverability. A `sail_turn_factor` could be added to the modifier chain.
- **No sail types or individual sail tracking.** The system treats all sails as one aggregate. Future work could model mainsail, foresail, and jib separately, each with condition and speed contribution.
- **Linear degradation may be too forgiving.** A ship at 90% sails barely notices. Consider thresholds (e.g., below 50% sails, turn speed is also penalized).
- **No at-sea repair option.** Currently sails can only be repaired at port. A "jury-rig" ability using cargo (cloth, timber) could allow partial at-sea repair at reduced effectiveness.
- **Negative damage is not guarded** (same issue as hull). An explicit `maxf(amount, 0.0)` guard should be added to `apply_sail_damage()`.

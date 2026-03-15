# 41 — Provisions System

## 1. Purpose and Design Intent

Provisions represent the ship's food and water supply, measured in "days remaining." They are the primary timer on sea voyages: every 60 real seconds at sea consumes one day of provisions. When provisions run out, the crew starves -- losing one member every 30 seconds and suffering severe morale penalties.

This creates the game's fundamental tension loop: provisions are consumed at sea, purchased at port, and occupy cargo space (1 ton per day). Every day of provisions carried is a ton of trade goods the player cannot carry. The player must balance carrying enough food to reach the next port against maximizing profitable cargo.

Provisions are a RefCounted object owned by ShipManager, not a scene node. The tick logic (`tick(delta)`) is called by ShipManager's `_process()` only when the ship is at sea. Docking pauses consumption entirely.

## 2. Source Files

| File | Role |
|------|------|
| `systems/ship/provisions.gd` | `Provisions` class -- consumption, restocking, threshold detection |
| `systems/ship/ship_manager.gd` | Calls `provisions.tick(delta)`, `provisions.restock()`, `provisions.setup()`; handles `_tick_starvation()`; syncs `provisions_weight` to EconomyManager |
| `systems/game_events.gd` | `provisions_low` and `provisions_depleted` signals |
| `scenes/ui/ship_status.gd` | Reads `provisions.days_remaining` and `Provisions.LOW_THRESHOLD` for display and color |
| `scenes/ui/crew_panel.gd` | Reads `provisions.days_remaining`, `Provisions.SECONDS_PER_DAY` for detailed display; hosts restock button |

## 3. State Variables

| Name | Type | Range | Default | Location |
|------|------|-------|---------|----------|
| `days_remaining` | float | >= 0.0 (no upper cap) | 30.0 | Provisions |
| `_elapsed` | float | 0.0 to `SECONDS_PER_DAY` | 0.0 | Provisions (internal accumulator) |
| `_low_fired` | bool | true/false | false | Provisions (threshold flag) |
| `_depleted_fired` | bool | true/false | false | Provisions (threshold flag) |
| `_starvation_timer` | float | 0.0 to `STARVATION_INTERVAL` | 0.0 | ShipManager |
| `_starvation_morale_timer` | float | 0.0 to `MORALE_TICK_INTERVAL` | 0.0 | ShipManager |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|------|-------|------|-----------|
| `SECONDS_PER_DAY` | 60.0 | real seconds / game day | 1 minute = 1 day of food. A 30-day supply lasts 30 minutes of sailing. |
| `LOW_THRESHOLD` | 5.0 | days | Warning fires when 5 days remain (~5 minutes of real time). Gives the player time to change course. |
| `RESTOCK_COST_PER_DAY` | 5 | gold / day | Moderate cost; 30 days = 150 gold. |
| `CARGO_PER_DAY` | 1 | ton / day | Each day of provisions weighs 1 ton. 30 days = 30 tons of cargo space used. |
| `STARVATION_INTERVAL` | 30.0 | seconds | One crew member dies every 30 seconds during starvation. On a Sloop with 16 crew, total wipeout takes 480 seconds (8 minutes). |
| Starting provisions | 30.0 | days | Passed to `setup()` from `switch_ship()`. Hardcoded, not derived from ship type. |

## 5. Formulas and Algorithms

### tick(delta) -- consumption at sea

```
if days_remaining <= 0.0:
    return { "low": false, "depleted": false }

_elapsed += delta
if _elapsed >= SECONDS_PER_DAY:
    consumed_days = floor(_elapsed / SECONDS_PER_DAY)
    _elapsed -= consumed_days * SECONDS_PER_DAY
    days_remaining = max(days_remaining - consumed_days, 0.0)

# Threshold checks (one-shot flags)
if days_remaining <= LOW_THRESHOLD and not _low_fired:
    events.low = true
    _low_fired = true

if days_remaining <= 0.0 and not _depleted_fired:
    events.depleted = true
    _depleted_fired = true

return events
```

The `floor(_elapsed / SECONDS_PER_DAY)` handles the case where a very long frame accumulates more than one day's worth of time, though in practice this should not happen with `SECONDS_PER_DAY = 60.0`.

**Worked example -- normal consumption:**
```
days_remaining = 30.0, _elapsed = 0.0, SECONDS_PER_DAY = 60.0

After 60 seconds of at-sea frames (delta accumulates to 60.0):
  _elapsed = 60.0
  _elapsed >= 60.0 → consumed_days = floor(60.0 / 60.0) = 1.0
  _elapsed = 60.0 - 1.0 * 60.0 = 0.0
  days_remaining = max(30.0 - 1.0, 0.0) = 29.0

After another 60 seconds:
  days_remaining = 28.0

...

After 25 minutes (1500 seconds, 25 game days consumed):
  days_remaining = 5.0 → LOW_THRESHOLD check fires
  _low_fired = true
  ShipManager receives events.low = true
  emit provisions_low(5)

After 30 minutes (1800 seconds, 30 game days consumed):
  days_remaining = 0.0 → depleted check fires
  _depleted_fired = true
  ShipManager receives events.depleted = true
  emit provisions_depleted()
```

### Starvation chain (ShipManager._tick_starvation)

Once `provisions.is_depleted()` returns true:

```
Every STARVATION_INTERVAL (30s):
    crew.lose_crew(1)
    emit crew_count_changed(crew.current_crew, crew.max_crew)

Every MORALE_TICK_INTERVAL (10s):
    crew.adjust_morale(-5.0)
    if tier_changed:
        emit crew_morale_changed(crew.current_tier)
```

**Worked example -- starvation on a Sloop:**
```
Starting state: crew = 16, morale = 40.0 (DISGRUNTLED), provisions depleted

t=0s:   Starvation begins
t=10s:  Starvation morale: 40.0 + (-5.0) = 35.0 (DISGRUNTLED)
        Normal morale:      35.0 + (-1.0) = 34.0 (DISGRUNTLED)
t=20s:  Starvation morale: 34.0 + (-5.0) = 29.0 (DISGRUNTLED)
        Normal morale:      29.0 + (-1.0) = 28.0 (DISGRUNTLED)
t=30s:  Crew death: crew = 16 - 1 = 15
        Starvation morale: 28.0 + (-5.0) = 23.0 (MUTINOUS! from DISGRUNTLED)
        Normal morale:      23.0 + (-1.0) = 22.0 (MUTINOUS)
t=40s:  Starvation morale: 22.0 + (-5.0) = 17.0
        Normal morale:      17.0 + (-1.0) = 16.0
t=50s:  Starvation morale: 16.0 + (-5.0) = 11.0
        Normal morale:      11.0 + (-1.0) = 10.0
t=60s:  Crew death: crew = 15 - 1 = 14
        Starvation morale: 10.0 + (-5.0) = 5.0
        Normal morale:      5.0 + (-1.0) = 4.0
t=70s:  Starvation morale: 4.0 + (-5.0) = clamp(-1.0) = 0.0
        Normal morale:      0.0 + (-1.0) = 0.0 (floor)

After t=70s, morale is permanently floored at 0.0 (Mutinous, 0.75x speed).
Crew continues dying every 30s:
t=90s:  crew = 13
t=120s: crew = 12
...
t=480s: crew = 0 (all dead, 8 minutes of starvation)
```

### restock(days_to_buy, gold_available)

```
max_affordable = floor(gold_available / RESTOCK_COST_PER_DAY)
actual = min(days_to_buy, max_affordable)
if actual <= 0.0:
    return 0.0

days_remaining += actual

# Reset flags if thresholds are cleared
if days_remaining > 0.0:
    _depleted_fired = false
if days_remaining > LOW_THRESHOLD:
    _low_fired = false

return actual
```

**Worked example -- restock after depletion:**
```
days_remaining = 0.0, gold = 40, _depleted_fired = true, _low_fired = true

restock(5.0, 40):
  max_affordable = floor(40 / 5) = 8.0
  actual = min(5.0, 8.0) = 5.0
  days_remaining = 0.0 + 5.0 = 5.0
  _depleted_fired = false (days > 0)
  _low_fired = false (days > 5.0? No, 5.0 is not > 5.0)
  Actually: 5.0 > LOW_THRESHOLD (5.0)? → 5.0 > 5.0 = false → _low_fired stays true

  return 5.0

Note: After restocking to exactly 5.0 days, _low_fired remains true.
The provisions_low signal will NOT fire again because _low_fired was not reset.
This is a subtle edge case -- the player gets exactly the threshold amount
but no re-warning.
```

### get_restock_cost(days)

```
return ceil(days) * RESTOCK_COST_PER_DAY
```

**Examples:**
```
get_restock_cost(5.0) = ceil(5.0) * 5 = 5 * 5 = 25 gold
get_restock_cost(2.3) = ceil(2.3) * 5 = 3 * 5 = 15 gold
get_restock_cost(0.1) = ceil(0.1) * 5 = 1 * 5 = 5 gold
```

### Provisions weight sync

Every frame in ShipManager._process():

```
econ.provisions_weight = int(ceil(provisions.days_remaining))
```

**Examples:**
```
days_remaining = 30.0 → provisions_weight = 30 tons
days_remaining = 15.7 → provisions_weight = 16 tons
days_remaining = 0.0  → provisions_weight = 0 tons
days_remaining = 0.1  → provisions_weight = 1 ton
```

This means the EconomyManager always knows how much cargo space provisions occupy, so it can enforce cargo capacity limits correctly.

## 6. Signal Contract

### Emits (via ShipManager)

| Signal | Parameters | When |
|--------|------------|------|
| `GameEvents.provisions_low` | `days_remaining: int` | When `days_remaining` drops to or below `LOW_THRESHOLD` (5.0 days). One-shot: fires once, resets on restock above threshold. |
| `GameEvents.provisions_depleted` | (none) | When `days_remaining` reaches 0.0. One-shot: fires once, resets on restock above 0. |
| `GameEvents.crew_count_changed` | `new_count: int, max_count: int` | Every 30 seconds during starvation (crew death). |
| `GameEvents.crew_morale_changed` | `new_tier: int` | Every 10 seconds during starvation (morale penalty of -5.0 if tier changes). |

### Subscribes

The Provisions class does not subscribe to any signals. It is a passive object whose `tick()` is called by ShipManager.

ShipManager gates `tick()` calls behind `is_docked`:
```
if is_docked:
    return  # no consumption while docked
provisions.tick(delta)
```

## 7. State Machines and Transitions

### Provisions lifecycle

```
  setup(30.0)
       │
       ▼
  ┌─────────────────┐
  │   Stocked        │  days_remaining > LOW_THRESHOLD
  │   (> 5 days)     │
  └────┬─────────────┘
       │ days_remaining <= 5.0
       │ provisions_low signal (one-shot)
       ▼
  ┌─────────────────┐
  │   Low            │  0 < days_remaining <= LOW_THRESHOLD
  │   (1-5 days)     │
  └────┬─────────────┘
       │ days_remaining <= 0.0
       │ provisions_depleted signal (one-shot)
       ▼
  ┌─────────────────┐
  │   Depleted       │  days_remaining = 0.0
  │   (starvation)   │  crew_death every 30s, morale -5/10s
  └────┬─────────────┘
       │ restock()
       ▼
  Back to Stocked or Low depending on amount restocked
```

### One-shot flag behavior

The `_low_fired` and `_depleted_fired` booleans prevent repeated signal emission:

```
                 restock above threshold
_low_fired:     false ───────────────── true (on first crossing)
                  ▲                        │
                  └────────────────────────┘ (restock above LOW_THRESHOLD)

_depleted_fired: false ───────────────── true (on reaching 0)
                  ▲                        │
                  └────────────────────────┘ (restock above 0)
```

## 8. Edge Cases and Boundary Behavior

| Scenario | Behavior |
|----------|----------|
| `tick()` called while docked | Not possible -- ShipManager guards with `if is_docked: return`. |
| `days_remaining` is already 0 at `tick()` entry | Returns immediately with no events (already depleted). |
| Very long frame (> 120s) | `floor(120 / 60) = 2` days consumed in one tick. |
| `days_remaining` is fractional (e.g., 0.3) | Consumption of 1 day: `max(0.3 - 1.0, 0.0) = 0.0`. Depleted. |
| Restock to exactly LOW_THRESHOLD (5.0) | `5.0 > 5.0` is false, so `_low_fired` is NOT reset. No re-warning on next crossing. |
| Restock to 5.01 days | `5.01 > 5.0` is true, `_low_fired` reset. Warning will fire again at 5.0. |
| Restock with 0 gold | `max_affordable = floor(0 / 5) = 0`, `actual = 0`, returns 0.0. |
| Restock with 4 gold (below RESTOCK_COST_PER_DAY) | `max_affordable = floor(4 / 5) = 0`, returns 0.0. Cannot buy even 1 day. |
| Restock unlimited days | No upper cap on `days_remaining`. It can exceed 30, 100, or any value. |
| `provisions_weight` exceeds `cargo_capacity` | Not checked by Provisions or ShipManager. EconomyManager must enforce the cap. |
| `setup()` called with 0.0 starting days | `days_remaining = 0.0`. Depleted signal fires on first tick. Starvation begins immediately. |
| Multiple restocks at same port | Each restock adds to `days_remaining`. Flags reset if thresholds are cleared. |

## 9. Data Format

### Provisions object state

```gdscript
class_name Provisions
extends RefCounted

days_remaining: float    # >= 0.0, no upper bound
_elapsed: float          # internal accumulator, 0.0 to SECONDS_PER_DAY
_low_fired: bool         # one-shot flag for provisions_low signal
_depleted_fired: bool    # one-shot flag for provisions_depleted signal
```

### Tick return value

```gdscript
Dictionary = {
    "low": bool,       # true if provisions_low should be emitted this frame
    "depleted": bool,   # true if provisions_depleted should be emitted this frame
}
```

### EconomyManager integration

```gdscript
econ.provisions_weight: int  # ceil(days_remaining) in tons, synced every frame
```

## 10. Configuration and Tuning Guide

| Parameter | Where to Change | Current Value | Effect of Change |
|-----------|-----------------|---------------|------------------|
| `SECONDS_PER_DAY` | Provisions constant | 60.0 | Lower = faster consumption, shorter voyages; higher = slower burn, more exploration time |
| `LOW_THRESHOLD` | Provisions constant | 5.0 | Higher = earlier warning; lower = less notice before depletion |
| `RESTOCK_COST_PER_DAY` | Provisions constant | 5 gold/day | Higher = provisions are a bigger expense; lower = trivially cheap |
| `CARGO_PER_DAY` | Provisions constant | 1 ton/day | Higher = more cargo tradeoff; lower = provisions barely affect trade capacity |
| `STARVATION_INTERVAL` | ShipManager constant | 30.0s | Shorter = faster crew deaths; longer = more time to reach port |
| Starting days | `switch_ship()` hardcoded `30.0` | 30 days | More starting days = longer first voyage; fewer = more urgency |

### Voyage time budget

With 30 days of provisions and `SECONDS_PER_DAY = 60`:

```
Total sailing time = 30 * 60 = 1800 seconds = 30 minutes
Low warning fires at 5 days remaining = 25 minutes into voyage
Depletion at 30 minutes
First crew death at 30:30
```

### Cargo tradeoff analysis

With `CARGO_PER_DAY = 1`:

| Provisions (days) | Cargo Used (tons) | Remaining Cargo (Sloop/80) | Remaining Cargo (Frigate/200) |
|-------------------:|------------------:|---------------------------:|------------------------------:|
| 10 | 10 | 70 | 190 |
| 20 | 20 | 60 | 180 |
| 30 | 30 | 50 | 170 |
| 50 | 50 | 30 | 150 |

For a Sloop, 30 days of provisions consumes 37.5% of cargo capacity. For a Frigate, only 15%. This makes the provisions/cargo tradeoff much more meaningful for smaller ships.

### Starvation timeline by ship type

| Ship Type | Starting Crew (80%) | Time to Total Wipeout |
|-----------|--------------------:|----------------------:|
| Sloop | 16 | 16 * 30s = 480s = 8 min |
| Brigantine | 32 | 32 * 30s = 960s = 16 min |
| Frigate | 48 | 48 * 30s = 1440s = 24 min |

## 11. Dependencies

| Dependency | Direction | Nature |
|------------|-----------|--------|
| ShipManager (autoload) | Calls `tick()`, `restock()`, `setup()`, `is_depleted()` | Provisions is passive; ShipManager drives all behavior |
| CrewManager (RefCounted) | ShipManager calls `crew.lose_crew()` and `crew.adjust_morale()` during starvation | Starvation effects applied to crew |
| EconomyManager (autoload) | ShipManager writes `provisions_weight` | Cargo space accounting |
| EconomyManager (autoload) | ShipManager reads/writes `gold` for restock cost | Payment for restocking |
| GameEvents (autoload) | ShipManager emits `provisions_low`, `provisions_depleted` | Signal bus |
| ship_status.gd (UI) | Reads `provisions.days_remaining`, `Provisions.LOW_THRESHOLD` | Display and color coding |
| crew_panel.gd (UI) | Reads `provisions.days_remaining`, `Provisions.SECONDS_PER_DAY` | Detailed display and restock button |

## 12. Known Limitations and Future Work

- **No provisions cap.** `days_remaining` can grow without bound. A cap based on `cargo_capacity - current_cargo` should be enforced to prevent players from converting all cargo space to provisions.
- **Consumption rate is constant.** A Sloop with 16 crew eats at the same rate as a Frigate with 48 crew. Scaling consumption by `current_crew / base_crew` would be more realistic and create interesting tradeoffs around crew loss.
- **No spoilage.** Provisions never expire. Carrying 100 days of provisions should eventually lead to spoilage (reduced quality, morale impact).
- **No provision types.** All provisions are generic "days of food." Future work could differentiate between basic rations (cheap, morale-neutral) and luxury provisions (expensive, morale-boosting).
- **`_low_fired` is not reset when restocking to exactly `LOW_THRESHOLD`.** The comparison is `>` not `>=`, so restocking to exactly 5.0 days does not re-enable the warning. This is a minor bug.
- **No at-sea fishing or foraging.** The only way to get provisions is port restocking. Crew-based foraging or fishing mini-games could add depth.
- **Provisions weight is synced every frame.** `_sync_provisions_weight()` runs in `_process()`, writing to EconomyManager every frame. This is technically wasteful since `days_remaining` only changes once per 60 seconds. Syncing only on change would be more efficient.
- **Starting provisions is hardcoded at 30 days.** This should vary by ship type or be configurable. A Frigate should logically start with more provisions for its larger crew.
- **Restock button always buys 5 days.** The UI should offer a "fill up" option or a slider for the desired amount.
- **No visual indicator of cargo space used by provisions.** The player must mentally calculate that their 30 days of provisions are occupying 30 tons. The UI should show this explicitly.

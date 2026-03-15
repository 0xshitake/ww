# 40 — Morale System

## 1. Purpose and Design Intent

Morale is a time-based pressure mechanic. While at sea, morale decays slowly (-1.0 per tick). While docked, it recovers (+2.0 per tick). Starvation accelerates decay dramatically (-5.0 per tick). This creates a natural rhythm: sail out, trade, explore, but return to port before morale drops into penalty tiers.

Morale is divided into four tiers that apply discrete speed multipliers. The tier system (rather than a continuous modifier) creates clear breakpoints the player can feel: dropping from Content to Disgruntled means an immediate 10% speed loss, not a gradual slide. This makes morale management a concrete decision rather than a vague optimization.

The asymmetry between decay rate (-1.0/tick at sea) and recovery rate (+2.0/tick docked) means recovery is faster than decay, rewarding the player for docking even briefly. Combined with the 10-second tick interval, this gives morale changes a deliberate, non-frantic pace.

## 2. Source Files

| File | Role |
|------|------|
| `systems/ship/crew_manager.gd` | Owns `morale`, `current_tier`, `adjust_morale()`, `get_morale_speed_factor()`, `_calculate_tier()`, tier constants |
| `systems/ship/ship_manager.gd` | `_tick_morale()` accumulates delta and calls `adjust_morale()`; `_tick_starvation()` applies extra morale penalty; `MORALE_TICK_INTERVAL` constant |
| `systems/game_events.gd` | `crew_morale_changed` signal |
| `scenes/ui/ship_status.gd` | Reads tier name and applies color coding |
| `scenes/ui/crew_panel.gd` | Reads `morale` float value for progress bar and tier name for label |

## 3. State Variables

| Name | Type | Range | Default | Location |
|------|------|-------|---------|----------|
| `morale` | float | 0.0 to 100.0 | 60.0 | CrewManager |
| `current_tier` | int (MoraleTier) | 0 to 3 | CONTENT (2) | CrewManager |
| `_morale_timer` | float | 0.0 to MORALE_TICK_INTERVAL | 0.0 | ShipManager |
| `_starvation_morale_timer` | float | 0.0 to MORALE_TICK_INTERVAL | 0.0 | ShipManager |
| `is_docked` | bool | true/false | false | ShipManager |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|------|-------|------|-----------|
| `MORALE_TICK_INTERVAL` | 10.0 | seconds | One morale adjustment every 10 seconds; slow enough to feel gradual, fast enough to matter on longer voyages |
| At-sea decay rate | -1.0 | morale points/tick | 1 point every 10 seconds = 6 points per minute. From 60 (Content), takes ~100s to hit Disgruntled (50). |
| Docked recovery rate | +2.0 | morale points/tick | Twice the decay rate. From 0 (Mutinous), takes ~500s (8.3 min) to fully recover to 100. |
| Starvation morale penalty | -5.0 | morale points/tick | 5x the normal decay rate. Combined with the regular -1.0 at-sea decay, total is -6.0/tick during starvation. |

### Morale tier definitions

| Tier Name | Enum | Lower Bound | Upper Bound | Speed Factor | Color (ship_status) | Color (crew_panel bar) |
|-----------|------|-------------|-------------|--------------|----------------------|------------------------|
| Mutinous | 0 | 0 | 24 | 0.75 | Red (0.9, 0.2, 0.2) | Red (0.9, 0.2, 0.2) |
| Disgruntled | 1 | 25 | 49 | 0.90 | Yellow (0.9, 0.7, 0.2) | Yellow (0.9, 0.7, 0.2) |
| Content | 2 | 50 | 74 | 1.00 | White (0.9, 0.9, 0.9) | Blue (0.4, 0.6, 0.8) |
| High Spirits | 3 | 75 | 100 | 1.00 | Green (0.3, 0.85, 0.3) | Green (0.3, 0.85, 0.3) |

## 5. Formulas and Algorithms

### _tick_morale(delta)

```
_morale_timer += delta
if _morale_timer < MORALE_TICK_INTERVAL:
    return

_morale_timer -= MORALE_TICK_INTERVAL    # accumulator drain, not reset

amount = +2.0 if is_docked else -1.0
tier_changed = crew.adjust_morale(amount)
if tier_changed:
    emit crew_morale_changed(crew.current_tier)
```

The accumulator pattern (`-= MORALE_TICK_INTERVAL` rather than `= 0.0`) ensures ticks are evenly spaced regardless of frame rate variation. If a frame takes longer than one tick interval, only one tick fires (no catch-up).

### adjust_morale(amount)

```
old_tier = current_tier
morale = clamp(morale + amount, 0.0, 100.0)
current_tier = _calculate_tier(morale)
return current_tier != old_tier
```

### get_morale_speed_factor()

```
match current_tier:
    MUTINOUS:    return 0.75
    DISGRUNTLED: return 0.90
    _:           return 1.0
```

### Starvation morale penalty (_tick_starvation)

When provisions are depleted (`days_remaining <= 0`), a separate starvation morale timer runs in parallel with the normal morale timer:

```
if not provisions.is_depleted():
    _starvation_morale_timer = 0.0    # reset when not starving
    return

_starvation_morale_timer += delta
if _starvation_morale_timer >= MORALE_TICK_INTERVAL:
    _starvation_morale_timer -= MORALE_TICK_INTERVAL
    tier_changed = crew.adjust_morale(-5.0)
    if tier_changed:
        emit crew_morale_changed(crew.current_tier)
```

This starvation penalty **stacks** with the normal at-sea decay. During starvation at sea, morale changes per tick are:
- Normal tick: -1.0
- Starvation tick: -5.0
- Total effective: -6.0 per 10 seconds

However, the two timers are independent accumulators, so they may not fire on the same frame. Over time, the average combined rate is -6.0 per 10 seconds.

### Worked example -- voyage from port to port

```
Start: morale = 60.0, tier = CONTENT, docked

Depart port:
  is_docked = false
  _morale_timer = 0.0

t=10s:  morale = 60.0 + (-1.0) = 59.0  (CONTENT, no signal)
t=20s:  morale = 59.0 + (-1.0) = 58.0  (CONTENT)
t=30s:  morale = 58.0 + (-1.0) = 57.0  (CONTENT)
...
t=100s: morale = 50.0 + (-1.0) = 49.0  (DISGRUNTLED! tier changed)
        emit crew_morale_changed(DISGRUNTLED)
        Speed factor drops from 1.0 to 0.9

t=110s: morale = 49.0 + (-1.0) = 48.0  (DISGRUNTLED, no signal)
...

Arrive at port at t=150s:
  is_docked = true
  morale = 44.0 (DISGRUNTLED)

t=160s: morale = 44.0 + (+2.0) = 46.0  (DISGRUNTLED)
t=170s: morale = 46.0 + (+2.0) = 48.0  (DISGRUNTLED)
t=180s: morale = 48.0 + (+2.0) = 50.0  (CONTENT! tier changed)
        emit crew_morale_changed(CONTENT)
        Speed factor returns to 1.0

Summary:
  100 seconds at sea to drop from Content to Disgruntled
  30 seconds docked to recover from Disgruntled to Content
```

### Worked example -- starvation spiral

```
Start: morale = 40.0, tier = DISGRUNTLED, at sea, provisions depleted

t=10s:
  Normal tick: morale = 40.0 + (-1.0) = 39.0  (DISGRUNTLED)
  Starvation tick: morale = 39.0 + (-5.0) = 34.0  (DISGRUNTLED)

t=20s:
  Normal tick: morale = 34.0 + (-1.0) = 33.0  (DISGRUNTLED)
  Starvation tick: morale = 33.0 + (-5.0) = 28.0  (DISGRUNTLED)

t=30s:
  Normal tick: morale = 28.0 + (-1.0) = 27.0  (DISGRUNTLED)
  Starvation tick: morale = 27.0 + (-5.0) = 22.0  (MUTINOUS! tier changed)
  emit crew_morale_changed(MUTINOUS)
  Speed factor drops from 0.9 to 0.75

t=40s:
  Normal tick: morale = 22.0 + (-1.0) = 21.0  (MUTINOUS)
  Starvation tick: morale = 21.0 + (-5.0) = 16.0  (MUTINOUS)

...starvation also kills 1 crew every 30s (see spec 41)

t=70s: (7 ticks from start)
  morale = clamp(4.0 - 6.0, 0.0, 100.0) = 0.0  (MUTINOUS, floored)
  Morale cannot drop below 0.0
```

### Worked example -- full recovery from Mutinous while docked

```
Start: morale = 0.0, tier = MUTINOUS, docked

Ticks needed to reach each tier:
  0.0 → 25.0 (DISGRUNTLED):  ceil(25 / 2.0) = 13 ticks = 130 seconds
  25.0 → 50.0 (CONTENT):     ceil(25 / 2.0) = 13 ticks = 130 seconds
  50.0 → 75.0 (HIGH SPIRITS): ceil(25 / 2.0) = 13 ticks = 130 seconds
  75.0 → 100.0:              ceil(25 / 2.0) = 13 ticks = 130 seconds

Total: 0 → 100 = 50 ticks = 500 seconds = 8 minutes 20 seconds
```

### Time-to-crisis table (at sea, starting from 60.0 morale, no starvation)

| Morale Target | Ticks | Time |
|---------------|-------|------|
| 50 (Content/Disgruntled boundary) | 10 | 100s (1m 40s) |
| 25 (Disgruntled/Mutinous boundary) | 35 | 350s (5m 50s) |
| 0 (floor) | 60 | 600s (10m 0s) |

## 6. Signal Contract

### Emits

| Signal | Parameters | When |
|--------|------------|------|
| `GameEvents.crew_morale_changed` | `new_tier: int` | When `adjust_morale()` returns `true` (tier boundary crossed). Only fires on tier change, not every tick. |

### Subscribes (via ShipManager)

| Signal | Handler | Effect |
|--------|---------|--------|
| `GameEvents.player_docked` | `_on_player_docked` | Sets `is_docked = true`; morale starts recovering +2.0/tick. |
| `GameEvents.player_departed` | `_on_player_departed` | Sets `is_docked = false`; morale starts decaying -1.0/tick. |

## 7. State Machines and Transitions

### Morale state machine

```
                        adjust(+amount)
  ┌──────────┐         when morale >= 75         ┌──────────────┐
  │ Content  │ ──────────────────────────────────►│ High Spirits │
  │ (50-74)  │ ◄──────────────────────────────── │   (75-100)   │
  └────┬─────┘   adjust(-amount) when morale < 75└──────────────┘
       │                                                ▲
       │ morale < 50                                    │ morale >= 75
       ▼                                                │
  ┌────────────┐                                        │
  │ Disgruntled│────────────────────────────────────────┘
  │  (25-49)   │   (requires passing through Content)
  └────┬───────┘
       │ morale < 25
       ▼
  ┌───────────┐
  │ Mutinous  │
  │  (0-24)   │
  └───────────┘
```

Transitions always move one tier at a time per `adjust_morale()` call because each call changes morale by a fixed amount (1, 2, or 5 points) that is smaller than the tier width (25 points). A single `adjust_morale(-5.0)` call will never skip a tier, but it can cross a boundary.

### Morale context state

```
           player_docked
  ┌──────┐ ──────────► ┌────────┐
  │At Sea│             │ Docked │
  │-1/tick│ ◄────────── │+2/tick │
  └──┬───┘ player_departed └────────┘
     │
     │ provisions_depleted
     ▼
  ┌──────────────┐
  │At Sea (Starving)│
  │-1/tick (normal) │
  │-5/tick (starve) │
  └─────────────────┘
```

## 8. Edge Cases and Boundary Behavior

| Scenario | Behavior |
|----------|----------|
| Morale at 100.0, docked, +2.0 tick | `clamp(102.0, 0.0, 100.0) = 100.0`. No change, no tier change signal. |
| Morale at 0.0, at sea, -1.0 tick | `clamp(-1.0, 0.0, 100.0) = 0.0`. No change, no tier change signal. |
| Morale at exactly 50.0, -1.0 tick | `morale = 49.0`. Tier changes from CONTENT to DISGRUNTLED. Signal fires. Speed factor drops to 0.9. |
| Morale at exactly 25.0, -1.0 tick | `morale = 24.0`. Tier changes from DISGRUNTLED to MUTINOUS. Signal fires. Speed factor drops to 0.75. |
| Dock immediately after departing (same frame) | Technically possible. `is_docked` flips true, next tick gives +2.0. No issue. |
| Very long frame (e.g., 30s during a lag spike) | `_morale_timer` accumulates 30s but only fires one tick (not three). Some morale decay/recovery is lost. This is by design -- the accumulator subtracts `MORALE_TICK_INTERVAL` once, not `floor(timer / interval)` times. |
| Starvation begins mid-tick | `_starvation_morale_timer` starts accumulating from 0.0. First starvation penalty fires after a full 10s of starvation, not retroactively. |
| Starvation ends (restock while depleted) | `_starvation_morale_timer` is reset to 0.0 on the next `_tick_starvation()` call because `provisions.is_depleted()` returns false. |
| Both normal and starvation ticks fire on the same frame | Both call `adjust_morale()` sequentially. Morale drops by 6.0 total. If the first call causes a tier change, the signal fires. If the second call also causes a tier change (crossing two boundaries in one frame), the signal fires again. |

## 9. Data Format

### Tier signal payload

The `crew_morale_changed` signal carries a single `int` parameter: the new tier value from the `MoraleTier` enum.

```
0 = MUTINOUS
1 = DISGRUNTLED
2 = CONTENT
3 = HIGH_SPIRITS
```

UI code uses `CrewManager.MoraleTier.HIGH_SPIRITS` etc. for match statements.

### Morale bar display (crew_panel.gd)

```
Bar: ProgressBar with max_value=100.0, value=morale (raw float)
Label: "TierName (morale)" e.g., "Content (60)"
```

### Morale tier display (ship_status.gd)

```
Label: "Morale: TierName" e.g., "Morale: Content"
Color: themed per tier (see table in Section 4)
```

## 10. Configuration and Tuning Guide

| Parameter | Where to Change | Current Value | Effect of Change |
|-----------|-----------------|---------------|------------------|
| `MORALE_TICK_INTERVAL` | ShipManager constant | 10.0s | Shorter = faster morale changes, more urgency; longer = more relaxed pacing |
| At-sea decay | `_tick_morale()` hardcoded `-1.0` | -1.0/tick | Higher magnitude = shorter safe sailing time; lower = more exploration before penalties |
| Docked recovery | `_tick_morale()` hardcoded `+2.0` | +2.0/tick | Higher = faster recovery, shorter port stays needed; lower = docking costs more time |
| Starvation penalty | `_tick_starvation()` hardcoded `-5.0` | -5.0/tick | Higher = faster spiral into Mutinous; lower = more forgiving starvation |
| Tier thresholds | `_calculate_tier()` and `MORALE_TIER_THRESHOLDS` | [0, 25, 50, 75] | Narrower tiers = more frequent tier changes; wider = more stable tiers |
| Speed factors | `get_morale_speed_factor()` | Mutinous=0.75, Disgruntled=0.9 | Harsher penalties make morale more consequential |
| Starting morale | `setup()` hardcoded `60.0` | 60.0 | Higher = more buffer before first penalty; lower = starts closer to Disgruntled |

### Tuning scenarios

**"Morale feels irrelevant"** -- players never drop below Content:
- Increase at-sea decay from -1.0 to -2.0 (halves safe sailing time from 100s to 50s)
- Or increase tick interval from 10s to 5s (same effect via frequency)
- Or lower starting morale from 60 to 52 (less buffer)

**"Morale is too punishing"** -- players spend too much time docked:
- Decrease at-sea decay from -1.0 to -0.5
- Or increase docked recovery from +2.0 to +3.0
- Or change Disgruntled speed factor from 0.9 to 0.95

**"Starvation spiral is too fast"** -- players cannot recover:
- Decrease starvation penalty from -5.0 to -3.0
- Or increase docked recovery (but this also makes non-starvation recovery faster)

## 11. Dependencies

| Dependency | Direction | Nature |
|------------|-----------|--------|
| CrewManager (RefCounted) | Owns morale state | `morale`, `current_tier`, `adjust_morale()`, `get_morale_speed_factor()` |
| ShipManager (autoload) | Drives morale ticks | `_tick_morale()` and `_tick_starvation()` in `_process()` |
| Provisions (RefCounted) | `is_depleted()` gates starvation penalty | If provisions run out, starvation morale penalty begins |
| `_apply_modifiers()` | Reads `get_morale_speed_factor()` | Morale factor multiplied into `max_speed` and `acceleration` |
| GameEvents (autoload) | Signal bus | `crew_morale_changed` emitted on tier change |
| ship_status.gd (UI) | Reads `current_tier` | Color-coded morale label |
| crew_panel.gd (UI) | Reads `morale` and `current_tier` | Progress bar and tier label |

## 12. Known Limitations and Future Work

- **No positive morale events.** Morale only decays or recovers. Future work should add positive events (completing quests, visiting new ports, good trades) that boost morale.
- **High Spirits has no bonus over Content.** Both give 1.0x speed. There is no incentive to push morale above 50 except as a buffer. Adding a 1.05x bonus for High Spirits would reward active morale management.
- **No morale effect on crew actions.** Mutinous crew should refuse orders, steal cargo, or demand docking. Currently they just go 25% slower.
- **No event-driven morale changes.** Only time-based ticks. Combat victories, port discoveries, or trade profits should adjust morale.
- **Crew count has no morale effect.** Losing crew to starvation does not reduce morale beyond the starvation penalty itself. Watching crewmates die should be demoralizing.
- **No morale-based UI warnings.** The HUD changes color but there is no popup or logbook entry when morale drops to Disgruntled or Mutinous.
- **Single morale value for entire crew.** In reality, officers and crew might have different morale. Future work could model officer satisfaction separately.
- **Starvation penalty stacks additively with normal decay.** This means the effective rate is -6.0/tick, which is severe. If the starvation penalty was meant to replace normal decay rather than stack, this is a bug. Current behavior matches the code.
- **Long frame drops can lose morale ticks.** The accumulator drains one interval per frame, so a 30-second lag spike processes only one tick instead of three. This is conservative (prevents morale from cratering during load screens) but inconsistent with real time.

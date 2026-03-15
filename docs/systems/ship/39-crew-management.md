# 39 — Crew Management

## 1. Purpose and Design Intent

CrewManager tracks the ship's human resources: headcount, named officers, and morale. It is a RefCounted object owned by ShipManager, not an autoload -- this keeps crew state tightly coupled to the ship rather than existing as a global singleton.

The design separates crew into two layers:
1. **Anonymous crew** -- a headcount integer that affects no mechanics directly (yet) but is depleted by starvation. Represents the nameless sailors who keep the ship running.
2. **Named officers** -- an array of dictionaries with name, role, and skill level. Officers provide mechanical bonuses (Navigator skill affects turn speed, Quartermaster skill is defined but unused). They give the crew a personality and future quest hooks.

Morale is a float value that ticks over time and determines a tier (Mutinous/Disgruntled/Content/High Spirits). The tier drives a speed multiplier. Morale management is documented separately in spec 40.

## 2. Source Files

| File | Role |
|------|------|
| `systems/ship/crew_manager.gd` | `CrewManager` class -- all crew state and methods |
| `systems/ship/ship_manager.gd` | Owns the `crew` instance; calls `setup()`, `adjust_morale()`, `lose_crew()`, `get_morale_speed_factor()`, `get_navigator_skill()` |
| `systems/game_events.gd` | `crew_count_changed` and `crew_morale_changed` signals |
| `scenes/ui/ship_status.gd` | Reads `crew.current_crew`, `crew.max_crew`, `crew.get_tier_name()`, `crew.current_tier` |
| `scenes/ui/crew_panel.gd` | Reads `crew.morale`, `crew.get_tier_name()`, `crew.officers` |

## 3. State Variables

| Name | Type | Range | Default | Notes |
|------|------|-------|---------|-------|
| `current_crew` | int | 0 to `max_crew` | `int(max_crew * 0.8)` | Anonymous crew headcount |
| `max_crew` | int | Set by ship type's `crew_capacity` | 0 (before setup) | Maximum crew the ship can carry |
| `morale` | float | 0.0 to 100.0 | 60.0 | Continuous morale value; drives tier calculation |
| `current_tier` | int (MoraleTier enum) | 0 to 3 | `CONTENT` (2) | Cached tier for signal comparison |
| `officers` | Array of Dictionary | 0 to N entries | 2 entries (Navigator, Quartermaster) | Named crew with roles and skills |
| `_rng` | RandomNumberGenerator | N/A | Initialized in `_init()` | Used for officer name and skill generation |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|------|-------|------|-----------|
| Starting crew fraction | 0.8 (80%) | ratio | Ship starts undermanned; creates early incentive to visit ports (once hiring is implemented) |
| Starting morale | 60.0 | morale points | Starts in Content tier (50-74 range); gives room to decline before penalties kick in |
| Starting officers count | 2 | officers | Navigator and Quartermaster; minimum viable officer roster |
| Officer skill range min | 3 | skill points | Worst possible starting officer; below the neutral point of 5 |
| Officer skill range max | 7 | skill points | Best possible starting officer; above the neutral point of 5 |
| Skill neutral point | 5 | skill points | Where navigator bonus = 0% (nav_bonus = 1.0); implicit, not a constant |
| First names pool size | 20 | names | Enough variety to avoid frequent repeats with 2 officers |
| Last names pool size | 20 | names | Combined with first names gives 400 possible full names |

### Morale tier thresholds

| Tier | Enum Value | Lower Bound | Upper Bound | Speed Factor |
|------|------------|-------------|-------------|--------------|
| Mutinous | 0 | 0 | 24 | 0.75 |
| Disgruntled | 1 | 25 | 49 | 0.90 |
| Content | 2 | 50 | 74 | 1.00 |
| High Spirits | 3 | 75 | 100 | 1.00 |

### Officer name pools

**First names (20):**
Alistair, Barnaby, Cedric, Desmond, Edmund, Fletcher, Geoffrey, Horatio, Ignatius, Jasper, Klaus, Lachlan, Malcolm, Nigel, Oswald, Percival, Quentin, Reginald, Sebastian, Thaddeus

**Last names (20):**
Blackwood, Cromwell, Drake, Everett, Fitzroy, Grenville, Hawkins, Ironside, Jarvis, Kensington, Lancaster, Montague, Northcott, Pembroke, Raleigh, Stanton, Trelawney, Underwood, Whitmore, York

## 5. Formulas and Algorithms

### setup(crew_capacity)

```
max_crew = crew_capacity
current_crew = int(max_crew * 0.8)
morale = 60.0
current_tier = _calculate_tier(60.0) → CONTENT
_generate_starting_officers()
```

**Worked example -- Sloop (crew_capacity = 20):**
```
max_crew = 20
current_crew = int(20 * 0.8) = int(16.0) = 16
morale = 60.0
current_tier = CONTENT
Generate 2 officers
```

**Worked example -- Frigate (crew_capacity = 60):**
```
max_crew = 60
current_crew = int(60 * 0.8) = int(48.0) = 48
morale = 60.0
current_tier = CONTENT
Generate 2 officers
```

### _create_officer(role)

```
first = FIRST_NAMES[randi_range(0, 19)]   # uniform random from 20 names
last = LAST_NAMES[randi_range(0, 19)]     # uniform random from 20 names
skill = randi_range(3, 7)                  # uniform random integer 3-7

return { "name": first + " " + last, "role": role, "skill": skill }
```

**Worked example:**
```
RNG picks first index 7 → "Horatio"
RNG picks last index 4 → "Fitzroy"
RNG picks skill → 5

Officer: { "name": "Horatio Fitzroy", "role": "Navigator", "skill": 5 }
```

**Skill distribution:** With `randi_range(3, 7)`, each value has equal probability (20%). Expected value = (3+4+5+6+7)/5 = 5.0.

| Skill | Probability | Nav Bonus (if Navigator) |
|-------|-------------|--------------------------|
| 3 | 20% | 1.0 + (3-5)*0.02 = 0.96 (-4%) |
| 4 | 20% | 1.0 + (4-5)*0.02 = 0.98 (-2%) |
| 5 | 20% | 1.0 + (5-5)*0.02 = 1.00 (0%) |
| 6 | 20% | 1.0 + (6-5)*0.02 = 1.02 (+2%) |
| 7 | 20% | 1.0 + (7-5)*0.02 = 1.04 (+4%) |

### get_navigator_skill()

```
for each officer in officers:
    if officer.role == "Navigator":
        return officer.skill
return 0    # fallback if no Navigator exists
```

Note: the fallback value of 0 would produce `nav_bonus = 1.0 + (0 - 5) * 0.02 = 0.90`, a 10% turn speed penalty. This is more severe than any generated Navigator (minimum skill 3 gives 0.96). The fallback represents a ship with no navigator at all.

### get_quartermaster_skill()

Same pattern as `get_navigator_skill()` but for the "Quartermaster" role. Currently unused in any gameplay formula.

### lose_crew(count)

```
current_crew = max(current_crew - count, 0)
return current_crew > 0    # true if any crew remain
```

**Worked example -- starvation crew loss on Sloop:**
```
current_crew = 3

lose_crew(1):
  current_crew = max(3 - 1, 0) = 2
  return true (crew > 0)

lose_crew(1):
  current_crew = max(2 - 1, 0) = 1
  return true

lose_crew(1):
  current_crew = max(1 - 1, 0) = 0
  return false (no crew remain)
```

### _calculate_tier(value)

```
if value >= 75.0: return HIGH_SPIRITS
elif value >= 50.0: return CONTENT
elif value >= 25.0: return DISGRUNTLED
else: return MUTINOUS
```

Note: Threshold values (75, 50, 25) belong to the tier above them. Morale of exactly 50.0 = CONTENT, not DISGRUNTLED. Morale of exactly 25.0 = DISGRUNTLED, not MUTINOUS.

## 6. Signal Contract

### Emits (via ShipManager)

CrewManager itself does not emit signals. ShipManager emits on its behalf:

| Signal | Parameters | When |
|--------|------------|------|
| `GameEvents.crew_count_changed` | `new_count: int, max_count: int` | After `lose_crew()` during starvation ticks; after `switch_ship()` |
| `GameEvents.crew_morale_changed` | `new_tier: int` | After `adjust_morale()` when the tier changes; after `switch_ship()` |

### Subscribes

CrewManager does not subscribe to any signals. It is a passive data object driven entirely by ShipManager's `_process()` loop.

## 7. State Machines and Transitions

### Morale tier state machine

```
                    morale >= 75
  ┌──────────┐ ─────────────────► ┌──────────────┐
  │ Content  │                    │ High Spirits │
  │ (50-74)  │ ◄───────────────── │   (75-100)   │
  └────┬─────┘    morale < 75     └──────────────┘
       │
morale < 50
       │
  ┌────▼──────────┐
  │  Disgruntled  │
  │   (25-49)     │
  └────┬──────────┘
       │
morale < 25
       │
  ┌────▼──────┐
  │ Mutinous  │
  │  (0-24)   │
  └───────────┘
```

Transitions are bidirectional; morale can rise or fall through any adjacent tier. The `adjust_morale()` method returns `true` only when the tier changes, which gates the `crew_morale_changed` signal emission.

### Crew headcount lifecycle

```
  setup(capacity)
       │
       ▼
  current_crew = 80% of max
       │
       │ lose_crew(1)  ← starvation
       ▼
  current_crew decrements
       │
       │ (repeated)
       ▼
  current_crew = 0 (no crew remain)
```

There is no way to increase crew currently. Once crew are lost, they are gone until `switch_ship()` resets everything.

## 8. Edge Cases and Boundary Behavior

| Scenario | Behavior |
|----------|----------|
| `setup(0)` -- zero crew capacity | `max_crew = 0`, `current_crew = int(0 * 0.8) = 0`. Officers are still generated. Morale ticks still occur. |
| `setup(1)` -- minimum crew | `current_crew = int(1 * 0.8) = int(0.8) = 0`. Ship starts with 0 crew out of max 1. |
| `setup(2)` -- two crew | `current_crew = int(2 * 0.8) = int(1.6) = 1`. Ship has 1 crew. |
| `lose_crew()` when `current_crew = 0` | `max(0 - 1, 0) = 0`. Returns `false`. No negative crew. |
| `lose_crew(5)` when `current_crew = 3` | `max(3 - 5, 0) = 0`. Crew goes to 0 in one call, not -2. Returns `false`. |
| Morale at exactly 25.0 | `_calculate_tier(25.0)` returns `DISGRUNTLED` (the `>= 25.0` check matches). |
| Morale at exactly 0.0 | `_calculate_tier(0.0)` returns `MUTINOUS`. |
| Morale at exactly 100.0 | `_calculate_tier(100.0)` returns `HIGH_SPIRITS`. |
| Duplicate officer names | Possible. RNG could pick the same first+last combination for both officers. No uniqueness check exists. |
| Navigator with skill 0 (fallback) | Returns skill 0 if no Navigator exists. `nav_bonus = 1.0 + (0-5)*0.02 = 0.90`. Turn speed reduced by 10%. |

## 9. Data Format

### Officer dictionary

```gdscript
{
    "name": String,    # "FirstName LastName", e.g., "Horatio Fitzroy"
    "role": String,    # "Navigator" or "Quartermaster"
    "skill": int,      # 3 to 7 (at generation; no mechanism to change)
}
```

### Officers array

```gdscript
officers: Array = [
    { "name": "Horatio Fitzroy", "role": "Navigator", "skill": 5 },
    { "name": "Cedric Pembroke", "role": "Quartermaster", "skill": 4 },
]
```

### Morale tier enum

```gdscript
enum MoraleTier { MUTINOUS = 0, DISGRUNTLED = 1, CONTENT = 2, HIGH_SPIRITS = 3 }
```

### Tier name lookup

```gdscript
const MORALE_TIER_NAMES: Dictionary = {
    0: "Mutinous",
    1: "Disgruntled",
    2: "Content",
    3: "High Spirits",
}
```

## 10. Configuration and Tuning Guide

| Parameter | Where to Change | Current Value | Effect of Change |
|-----------|-----------------|---------------|------------------|
| Starting crew fraction | `setup()` hardcoded `0.8` | 80% | Higher = more crew buffer against starvation; lower = more urgency to hire |
| Starting morale | `setup()` hardcoded `60.0` | 60 (Content) | Higher starting morale gives more buffer; lower starts closer to Disgruntled |
| Skill range (3-7) | `_create_officer()` hardcoded | 3-7 | Wider range = more RNG impact on gameplay; narrower = more consistent starts |
| Number of starting officers | `_generate_starting_officers()` hardcoded | 2 | More officers = more bonuses; fewer = more reliance on base stats |
| Name pool size | `FIRST_NAMES`, `LAST_NAMES` arrays | 20 each | Larger pools reduce name collisions; smaller pools give a more intimate feel |
| Speed factors per tier | `get_morale_speed_factor()` | Mutinous=0.75, Disgruntled=0.9, Content/High=1.0 | Harsher penalties make morale management more critical |
| Tier threshold values | `MORALE_TIER_THRESHOLDS` and `_calculate_tier()` | [0, 25, 50, 75] | Changing thresholds shifts how long each tier lasts during decay/recovery |

**Tuning tip:** The current system has no reward for High Spirits over Content -- both give 1.0x speed. Consider adding a bonus for High Spirits (e.g., 1.05x speed, reduced provision consumption, or trade price bonuses) to incentivize active morale management rather than just avoiding penalties.

## 11. Dependencies

| Dependency | Direction | Nature |
|------------|-----------|--------|
| ShipManager (autoload) | Owns `crew` instance | Creates CrewManager in `_ready()`, calls all methods |
| ShipStats (Resource) | Provides `crew_capacity` | Passed to `setup()` during `switch_ship()` |
| ship.gd (CharacterBody2D) | Receives modified `turn_speed` | Via ShipManager's `_apply_modifiers()` using `get_navigator_skill()` |
| ship_status.gd (UI) | Reads crew state | Polls `current_crew`, `max_crew`, `get_tier_name()`, `current_tier` every frame |
| crew_panel.gd (UI) | Reads crew state | Polls `morale`, `get_tier_name()`, `officers` when visible |

## 12. Known Limitations and Future Work

- **No crew hiring.** Lost crew cannot be replaced. A hire mechanic at ports is essential for long-term gameplay.
- **No crew death from combat.** Only starvation removes crew. Future combat should cause crew casualties.
- **Officers cannot be replaced, upgraded, or dismissed.** Once generated, officers are permanent until `switch_ship()` regenerates them.
- **Officer skill is static.** No experience or leveling system. Officers with skill 3 remain at skill 3 forever.
- **Quartermaster skill is unused.** `get_quartermaster_skill()` exists but no formula references it. Future work could tie it to trade price bonuses or crew morale recovery rate.
- **No crew capacity effect on gameplay.** Having more or fewer crew than needed has no mechanical consequence. A "minimum crew" threshold below which the ship handles poorly would add depth.
- **Duplicate officer names are possible.** No uniqueness check on name generation. With 400 combinations and only 2 officers, this is rare but should be prevented.
- **No officer role variety.** Only Navigator and Quartermaster exist. Future roles could include Bosun (hull repair speed), Surgeon (crew survival), Lookout (exploration range), etc.
- **CrewManager is RefCounted, not Node.** It cannot participate in the scene tree or use signals/timers directly. All timing is handled by ShipManager's `_process()`. This is intentional but limits future extensibility if crew needs its own ticking behavior.

# 37 — Ship Types

## 1. Purpose and Design Intent

Ship types define the base statistical profile of the player's vessel. Each type represents a distinct gameplay archetype -- speed vs. cargo vs. durability -- creating meaningful trade-offs when the player upgrades or switches ships. The type system is intentionally simple: a flat dictionary of ShipStats resources, no inheritance hierarchy, no component composition. This keeps the ship type as pure data that flows into the modifier chain.

Three ship types are defined at launch, covering the design space from nimble scout (Sloop) to balanced trader (Brigantine) to heavy hauler (Frigate). The system supports adding new types by appending entries to `_define_ship_types()` or by loading `.tres` resource files.

## 2. Source Files

| File | Role |
|------|------|
| `systems/ship/ship_stats.gd` | `ShipStats` Resource class with `@export` properties |
| `systems/ship/ship_manager.gd` | `_define_ship_types()` populates `ship_types` dictionary; `switch_ship()` applies a type |
| `scenes/ui/crew_panel.gd` | Reads `current_stats.ship_type` and `current_stats.description` for display |
| `scenes/ui/ship_status.gd` | Reads `current_stats.ship_type` for header label |

## 3. State Variables

### ShipStats Resource (per-type data)

| Name | Type | Range | Default | Notes |
|------|------|-------|---------|-------|
| `ship_type` | String | Any | `""` | Display name and dictionary key |
| `max_speed` | float | > 0.0 | 0.0 | Pixels per second base top speed |
| `acceleration` | float | > 0.0 | 0.0 | Pixels per second squared |
| `turn_speed` | float | > 0.0 | 0.0 | Radians per second base turn rate |
| `cargo_capacity` | int | > 0 | 0 | Tons of cargo the ship can carry |
| `hull_max` | float | > 0.0 | 0.0 | Total HP across all four hull sections |
| `crew_capacity` | int | > 0 | 0 | Maximum crew headcount |
| `description` | String | Any | `""` | Flavor text shown in crew panel |

### ShipManager (runtime type state)

| Name | Type | Range | Default | Notes |
|------|------|-------|---------|-------|
| `ship_types` | Dictionary (String -> ShipStats) | 3 entries at launch | `{}` | Populated in `_ready()` |
| `current_stats` | ShipStats | Reference to one entry | null | Set by `switch_ship()` |
| `base_max_speed` | float | Copied from `current_stats.max_speed` | 0.0 | Unmodified base for modifier chain |
| `base_acceleration` | float | Copied from `current_stats.acceleration` | 0.0 | Unmodified base for modifier chain |
| `base_turn_speed` | float | Copied from `current_stats.turn_speed` | 0.0 | Unmodified base for modifier chain |

## 4. Constants and Magic Numbers

### Ship type definitions

| Property | Sloop | Brigantine | Frigate | Unit |
|----------|-------|------------|---------|------|
| `max_speed` | 250.0 | 200.0 | 160.0 | px/s |
| `acceleration` | 120.0 | 80.0 | 50.0 | px/s^2 |
| `turn_speed` | 2.0 | 1.2 | 0.8 | rad/s |
| `cargo_capacity` | 80 | 150 | 200 | tons |
| `hull_max` | 100.0 | 180.0 | 300.0 | HP |
| `crew_capacity` | 20 | 40 | 60 | crew |

| Derived Value | Sloop | Brigantine | Frigate | Formula |
|---------------|-------|------------|---------|---------|
| `section_max` | 25.0 | 45.0 | 75.0 | `hull_max / 4.0` |
| Starting crew (80%) | 16 | 32 | 48 | `int(crew_capacity * 0.8)` |

### Design ratios

| Ratio | Sloop | Brigantine | Frigate | Observation |
|-------|-------|------------|---------|-------------|
| Speed / Cargo | 3.13 | 1.33 | 0.80 | Sloop optimized for speed, Frigate for cargo |
| Hull / Cargo | 1.25 | 1.20 | 1.50 | Frigate gets disproportionately more hull per ton |
| Speed / Turn | 125 | 167 | 200 | Frigate has worst speed-to-turn ratio (feels sluggish) |

## 5. Formulas and Algorithms

### switch_ship(type_name)

```
1. Look up type_name in ship_types dictionary
2. Set current_stats = ship_types[type_name]
3. Copy base values:
   base_max_speed = current_stats.max_speed
   base_acceleration = current_stats.acceleration
   base_turn_speed = current_stats.turn_speed
4. Reset hull sections:
   section_max = current_stats.hull_max / 4.0
   for each section in [bow, port, starboard, stern]:
       hull_sections[section] = section_max
5. Reset sail_condition = 100.0
6. Setup crew for new capacity:
   crew.setup(current_stats.crew_capacity)
7. Setup provisions:
   provisions.setup(30.0)
8. Reset timers to 0.0
9. Emit initial signals:
   crew_count_changed(crew.current_crew, crew.max_crew)
   crew_morale_changed(crew.current_tier)
```

**Worked example -- switching from Sloop to Brigantine:**
```
Before:
  current_stats.ship_type = "Sloop"
  base_max_speed = 250.0
  section_max = 25.0
  crew.max_crew = 20, crew.current_crew = 16

switch_ship("Brigantine"):
  current_stats = ship_types["Brigantine"]
  base_max_speed = 200.0
  base_acceleration = 80.0
  base_turn_speed = 1.2
  section_max = 180.0 / 4.0 = 45.0
  all hull_sections = 45.0
  sail_condition = 100.0
  crew.setup(40):
    max_crew = 40
    current_crew = int(40 * 0.8) = 32
    morale = 60.0, tier = CONTENT
    officers regenerated
  provisions.setup(30.0):
    days_remaining = 30.0

After:
  Brigantine with 45 HP/section, 32 crew, 30 days provisions
  emit crew_count_changed(32, 40)
  emit crew_morale_changed(CONTENT)
```

### Archetype comparison -- time to cross 10,000 px

Assuming full sails, Content morale, and ignoring wind:
```
Sloop:    10000 / 250 = 40.0 seconds
Brigantine: 10000 / 200 = 50.0 seconds  (+25% slower)
Frigate:  10000 / 160 = 62.5 seconds  (+56% slower)
```

### Archetype comparison -- storms to destroy one section

```
Average storm hull damage = (10 + 25) / 2 = 17.5 HP per storm

Sloop section_max = 25.0:   25.0 / 17.5 = 1.43 storms (often 1 storm kills a section)
Brigantine section_max = 45.0: 45.0 / 17.5 = 2.57 storms
Frigate section_max = 75.0:  75.0 / 17.5 = 4.29 storms
```

## 6. Signal Contract

### Emits (on switch_ship)

| Signal | Parameters | When |
|--------|------------|------|
| `GameEvents.crew_count_changed` | `new_count: int, max_count: int` | After `switch_ship()` resets crew |
| `GameEvents.crew_morale_changed` | `new_tier: int` | After `switch_ship()` resets morale |

### Subscribes

The ship type system does not subscribe to any signals. Type switching is triggered by direct calls to `switch_ship()` (currently only from `_ready()` for initial setup and the F4 debug key for cycling).

## 7. State Machines and Transitions

Ship type is a discrete state with three possible values:

```
         switch_ship("Sloop")
              ┌──────┐
              │ Sloop │
              └──┬───┘
                 │ switch_ship("Brigantine")
              ┌──▼───────┐
              │Brigantine │
              └──┬────────┘
                 │ switch_ship("Frigate")
              ┌──▼─────┐
              │ Frigate │
              └─────────┘
```

Transitions are unrestricted: any type can switch to any other type. There is no cost, cooldown, or prerequisite for switching (the debug cycle is the only current trigger beyond initial setup). Future work should gate type switching behind gold cost, port availability, or quest completion.

On every transition, all ship state is fully reset (hull, sails, crew, provisions). There is no partial state carry-over.

## 8. Edge Cases and Boundary Behavior

| Scenario | Behavior |
|----------|----------|
| `switch_ship()` with unknown type name | `push_warning()` printed, no state change. |
| `switch_ship()` to the current type | Full reset occurs anyway (hull, crew, provisions all reset to defaults). This is a feature during development but may need a guard in production. |
| Ship type dictionary is empty | Cannot happen; `_define_ship_types()` runs in `_ready()` before any `switch_ship()` call. |
| `ShipStats` resource with 0.0 max_speed | Ship would be unable to move. `_apply_modifiers()` would set `_ship_node.max_speed = 0.0`. |
| `ShipStats` resource with 0 crew_capacity | `crew.setup(0)` would set `current_crew = int(0 * 0.8) = 0`, `max_crew = 0`. The morale and provisions systems would still function but crew loss from starvation would immediately hit 0. |

## 9. Data Format

### ShipStats Resource class

```gdscript
class_name ShipStats
extends Resource

@export var ship_type: String
@export var max_speed: float
@export var acceleration: float
@export var turn_speed: float
@export var cargo_capacity: int     # tons
@export var hull_max: float
@export var crew_capacity: int
@export var description: String
```

The `@export` annotations make these properties editable in the Godot Inspector when saved as `.tres` files. Currently, all types are defined in code rather than as resource files.

### ship_types Dictionary

```gdscript
ship_types: Dictionary = {
    "Sloop": ShipStats,
    "Brigantine": ShipStats,
    "Frigate": ShipStats,
}
```

Keys are PascalCase display names, used directly in UI labels.

## 10. Configuration and Tuning Guide

| Parameter | Where to Change | Effect of Increase | Effect of Decrease |
|-----------|-----------------|--------------------|--------------------|
| `max_speed` | `_define_ship_types()` or `.tres` files | Ship feels faster; reduces travel time between ports | Slower travel; may feel punishing on long routes |
| `acceleration` | Same | Ship reaches top speed faster; more responsive controls | Sluggish start; more realistic but potentially frustrating |
| `turn_speed` | Same | Ship rotates faster; easier to navigate narrow passages | Wider turning arcs; requires more planning |
| `cargo_capacity` | Same | More goods per trip; higher profit potential | Fewer goods; more trips needed |
| `hull_max` | Same | More damage absorption; less frequent repair stops | More fragile; storms are deadlier |
| `crew_capacity` | Same | Higher starting crew; more buffer against starvation crew loss | Smaller crew; starvation is more immediately dangerous |

**Adding a new ship type:**
1. Create a new `ShipStats` instance in `_define_ship_types()` or as a `.tres` resource file.
2. Add it to the `ship_types` dictionary with a unique string key.
3. No other code changes are needed -- `switch_ship()`, the modifier chain, and all UI code use the dictionary dynamically.

**Suggested future types and their stat ranges:**
```
Pinnace  (tiny scout):   speed=280, accel=150, turn=2.5, cargo=40, hull=60,  crew=10
Galleon  (heavy trader): speed=140, accel=40,  turn=0.6, cargo=300, hull=400, crew=80
Schooner (fast trader):  speed=230, accel=100, turn=1.8, cargo=120, hull=120, crew=25
```

## 11. Dependencies

| Dependency | Direction | Nature |
|------------|-----------|--------|
| ShipStats (Resource) | ShipManager creates and stores | Pure data class; no logic of its own |
| CrewManager (RefCounted) | ShipManager calls `crew.setup(crew_capacity)` on switch | Crew headcount scales to ship type |
| Provisions (RefCounted) | ShipManager calls `provisions.setup(30.0)` on switch | Fixed 30 days regardless of ship type |
| Hull sections | ShipManager resets from `hull_max` | `section_max = hull_max / 4.0` |
| `_apply_modifiers()` | Reads `base_max_speed`, `base_acceleration`, `base_turn_speed` | Modifier chain starts from type-defined base values |
| ship.gd (CharacterBody2D) | ShipManager writes `max_speed`, `acceleration`, `turn_speed` | Final modified values applied to the ship node each frame |

## 12. Known Limitations and Future Work

- **No ship purchasing or upgrade flow.** `switch_ship()` is only called from `_ready()` and the F4 debug key. A proper shipyard UI at ports is needed.
- **All state resets on type switch.** Switching from a damaged Sloop to a Brigantine gives a fresh, fully-repaired Brigantine. Future implementation should either carry damage proportionally or require repair before switching.
- **Types are defined in code, not data files.** Moving to `.tres` resource files would allow modding and easier tuning without touching code.
- **No ship level or upgrades.** Each type is a fixed stat block. A per-ship upgrade system (better sails, reinforced hull, expanded hold) would add depth.
- **Provisions always start at 30 days regardless of ship type.** Larger ships should logically start with more provisions or have different consumption rates.
- **No crew capacity scaling of provision consumption.** A Frigate with 60 crew eats the same rate as a Sloop with 20 crew. Future work should scale consumption by crew count.
- **cargo_capacity is defined but not enforced in the ship system.** Enforcement happens in EconomyManager. The stat exists here purely as data.
- **description is display-only.** It has no mechanical effect but should be maintained for UI consistency.

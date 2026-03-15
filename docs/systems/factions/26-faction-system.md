# 26 — Faction System

## 1. Purpose and Design Intent

The faction system models the political landscape of the Caribbean during the Age of Sail. Four factions — Spain, England, Netherlands, and Pirates — compete for influence, and the player's actions shift their standing with each. The system is built on two classes: `Faction` (an immutable data container holding identity and rival relationships) and `FactionManager` (an autoload singleton managing runtime reputation state and conflict transmission).

Design principles:

- **Rival relationships create tension.** Helping one faction hurts its rivals. Players cannot befriend everyone simultaneously, forcing meaningful choices.
- **Symmetric rivalry graph.** If A lists B as a rival, B lists A as a rival. The graph is undirected.
- **Factions are data, not behavior.** Factions do not have autonomous behavior (no NPC fleets, no territory control). They are a reputation framework that other systems consume for pricing, quest gating, and narrative flavor.
- **Hardcoded initialization, data-driven consumption.** The four factions and their rivalries are defined in code (`_define_factions`). Systems that consume faction data (economy, quests) reference faction IDs from their own data files.

## 2. Source Files

| File | Role |
|---|---|
| `systems/quests/faction.gd` | `Faction` class (extends Resource). Identity fields, tier constants, tier lookup. |
| `systems/quests/faction_manager.gd` | `FactionManager` autoload. Reputation state, change logic, conflict transmission. |
| `systems/game_events.gd` | Defines `reputation_changed` signal. |

## 3. State Variables

### Faction (Resource, Immutable)

| Name | Type | Range / Domain | Default | Description |
|---|---|---|---|---|
| `id` | `String` | `spain`, `england`, `netherlands`, `pirates` | `""` | Machine-readable faction identifier. |
| `display_name` | `String` | any | `""` | Human-readable name for UI display. |
| `rivals` | `Array[String]` | faction_ids | `[]` | List of rival faction IDs. Used for conflict transmission. |

### FactionManager (Autoload, Mutable)

| Name | Type | Range / Domain | Default | Description |
|---|---|---|---|---|
| `_factions` | `Dictionary` | `String -> Faction` | populated in `_ready()` | All faction resources keyed by `id`. |
| `_reputation` | `Dictionary` | `String -> float` | all values `0.0` | Player's current reputation with each faction. Clamped to [-100, 100]. |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|---|---|---|---|
| `CONFLICT_TRANSMISSION_RATE` | `0.5` | multiplier | Rival penalty = positive reputation gain * 0.5. At 0.5, gaining 20 rep costs 10 per rival. Balances faction progression without making it punitive. |
| `MIN_REPUTATION` | `-100.0` | reputation points | Floor of reputation range. Represents maximum hostility. |
| `MAX_REPUTATION` | `100.0` | reputation points | Ceiling of reputation range. Represents maximum alliance. |
| `STARTING_REPUTATION` | `0.0` | reputation points | All factions begin at Neutral (Tier 3). Player starts with a clean slate. |

## 5. Formulas and Algorithms

### 5.1 Faction Definition (Initialization)

Factions are created in `_define_factions()`, called from `_ready()`:

```
_add_faction("spain",       "Spain",       ["england", "pirates"])
_add_faction("england",     "England",     ["spain", "netherlands"])
_add_faction("netherlands", "Netherlands", ["england", "pirates"])
_add_faction("pirates",     "Pirates",     ["spain", "netherlands"])
```

### 5.2 Rivalry Graph

The rivalry relationships form an undirected graph:

```
    Spain ──────── England
      │  \        / │
      │   \      /  │
      │    \    /   │
      │     \  /    │
      │      \/     │
      │      /\     │
      │     /  \    │
      │    /    \   │
      │   /      \  │
    Pirates ──── Netherlands
```

Adjacency list:

| Faction | Rivals |
|---|---|
| Spain | England, Pirates |
| England | Spain, Netherlands |
| Netherlands | England, Pirates |
| Pirates | Spain, Netherlands |

**Symmetry verification:**
- Spain lists England as rival; England lists Spain as rival. Symmetric.
- Spain lists Pirates as rival; Pirates lists Spain as rival. Symmetric.
- England lists Netherlands as rival; Netherlands lists England as rival. Symmetric.
- Netherlands lists Pirates as rival; Pirates lists Netherlands as rival. Symmetric.

**Non-rival pairs** (no conflict transmission between these):
- Spain and Netherlands
- England and Pirates

This means a player can build reputation with Spain and Netherlands simultaneously (or England and Pirates) without direct conflict transmission between them.

### 5.3 Reputation Initialization

```
_initialize_reputation():
  for faction_id in _factions:
    _reputation[faction_id] = STARTING_REPUTATION  (0.0)
```

All factions start at 0.0, which falls in Tier 3 (Neutral) since `0.0 >= -25.0` (Tier 3 threshold) and `0.0 < 25.0` (Tier 4 threshold).

### 5.4 Faction Lookup API

```
get_reputation(faction_id) -> float:
  return _reputation.get(faction_id, 0.0)

get_tier(faction_id) -> int:
  return Faction.get_tier_for_value(get_reputation(faction_id))

get_tier_name_for(faction_id) -> String:
  return Faction.get_tier_name(get_tier(faction_id))

get_faction(faction_id) -> Faction:
  return _factions.get(faction_id, null)

get_all_faction_ids() -> Array:
  return _factions.keys()
```

**Worked example:** Player has 60.0 reputation with Spain.

1. `get_reputation("spain")` returns `60.0`.
2. `get_tier("spain")` calls `Faction.get_tier_for_value(60.0)`:
   - Walk thresholds from index 7 down: `90.0` (60 < 90, skip), `75.0` (60 < 75, skip), `50.0` (60 >= 50, return 5).
   - Tier = 5.
3. `get_tier_name_for("spain")` calls `Faction.get_tier_name(5)` returns `"Friendly"`.

## 6. Signal Contract

### Signals Emitted

| Signal | Arguments | When |
|---|---|---|
| `reputation_changed` | `faction_id: String, old_tier: int, new_tier: int` | Emitted by `change_reputation()` or `_apply_rival_penalty()` when the reputation value crosses a tier boundary. Only fires on tier change, not on every reputation modification. |

### Signals Subscribed

FactionManager does not subscribe to any signals. It is a passive service called by QuestManager and consumed by EconomyManager.

### Signal Consumers

| System | Signal | Reaction |
|---|---|---|
| `EconomyManager` | `reputation_changed` | Updates `reputation_modifier` on all ports belonging to the affected faction. Refreshes prices at current port. |
| `QuestJournal` | `reputation_changed` | Shows notification with new tier name. Refreshes journal faction section if open. |

## 7. State Machines and Transitions

The faction system itself does not have a state machine. Reputation is a continuous value, and tiers are a derived property. See spec 27 for the tier system.

### Initialization Sequence

```
_ready():
  1. _define_factions()     — creates 4 Faction resources, stores in _factions
  2. _initialize_reputation() — sets all values to STARTING_REPUTATION (0.0)
```

Both steps complete synchronously before any signals can be processed.

## 8. Edge Cases and Boundary Behavior

| Scenario | Behavior |
|---|---|
| `change_reputation()` called with unknown faction_id | `push_warning` logged. No state change. Returns without error. |
| `get_reputation()` called with unknown faction_id | Returns `0.0` (dictionary default). |
| `get_faction()` called with unknown faction_id | Returns `null`. |
| `get_tier()` called with unknown faction_id | Returns tier for value 0.0, which is Tier 3 (Neutral). |
| Faction with empty rivals list | Conflict transmission loop body never executes. Only the primary faction's reputation changes. |
| Rivalry is asymmetric (A lists B, but B doesn't list A) | Not possible with current hardcoded definitions, but if it occurred, conflict transmission would only fire in the direction that lists the other as a rival. |
| All factions at MAX_REPUTATION simultaneously | Not achievable through normal gameplay due to conflict transmission, but the system would clamp all at 100.0 without error. |
| `_add_faction()` called with duplicate id | Later call overwrites earlier entry in `_factions`. `_reputation` is initialized in `_initialize_reputation()` which iterates `_factions`, so only one entry per key. |

## 9. Data Format

### Faction Resource (Runtime)

```
Faction {
  id: "spain",
  display_name: "Spain",
  rivals: ["england", "pirates"]
}
```

### FactionManager State (Runtime)

```
_factions: {
  "spain": Faction(spain),
  "england": Faction(england),
  "netherlands": Faction(netherlands),
  "pirates": Faction(pirates)
}

_reputation: {
  "spain": 0.0,
  "england": 0.0,
  "netherlands": 0.0,
  "pirates": 0.0
}
```

### Rivalry Matrix (for reference)

|  | Spain | England | Netherlands | Pirates |
|---|---|---|---|---|
| **Spain** | — | Rival | — | Rival |
| **England** | Rival | — | Rival | — |
| **Netherlands** | — | Rival | — | Rival |
| **Pirates** | Rival | — | Rival | — |

## 10. Configuration and Tuning Guide

| What to tune | Where | Impact |
|---|---|---|
| Add a new faction | `_define_factions()` in `faction_manager.gd` | Must also add rivalry entries to existing factions if desired. Update `PORT_FACTIONS` in `EconomyManager`. Add quest JSON files referencing new faction. |
| Change rivalry pairs | `_define_factions()` rival arrays | Affects conflict transmission paths. Ensure symmetry (if A rivals B, B should rival A). |
| Adjust starting reputation | `STARTING_REPUTATION` in `faction_manager.gd` | Non-zero start means player begins with pre-existing relationships. Could be used for faction-specific starting scenarios. |
| Per-faction starting reputation | `_initialize_reputation()` | Replace uniform assignment with per-faction values for asymmetric starts (e.g., born in Spain = spain starts at 25). |
| Change reputation bounds | `MIN_REPUTATION`, `MAX_REPUTATION` | Widens or narrows the reputation range. Must also adjust `TIER_THRESHOLDS` to distribute tiers across the new range. |
| Load factions from data file | New JSON or `.tres` format | Move faction definitions from code to data files. Would require a loading pipeline similar to quest loading. |

## 11. Dependencies

| Dependency | Direction | Purpose |
|---|---|---|
| `GameEvents` (autoload) | Emits `reputation_changed` | Only signal emitted by the faction system. |
| `QuestManager` (autoload) | Called by | `change_reputation()` called during quest reward granting. `get_reputation()` called for prerequisite checks. |
| `EconomyManager` (autoload) | Consumed by | Subscribes to `reputation_changed` to update port price modifiers. References `PORT_FACTIONS` mapping. |
| `QuestJournal` (UI) | Consumed by | Reads faction data for journal display. Subscribes to `reputation_changed` for notifications. |

## 12. Known Limitations and Future Work

- **Hardcoded factions.** The four factions and their rivalries are defined in code, not data files. Adding or modifying factions requires code changes.
- **No faction behavior.** Factions are purely a reputation framework. They do not control territory, send ships, declare wars, or take autonomous actions.
- **No multi-level rivalries.** Rivalries are binary (rival or not). There is no concept of mild tension vs. open war.
- **No alliance mechanics.** Two non-rival factions (e.g., Spain and Netherlands) have no positive coupling. Helping one does not help the other.
- **No decay toward neutral.** Reputation is permanent. There is no drift toward 0 over time, which could model fading goodwill or grudges.
- **No faction events.** Wars, truces, trade agreements, or other political events that would shift the rivalry graph are not implemented.
- **No per-port faction control changes.** Ports are permanently assigned to factions via `PORT_FACTIONS` in EconomyManager. Conquest or political events cannot reassign them.
- **No faction-specific dialogue or NPC behavior.** Factions affect prices and quest availability but do not change NPC dialogue, port services, or visual presentation.

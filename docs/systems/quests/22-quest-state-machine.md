# 22 — Quest State Machine

## 1. Purpose and Design Intent

The quest state machine governs the lifecycle of every quest from the moment it enters the player's awareness to its final resolution. It is deliberately simple: four states, two transitions, and a default-absent convention that avoids initializing state for quests the player has never touched. This keeps the runtime dictionaries small and makes save/load trivial (only store quests that have left the default state).

The state machine is designed so that:

- Forward-only transitions prevent quests from reverting to earlier states.
- The `FAILED` state is reserved but unimplemented, keeping the enum future-proof.
- Absence from the state dictionary is itself a valid state (AVAILABLE), avoiding the need to pre-populate state for every loaded quest.

## 2. Source Files

| File | Role |
|---|---|
| `systems/quests/quest_manager.gd` | Defines `enum QuestState`, owns `_quest_states` and `_quest_progress` dictionaries, enforces all transitions. |
| `systems/quests/quest_definition.gd` | Holds prerequisites that gate the AVAILABLE state. |

## 3. State Variables

| Name | Type | Range / Domain | Default | Description |
|---|---|---|---|---|
| `_quest_states` | `Dictionary` | `String -> QuestState (0-3)` | `{}` | Maps quest_id to its current state. Only contains quests that have been accepted, completed, or failed. |
| `_quest_progress` | `Dictionary` | `String -> Dictionary` | `{}` | Maps quest_id to its objective progress. Inner dict: `objective_id -> int`. Only exists for ACTIVE quests. |

### QuestState Enum Values

| Name | Integer Value | Meaning |
|---|---|---|
| `AVAILABLE` | `0` | Quest can be offered to the player (also the implicit state when absent from `_quest_states`). |
| `ACTIVE` | `1` | Player has accepted the quest. Objectives are being tracked. |
| `COMPLETED` | `2` | All objectives fulfilled. Rewards granted. Terminal state. |
| `FAILED` | `3` | Quest failed. Terminal state. (Reserved, no code path currently reaches this.) |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|---|---|---|---|
| `QuestState.AVAILABLE` | `0` | enum | Default return value of `get_state()` when quest_id is absent from `_quest_states`. Using 0 (the first enum value) as the implicit default allows the dictionary to remain sparse. |
| `QuestState.ACTIVE` | `1` | enum | Active quests have progress tracked in `_quest_progress`. |
| `QuestState.COMPLETED` | `2` | enum | Terminal. Rewards have been granted. Quest cannot be re-accepted. |
| `QuestState.FAILED` | `3` | enum | Terminal. Reserved for future failure conditions. |

## 5. Formulas and Algorithms

### 5.1 State Transition: AVAILABLE -> ACTIVE (`accept_quest`)

```
accept_quest(quest_id) -> bool:
  1. Look up defn = _definitions[quest_id]
     - If not found: push_warning, return false
  2. Check _quest_states.has(quest_id)
     - If true: push_warning (already in some state), return false
  3. Check _check_prerequisites(defn)
     - If false: push_warning, return false
  4. Set _quest_states[quest_id] = QuestState.ACTIVE
  5. Initialize _quest_progress[quest_id] = {}
  6. For each objective in defn.objectives:
       _quest_progress[quest_id][objective.id] = 0
  7. Snapshot _ports_at_accept[quest_id] = _visited_ports.duplicate()
  8. Emit GameEvents.quest_accepted(quest_id)
  9. Return true
```

**Worked example:** Player accepts `"governors_cargo"` for the first time.

1. `_definitions["governors_cargo"]` exists (loaded at startup). Proceed.
2. `_quest_states.has("governors_cargo")` is `false` (first interaction). Proceed.
3. `_check_prerequisites()`: `min_reputation = {}` (no checks), `completed_quests = []` (no checks). Returns `true`. Proceed.
4. `_quest_states["governors_cargo"] = 1` (ACTIVE).
5. `_quest_progress["governors_cargo"] = {}`.
6. One objective `"deliver_rum"`: `_quest_progress["governors_cargo"]["deliver_rum"] = 0`.
7. `_ports_at_accept["governors_cargo"] = {}` (assuming no ports visited yet).
8. `GameEvents.quest_accepted.emit("governors_cargo")`.
9. Returns `true`.

### 5.2 State Transition: ACTIVE -> COMPLETED (`_complete_quest`)

```
_complete_quest(quest_id) -> void:
  1. Guard: _quest_states[quest_id] must == QuestState.ACTIVE
     - If not: return (no-op)
  2. Set _quest_states[quest_id] = QuestState.COMPLETED
  3. Grant gold: EconomyManager.player_gold += defn.gold_reward
  4. Grant reputation: for each faction_id in defn.reputation_rewards:
       FactionManager.change_reputation(faction_id, amount)
  5. Emit GameEvents.quest_completed(quest_id)
```

**Worked example:** Player completes `"governors_cargo"`.

1. `_quest_states["governors_cargo"]` is `1` (ACTIVE). Proceed.
2. `_quest_states["governors_cargo"] = 2` (COMPLETED).
3. `EconomyManager.player_gold += 200`. If player had 500 gold, now has 700.
4. `FactionManager.change_reputation("spain", 15.0)`. Spain reputation increases by 15. If Spain has rivals (england, pirates), conflict transmission applies (see spec 27).
5. `GameEvents.quest_completed.emit("governors_cargo")`.

### 5.3 Default State Resolution

```
get_state(quest_id) -> QuestState:
  return _quest_states.get(quest_id, QuestState.AVAILABLE)
```

If `quest_id` is not a key in `_quest_states`, the function returns `QuestState.AVAILABLE` (0). This means:

- A quest that has never been interacted with returns AVAILABLE.
- A quest whose JSON file was never loaded also returns AVAILABLE (but cannot be accepted because `_definitions` will not contain it).

### 5.4 Prerequisite Check (gates AVAILABLE -> ACTIVE)

```
_check_prerequisites(defn) -> bool:
  1. For each faction_id in defn.min_reputation:
       if FactionManager.get_reputation(faction_id) < required:
         return false
  2. For each req_quest_id in defn.completed_quests:
       if _quest_states[req_quest_id] != QuestState.COMPLETED:
         return false
  3. return true
```

**Worked example:** `dutch_trading_company` requires `min_reputation = { "netherlands": 25 }`.

- Player's Netherlands reputation is 20. `20 < 25` -> returns `false`. Quest is not offered.
- Player completes a quest granting +25 Netherlands rep, bringing it to 30 (after starting at 0, gaining 25, with potential conflict transmission reducing it — see spec 27). If final value >= 25, prerequisite passes.

## 6. Signal Contract

### Signals Emitted During Transitions

| Transition | Signal | Arguments |
|---|---|---|
| AVAILABLE -> ACTIVE | `quest_accepted` | `quest_id: String` |
| ACTIVE -> COMPLETED | `quest_objective_completed` | `quest_id: String, objective_id: String` (per objective, before quest_completed) |
| ACTIVE -> COMPLETED | `quest_completed` | `quest_id: String` |

### Signals That Trigger Transition Evaluation

| Signal | Subscribed Handler | May Trigger |
|---|---|---|
| `player_docked` | `_on_player_docked` | `quest_available` emissions (not a state transition, but prerequisite-checked availability). Also triggers `_check_delivery_objectives` which may complete objectives and quests. |
| `port_discovered` | `_on_port_discovered` | `_check_explore_objectives` which may complete objectives and quests. |

## 7. State Machines and Transitions

### State Diagram

```
                         accept_quest()
    [Not in dict] ──────────────────────────> ACTIVE (1)
    (implicit AVAILABLE)                        │
                                                │ all objectives met
                                                │ (_complete_quest)
                                                v
                                           COMPLETED (2)

                                           FAILED (3)
                                           (reserved, unreachable)
```

### Transition Table

| From | To | Trigger | Guard Conditions | Side Effects |
|---|---|---|---|---|
| (absent) | ACTIVE | `accept_quest(quest_id)` | Definition exists; not already in `_quest_states`; prerequisites met | Initialize progress dict; snapshot visited ports; emit `quest_accepted` |
| ACTIVE | COMPLETED | `_complete_quest(quest_id)` | Current state is ACTIVE; all objectives' progress >= required quantity | Grant gold; grant reputation; emit `quest_completed` |
| ACTIVE | FAILED | (not implemented) | — | — |

### Illegal Transitions

| Attempted | Why Blocked | Mechanism |
|---|---|---|
| ACTIVE -> AVAILABLE | No code path exists to revert state | `_quest_states` is never deleted from once set |
| COMPLETED -> ACTIVE | `accept_quest` checks `_quest_states.has(quest_id)` | Returns false, logs warning |
| COMPLETED -> AVAILABLE | No code path | Dictionary entry persists |
| (absent) -> COMPLETED | Must pass through ACTIVE first | `_complete_quest` guards on `state == ACTIVE` |
| Any -> FAILED | Not implemented | `FAILED` enum value exists but no code assigns it |

## 8. Edge Cases and Boundary Behavior

| Scenario | Behavior |
|---|---|
| Accept quest that is already ACTIVE | `accept_quest` returns `false`. `_quest_states.has(quest_id)` is true, so the guard rejects it. |
| Accept quest that is already COMPLETED | Same as above. The key exists in `_quest_states`. |
| Complete quest that is not ACTIVE | `_complete_quest` checks `_quest_states.get(quest_id) != QuestState.ACTIVE` and returns immediately. No-op. |
| Complete quest with zero objectives | All-complete check defaults to `true` (empty loop), so `_complete_quest` fires immediately on first objective evaluation pass. |
| Two quests complete on the same dock event | Both are processed in the `for quest_id in get_active_quests()` loop. Each gets its own `quest_completed` signal. |
| `get_state()` for a quest_id that doesn't exist in `_definitions` | Returns `QuestState.AVAILABLE` (0). The quest cannot be accepted because `_definitions.get()` will return null. |
| Progress dict accessed for non-active quest | `get_progress()` returns `{}` (empty dictionary) via `.get()` default. |

## 9. Data Format

### _quest_states Dictionary (Runtime)

```
{
  "governors_cargo": 1,       # QuestState.ACTIVE
  "smugglers_run": 2,         # QuestState.COMPLETED
  # quests not present are implicitly AVAILABLE (0)
}
```

### _quest_progress Dictionary (Runtime)

```
{
  "governors_cargo": {
    "deliver_rum": 0           # 0 of 5 delivered
  },
  "charting_unknown_waters": {
    "discover_ports": 2        # 2 of 3 discovered
  }
}
```

### Future Save Format (Proposed)

```json
{
  "quest_states": {
    "governors_cargo": 1,
    "smugglers_run": 2
  },
  "quest_progress": {
    "governors_cargo": { "deliver_rum": 3 }
  },
  "visited_ports": ["san_miguel", "port_royal", "tortuga"],
  "ports_at_accept": {
    "charting_unknown_waters": ["san_miguel", "havana"]
  }
}
```

## 10. Configuration and Tuning Guide

| What to tune | Where | Impact |
|---|---|---|
| Add new terminal states (e.g., EXPIRED) | `enum QuestState` in `quest_manager.gd` | Must add transition logic and update `get_available_quests_at_port` filtering. |
| Allow quest re-acceptance after failure | `accept_quest()` guard logic | Remove or relax the `_quest_states.has(quest_id)` check. Must also clear progress. |
| Add timed quest failure | New timer or `_process` check | Set `_quest_states[quest_id] = QuestState.FAILED`, emit `quest_failed` signal. |
| Limit concurrent active quests | `accept_quest()` guard | Count entries in `_quest_states` where value == ACTIVE, reject if >= limit. |

## 11. Dependencies

| Dependency | Direction | Purpose |
|---|---|---|
| `QuestDefinition` | Data source | Provides prerequisites that gate the AVAILABLE -> ACTIVE transition. |
| `EconomyManager` | Write on COMPLETED | Receives gold reward via `player_gold +=`. |
| `FactionManager` | Read on AVAILABLE check; Write on COMPLETED | Reads reputation for prerequisite check; calls `change_reputation()` for rewards. |
| `GameEvents` | Emit | Broadcasts state transition signals. |

## 12. Known Limitations and Future Work

- **FAILED state is unreachable.** The enum value exists but no code assigns it. Adding failure conditions (timeouts, reputation drops, rival quest conflicts) is the primary future work item.
- **No quest abandonment.** Players cannot voluntarily drop an active quest. This would require a new ACTIVE -> AVAILABLE (or ACTIVE -> ABANDONED) transition with progress cleanup.
- **Progress is never decremented.** Once objective progress increases, it stays. Selling delivered cargo after partial credit does not reduce progress.
- **No state persistence.** All state is in-memory only. Game restart resets all quests to AVAILABLE with no progress.
- **No state change history.** There is no log of when transitions occurred, which would be useful for analytics and the logbook system.

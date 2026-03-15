# 23 — Quest Objectives

## 1. Purpose and Design Intent

Quest objectives are the concrete tasks the player must accomplish to complete a quest. Each quest has one or more objectives, and all must be fulfilled for the quest to complete. The system currently supports two objective types — `deliver` and `explore` — chosen because they directly exercise the game's two core loops (trading and exploration) without requiring combat or dialogue systems that do not yet exist.

Design principles:

- **Objectives are evaluated reactively.** The system does not poll; it responds to `player_docked` and `port_discovered` signals.
- **Cargo is consumed on delivery.** Delivering goods removes them from the player's hold, creating real economic cost.
- **Explore objectives only count new discoveries.** Ports visited before accepting the quest do not count, preventing trivial completion of exploration quests.
- **All-or-nothing completion.** A quest completes only when every objective in its list has reached its required quantity.

## 2. Source Files

| File | Role |
|---|---|
| `systems/quests/quest_manager.gd` | `_check_delivery_objectives()`, `_check_explore_objectives()` — evaluation logic. |
| `systems/quests/quest_definition.gd` | `objectives` array — immutable objective data parsed from JSON. |
| `data/quests/*.json` | Concrete objective definitions for each quest. |

## 3. State Variables

| Name | Type | Range / Domain | Default | Description |
|---|---|---|---|---|
| `_quest_progress[quest_id][objective_id]` | `int` | `0` to `objective.quantity` | `0` | Current progress toward this objective's required quantity. |
| `_visited_ports` | `Dictionary` | `String -> true` | `{}` | All ports ever visited. Used by explore objective evaluation. |
| `_ports_at_accept[quest_id]` | `Dictionary` | `String -> true` | `{}` | Snapshot of `_visited_ports` at quest acceptance time. Used to determine which ports are "new" for explore objectives. |
| `_cargo` | `Dictionary` | `String -> int` | `{}` | Shadow cargo copy. Fallback source for delivery checks if EconomyManager is unavailable. |

### Objective Dictionary Fields

Each entry in `QuestDefinition.objectives` is a Dictionary with these keys:

| Key | Type | Required | Used By | Description |
|---|---|---|---|---|
| `id` | `String` | Yes | Both | Unique identifier within the quest. Used as key in `_quest_progress`. |
| `type` | `String` | Yes | Both | `"deliver"` or `"explore"`. Determines which evaluation path runs. |
| `description` | `String` | Yes | Both | Human-readable text shown in UI. |
| `quantity` | `int` | Yes | Both | Required amount (units of cargo, or number of ports). |
| `good_id` | `String` | Deliver only | Deliver | Which trade good must be delivered. |
| `target_port` | `String` | Deliver only | Deliver | Port where delivery must occur. |

## 4. Constants and Magic Numbers

There are no constants specific to objective evaluation. The key values are data-driven from JSON:

| Field | Typical Values | Unit | Rationale |
|---|---|---|---|
| `quantity` (deliver) | 3, 5, 10 | units of cargo | Starter quests use small amounts. 5 rum is roughly 50 gold cost at base price, making the 200 gold reward worthwhile. |
| `quantity` (explore) | 3 | ports | Discovering 3 ports requires meaningful sailing. The world has 8 ports total, so 3 represents roughly 37% exploration. |

## 5. Formulas and Algorithms

### 5.1 Deliver Objective Evaluation

Triggered by `_on_player_docked(port_id)` via `_check_delivery_objectives(port_id)`.

```
_check_delivery_objectives(port_id):
  for each active quest:
    all_complete = true
    for each objective in quest.objectives:
      if objective.type != "deliver":
        if progress < required: all_complete = false
        continue

      if objective.target_port != port_id:
        if progress < required: all_complete = false
        continue

      # At the right port with a deliver objective
      have = EconomyManager.cargo[good_id]  (or shadow _cargo)
      required = objective.quantity

      if have >= required AND progress < required:
        # CONSUME cargo
        EconomyManager.remove_cargo(good_id, required)
        shadow_cargo[good_id] -= required
        progress[obj_id] = required
        emit quest_objective_completed(quest_id, obj_id)
      elif progress < required:
        all_complete = false

    if all_complete:
      _complete_quest(quest_id)
```

**Worked example: `governors_cargo` — Deliver 5 rum to port_royal**

Setup:
- Player has 8 rum in cargo (EconomyManager.cargo = `{ "rum": 8 }`).
- Player docks at `port_royal`.
- Quest `governors_cargo` is ACTIVE with progress `{ "deliver_rum": 0 }`.

Evaluation:
1. Iterate active quests. Find `governors_cargo`.
2. Set `all_complete = true`.
3. Objective: `{ id: "deliver_rum", type: "deliver", good_id: "rum", quantity: 5, target_port: "port_royal" }`.
4. `type == "deliver"` — proceed with delivery check.
5. `target_port == "port_royal"` matches `port_id` — proceed.
6. `have = 8` (from EconomyManager), `required = 5`.
7. `have (8) >= required (5)` AND `progress (0) < required (5)` — condition met.
8. Consume: `EconomyManager.remove_cargo("rum", 5)`. Player now has 3 rum.
9. Shadow: `_cargo["rum"] = max(8 - 5, 0) = 3`.
10. Set `progress["deliver_rum"] = 5`.
11. Emit `quest_objective_completed("governors_cargo", "deliver_rum")`.
12. After loop: `all_complete = true` (only one objective, now fulfilled).
13. Call `_complete_quest("governors_cargo")`.

**Edge case: Player has 4 rum (less than required 5)**

At step 7: `have (4) >= required (5)` is `false`. Progress stays at 0. `all_complete = false`. Quest remains ACTIVE. No cargo consumed. Player must acquire 1 more rum and return to port_royal.

### 5.2 Explore Objective Evaluation

Triggered by `_on_port_discovered(port_id)` via `_check_explore_objectives(port_id)`.

```
_check_explore_objectives(port_id):
  for each active quest:
    all_complete = true
    for each objective in quest.objectives:
      if objective.type != "explore":
        if progress < required: all_complete = false
        continue

      required = objective.quantity
      old_progress = progress[obj_id]

      # Count ports discovered AFTER quest acceptance
      ports_before = _ports_at_accept[quest_id]
      new_count = 0
      for visited_id in _visited_ports:
        if visited_id NOT in ports_before:
          new_count += 1

      progress[obj_id] = min(new_count, required)

      if progress >= required:
        if old_progress < required:
          emit quest_objective_completed(quest_id, obj_id)
      else:
        all_complete = false

    if all_complete:
      _complete_quest(quest_id)
```

**Worked example: `charting_unknown_waters` — Discover 3 new ports**

Setup:
- Player has visited `havana` and `san_miguel` before accepting the quest.
- Player accepts quest. Snapshot: `_ports_at_accept["charting_unknown_waters"] = { "havana": true, "san_miguel": true }`.
- Progress initialized: `{ "discover_ports": 0 }`.

Step 1: Player discovers `port_royal` (new port).
- `_visited_ports = { "havana": true, "san_miguel": true, "port_royal": true }`.
- `ports_before = { "havana": true, "san_miguel": true }`.
- Loop: `havana` in ports_before (skip), `san_miguel` in ports_before (skip), `port_royal` NOT in ports_before (count: 1).
- `new_count = 1`. `progress["discover_ports"] = min(1, 3) = 1`.
- `1 < 3` — not complete. `all_complete = false`.

Step 2: Player discovers `tortuga`.
- `_visited_ports` now includes `tortuga`.
- `new_count = 2` (port_royal, tortuga). `progress = min(2, 3) = 2`.
- Still not complete.

Step 3: Player discovers `nassau`.
- `_visited_ports` now includes `nassau`.
- `new_count = 3` (port_royal, tortuga, nassau). `progress = min(3, 3) = 3`.
- `progress (3) >= required (3)` AND `old_progress (2) < required (3)`.
- Emit `quest_objective_completed("charting_unknown_waters", "discover_ports")`.
- `all_complete = true`. Call `_complete_quest("charting_unknown_waters")`.

### 5.3 Per-Unit Cargo Check (Deliver)

The delivery check is all-or-nothing per objective, not per-unit:

- The player must have **all** required units at the moment of docking.
- If `have >= required`, the entire `required` quantity is consumed in one operation.
- There is no partial delivery. You cannot deliver 3 of 5 rum, leave, return with 2 more.

### 5.4 Mixed Objective Quests

A quest can contain both deliver and explore objectives. The `all_complete` flag spans all objective types. Each evaluation function checks non-matching objective types for completion status (the `progress < required` fallback check with `all_complete = false`).

**Hypothetical example:** A quest with objectives `[deliver_rum(5), discover_ports(2)]`:

- When `_check_delivery_objectives` runs, it processes `deliver_rum` and checks `discover_ports` progress. If `discover_ports` is at 1/2, `all_complete = false` even if delivery succeeds.
- When `_check_explore_objectives` runs after a discovery, it processes `discover_ports` and checks `deliver_rum` progress. If `deliver_rum` is at 0/5, `all_complete = false`.
- The quest only completes when both objectives are fulfilled and either check function runs.

## 6. Signal Contract

### Signals Emitted

| Signal | Arguments | When |
|---|---|---|
| `quest_objective_completed` | `quest_id: String, objective_id: String` | An individual objective's progress crosses from below-required to at-or-above-required. Emitted exactly once per objective. |
| `quest_completed` | `quest_id: String` | All objectives in a quest are fulfilled. Immediately follows the last `quest_objective_completed`. |

### Signals That Trigger Evaluation

| Signal | Evaluates |
|---|---|
| `player_docked(port_id)` | Delivery objectives (checks if docked at target_port with sufficient cargo). |
| `port_discovered(port_id)` | Explore objectives (counts new-since-acceptance port discoveries). |

## 7. State Machines and Transitions

### Objective Progress State

Each objective progresses through a simple linear model:

```
   [0] ──(incremental progress)──> [partial] ──(threshold met)──> [required]
                                                                     │
                                                               (objective_completed
                                                                signal emitted)
```

For deliver objectives, progress jumps from 0 to `required` in one step (all-or-nothing).
For explore objectives, progress increments by 1 per new port discovered.

### Completion Signal Deduplication

The `quest_objective_completed` signal is emitted exactly once per objective:

- **Deliver:** The `have >= required AND progress < required` guard ensures the signal fires only on the first successful delivery check. Once `progress = required`, the guard blocks re-emission.
- **Explore:** The `old_progress < required` guard captures the moment progress crosses the threshold. Subsequent port discoveries do not re-emit.

## 8. Edge Cases and Boundary Behavior

| Scenario | Behavior |
|---|---|
| Player docks at target_port with exactly the required cargo | Delivery succeeds. Cargo consumed. Player has 0 of that good remaining. |
| Player docks at target_port with more than required | Only `required` quantity consumed. Excess remains in cargo. |
| Player docks at target_port with less than required | No delivery. No cargo consumed. Progress unchanged. |
| Player docks at wrong port with cargo | Objective not evaluated for delivery (port mismatch). Cargo untouched. |
| Player re-docks at target_port after partial delivery failure | Objective re-evaluates. If cargo now sufficient, delivery succeeds. |
| Explore quest: player revisits already-counted port | `_visited_ports` already has it. `new_count` doesn't change. No progress increment. |
| Explore quest: player visits port they visited before accepting | Port is in `_ports_at_accept` snapshot. Not counted as new. |
| Explore quest: port discovered via `port_discovered` signal vs `player_docked` | Both add to `_visited_ports`. `port_discovered` triggers `_check_explore_objectives`. `player_docked` also adds to `_visited_ports` but calls `_check_delivery_objectives`, not explore. The explore check runs only on `port_discovered`. |
| Quest with zero objectives | `all_complete` starts `true` and no loop iterations occur. Quest completes immediately on first evaluation pass (e.g., when player docks). |
| Quest with one completed and one incomplete objective | `all_complete` is `false`. Quest remains ACTIVE until all objectives are fulfilled. |
| EconomyManager is null during delivery check | Falls back to shadow `_cargo` dictionary. Cargo not consumed from EconomyManager (it doesn't exist). Shadow copy updated. |
| Deliver objective with `quantity: 0` | `have (any) >= 0` is true and `progress (0) < 0` is false. The guard blocks because `progress` (0) is not `< required` (0). No delivery occurs. Objective is treated as already complete. |
| Two deliver objectives for same good at same port | Both evaluate independently. Each consumes its own `required` quantity. If player has 15 rum and both require 5, 10 rum consumed total. |

## 9. Data Format

### Deliver Objective JSON

```json
{
  "id": "deliver_rum",
  "type": "deliver",
  "good_id": "rum",
  "quantity": 5,
  "target_port": "port_royal",
  "description": "Deliver 5 barrels of Rum to Port Royal"
}
```

### Explore Objective JSON

```json
{
  "id": "discover_ports",
  "type": "explore",
  "quantity": 3,
  "description": "Discover 3 new ports"
}
```

Note: explore objectives do not use `good_id` or `target_port`. These keys are absent from the JSON and not added during parsing.

### Progress Display Format

`get_objective_progress_text()` produces: `"<description> (<current>/<required>)"`.

Examples:
- `"Deliver 5 barrels of Rum to Port Royal (0/5)"`
- `"Deliver 5 barrels of Rum to Port Royal (5/5)"`
- `"Discover 3 new ports (2/3)"`

### Current Quest Catalog — Objectives Breakdown

| Quest ID | Objective ID | Type | Good | Qty | Target Port |
|---|---|---|---|---|---|
| `governors_cargo` | `deliver_rum` | deliver | rum | 5 | port_royal |
| `smugglers_run` | `deliver_rum` | deliver | rum | 10 | cartagena |
| `silk_road_caribbean` | `deliver_silk` | deliver | silk | 3 | bridgetown |
| `charting_unknown_waters` | `discover_ports` | explore | — | 3 | — |
| `dutch_trading_company` | `deliver_spices` | deliver | spices | 5 | nassau |

## 10. Configuration and Tuning Guide

| What to tune | Where | Impact |
|---|---|---|
| Delivery quantity | `quantity` field in quest JSON | Higher values require more cargo space and capital. Keep proportional to reward. |
| Explore target count | `quantity` field in quest JSON | Must be <= total discoverable ports minus ports the player will have visited before accepting. Currently 8 ports total, so max practical value is ~6. |
| Add a new objective type | `quest_manager.gd` | Create `_check_<type>_objectives()`, call it from the appropriate signal handler, and handle the new type string in `from_json` parsing. |
| Allow partial delivery | `_check_delivery_objectives()` | Change from all-or-nothing to incremental: consume `min(have, remaining)` per dock event, increment progress accordingly. |
| Add per-objective rewards | `quest_definition.gd` + JSON schema | Add reward fields to objective dictionaries, grant them in `quest_objective_completed` emission. |

## 11. Dependencies

| Dependency | Direction | Purpose |
|---|---|---|
| `EconomyManager.cargo` | Read | Checks if player has sufficient goods for deliver objectives. |
| `EconomyManager.remove_cargo()` | Call | Consumes delivered goods from player's hold. |
| `GameEvents.player_docked` | Subscribe | Triggers delivery objective evaluation. |
| `GameEvents.port_discovered` | Subscribe | Triggers explore objective evaluation. |
| `GameEvents.quest_objective_completed` | Emit | Notifies UI of individual objective completion. |
| `GameEvents.quest_completed` | Emit | Notifies UI and other systems of full quest completion. |

## 12. Known Limitations and Future Work

- **Only two objective types.** `deliver` and `explore` cover trading and exploration. Future types: `combat` (defeat N enemies), `escort` (protect NPC ship), `fetch` (buy specific goods), `visit` (dock at specific port without cargo), `talk` (interact with NPC).
- **No partial delivery.** All-or-nothing design means players can't chip away at large deliveries. This is intentional for simplicity but may frustrate players with small cargo holds.
- **Explore objectives count all new ports equally.** There is no concept of discovering specific ports, only any N ports. A future `visit` type could require specific port visits.
- **No objective ordering.** All objectives are evaluated in parallel. Future work could add sequential objectives where objective B only activates after objective A is complete.
- **No time limits on objectives.** There is no deadline or expiration mechanism.
- **Cargo source not validated.** The system does not check where the player obtained the cargo. A player could buy rum at port_royal and "deliver" it at port_royal if a quest pointed there.
- **Explore progress recalculated from scratch.** Each `_check_explore_objectives` call iterates all visited ports. With many ports this is O(n) per discovery event, though n is small in practice.

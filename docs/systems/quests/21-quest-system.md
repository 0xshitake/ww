# 21 — Quest System

## 1. Purpose and Design Intent

QuestManager is the autoload singleton that owns the entire quest lifecycle: loading definitions from JSON at startup, offering quests when the player docks, tracking acceptance and progress, evaluating objectives, consuming cargo, granting rewards, and emitting signals so the UI and other systems can react. It is the single source of truth for what quests exist, what state they are in, and how far along each objective has progressed.

The system is designed around three principles:

1. **Data-driven definitions.** Every quest is a JSON file in a known directory. No quest logic is hardcoded; adding a quest means adding a file.
2. **Signal-only communication.** QuestManager never calls methods on EconomyManager, FactionManager, or the UI directly in its public API. It reads state from those singletons when evaluating objectives but communicates outward exclusively through GameEvents signals.
3. **Stateless definitions, stateful manager.** `QuestDefinition` is an immutable data container loaded once. All mutable runtime state (quest states, progress counters, visited-port snapshots) lives in QuestManager dictionaries.

## 2. Source Files

| File | Role |
|---|---|
| `systems/quests/quest_manager.gd` | Autoload singleton. Lifecycle, state, objective evaluation, rewards. |
| `systems/quests/quest_definition.gd` | `QuestDefinition` Resource class. Immutable data container for one quest. |
| `data/quests/governors_cargo.json` | Starter quest: deliver rum to Port Royal (Spain faction). |
| `data/quests/smugglers_run.json` | Starter quest: deliver rum to Cartagena (Pirates faction). |
| `data/quests/silk_road_caribbean.json` | Starter quest: deliver silk to Bridgetown (England faction). |
| `data/quests/charting_unknown_waters.json` | Starter quest: discover 3 new ports (Spain faction, explore type). |
| `data/quests/dutch_trading_company.json` | Starter quest: deliver spices to Nassau (Netherlands, has prerequisites). |
| `systems/game_events.gd` | Signal bus — defines all quest-related signals. |

## 3. State Variables

### QuestManager

| Name | Type | Range / Domain | Default | Description |
|---|---|---|---|---|
| `_definitions` | `Dictionary` | `String -> QuestDefinition` | `{}` | All loaded quest definitions, keyed by `quest_id`. Populated once in `_ready()`. |
| `_quest_states` | `Dictionary` | `String -> QuestState` | `{}` | Current state of each quest the player has interacted with. Absent key = AVAILABLE. |
| `_quest_progress` | `Dictionary` | `String -> Dictionary` | `{}` | Per-quest objective progress. Inner dict: `objective_id -> int` (current count). |
| `_visited_ports` | `Dictionary` | `String -> true` | `{}` | Set of all port IDs the player has ever visited (docked at or discovered). |
| `_ports_at_accept` | `Dictionary` | `String -> Dictionary` | `{}` | Snapshot of `_visited_ports` at the moment each quest was accepted. Used for explore-type objectives. |
| `_cargo` | `Dictionary` | `String -> int` (>= 0) | `{}` | Shadow copy of player cargo. Updated via `trade_completed` signals. Fallback if EconomyManager unavailable. |
| `_current_port` | `String` | port_id or `""` | `""` | The port the player is currently docked at. Empty string means at sea. |

### QuestDefinition

| Name | Type | Range / Domain | Default | Description |
|---|---|---|---|---|
| `id` | `String` | non-empty, unique | `""` | Machine-readable quest identifier. Must match filename convention. |
| `title` | `String` | any | `""` | Human-readable quest name displayed in UI. |
| `description` | `String` | any | `""` | Narrative text shown in offer panel and journal. |
| `faction` | `String` | faction_id | `""` | Which faction issues this quest. |
| `available_at` | `String` | port_id | `""` | The port where this quest can be picked up. |
| `objectives` | `Array[Dictionary]` | see spec 23 | `[]` | Ordered list of objective dictionaries. |
| `gold_reward` | `int` | >= 0 | `0` | Gold granted on completion. |
| `reputation_rewards` | `Dictionary` | `String -> int` | `{}` | Reputation changes granted on completion, keyed by faction_id. |
| `min_reputation` | `Dictionary` | `String -> int` | `{}` | Minimum reputation required per faction to accept the quest. |
| `completed_quests` | `Array[String]` | quest_ids | `[]` | Quests that must be COMPLETED before this one becomes available. |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|---|---|---|---|
| `QUEST_DATA_PATH` | `"res://data/quests/"` | directory path | Central location for all quest JSON files. Scanned with `DirAccess` on load. |

## 5. Formulas and Algorithms

### 5.1 JSON Loading Pipeline

The loading pipeline runs once during `_ready()`. The sequence is:

```
DirAccess.open(QUEST_DATA_PATH)
  -> dir.list_dir_begin()
  -> for each file ending in ".json":
       FileAccess.open(path, READ)
       -> file.get_as_text()
       -> JSON.new().parse(text)
       -> validate json.data is Dictionary
       -> QuestDefinition.from_json(data)
       -> validate defn.id is not empty
       -> store in _definitions[defn.id]
```

**Step-by-step worked example** using `governors_cargo.json`:

1. `DirAccess.open("res://data/quests/")` returns a valid directory handle.
2. Iterator yields `"governors_cargo.json"` (among others).
3. `FileAccess.open("res://data/quests/governors_cargo.json", READ)` succeeds.
4. `get_as_text()` returns the full JSON string.
5. `JSON.new().parse(text)` returns `OK`. `json.data` is a Dictionary.
6. `QuestDefinition.from_json(data)` creates a new QuestDefinition:
   - `id = "governors_cargo"`
   - `title = "The Governor's Cargo"`
   - `faction = "spain"`
   - `available_at = "san_miguel"`
   - `objectives = [{ id: "deliver_rum", type: "deliver", good_id: "rum", quantity: 5, target_port: "port_royal", description: "Deliver 5 barrels of Rum to Port Royal" }]`
   - `gold_reward = 200`
   - `reputation_rewards = { "spain": 15 }`
   - `min_reputation = {}`, `completed_quests = []`
7. `defn.id` is `"governors_cargo"` (not empty), so store: `_definitions["governors_cargo"] = defn`.

### 5.2 from_json Parsing

`QuestDefinition.from_json()` is a static factory method. Key behaviors:

- All fields default to empty/zero if missing from JSON.
- `objectives` array: each element is parsed into a clean Dictionary with only the expected keys. `good_id` and `target_port` are only included if present in the source.
- `rewards.gold` is cast to `int`.
- `rewards.reputation` entries are cast to `int`.
- `prerequisites.min_reputation` entries are cast to `int`.
- `prerequisites.completed_quests` entries are cast to `String`.

### 5.3 Available Quest Discovery

When the player docks at a port, `get_available_quests_at_port(port_id)` filters:

```
for each quest_id in _definitions:
  1. defn.available_at must == port_id            (location match)
  2. quest_id must NOT be in _quest_states        (not yet accepted/completed/failed)
  3. _check_prerequisites(defn) must return true  (reputation + quest prereqs met)
```

**Worked example:** Player docks at `"bridgetown"` with Netherlands reputation = 30.

- `dutch_trading_company`: `available_at = "bridgetown"` (pass), not in `_quest_states` (pass), `min_reputation = { "netherlands": 25 }`, player has 30 >= 25 (pass). **Included.**
- `governors_cargo`: `available_at = "san_miguel"` != `"bridgetown"`. **Excluded.**

## 6. Signal Contract

### Signals Emitted

| Signal | Arguments | When |
|---|---|---|
| `quest_available` | `quest_id: String, port_id: String` | Player docks at a port that has available quests passing prerequisite checks. One emission per available quest. |
| `quest_accepted` | `quest_id: String` | `accept_quest()` succeeds. State transitions from absent to ACTIVE. |
| `quest_objective_completed` | `quest_id: String, objective_id: String` | An individual objective's progress reaches its required quantity. Emitted once per objective. |
| `quest_completed` | `quest_id: String` | All objectives for a quest are fulfilled. State transitions from ACTIVE to COMPLETED. |

### Signals Subscribed

| Signal | Handler | Purpose |
|---|---|---|
| `player_docked` | `_on_player_docked(port_id)` | Sets `_current_port`, marks port visited, checks delivery objectives, emits `quest_available` for qualifying quests. |
| `player_departed` | `_on_player_departed(port_id)` | Clears `_current_port`. |
| `trade_completed` | `_on_trade_completed(port_id, good_id, quantity, is_buy)` | Updates shadow `_cargo` dictionary. |
| `port_discovered` | `_on_port_discovered(port_id)` | Marks port visited, checks explore objectives. |

## 7. State Machines and Transitions

See spec 22 for the full quest state machine. At the system level, QuestManager enforces:

- A quest not in `_quest_states` is implicitly AVAILABLE.
- `accept_quest()` is the only way to move a quest into the state machine.
- `_complete_quest()` is private and only called when all objectives are met.
- There is no public API to fail a quest in the current implementation.

## 8. Edge Cases and Boundary Behavior

| Scenario | Behavior |
|---|---|
| Quest JSON directory does not exist | `push_warning` logged, `_definitions` stays empty, game continues without quests. |
| JSON file has parse error | `push_warning` with error message, file skipped, other quests load normally. |
| JSON root is not a Dictionary | `push_warning`, file skipped. |
| Quest has empty `id` field | `push_warning`, definition discarded. |
| `accept_quest()` called with unknown quest_id | Returns `false`, logs `push_warning`. |
| `accept_quest()` called for already accepted/completed quest | Returns `false`, logs `push_warning` (quest_id already in `_quest_states`). |
| `accept_quest()` called when prerequisites not met | Returns `false`, logs `push_warning`. |
| `get_state()` for quest never interacted with | Returns `QuestState.AVAILABLE` (default fallback). |
| Player docks at port with no available quests | No `quest_available` signals emitted. |
| EconomyManager not loaded (null) | `get_gold()` returns 0. Delivery checks fall back to shadow `_cargo`. Gold rewards not deposited. |
| FactionManager not loaded (null) | Prerequisites always pass (no reputation gate). Reputation rewards skipped silently. |
| Duplicate quest IDs across JSON files | Later-loaded file overwrites earlier definition (dictionary key collision). Load order depends on `DirAccess` iteration order. |

## 9. Data Format

### Quest JSON Schema

```json
{
  "id": "string (required, unique)",
  "title": "string",
  "description": "string",
  "faction": "string (faction_id)",
  "available_at": "string (port_id)",
  "objectives": [
    {
      "id": "string (unique within quest)",
      "type": "deliver | explore",
      "description": "string",
      "quantity": "integer >= 1",
      "good_id": "string (only for deliver type)",
      "target_port": "string (only for deliver type)"
    }
  ],
  "rewards": {
    "gold": "integer >= 0",
    "reputation": {
      "<faction_id>": "integer"
    }
  },
  "prerequisites": {
    "min_reputation": {
      "<faction_id>": "integer"
    },
    "completed_quests": ["string (quest_id)"]
  }
}
```

### Starter Quest Catalog

| ID | Title | Type | Faction | Available At | Objectives Summary |
|---|---|---|---|---|---|
| `governors_cargo` | The Governor's Cargo | deliver | spain | san_miguel | Deliver 5 rum to port_royal |
| `smugglers_run` | Smuggler's Run | deliver | pirates | tortuga | Deliver 10 rum to cartagena |
| `silk_road_caribbean` | Silk Road of the Caribbean | deliver | england | nassau | Deliver 3 silk to bridgetown |
| `charting_unknown_waters` | Charting Unknown Waters | explore | spain | havana | Discover 3 new ports |
| `dutch_trading_company` | Dutch Trading Company | deliver | netherlands | bridgetown | Deliver 5 spices to nassau |

## 10. Configuration and Tuning Guide

| What to tune | Where | Impact |
|---|---|---|
| Add a new quest | Create a new `.json` file in `data/quests/` | Automatically loaded on next game start. No code changes needed. |
| Change quest data path | `QUEST_DATA_PATH` constant in `quest_manager.gd` | Must match actual directory. All JSON files in the new path will be loaded. |
| Add a new objective type | Requires code changes in `quest_manager.gd` | Add a new `_check_<type>_objectives()` method and call it from the appropriate signal handler. |
| Adjust prerequisite logic | `_check_prerequisites()` in `quest_manager.gd` | Currently checks `min_reputation` and `completed_quests`. Additional checks (e.g., min gold, inventory requirements) can be added here. |
| Debug cargo injection | Press `F2` at runtime | Adds 10 of each test good (`rum, silk, spices, timber, cotton`) to both shadow cargo and EconomyManager. |

## 11. Dependencies

| Dependency | Direction | Purpose |
|---|---|---|
| `GameEvents` (autoload) | Emits to, subscribes from | All inter-system communication. |
| `EconomyManager` (autoload) | Reads `cargo`, `player_gold`; calls `remove_cargo()` | Checks if player has goods for delivery; consumes cargo on delivery; deposits gold reward. |
| `FactionManager` (autoload) | Reads `get_reputation()`; calls `change_reputation()` | Checks reputation prerequisites; grants reputation rewards. |
| `QuestDefinition` (Resource class) | Creates via `from_json()` | Immutable data container for quest definitions. |
| `QuestJournal` (UI scene) | Reads via public API | UI reads quest states and progress for display. Never modifies state. |

## 12. Known Limitations and Future Work

- **No quest failure.** The `FAILED` state exists in the enum but no code path transitions to it. Future work: timed quests, faction-reputation-loss triggers, or player-initiated abandonment.
- **No quest chaining UI.** `completed_quests` prerequisite works but there is no visual indication that a quest will unlock after completing another.
- **Single objective type per category.** Only `deliver` and `explore` are implemented. Future types could include `combat`, `escort`, `fetch` (buy-and-deliver), or `talk`.
- **No quest log persistence.** Quest state is lost on game exit. Save/load integration is needed.
- **Shadow cargo duplication.** `_cargo` duplicates EconomyManager state. This exists as a Phase 2 safety net and should be removed when economy integration is complete.
- **No maximum active quest limit.** The player can accept every available quest simultaneously.
- **Load order non-determinism.** `DirAccess` iteration order may vary across platforms. If two JSON files share an `id`, the winner is unpredictable.

# 24 — Quest Rewards

## 1. Purpose and Design Intent

Quest rewards are the payoff for completing quest objectives. They serve two purposes: advancing the player's economic position (gold) and shifting the political landscape (faction reputation). The reward system is designed to make quests feel consequential — completing a quest for one faction improves standing with that faction but may damage relations with its rivals through the conflict transmission mechanic (see spec 27).

Design principles:

- **Rewards are granted atomically.** When a quest completes, all rewards fire in a single `_complete_quest()` call. There is no partial reward state.
- **Gold goes to EconomyManager.** The economy system is the single source of truth for player wealth. QuestManager deposits directly into `EconomyManager.player_gold`.
- **Reputation goes through FactionManager.** Each reputation reward entry calls `FactionManager.change_reputation()`, which handles clamping, tier evaluation, and conflict transmission.
- **Signals notify the world.** `quest_completed` and `quest_objective_completed` let the UI and other systems react without being called directly.

## 2. Source Files

| File | Role |
|---|---|
| `systems/quests/quest_manager.gd` | `_complete_quest()` — grants gold and reputation rewards. |
| `systems/quests/quest_definition.gd` | `gold_reward`, `reputation_rewards` — immutable reward data. |
| `systems/quests/faction_manager.gd` | `change_reputation()` — receives reputation reward calls. |
| `systems/economy/economy_manager.gd` | `player_gold` — receives gold deposits. |
| `data/quests/*.json` | Reward values for each quest. |

## 3. State Variables

| Name | Type | Range / Domain | Default | Description |
|---|---|---|---|---|
| `QuestDefinition.gold_reward` | `int` | >= 0 | `0` | Gold granted on quest completion. |
| `QuestDefinition.reputation_rewards` | `Dictionary` | `String -> int` | `{}` | Reputation changes per faction, applied on quest completion. Values are typically positive but could be negative. |
| `EconomyManager.player_gold` | `int` | >= 0 | `500` (STARTING_GOLD) | Player's current gold balance. Modified directly by QuestManager. |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|---|---|---|---|
| `STARTING_GOLD` | `500` | gold | EconomyManager constant. Starting balance before any quest rewards. |
| `CONFLICT_TRANSMISSION_RATE` | `0.5` | multiplier | FactionManager constant. Rival factions lose `gain * 0.5` when a faction's reputation increases. Relevant because reputation rewards trigger conflict transmission. |

### Starter Quest Reward Values

| Quest ID | Gold | Reputation | Design Rationale |
|---|---|---|---|
| `governors_cargo` | 200 | spain +15 | Entry-level. Low cargo cost (5 rum ~50g at base price), modest reward. ~300% return on cargo investment. |
| `smugglers_run` | 250 | pirates +25 | Higher risk (10 rum ~100g cost), higher pirate rep payoff. ~250% return. |
| `silk_road_caribbean` | 350 | england +20 | Silk is expensive (~35g base per unit, 3 units ~105g). Higher gold reward. ~330% return. |
| `charting_unknown_waters` | 400 | spain +20 | No cargo cost, but requires exploration time. Pure time investment rewarded with high gold. |
| `dutch_trading_company` | 500 | netherlands +25 | Gated by prerequisite (25 Netherlands rep). Highest gold reward in starter set. 5 spices ~75g cost. ~660% return. Premium for completing the prerequisite chain. |

## 5. Formulas and Algorithms

### 5.1 Reward Granting Sequence

```
_complete_quest(quest_id):
  1. Guard: _quest_states[quest_id] must == ACTIVE. If not, return.
  2. Set _quest_states[quest_id] = COMPLETED.
  3. Look up defn = _definitions[quest_id].

  4. GOLD REWARD:
     econ = get_node_or_null("/root/EconomyManager")
     if econ:
       econ.player_gold += defn.gold_reward
     print("QuestManager: granted %d gold" % defn.gold_reward)

  5. REPUTATION REWARDS:
     faction_mgr = _get_faction_manager()
     if faction_mgr:
       for faction_id in defn.reputation_rewards:
         faction_mgr.change_reputation(faction_id, float(defn.reputation_rewards[faction_id]))

  6. Emit GameEvents.quest_completed(quest_id)
```

### 5.2 Worked Example: Completing `governors_cargo`

**Initial state:**
- `EconomyManager.player_gold = 450` (started at 500, spent 50 on rum)
- `FactionManager._reputation = { spain: 0.0, england: 0.0, netherlands: 0.0, pirates: 0.0 }`
- Quest objectives all fulfilled.

**Execution:**

1. Guard passes — quest is ACTIVE.
2. `_quest_states["governors_cargo"] = COMPLETED`.
3. `defn.gold_reward = 200`, `defn.reputation_rewards = { "spain": 15 }`.
4. **Gold:** `EconomyManager.player_gold = 450 + 200 = 650`.
5. **Reputation:** `FactionManager.change_reputation("spain", 15.0)`:
   - Spain: `0.0 + 15.0 = 15.0` (still Tier 3 / Neutral, since threshold for Tier 4 is 25.0).
   - Conflict transmission (spain rivals = england, pirates):
     - Penalty = `-15.0 * 0.5 = -7.5`
     - England: `0.0 + (-7.5) = -7.5` (still Tier 3 / Neutral, threshold for Tier 2 is -25.0).
     - Pirates: `0.0 + (-7.5) = -7.5` (still Tier 3 / Neutral).
   - No tier changes occurred, so no `reputation_changed` signals emitted from FactionManager.
6. `GameEvents.quest_completed.emit("governors_cargo")`.

**Final state:**
- `player_gold = 650`
- Spain reputation: `15.0` (Neutral)
- England reputation: `-7.5` (Neutral)
- Pirates reputation: `-7.5` (Neutral)
- Netherlands reputation: `0.0` (Neutral) — not a rival of Spain.

### 5.3 Worked Example: Completing `smugglers_run` After `governors_cargo`

**Initial state** (continuing from above):
- `player_gold = 650`
- Reputations: spain=15.0, england=-7.5, netherlands=0.0, pirates=-7.5

**Execution:**

1. `defn.gold_reward = 250`, `defn.reputation_rewards = { "pirates": 25 }`.
2. **Gold:** `player_gold = 650 + 250 = 900`.
3. **Reputation:** `FactionManager.change_reputation("pirates", 25.0)`:
   - Pirates: `-7.5 + 25.0 = 17.5` (Tier 3 / Neutral).
   - Conflict transmission (pirates rivals = spain, netherlands):
     - Penalty = `-25.0 * 0.5 = -12.5`
     - Spain: `15.0 + (-12.5) = 2.5` (Tier 3 / Neutral).
     - Netherlands: `0.0 + (-12.5) = -12.5` (Tier 3 / Neutral).
   - No tier changes.

**Final state:**
- `player_gold = 900`
- spain=2.5, england=-7.5, netherlands=-12.5, pirates=17.5
- Notice: doing work for pirates has eroded the Spain reputation the player earned from `governors_cargo`, and damaged Netherlands standing.

### 5.4 Cumulative Effect: All 5 Starter Quests

Assuming the player completes all 5 starter quests (order: governors_cargo, smugglers_run, silk_road_caribbean, charting_unknown_waters, dutch_trading_company):

| After Quest | Gold | Spain | England | Netherlands | Pirates |
|---|---|---|---|---|---|
| Start | 500 | 0.0 | 0.0 | 0.0 | 0.0 |
| governors_cargo | 650* | 15.0 | -7.5 | 0.0 | -7.5 |
| smugglers_run | 800* | 2.5 | -7.5 | -12.5 | 17.5 |
| silk_road_caribbean | 1045* | -7.5 | 12.5 | -22.5 | 17.5 |
| charting_unknown_waters | 1345* | 12.5 | 2.5 | -22.5 | 7.5 |
| dutch_trading_company | 1770* | 12.5 | -10.0 | 2.5 | -5.0 |

*Gold values approximate — actual amounts depend on cargo costs incurred during trading.

Note: `dutch_trading_company` requires Netherlands >= 25. At this point in the sequence, Netherlands is at -22.5, so the player would need to raise it by other means (e.g., trading at Netherlands ports, or completing this quest earlier in the sequence before Netherlands drops). This demonstrates that quest order matters due to conflict transmission.

### 5.5 Signal Emission Order

When a quest completes, signals are emitted in this order:

1. `quest_objective_completed(quest_id, last_objective_id)` — from the objective evaluation function, for the final objective that crossed its threshold.
2. `quest_completed(quest_id)` — from `_complete_quest()`, after rewards are granted.
3. `reputation_changed(faction_id, old_tier, new_tier)` — from `FactionManager.change_reputation()`, if any tier boundary was crossed. This fires during step 5 of `_complete_quest()`, which is before the `quest_completed` signal in step 6.

Corrected order within `_complete_quest`:
1. State set to COMPLETED.
2. Gold deposited.
3. `reputation_changed` signals (if tier boundaries crossed) — fired during `change_reputation()` calls.
4. `quest_completed` signal emitted.

## 6. Signal Contract

### Signals Emitted

| Signal | Arguments | When |
|---|---|---|
| `quest_completed` | `quest_id: String` | After all rewards have been granted. This is the last signal emitted by `_complete_quest()`. |
| `quest_objective_completed` | `quest_id: String, objective_id: String` | Before `quest_completed`. Emitted by the objective evaluation function when an objective crosses its required threshold. |

### Signals Indirectly Triggered

| Signal | Emitted By | Cause |
|---|---|---|
| `reputation_changed` | `FactionManager` | `change_reputation()` called during reward granting. Only fires if a tier boundary is crossed. |
| `cargo_changed` | `EconomyManager` | `remove_cargo()` called during delivery objective fulfillment (before rewards, during objective check). |

### Signals Subscribed (by UI for reward display)

| Signal | Subscriber | Reaction |
|---|---|---|
| `quest_completed` | `QuestJournal` | Shows notification: `"Quest Complete: <title> (+<gold> gold)"`. Updates gold display. Refreshes journal if open. |
| `quest_objective_completed` | `QuestJournal` | Shows notification: `"Objective Complete: <description>"`. |
| `reputation_changed` | `QuestJournal` | Shows notification: `"<Faction> standing: <TierName>"`. |

## 7. State Machines and Transitions

Reward granting is not a state machine itself but is a side effect of the ACTIVE -> COMPLETED transition (see spec 22). The key invariant is:

```
Rewards are granted if and only if the quest transitions from ACTIVE to COMPLETED.
```

There is no mechanism to grant partial rewards, revoke rewards, or grant rewards without completing the quest.

### Reward Atomicity

All rewards are granted in a single synchronous function call. There is no yield, await, or deferred execution. This means:

- Gold is immediately available after `_complete_quest()` returns.
- Reputation changes (and their conflict transmission cascades) complete synchronously.
- All signals are emitted before `_complete_quest()` returns.

## 8. Edge Cases and Boundary Behavior

| Scenario | Behavior |
|---|---|
| Quest with `gold_reward: 0` | No gold deposited. `print` still logs "granted 0 gold". |
| Quest with empty `reputation_rewards` | Reputation loop body never executes. No reputation changes. |
| Quest with negative reputation reward | `change_reputation()` handles negative values. Reputation decreases. Conflict transmission only activates for positive `amount`, so negative rewards do not cause rival bonuses. |
| EconomyManager is null | Gold reward silently lost. `print` still logs the grant. No error raised. |
| FactionManager is null | Reputation rewards silently skipped. Quest still marked COMPLETED. |
| Multiple quests complete simultaneously | Each gets its own `_complete_quest()` call. Gold and reputation stack. Conflict transmission from each reputation change applies independently. |
| Quest completes while player is at sea | Possible for explore quests (triggered by `port_discovered`, which can fire without docking). Gold and reputation still granted normally. |
| Reputation reward causes tier change | `FactionManager` emits `reputation_changed`. UI shows notification. Price modifiers update via `EconomyManager._on_reputation_changed()`. |
| Reputation reward pushes value beyond [-100, 100] clamp | `FactionManager.change_reputation()` uses `clampf()`. Value stays at boundary. |
| Conflict transmission cascades through multiple rivals | Each faction's rivals are processed independently. No recursive transmission — penalty is applied only to direct rivals of the faction gaining reputation. |

## 9. Data Format

### Reward Section in Quest JSON

```json
{
  "rewards": {
    "gold": 200,
    "reputation": {
      "spain": 15
    }
  }
}
```

### Multi-Faction Reward Example (Hypothetical)

```json
{
  "rewards": {
    "gold": 300,
    "reputation": {
      "spain": 10,
      "england": -5
    }
  }
}
```

This would grant 300 gold, +10 Spain (with -5 to Spain's rivals via conflict transmission), and -5 England (no conflict transmission since amount is negative).

### Reward Catalog (Current Quests)

| Quest ID | Gold | Reputation Changes (Direct) | Estimated Net Reputation (with Conflict Transmission) |
|---|---|---|---|
| `governors_cargo` | 200 | spain +15 | spain +15, england -7.5, pirates -7.5 |
| `smugglers_run` | 250 | pirates +25 | pirates +25, spain -12.5, netherlands -12.5 |
| `silk_road_caribbean` | 350 | england +20 | england +20, spain -10, netherlands -10 |
| `charting_unknown_waters` | 400 | spain +20 | spain +20, england -10, pirates -10 |
| `dutch_trading_company` | 500 | netherlands +25 | netherlands +25, england -12.5, pirates -12.5 |

## 10. Configuration and Tuning Guide

| What to tune | Where | Impact |
|---|---|---|
| Gold reward amount | `rewards.gold` in quest JSON | Higher values accelerate economic progression. Compare to trade profits (~20-50g per trip) to maintain balance. |
| Reputation reward amount | `rewards.reputation.<faction>` in quest JSON | Combined with CONFLICT_TRANSMISSION_RATE (0.5), each point of reputation gained costs 0.5 points with each rival. Tier thresholds are at [-100, -75, -50, -25, 25, 50, 75, 90]. |
| Conflict transmission rate | `CONFLICT_TRANSMISSION_RATE` in `faction_manager.gd` | At 0.5, gaining 20 rep costs 10 per rival. At 1.0, every gain is matched by equal loss. At 0.0, factions are independent. |
| Add item rewards | `_complete_quest()` in `quest_manager.gd` + JSON schema | Add `item_rewards` field to JSON, parse in `from_json()`, grant in `_complete_quest()` by adding to EconomyManager cargo. |
| Add XP or unlock rewards | `_complete_quest()` in `quest_manager.gd` | Add new reward types to the granting sequence. Emit appropriate signals for UI. |
| Scale rewards by difficulty | Quest JSON (manual) or dynamic formula | Currently rewards are static per quest. A future system could scale by distance, danger, or reputation tier. |

## 11. Dependencies

| Dependency | Direction | Purpose |
|---|---|---|
| `EconomyManager.player_gold` | Write | Direct integer addition for gold reward. |
| `FactionManager.change_reputation()` | Call | Triggers reputation change + conflict transmission + potential tier change signal. |
| `GameEvents.quest_completed` | Emit | Notifies UI and any listening systems. |
| `GameEvents.reputation_changed` | Indirectly emitted | FactionManager emits this during `change_reputation()` if a tier boundary is crossed. |
| `QuestJournal` | Reads via signals | Displays notification with quest title and gold amount. Updates gold display. |

## 12. Known Limitations and Future Work

- **No item rewards.** Only gold and reputation are granted. Future work: cargo items, ship upgrades, crew members, map reveals.
- **No reward preview for prerequisites.** Players cannot see what rewards a locked quest would give. The offer panel shows rewards only after prerequisites are met.
- **No reward scaling.** Rewards are fixed per quest definition. A difficulty-based or reputation-tier-based scaling system could make late-game quests more rewarding.
- **No reward for individual objectives.** Rewards only fire on quest completion. Per-objective gold or reputation bonuses could incentivize progress on multi-objective quests.
- **Gold can overflow int range.** No upper bound on `player_gold`. In practice, quest rewards are small enough that this is not a concern.
- **No reward history.** There is no record of which rewards were granted and when. The logbook system could track this in the future.
- **Conflict transmission is invisible in rewards.** The quest offer panel shows direct reputation rewards (e.g., "+15 Spain") but does not warn about rival faction penalties. Players learn about conflict transmission through gameplay experience.

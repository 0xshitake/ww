# 28 — Reputation Effects

## 1. Purpose and Design Intent

Reputation effects are how the faction tier system manifests in gameplay. The primary effect is trade pricing: friendly factions offer discounts, hostile factions charge premiums. The secondary effect is quest gating: certain quests require minimum reputation with specific factions. Together, these create a feedback loop where doing quests for a faction improves trade terms at their ports, which funds further quests, while alienating rivals limits access to their ports and missions.

Design principles:

- **Reputation affects the wallet.** Price modifiers range from 0.80 (Allied, 20% discount) to 1.50 (Hostile, 50% markup). This makes faction standing an economic force, not just a label.
- **Quest gating creates progression.** `min_reputation` prerequisites ensure that high-value quests require earned trust, creating a natural difficulty curve.
- **Effects propagate through signals.** When a tier changes, `reputation_changed` triggers price recalculation across all ports owned by that faction. No polling required.

## 2. Source Files

| File | Role |
|---|---|
| `systems/economy/economy_manager.gd` | `REPUTATION_PRICE_MODIFIERS`, `PORT_FACTIONS`, `_on_reputation_changed()`. |
| `systems/economy/port_economy.gd` | `reputation_modifier` field, `calculate_price()` — applies the modifier. |
| `systems/quests/quest_manager.gd` | `_check_prerequisites()` — reads `min_reputation` from quest definitions. |
| `systems/quests/quest_definition.gd` | `min_reputation` field — per-faction reputation requirements. |
| `systems/quests/faction_manager.gd` | Emits `reputation_changed`, provides `get_reputation()`. |

## 3. State Variables

| Name | Type | Range / Domain | Default | Description |
|---|---|---|---|---|
| `PortEconomy.reputation_modifier` | `float` | 0.80 to 1.50 | `1.0` | Per-port price multiplier derived from faction reputation tier. Applied in `calculate_price()`. |
| `PortEconomy.faction_id` | `String` | faction_id or `""` | `""` | Which faction controls this port. Set during initialization from `PORT_FACTIONS`. |
| `QuestDefinition.min_reputation` | `Dictionary` | `String -> int` | `{}` | Minimum reputation required per faction to accept the quest. |

## 4. Constants and Magic Numbers

### Price Modifiers Per Tier

| Tier Index | Tier Name | Modifier | Effect | Price Impact |
|---|---|---|---|---|
| 0 | Hostile | 1.50 | +50% markup | Buy costs 50% more, sell earns 50% more from port's perspective (player pays more to buy, gets more for selling) |
| 1 | Unfriendly | 1.30 | +30% markup | |
| 2 | Wary | 1.15 | +15% markup | |
| 3 | Neutral | 1.00 | No modifier | Baseline pricing |
| 4 | Acquainted | 0.95 | -5% discount | |
| 5 | Friendly | 0.90 | -10% discount | |
| 6 | Trusted | 0.85 | -15% discount | |
| 7 | Allied | 0.80 | -20% discount | Best possible price |

```gdscript
const REPUTATION_PRICE_MODIFIERS: Array[float] = [
    1.50, 1.30, 1.15, 1.00, 0.95, 0.90, 0.85, 0.80
]
```

### Port-to-Faction Mapping

| Port ID | Faction | Display Name |
|---|---|---|
| `san_miguel` | spain | Spain |
| `havana` | spain | Spain |
| `cartagena` | spain | Spain |
| `port_royal` | england | England |
| `nassau` | england | England |
| `bridgetown` | netherlands | Netherlands |
| `maracaibo` | netherlands | Netherlands |
| `tortuga` | pirates | Pirates |

```gdscript
const PORT_FACTIONS: Dictionary = {
    "san_miguel": "spain", "havana": "spain", "cartagena": "spain",
    "port_royal": "england", "nassau": "england",
    "bridgetown": "netherlands", "maracaibo": "netherlands",
    "tortuga": "pirates",
}
```

### Quest Prerequisites (Current Catalog)

| Quest ID | min_reputation | Description |
|---|---|---|
| `governors_cargo` | `{}` | No reputation requirement. |
| `smugglers_run` | `{}` | No reputation requirement. |
| `silk_road_caribbean` | `{}` | No reputation requirement. |
| `charting_unknown_waters` | `{}` | No reputation requirement. |
| `dutch_trading_company` | `{ "netherlands": 25 }` | Requires Acquainted (Tier 4+) with Netherlands. |

## 5. Formulas and Algorithms

### 5.1 Price Calculation Formula

```
calculate_price(trade_good) -> float:
  tier = get_price_tier(trade_good.good_id)   # based on stock level
  return base_price * tier.multiplier * reputation_modifier
```

The three factors are:
1. **Base price** — intrinsic value of the good (from TradeGood resource).
2. **Stock tier multiplier** — supply/demand at this port (0.4 to 2.0, see economy spec).
3. **Reputation modifier** — faction relationship (0.80 to 1.50).

**Worked example: Buying rum at a Spain port**

Given:
- Rum base_price = 10 gold
- Port stock: Normal tier (multiplier 1.0)
- Player reputation with Spain: Friendly (Tier 5, modifier 0.90)

```
price = 10 * 1.0 * 0.90 = 9.0 gold per unit
```

Compared to Neutral (modifier 1.0): `10 * 1.0 * 1.0 = 10.0`. **Savings: 1.0 gold per unit (10%).**

**Worked example: Buying at Hostile port**

Same scenario but Spain reputation at Hostile (Tier 0, modifier 1.50):

```
price = 10 * 1.0 * 1.50 = 15.0 gold per unit
```

Compared to Neutral: **Markup: 5.0 gold per unit (50%).**

### 5.2 Price Modifier Update Flow

```
When reputation_changed(faction_id, old_tier, new_tier) fires:
  EconomyManager._on_reputation_changed(faction_id, old_tier, new_tier):
    1. modifier = REPUTATION_PRICE_MODIFIERS[clamp(new_tier, 0, 7)]
    2. For each port_id in port_economies:
         If port_economy.faction_id == faction_id:
           port_economy.reputation_modifier = modifier
    3. If player is docked at a port:
         _emit_price_updates(current_port_id)
```

**Worked example:** Player completes a quest granting +30 Spain rep, pushing Spain from Tier 3 (Neutral) to Tier 4 (Acquainted).

1. `reputation_changed("spain", 3, 4)` fires.
2. EconomyManager receives signal.
3. `modifier = REPUTATION_PRICE_MODIFIERS[4] = 0.95`.
4. Ports with `faction_id == "spain"`: san_miguel, havana, cartagena.
5. All three get `reputation_modifier = 0.95`.
6. If player is docked at havana, `_emit_price_updates("havana")` fires `price_updated` signals for each good.
7. Market UI refreshes to show new prices.

### 5.3 Multi-Tier Price Impact Table

For a good with base_price = 20 at Normal stock (multiplier 1.0):

| Tier | Name | Modifier | Price | vs Neutral |
|---|---|---|---|---|
| 0 | Hostile | 1.50 | 30.0 | +10.0 (+50%) |
| 1 | Unfriendly | 1.30 | 26.0 | +6.0 (+30%) |
| 2 | Wary | 1.15 | 23.0 | +3.0 (+15%) |
| 3 | Neutral | 1.00 | 20.0 | baseline |
| 4 | Acquainted | 0.95 | 19.0 | -1.0 (-5%) |
| 5 | Friendly | 0.90 | 18.0 | -2.0 (-10%) |
| 6 | Trusted | 0.85 | 17.0 | -3.0 (-15%) |
| 7 | Allied | 0.80 | 16.0 | -4.0 (-20%) |

**Hostile-to-Allied swing:** 30.0 to 16.0 = 46.7% price reduction. For a 10-unit cargo hold, that is 140 gold saved per trip on this one good.

### 5.4 Combined Stock and Reputation Effects

For base_price = 20, showing extremes:

| Stock Tier | Stock Mult | Neutral (1.0) | Hostile (1.50) | Allied (0.80) |
|---|---|---|---|---|
| Scarce | 2.0 | 40.0 | 60.0 | 32.0 |
| Normal | 1.0 | 20.0 | 30.0 | 16.0 |
| Surplus | 0.4 | 8.0 | 12.0 | 6.4 |

**Maximum price:** Scarce stock + Hostile = `20 * 2.0 * 1.50 = 60.0` (3x base).
**Minimum price:** Surplus stock + Allied = `20 * 0.4 * 0.80 = 6.4` (0.32x base).
**Full range ratio:** 60.0 / 6.4 = **9.375x** price difference between worst and best conditions.

### 5.5 Quest Prerequisite Check

```
_check_prerequisites(defn) -> bool:
  for faction_id in defn.min_reputation:
    required = defn.min_reputation[faction_id]
    actual = FactionManager.get_reputation(faction_id)
    if actual < required:
      return false
  return true
```

**Worked example: `dutch_trading_company` requires `{ "netherlands": 25 }`**

- Player's Netherlands reputation: 20.0.
- `20.0 < 25` -> return `false`. Quest not available.
- Player completes a trade that triggers reputation gain, bringing Netherlands to 30.0.
- Next time player docks at bridgetown: `30.0 < 25` is `false`, so the check does NOT return false. Loop completes. Return `true`. Quest appears as available.

### 5.6 Reputation Effect on Trade Profitability

Consider a trade route: buy rum at Tortuga (pirates), sell at Havana (spain).

Scenario A: Neutral with both factions.
- Buy at Tortuga: `10 * 1.0 * 1.0 = 10.0` per unit.
- Sell at Havana: `10 * 1.0 * 1.0 = 10.0` per unit.
- Profit: 0.0 per unit (stock tiers would create the actual spread).

Scenario B: Allied with Pirates, Hostile with Spain.
- Buy at Tortuga: `10 * 1.0 * 0.80 = 8.0` per unit (allied discount).
- Sell at Havana: `10 * 1.0 * 1.50 = 15.0` per unit (hostile markup).
- Note: The reputation modifier applies equally to buy and sell prices. When buying, lower is better (player pays less). When selling, **higher modifier means the port values goods more highly** — but the modifier is on the port's price calculation. At a Hostile port, goods are priced higher, so the player receives more gold when selling.

Wait — re-examining the code: `calculate_price()` returns a single price used for both buying and selling. When buying, the player pays `ceili(price)`. When selling, the player receives `floori(price)`. So a Hostile port's higher prices are bad for buying (player pays more) but good for selling (player receives more). A Friendly port's lower prices are good for buying but bad for selling.

**Trade strategy implication:** Buy from friendly factions (low prices), sell at hostile factions (high prices). This creates an interesting tension — the player profits from maintaining asymmetric relationships.

## 6. Signal Contract

### Signal Flow

```
FactionManager.change_reputation()
  └─> emits reputation_changed(faction_id, old_tier, new_tier)
        ├─> EconomyManager._on_reputation_changed()
        │     └─> updates reputation_modifier on all ports of that faction
        │     └─> emits price_updated signals if player is docked
        │           └─> MarketScreen refreshes price display
        └─> QuestJournal._on_reputation_changed()
              └─> shows notification
              └─> refreshes journal if open
```

### Signals Involved

| Signal | Emitter | Subscriber | Effect |
|---|---|---|---|
| `reputation_changed` | FactionManager | EconomyManager | Updates `reputation_modifier` on ports, refreshes prices. |
| `reputation_changed` | FactionManager | QuestJournal | Shows tier change notification. |
| `price_updated` | EconomyManager | MarketScreen (UI) | Refreshes displayed prices for affected goods. |

### Indirect Effects (No Signal, Evaluated on Demand)

| Effect | When Evaluated | Mechanism |
|---|---|---|
| Quest prerequisite check | On `player_docked` signal | `get_available_quests_at_port()` calls `_check_prerequisites()` which reads `FactionManager.get_reputation()`. |

## 7. State Machines and Transitions

There is no dedicated state machine for reputation effects. Effects are reactive:

### Price Modifier Lifecycle

```
[Default: 1.0]
    │
    │ reputation_changed signal
    v
[Updated: REPUTATION_PRICE_MODIFIERS[new_tier]]
    │
    │ next reputation_changed for same faction
    v
[Updated again]
```

The modifier is set once per tier change and persists until the next tier change for that faction.

### Quest Availability Lifecycle

```
[Quest Hidden]  (prerequisites not met)
    │
    │ reputation reaches min_reputation threshold
    │ (evaluated on next dock event)
    v
[Quest Available]  (shown in offer panel)
    │
    │ player accepts or reputation drops below threshold
    v
[Quest Accepted] or [Quest Hidden again]
```

Note: If a quest is available and the player does not accept it, then reputation drops below the threshold (due to conflict transmission from another action), the quest will not be offered again until reputation recovers. This is evaluated per dock event, not continuously.

## 8. Edge Cases and Boundary Behavior

| Scenario | Behavior |
|---|---|
| Port with no faction (`faction_id = ""`) | `reputation_modifier` stays at default 1.0 forever. No faction-based pricing. |
| Port not in `PORT_FACTIONS` mapping | `faction_id` set to `""` during initialization. Same as above. |
| Tier changes while player is at sea | `reputation_modifier` updates on all ports of that faction immediately, but `_emit_price_updates` only fires if player is docked. Prices are correct when player next docks. |
| Tier changes while player is docked at affected port | `_emit_price_updates` fires immediately. Market UI refreshes. Player sees prices change in real time. |
| Multiple tier changes in one frame (e.g., quest grants rep to two factions that share a port) | Each `reputation_changed` signal triggers `_on_reputation_changed` independently. The port's `reputation_modifier` is overwritten by the latest. Since one port can only belong to one faction, this is not actually an issue. |
| Quest `min_reputation` set to 0 | `get_reputation()` returns 0.0 at start. `0.0 < 0` is false, so prerequisite passes. Quest available from the start. |
| Quest `min_reputation` set to negative value (e.g., -50) | Prerequisite met as long as reputation is >= -50. Unusual but functional — could gate quests behind "earn forgiveness" scenarios. |
| Quest `min_reputation` for multiple factions | All must be satisfied. E.g., `{ "spain": 25, "england": 25 }` requires Acquainted with both, which is difficult due to their rivalry. |
| `REPUTATION_PRICE_MODIFIERS` has fewer than 8 entries | `clampi(new_tier, 0, 7)` could produce an out-of-bounds index. The constant must have exactly 8 entries matching `TIER_THRESHOLDS.size()`. |
| Reputation modifier of 0.0 | Not in current data. Would make all goods free. The minimum modifier is 0.80. |

## 9. Data Format

### REPUTATION_PRICE_MODIFIERS Lookup Table

```gdscript
const REPUTATION_PRICE_MODIFIERS: Array[float] = [
    1.50,  # Tier 0: Hostile
    1.30,  # Tier 1: Unfriendly
    1.15,  # Tier 2: Wary
    1.00,  # Tier 3: Neutral
    0.95,  # Tier 4: Acquainted
    0.90,  # Tier 5: Friendly
    0.85,  # Tier 6: Trusted
    0.80   # Tier 7: Allied
]
```

### PORT_FACTIONS Mapping

```gdscript
const PORT_FACTIONS: Dictionary = {
    "san_miguel": "spain",
    "havana": "spain",
    "cartagena": "spain",
    "port_royal": "england",
    "nassau": "england",
    "bridgetown": "netherlands",
    "maracaibo": "netherlands",
    "tortuga": "pirates",
}
```

### Faction Port Distribution

| Faction | Ports | Count |
|---|---|---|
| Spain | san_miguel, havana, cartagena | 3 |
| England | port_royal, nassau | 2 |
| Netherlands | bridgetown, maracaibo | 2 |
| Pirates | tortuga | 1 |

Spain controls the most ports (3), making Spain reputation the most impactful for trade pricing across the map.

### Quest min_reputation JSON Format

```json
{
  "prerequisites": {
    "min_reputation": {
      "netherlands": 25
    },
    "completed_quests": []
  }
}
```

## 10. Configuration and Tuning Guide

| What to tune | Where | Impact |
|---|---|---|
| Price modifier values | `REPUTATION_PRICE_MODIFIERS` in `economy_manager.gd` | Steeper curve = more reward for faction investment. Flatter curve = faction rep matters less for economy. |
| Price modifier for Hostile | `REPUTATION_PRICE_MODIFIERS[0]` | Currently 1.50 (50% markup). Values above 2.0 would make hostile ports nearly unusable. Values below 1.2 would remove economic penalty. |
| Price modifier for Allied | `REPUTATION_PRICE_MODIFIERS[7]` | Currently 0.80 (20% discount). Lower values (0.50) create strong economic incentive. Higher values (0.95) diminish the reward. |
| Port-faction assignments | `PORT_FACTIONS` in `economy_manager.gd` | Determines which ports are affected by each faction's reputation. Adding ports or changing ownership affects trade route economics. |
| Quest reputation prerequisites | `min_reputation` in quest JSON | Higher thresholds create longer progression chains. Lower thresholds make quests more accessible. Use tier boundaries (25, 50, 75, 90) as guidelines. |
| Add sell-price modifier | `economy_manager.gd` sell_good function | Could use a separate modifier for selling vs buying. Currently the same modifier applies to both, which means hostile ports are expensive to buy at but lucrative to sell at. |
| Add port access restriction | New code in dock mechanics | Could deny docking at ports when reputation is Hostile (Tier 0). Would require a new check in the dock event handler. |
| Add reputation-gated services | Port service systems | Repair, crew hiring, or ship upgrades could require minimum reputation levels at the port's faction. |

## 11. Dependencies

| Dependency | Direction | Purpose |
|---|---|---|
| `FactionManager` | Provides signal + API | Emits `reputation_changed`. Provides `get_reputation()` for prerequisite checks. |
| `EconomyManager` | Consumes signal, owns constants | Subscribes to `reputation_changed`. Owns `REPUTATION_PRICE_MODIFIERS` and `PORT_FACTIONS`. |
| `PortEconomy` | Stores modifier, applies in formula | `reputation_modifier` field multiplied into `calculate_price()`. |
| `QuestManager` | Consumes API | Reads `get_reputation()` for prerequisite evaluation. |
| `QuestDefinition` | Data source | `min_reputation` dictionary defines quest prerequisites. |
| `GameEvents` | Transport | `reputation_changed` signal bus. |

## 12. Known Limitations and Future Work

- **Same modifier for buy and sell.** The `reputation_modifier` scales both buy and sell prices equally. This creates the quirk where hostile ports are expensive to buy from but profitable to sell to. A split modifier (buy multiplier vs sell multiplier) would give designers more control.
- **No port access restrictions.** Even at Hostile reputation, the player can dock and trade. Future work could deny docking, restrict services, or trigger hostile NPC encounters at low reputation.
- **No reputation-gated port services.** Repairs, crew hiring, and ship upgrades are not gated by faction reputation. Adding tier requirements to these services would deepen the faction system.
- **Static PORT_FACTIONS mapping.** Port ownership is hardcoded and permanent. Dynamic faction control (through events, quests, or conquest) is not supported.
- **No reputation-based NPC behavior.** NPCs do not react to the player's faction standing. Dialogue, NPC movement, and encounter hostility could all be influenced by reputation.
- **Limited quest prerequisite expressiveness.** Only `min_reputation` (minimum threshold) is supported. Future work could add `max_reputation` (maximum threshold, for quests from rival factions), `tier_exactly` (specific tier required), or compound conditions.
- **No visual indicators in world.** There is no visual feedback (port colors, flag changes, NPC reactions) when the player's reputation changes. Effects are only visible in the journal and through price numbers.
- **Price modifier does not affect quest cargo costs.** When delivering cargo for a quest, the cargo was purchased at market price (with reputation modifier), but the quest reward is fixed. This means friendly ports provide cheaper quest cargo, creating a hidden benefit of high reputation beyond the explicit reward.

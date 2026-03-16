# 17 -- Player Wallet

## 1. Purpose and Design Intent

The player wallet is the single authoritative store of the player's gold. Rather than a separate class, gold is stored as a plain integer on the `EconomyManager` autoload singleton. Other systems that need gold (ShipManager for repairs, QuestManager for rewards) access it through well-defined delegation patterns -- never through their own local copies.

Design goals:

- **Single source of truth.** One variable (`EconomyManager.player_gold`) is the canonical gold amount. No duplication, no sync bugs.
- **Cross-system access without coupling.** ShipManager uses a getter/setter property. QuestManager uses `get_node`. Neither imports EconomyManager's class.
- **Simplicity.** Gold is an integer. No fractional gold, no multiple currencies, no wallet object. The simplest design that works.

## 2. Source Files

| File | Role |
|---|---|
| `systems/economy/economy_manager.gd` | Owns `player_gold` variable |
| `systems/ship/ship_manager.gd` | Delegates `gold` property via getter/setter to EconomyManager |
| `systems/quests/quest_manager.gd` | Reads gold via `get_node()`, deposits rewards directly |

## 3. State Variables

| Name | Type | Range | Default | Location |
|---|---|---|---|---|
| `player_gold` | `int` | 0..unbounded | `STARTING_GOLD` (500) | `EconomyManager` (has setter that emits `gold_changed`) |
| `gold` (property) | `int` | Delegates to `player_gold` | -- | `ShipManager` |

There is only ONE actual gold value. `ShipManager.gold` is a computed property that reads/writes the same underlying `EconomyManager.player_gold`.

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|---|---|---|---|
| `STARTING_GOLD` | `500` | gold | Starting capital. Enough to buy roughly 33 units of Rum (at base price 15) or 8 units of Silk (at base price 60). Balances early-game exploration funding against meaningful trade decisions. |

### Gold Requirements at Game Start (with default Sloop, 80-ton capacity, 30-ton provisions = 50 usable tons)

| Strategy | Good | Units | Weight | Cost (Normal tier) | Affordable? |
|---|---|---|---|---|---|
| Fill hold with cheap goods | Salt (5g, 3t) | 16 | 48t | 80g | Yes (420g left) |
| Fill hold with mid goods | Rum (15g, 3t) | 16 | 48t | 240g | Yes (260g left) |
| Fill hold with expensive goods | Silk (60g, 1t) | 50 | 50t | 3000g | No (can buy 8) |
| Mix: 10 Rum + 5 Coffee | -- | 15 | 40t | 240g | Yes (260g left) |

The 500g starting gold forces players to begin with cheap-to-mid goods and work up to luxuries.

## 5. Formulas and Algorithms

### 5.0 Setter and Signal Emission

`player_gold` uses a GDScript setter that emits `GameEvents.gold_changed` on any mutation:

```gdscript
var player_gold: int = STARTING_GOLD:
    set(value):
        if value != player_gold:
            player_gold = value
            GameEvents.gold_changed.emit(player_gold)
```

The setter fires for every gold change -- trades, quest rewards, repairs, provision restocks. The guard `if value != player_gold` prevents spurious emissions when writing the same value. The signal carries the new balance, not the delta, so subscribers always see the current authoritative amount.

This means all paths that modify `player_gold` (including `ShipManager.gold` setter delegation and direct `econ.player_gold += reward` from QuestManager) automatically emit the signal without any additional code at the call site.

### 5.1 Gold Deduction (Buy)

In `EconomyManager.buy_good()`:

```
# Per-unit loop accumulates total_cost
player_gold -= total_cost
```

The per-unit loop (see spec 16) ensures the player can only spend gold they have. If mid-purchase the running total exceeds `player_gold`, the loop breaks and only deducts what was actually bought.

**Worked example:**
- Player has 100 gold
- Buying Rum at Normal tier (15g each)
- Units 1--6: 15g each = 90g total. Player gold: 100 - 90 = 10g
- Unit 7: 15g would make total 105g > 100g. Loop breaks at i=6.
- Final: player_gold = 10, bought 6 units.

### 5.2 Gold Addition (Sell)

In `EconomyManager.sell_good()`:

```
# Per-unit loop accumulates total_earned
player_gold += total_earned
```

No upper bound on gold. The player can accumulate unlimited wealth.

### 5.3 Gold Addition (Quest Reward)

In `QuestManager._complete_quest()`:

```
var econ := get_node_or_null("/root/EconomyManager")
if econ:
    econ.player_gold += defn.gold_reward
```

Quest rewards are added directly -- no per-unit loop, no rounding, no tier calculation. The reward amount is the flat integer from the quest definition.

### 5.4 Gold Deduction (Ship Repair)

In `ShipManager.repair_section()` and `repair_sails()`:

```
gold -= cost    # Uses the ShipManager.gold setter
```

Which translates to:

```
var econ := get_node_or_null("/root/EconomyManager")
if econ:
    econ.player_gold = value
```

The setter writes directly to `EconomyManager.player_gold`.

### 5.5 Gold Deduction (Provisions Restock)

In `ShipManager.restock_provisions()`:

```
gold -= provisions.get_restock_cost(purchased)
```

Same delegation pattern as repairs.

### 5.6 ShipManager Gold Delegation

```gdscript
var gold: int:
    get:
        var econ := get_node_or_null("/root/EconomyManager")
        return econ.player_gold if econ else 0
    set(value):
        var econ := get_node_or_null("/root/EconomyManager")
        if econ:
            econ.player_gold = value
```

- The getter returns 0 if EconomyManager is not found (safety fallback).
- The setter silently does nothing if EconomyManager is not found.
- Writing through this setter triggers EconomyManager's `player_gold` setter, which emits `GameEvents.gold_changed`.

### 5.7 QuestManager Gold Read

```gdscript
func get_gold() -> int:
    var econ := get_node_or_null("/root/EconomyManager")
    return econ.player_gold if econ else 0
```

Used to check if the player can afford quest-related costs (if any). Read-only access.

## 6. Signal Contract

Gold changes emit a dedicated `gold_changed` signal via the `player_gold` setter:

| Direction | Signal | When Gold Changes | Context |
|---|---|---|---|
| Emits | `GameEvents.gold_changed(new_amount)` | On every mutation | Setter emits automatically. Subscribers: Journal, Cargo. |
| Emits | `GameEvents.trade_completed` | After buy/sell | MarketScreen updates gold display in `_update_all_rows()` |
| Emits | `GameEvents.cargo_changed` | After buy/sell/remove_cargo | CargoPanel updates gold display |

All gold mutations -- trades, quest rewards, repairs, provision restocks -- now emit `gold_changed` automatically through the setter. UI no longer needs to piggyback on unrelated signals to detect gold changes.

## 7. State Machines and Transitions

Gold has no state machine. It is a single integer that increases (sell, quest reward) or decreases (buy, repair, restock). There are no states, tiers, or thresholds that trigger behavior changes.

### Implicit States (not codified)

| Condition | Informal State | Impact |
|---|---|---|
| `player_gold = 0` | Broke | Cannot buy goods, cannot repair, cannot restock provisions |
| `player_gold < cheapest_good_price` | Effectively broke for trading | May still afford repairs |
| `player_gold >= 500` | Starting wealth or above | Full trading freedom |

None of these states are checked or trigger events.

## 8. Edge Cases and Boundary Behavior

| Edge Case | Behavior |
|---|---|
| Gold reaches 0 | No special handling. Player simply cannot buy. `can_buy()` returns false for all goods. |
| Gold goes negative | **Cannot happen** through normal buy path (per-unit loop checks before each deduction). However, `ShipManager.gold = value` setter does no bounds check. A direct `econ.player_gold += defn.gold_reward` with negative reward would go negative. |
| EconomyManager not loaded when ShipManager reads gold | Returns 0 (fallback in getter). |
| EconomyManager not loaded when ShipManager writes gold | Write silently fails (setter does nothing). |
| EconomyManager not loaded when QuestManager deposits reward | `if econ:` check prevents null access. Reward is lost. |
| Multiple systems write gold in same frame | No mutex or transaction. Last write wins. However, current code has no simultaneous writes -- trades, repairs, and quests happen sequentially in response to player actions. |
| Integer overflow | Godot `int` is 64-bit signed. Overflow at 9.2 quintillion gold. Not a practical concern. |

## 9. Data Format

### 9.1 Runtime State

```
EconomyManager.player_gold = 500    # single int
```

### 9.2 Access Patterns

| System | Access Method | Read/Write |
|---|---|---|
| EconomyManager (self) | Direct: `player_gold` | R/W |
| ShipManager | Property delegation: `gold` getter/setter | R/W |
| QuestManager | `get_node("/root/EconomyManager").player_gold` | R/W |
| MarketScreen | `EconomyManager.player_gold` (autoload reference) | R |
| CargoPanel | `EconomyManager.player_gold` (autoload reference) | R |

### 9.3 Serialization (future)

Not currently implemented. A save system would need to persist:
```json
{
    "player_gold": 1250
}
```

## 10. Configuration and Tuning Guide

### Adjusting Starting Gold

| STARTING_GOLD | Effect |
|---|---|
| 100 | Very tight. Player can barely fill a Sloop. Forces immediate cheap-good trading. |
| 250 | Moderate. One full load of mid-tier goods. |
| 500 (current) | Comfortable. Can experiment with different goods. |
| 1000 | Generous. Can buy some luxury goods from the start. |
| 2000 | Easy mode. Silk trading viable immediately. |

### Gold Sinks and Sources

Current gold sinks:
- Buying trade goods
- Ship hull repair (2 gold per HP)
- Sail repair (3 gold per %)
- Provisions restock

Current gold sources:
- Selling trade goods
- Quest rewards (`defn.gold_reward`)

If gold inflation becomes a problem (player accumulates too much), consider:
- Port docking fees
- Crew wages (periodic gold drain)
- Insurance costs
- Higher repair costs at hostile ports

## 11. Dependencies

| Dependency | Direction | Nature |
|---|---|---|
| `economy_manager.gd` | Owner | Defines and holds `player_gold` |
| `ship_manager.gd` | Consumer | Reads/writes via property delegation |
| `quest_manager.gd` | Consumer | Reads via `get_gold()`, writes via direct assignment |
| `market_screen.gd` | Consumer | Reads for display |
| `cargo_panel.gd` | Consumer | Reads for display |
| Autoload system | Infrastructure | EconomyManager must be autoloaded before ShipManager and QuestManager |

## 12. Known Limitations and Future Work

| Limitation | Impact | Future Direction |
|---|---|---|
| ~~No `gold_changed` signal~~ | ~~Resolved.~~ `player_gold` setter now emits `GameEvents.gold_changed(new_amount)` on every mutation | -- |
| No lower bound check | Direct assignment could set gold negative | Add setter validation: `player_gold = maxi(0, value)` |
| No transaction logging | Cannot show player where gold was spent/earned | Add transaction log for Logbook integration |
| No multiple currencies | Cannot model doubloons, pieces of eight, etc. | Add currency system if historical flavor demands it |
| No gold display formatting | Large numbers shown as raw integers (e.g., "12345") | Add thousand separators or abbreviations (e.g., "12.3k") |
| No interest or investment | Gold sitting in wallet has no growth mechanic | Consider bank/investment system at ports |
| ShipManager getter returns 0 when EconomyManager missing | Could mask initialization bugs | Add warning in getter when EconomyManager is null |

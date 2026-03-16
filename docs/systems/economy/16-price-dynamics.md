# 16 -- Price Dynamics

## 1. Purpose and Design Intent

Price dynamics define how the cost of every trade good is calculated at every port, how prices change in response to player actions, and how the player perceives price trends. The system creates a feedback loop: buying drives prices up, selling drives prices down, and NPC recovery drifts prices back toward equilibrium.

Design goals:

- **Per-unit recalculation.** Each unit bought or sold recalculates the price, so bulk trades have diminishing (buying) or increasing (selling) marginal returns. This prevents trivially profitable arbitrage.
- **Asymmetric rounding.** Buy prices use `ceili()` (round up), sell prices use `floori()` (round down). The house always wins -- the player pays a fractional-gold spread on every transaction.
- **Trend visibility.** The player can compare current prices against the last time they visited a port, creating information-as-reward for exploration.

## 2. Source Files

| File | Role |
|---|---|
| `systems/economy/port_economy.gd` | `calculate_price()`, `get_trend()`, `snapshot_prices()` |
| `systems/economy/economy_manager.gd` | `buy_good()`, `sell_good()`, per-unit loops, rounding |

## 3. State Variables

| Name | Type | Range | Default | Location |
|---|---|---|---|---|
| `reputation_modifier` | `float` | 0.80..1.50 | `1.0` | PortEconomy |
| `stocks[good_id]` | `int` | 0..100 | Set at init | PortEconomy |
| `last_seen_prices[good_id]` | `float` | 0.0..inf | Not set until first departure | PortEconomy |
| `player_gold` | `int` | 0..inf | 500 | EconomyManager |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|---|---|---|---|
| Tier multipliers | 2.0, 1.4, 1.0, 0.7, 0.4 | dimensionless | See spec 15 for full tier table |
| Trend threshold | `0.5` | gold | Price must change by more than 0.5 gold to register as a trend. Prevents noise from fractional changes. |
| `REPUTATION_PRICE_MODIFIERS` | [1.50, 1.30, 1.15, 1.00, 0.95, 0.90, 0.85, 0.80] | dimensionless | 8 tiers indexed 0 (hostile) to 7 (max friendly). Neutral = index 3 (1.00). |
| Buy rounding | `ceili()` | -- | Round up to nearest integer. Player always pays at least 1g. |
| Sell rounding | `floori()` | -- | Round down to nearest integer. Player never earns more than the float price. |

## 5. Formulas and Algorithms

### 5.1 Core Price Formula

```
price = base_price * tier_multiplier * reputation_modifier
```

Where:
- `base_price` is from the TradeGood resource (integer).
- `tier_multiplier` is from the STOCK_TIERS array based on current stock ratio.
- `reputation_modifier` is from the port's faction reputation (1.0 = neutral).

**Worked example -- Rum at a neutral port:**
- base_price = 15
- Stock = 50, ratio = 0.50, tier = Normal, multiplier = 1.0
- reputation_modifier = 1.0
- Price = 15 * 1.0 * 1.0 = **15.0 gold**

**Worked example -- Silk at a hostile Spanish port with low stock:**
- base_price = 60
- Stock = 18, ratio = 0.18, tier = Scarce, multiplier = 2.0
- reputation_modifier = 1.30 (tier 1, hostile)
- Price = 60 * 2.0 * 1.30 = **156.0 gold**

**Worked example -- Salt at a friendly English port with surplus:**
- base_price = 5
- Stock = 90, ratio = 0.90, tier = Surplus, multiplier = 0.4
- reputation_modifier = 0.85 (tier 6, friendly)
- Price = 5 * 0.4 * 0.85 = **1.7 gold**
- Buy price: ceili(1.7) = **2 gold**
- Sell price: floori(1.7) = **1 gold**

### 5.2 Per-Unit Buy Recalculation

When the player buys N units, each unit is processed individually:

```
total_cost = 0
for i in range(actual_qty):
    unit_price = port_econ.calculate_price(trade_good)   # price at CURRENT stock
    total_cost += ceili(unit_price)
    if total_cost > player_gold:
        total_cost -= ceili(unit_price)                   # undo last unit
        actual_qty = i                                     # bought i units total
        break
    port_econ.buy_stock(good_id, 1)                       # stock decreases by 1
```

**Worked example -- Buying 5 Rum at stock=42, neutral port:**

| Unit | Stock Before | Ratio | Tier | Raw Price | ceili() | Running Total |
|---|---|---|---|---|---|---|
| 1 | 42 | 0.42 | Normal (1.0) | 15.0 | 15 | 15 |
| 2 | 41 | 0.41 | Normal (1.0) | 15.0 | 15 | 30 |
| 3 | 40 | 0.40 | Normal (1.0) | 15.0 | 15 | 45 |
| 4 | 39 | 0.39 | Low (1.4) | 21.0 | 21 | 66 |
| 5 | 38 | 0.38 | Low (1.4) | 21.0 | 21 | 87 |

**Total cost: 87 gold** for 5 units of Rum. The price jumped at unit 4 when stock crossed from Normal to Low tier.

Note: Stock = 40, ratio = 0.40 falls in Normal tier because 0.40 >= 0.4 (Normal min_ratio) and 0.40 < 0.6 (Normal max_ratio). Stock = 39, ratio = 0.39 falls in Low because 0.39 >= 0.2 and 0.39 < 0.4.

### 5.3 Per-Unit Sell Accumulation

Selling works symmetrically with buying -- price is calculated BEFORE the stock mutation:

```
total_earned = 0
for i in range(actual_qty):
    unit_price = port_econ.calculate_price(trade_good)  # price BEFORE stock increase
    sold = port_econ.sell_stock(good_id, 1)              # stock increases by 1
    if sold == 0:
        actual_qty = i
        break
    total_earned += floori(unit_price)
```

**Symmetric with buying:** Both buy and sell calculate the price at the current stock level BEFORE mutating stock. This means the player gets the pre-increase price on sells, matching the pre-decrease price they pay on buys.

**Worked example -- Selling 3 Coffee at stock=59, neutral port:**

| Unit | Stock Before | Ratio | Tier | Raw Price | floori() | sell_stock() | Stock After | Running Total |
|---|---|---|---|---|---|---|---|---|
| 1 | 59 | 0.59 | Normal (1.0) | 18.0 | 18 | +1 | 60 | 18 |
| 2 | 60 | 0.60 | Normal (1.0) | 18.0 | 18 | +1 | 61 | 36 |
| 3 | 61 | 0.61 | Abundant (0.7) | 12.6 | 12 | +1 | 62 | 48 |

**Total earned: 48 gold** for 3 units. The price dropped at unit 3 when stock had already crossed into Abundant tier. Compare with the old behavior where price was calculated after the stock increase: the player now earns the higher pre-mutation price for each unit.

### 5.4 Buy-Sell Spread

Because buying uses `ceili()` and selling uses `floori()`, there is always a spread at non-integer prices:

| Good | Stock | Tier | Raw Price | Buy (ceili) | Sell (floori) | Spread |
|---|---|---|---|---|---|---|
| Salt | 90 | Surplus | 2.0 | 2 | 2 | 0 |
| Salt | 90 | Surplus, hostile (1.3) | 2.6 | 3 | 2 | 1 |
| Silk | 50 | Normal | 60.0 | 60 | 60 | 0 |
| Coffee | 70 | Abundant | 12.6 | 13 | 12 | 1 |

When the raw price is already an integer, the spread is 0. Otherwise, the spread is always 1 gold.

### 5.5 Trend Detection

```
get_trend(trade_good) -> int:
    current_price = calculate_price(trade_good)
    last_price = last_seen_prices.get(good_id, -1.0)
    if last_price < 0.0:
        return 0                            # never visited
    if current_price > last_price + 0.5:
        return 1                            # price went up
    elif current_price < last_price - 0.5:
        return -1                           # price went down
    return 0                                # stable
```

The threshold of 0.5 prevents tiny fluctuations from showing false trend arrows.

**Worked example:**
- Player last visited Havana when Rum stock was 50 (price = 15.0)
- `last_seen_prices["rum"] = 15.0`
- NPC ticks have not changed stock (still 50)
- But reputation improved: modifier went from 1.0 to 0.90
- Current price = 15 * 1.0 * 0.90 = 13.5
- Delta = 13.5 - 15.0 = -1.5
- `-1.5 < -0.5` --> trend = **-1** (price went down, shown as green "v")

### 5.6 Price Snapshot on Departure

When the player departs a port (`_on_player_departed`), `snapshot_prices()` is called:

```
for good_id in stocks:
    last_seen_prices[good_id] = calculate_price(trade_good)
```

This captures the prices AT THE MOMENT OF DEPARTURE, which become the baseline for trend comparison on the next visit.

### 5.7 Reputation Price Modifier Application

When `GameEvents.reputation_changed` fires:

1. EconomyManager finds the new modifier from `REPUTATION_PRICE_MODIFIERS[clampi(new_tier, 0, 7)]`.
2. Updates `port_econ.reputation_modifier` for every port controlled by that faction.
3. If the player is currently docked, emits `price_updated` signals to refresh the UI.

**Worked example -- Player reputation with Spain improves from tier 3 to tier 4:**
- Old modifier: `REPUTATION_PRICE_MODIFIERS[3]` = 1.00
- New modifier: `REPUTATION_PRICE_MODIFIERS[4]` = 0.95
- All Spanish ports (san_miguel, havana, cartagena) get `reputation_modifier = 0.95`
- Rum at stock 50 was 15.0, now 15 * 1.0 * 0.95 = **14.25**
- Buy price: ceili(14.25) = **15** (unchanged due to rounding)
- Sell price: floori(14.25) = **14** (was 15 -- player earns less, but prices are more favorable for buying)

## 6. Signal Contract

| Direction | Signal | Parameters | Context |
|---|---|---|---|
| Emits | `GameEvents.price_updated` | `(port_id, good_id, new_price)` | After buy/sell completes, after NPC tick (current port only), after reputation change |
| Emits | `GameEvents.trade_completed` | `(port_id, good_id, quantity, is_buy)` | After successful buy or sell |
| Emits | `GameEvents.cargo_changed` | `(cargo: Dictionary)` | After buy, sell, or remove_cargo |
| Subscribes | `GameEvents.reputation_changed` | `(faction_id, old_tier, new_tier)` | Updates reputation_modifier on affected ports |
| Subscribes | `GameEvents.player_docked` | `(port_id)` | Sets _current_port_id |
| Subscribes | `GameEvents.player_departed` | `(port_id)` | Triggers snapshot_prices, clears _current_port_id |

## 7. State Machines and Transitions

### Price State Machine (per good, per port)

The price does not have explicit states but is determined by the composition of three factors:

```
                  +-----------+
                  | Stock Tier |  <-- changes on buy/sell/NPC tick
                  +-----------+
                       |
    base_price  x  multiplier  x  reputation_modifier  =  price
                                        |
                                  +-----------+
                                  | Faction    |  <-- changes on reputation_changed signal
                                  | Reputation |
                                  +-----------+
```

Stock tier transitions are immediate (no debounce). Reputation changes are event-driven (signal-based).

## 8. Edge Cases and Boundary Behavior

| Edge Case | Behavior |
|---|---|
| Buy when stock hits 0 mid-purchase | Loop breaks when `buy_stock()` returns 0. Remaining units not purchased. |
| Buy when player runs out of gold mid-purchase | Loop detects `total_cost > player_gold`, undoes last unit, sets `actual_qty = i`. |
| Sell when stock hits MAX_STOCK (100) | `sell_stock()` returns 0, loop breaks. Remaining units stay in cargo. |
| Sell a good the port does not carry | `sell_stock()` returns 0 (stock = -1, fails `< 0` check). No gold earned. |
| Buy with exactly enough gold for partial purchase | Player buys as many units as affordable. Leftover gold may be insufficient for next unit. |
| Price = 0.0 (e.g., reputation_modifier = 0) | `ceili(0.0)` = 0. Player buys for free. `floori(0.0)` = 0. Player sells for nothing. |
| base_price = 0 | All prices are 0 regardless of tier/reputation. |
| Rapid buy-then-sell at same stock | Buy at ceili() then sell at floori() at same stock yields a loss due to rounding spread. |
| Trend when `last_seen_prices` is empty | Returns 0 (stable/unknown). UI shows "-" in gray. |
| Trend when price changed by exactly 0.5 | Not counted as a trend change (threshold is `> 0.5`, not `>= 0.5`). |

## 9. Data Format

### 9.1 Price Calculation Inputs

```
{
    "base_price": int,           // from TradeGood resource
    "stock": int,                // from PortEconomy.stocks[good_id]
    "stock_ratio": float,        // stock / MAX_STOCK
    "tier_multiplier": float,    // from STOCK_TIERS lookup
    "reputation_modifier": float // from PortEconomy, set by EconomyManager
}
```

### 9.2 REPUTATION_PRICE_MODIFIERS Array

```
Index:    0     1     2     3     4     5     6     7
Value:   1.50  1.30  1.15  1.00  0.95  0.90  0.85  0.80
Label:   Hated Hostile Unfriendly Neutral Friendly Warm Allied Exalted
```

Index 3 (Neutral, 1.00) is the default. Lower indices are hostile (higher prices), higher indices are friendly (lower prices).

### 9.3 last_seen_prices Structure

```
{
    "rum": 15.0,
    "silk": 48.0,
    "iron": 28.0,
    ...
}
```

Populated only after the player departs a port. Missing keys indicate the player has never visited this port (trend = 0).

## 10. Configuration and Tuning Guide

### Making Trading More Profitable

- Widen the multiplier spread: Scarce=2.5, Surplus=0.3 (currently 2.0/0.4)
- Lower the starting stock range minimum (currently 15) to create more Scarce opportunities at game start

### Making Trading Less Profitable

- Narrow the multiplier spread: Scarce=1.5, Surplus=0.6
- Raise the starting stock range (e.g., 30--70) so most ports start at Normal

### Adjusting Reputation Impact

- The 8-tier array can be tuned independently. Current range is 0.80--1.50 (70% spread).
- To make reputation matter more: widen to 0.60--2.00
- To make reputation matter less: narrow to 0.90--1.10

### Adjusting Trend Sensitivity

- Lower the 0.5 threshold to 0.1 for more frequent trend arrows (more visual feedback)
- Raise to 2.0 to only show trends on large price swings

### Adjusting the Buy-Sell Spread

The spread is structural (ceili vs floori). To eliminate it:
- Use `roundi()` for both buy and sell
- Or use floori for buy and ceili for sell (player-favorable)

The current design is intentional: it acts as a transaction tax that prevents micro-arbitrage.

## 11. Dependencies

| Dependency | Direction | Nature |
|---|---|---|
| `port_economy.gd` | Core | `calculate_price()`, `get_trend()`, `snapshot_prices()`, stock management |
| `trade_good.gd` | Input | Provides `base_price` |
| `economy_manager.gd` | Orchestrator | Runs buy/sell loops, applies rounding, emits signals |
| `game_events.gd` | Bus | `price_updated`, `trade_completed`, `cargo_changed`, `reputation_changed` |
| Faction system | Input | `reputation_changed` signal triggers modifier updates |

## 12. Known Limitations and Future Work

| Limitation | Impact | Future Direction |
|---|---|---|
| ~~Sell calculates price AFTER stock increase~~ | ~~Resolved.~~ Sell now calculates price BEFORE `sell_stock()`, matching buy behavior | -- |
| No transaction history | Cannot audit past trades or show profit/loss per good | Add trade log to Logbook system |
| No price floor/ceiling | Extreme combinations (Scarce + hostile) can make goods unaffordable | Add min/max price clamps |
| No demand elasticity | All goods use the same tier multipliers regardless of good type | Add per-good demand curves |
| Reputation affects all goods equally | No nuance (e.g., a faction might discount military goods but markup luxuries) | Add per-good faction preference weights |
| No event-driven price shocks | Prices only change from player actions, NPC recovery, and reputation | Add random events (e.g., "sugar blight" doubles sugar prices) |
| Trend only compares to last departure | Long-absent ports always show big trends | Add time-decay or multi-visit averaging |

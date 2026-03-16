# 15 -- Port Economy

## 1. Purpose and Design Intent

`PortEconomy` encapsulates the economic state of a single port: which goods are available, how much stock exists, and what the current price tier is. Every port in the game world has its own `PortEconomy` instance, stored in `EconomyManager.port_economies`.

Design goals:

- **Per-port personality.** Each port carries a random subset of goods (4--8 out of 12), making every port economically distinct and incentivizing multi-port trade routes.
- **Deterministic initialization.** The same world seed and port ID always produce the same starting goods and stock levels, ensuring reproducible gameplay.
- **Stock-tier pricing.** Stock quantity maps to one of 5 pricing tiers with discrete multipliers, creating clear buy/sell signals for the player.

## 2. Source Files

| File | Role |
|---|---|
| `systems/economy/port_economy.gd` | `PortEconomy` class (RefCounted) |
| `systems/economy/economy_manager.gd` | Creates and owns all PortEconomy instances in `_initialize_port_economies()` |

## 3. State Variables

| Name | Type | Range | Default |
|---|---|---|---|
| `port_id` | `String` | Non-empty port identifier | `""` |
| `faction_id` | `String` | Faction that controls this port (e.g., "spain", "england") | `""` |
| `reputation_modifier` | `float` | 0.80..1.50 | `1.0` |
| `stocks` | `Dictionary` | `{ good_id: int }`, each value 0..MAX_STOCK (100) | `{}` |
| `last_seen_prices` | `Dictionary` | `{ good_id: float }`, last price player observed | `{}` |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|---|---|---|---|
| `MAX_STOCK` | `100` | units | Upper bound for any single good at a port. Round number for easy ratio calculation. |
| `MIN_PORT_GOODS` | `4` | goods | Minimum goods per port (defined in EconomyManager). Ensures every port has meaningful trade. |
| `MAX_PORT_GOODS` | `8` | goods | Maximum goods per port. Out of 12 total goods, this means at most 67% are available at any port. |
| Starting stock range | `15..85` | units | `randi_range(15, 85)`. Avoids extremes (0 or 100) at game start so no port begins completely empty or fully saturated. |

### STOCK_TIERS Array (5 tiers)

| Index | Name | min_ratio | max_ratio | Multiplier | Color (RGBA) | Effect |
|---|---|---|---|---|---|---|
| 0 | Scarce | 0.0 | 0.2 | 2.0 | (1.0, 0.2, 0.2) red | Double price -- high demand, low supply |
| 1 | Low | 0.2 | 0.4 | 1.4 | (1.0, 0.6, 0.2) orange | 40% markup |
| 2 | Normal | 0.4 | 0.6 | 1.0 | (1.0, 1.0, 1.0) white | Base price |
| 3 | Abundant | 0.6 | 0.8 | 0.7 | (0.5, 0.8, 1.0) light blue | 30% discount |
| 4 | Surplus | 0.8 | 1.01 | 0.4 | (0.2, 0.4, 1.0) blue | 60% discount |

**Tier boundaries are inclusive on the lower end, exclusive on the upper end** (`ratio >= min_ratio and ratio < max_ratio`). The linear scan returns the first match. A ratio of exactly 0.2 matches Low (index 1), not Scarce, because Scarce's `max_ratio` is 0.2 and the comparison is strict less-than. The Surplus tier uses `max_ratio = 1.01` (slightly above 1.0) so that a full stock of 100 (ratio = 1.0) correctly matches Surplus instead of falling through to the Normal fallback.

## 5. Formulas and Algorithms

### 5.1 Deterministic Seeding

Each port gets a deterministic RNG seed derived from the world seed and port ID:

```
rng.seed = hash(str(world_seed) + port_id)
```

**Worked example:**
- `world_seed = 42`
- `port_id = "havana"`
- Seed string: `"42havana"`
- `hash("42havana")` produces a deterministic integer (Godot's built-in `hash()`)
- This seed is used for all random decisions for Havana: number of goods, which goods, and starting stock levels.

If `world_seed` is not available from the scene (e.g., no WorldGenerator), the fallback is `42`.

### 5.2 Good Selection Algorithm

```
1. Get all good IDs from goods_catalog.keys()
2. Duplicate the array
3. Fisher-Yates shuffle using port-specific RNG:
   for i in range(size - 1, 0, -1):
       j = rng.randi_range(0, i)
       swap(shuffled[i], shuffled[j])
4. num_goods = rng.randi_range(MIN_PORT_GOODS, MAX_PORT_GOODS)
5. num_goods = min(num_goods, total_goods_count)
6. Take the first num_goods from the shuffled array
```

**Worked example (Havana, seed from "42havana"):**
1. All 12 goods: [salt, timber, sugar, cotton, tobacco, rum, coffee, iron, tea, spices, silk, gold_ore]
2. RNG shuffles to (hypothetical): [rum, spices, iron, cotton, silk, tea, sugar, salt, timber, gold_ore, tobacco, coffee]
3. `rng.randi_range(4, 8)` = 6
4. Havana stocks: rum, spices, iron, cotton, silk, tea

### 5.3 Stock Initialization

For each assigned good:
```
starting_stock = rng.randi_range(15, 85)
port_econ.add_good(good_id, starting_stock)
```

`add_good()` clamps to `[0, MAX_STOCK]` via `clampi(starting_stock, 0, MAX_STOCK)`.

**Worked example (continuing Havana):**
| Good | Starting Stock | Stock Ratio | Tier |
|---|---|---|---|
| rum | 62 | 0.62 | Abundant |
| spices | 28 | 0.28 | Low |
| iron | 71 | 0.71 | Abundant |
| cotton | 43 | 0.43 | Normal |
| silk | 19 | 0.19 | Scarce |
| tea | 55 | 0.55 | Normal |

### 5.4 Stock Ratio Calculation

```
get_stock_ratio(good_id) = float(stock) / float(MAX_STOCK)
```

- Stock = 50 --> ratio = 0.50 --> Normal tier
- Stock = 0 --> ratio = 0.00 --> Scarce tier
- Stock = 100 --> ratio = 1.00 --> Surplus tier (1.00 >= 0.8 and 1.00 < 1.01)
- Stock = 20 --> ratio = 0.20 --> Low tier (0.20 >= 0.2 and 0.20 < 0.4; Scarce does not match because 0.20 is not < 0.2)

### 5.5 Tier Lookup

Linear scan of `STOCK_TIERS`. The first tier where `ratio >= min_ratio and ratio < max_ratio` is returned.

**Boundary case:** ratio = 0.20 does not match Scarce (0.20 is not < 0.2) but does match Low (0.20 >= 0.2 and 0.20 < 0.4). Boundary values fall into the next higher tier. Similarly, ratio = 1.0 matches Surplus because `max_ratio` is 1.01 (not 1.0), ensuring full stock is correctly classified.

Fallback: if no tier matches (should not happen with well-formed tiers covering 0.0--1.01), returns `STOCK_TIERS[2]` (Normal).

## 6. Signal Contract

PortEconomy itself does not emit or subscribe to signals. It is a passive data object operated on by EconomyManager.

| Direction | Signal | Handler | Context |
|---|---|---|---|
| Indirect emit (via EconomyManager) | `GameEvents.price_updated(port_id, good_id, new_price)` | -- | EconomyManager calls `calculate_price()` and emits |
| -- | -- | -- | PortEconomy has no `_ready()`, no signal connections |

## 7. State Machines and Transitions

### Stock State per Good

Each good's stock level implicitly transitions between tiers as stock changes:

```
SCARCE (0-20) <--> LOW (21-40) <--> NORMAL (41-60) <--> ABUNDANT (61-80) <--> SURPLUS (81-100)
```

Transitions are triggered by:
- **Buy:** Player buys --> stock decreases --> tier may shift upward (toward Scarce)
- **Sell:** Player sells --> stock increases --> tier may shift downward (toward Surplus)
- **NPC tick:** Recovery drifts stock toward midpoint (50) --> tier shifts toward Normal

There is no hysteresis or cooldown on tier transitions. A single unit change at a boundary (e.g., stock 40-->39) immediately changes the tier (Normal-->Low).

## 8. Edge Cases and Boundary Behavior

| Edge Case | Behavior |
|---|---|
| `get_stock()` for a good the port does not carry | Returns `-1` |
| `get_stock_ratio()` for an absent good | Returns `-1.0` |
| `get_price_tier()` for an absent good | Returns `{}` (empty dict) |
| `calculate_price()` for an absent good | Returns `0.0` (tier is empty) |
| `buy_stock()` when stock is 0 | Returns 0 (no units bought) |
| `sell_stock()` when stock is MAX_STOCK (100) | Returns 0 (no room, `room = 100 - 100 = 0`) |
| `sell_stock()` for a good the port does not carry | Returns 0 (stock is -1, caught by `< 0` check) |
| Stock clamped to [0, MAX_STOCK] | `add_good()` uses `clampi`. `buy_stock` cannot go below 0 due to `mini`. `sell_stock` cannot exceed MAX_STOCK due to `room` cap. |
| Port with no faction | `faction_id = ""`, `reputation_modifier` stays at 1.0. No faction reputation effects. |
| `reputation_modifier` set to 0 | All prices become 0. Player can buy for free. No guard against this. |

## 9. Data Format

### 9.1 In-Memory Structure

```
port_economies = {
    "havana": PortEconomy {
        port_id: "havana",
        faction_id: "spain",
        reputation_modifier: 1.0,
        stocks: {
            "rum": 62,
            "spices": 28,
            "iron": 71,
            "cotton": 43,
            "silk": 19,
            "tea": 55,
        },
        last_seen_prices: {}   # empty until first departure
    },
    "port_royal": PortEconomy { ... },
    ...
}
```

### 9.2 Port-to-Faction Mapping (defined in EconomyManager)

```
PORT_FACTIONS = {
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

Ports not in this dictionary get `faction_id = ""` (no faction affiliation).

### 9.3 STOCK_TIERS Dictionary Format

Each tier entry:
```
{
    "name": String,
    "min_ratio": float,
    "max_ratio": float,
    "multiplier": float,
    "color": Color
}
```

## 10. Configuration and Tuning Guide

### Adjusting Port Variety

- Increase `MAX_PORT_GOODS` (currently 8) to give ports more goods. At 12 (the total catalog size), every port would carry every good, eliminating trade route incentives.
- Decrease `MIN_PORT_GOODS` (currently 4) to create more specialized ports. Going below 3 may frustrate players who find a port with nothing useful.

### Adjusting Stock Range

- Widen `randi_range(15, 85)` to `randi_range(5, 95)` for more volatile starting conditions (more Scarce/Surplus ports).
- Narrow to `randi_range(35, 65)` for more uniform starts (most ports begin at Normal tier).

### Adjusting Tier Multipliers

| Goal | Change |
|---|---|
| Increase profit margins | Raise Scarce multiplier (currently 2.0) or lower Surplus multiplier (currently 0.4) |
| Flatten prices | Move all multipliers closer to 1.0 |
| Create more dramatic swings | Scarce=3.0, Low=1.8, Normal=1.0, Abundant=0.5, Surplus=0.2 |

### Adjusting Tier Boundaries

The current boundaries create 5 equal bands of 20 stock units each. Shifting boundaries changes how quickly the player can move prices into profitable tiers:
- Narrower Normal band (0.45--0.55) means small trades shift prices more easily.
- Wider Normal band (0.30--0.70) means the player needs larger volumes to move prices.

## 11. Dependencies

| Dependency | Direction | Nature |
|---|---|---|
| `trade_good.gd` (TradeGood) | Consumes | `calculate_price()` and `get_trend()` accept TradeGood parameter |
| `economy_manager.gd` | Owner | Creates, stores, and operates on PortEconomy instances |
| Godot `RefCounted` | Extends | Base class; instances are garbage-collected when no longer referenced |

PortEconomy has no autoload dependencies, no scene tree access, and no signal connections. It is a pure data class.

## 12. Known Limitations and Future Work

| Limitation | Impact | Future Direction |
|---|---|---|
| No persistence/save support | Port economies reset on game reload | Add `to_dict()` / `from_dict()` serialization |
| ~~Tier boundaries overlap at edges~~ | ~~Resolved.~~ Tier lookup now uses exclusive upper bound (`ratio < max_ratio`), and Surplus `max_ratio` is 1.01 to capture ratio=1.0 | -- |
| No port-specific good preferences | All goods equally likely at any port | Add per-port weight biases (e.g., Caribbean ports favor rum/sugar) |
| No seasonal variation | Stock and prices are static except for player/NPC actions | Add seasonal modifiers that shift stock targets per good |
| `sell_stock()` rejects goods the port does not carry | Player cannot sell goods to a port that does not already stock them | Add a mechanic to introduce new goods to a port via player sales |
| No maximum price cap | Hostile reputation (1.5) + Scarce tier (2.0) = 3.0x base price | Consider a hard cap to prevent gold drain on essential purchases |
| Single faction per port | Simplistic political model | Support multiple faction influences with weighted modifiers |

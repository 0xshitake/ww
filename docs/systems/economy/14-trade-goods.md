# 14 -- Trade Goods

## 1. Purpose and Design Intent

The trade goods catalog defines every commodity the player can buy, sell, and carry. Each good is a Godot `Resource` (`.tres` file) loaded at startup into `EconomyManager.goods_catalog`. Goods are the atomic unit of the economy system: prices, cargo weight, and quest objectives all reference a good by its `good_id`.

Design goals:

- **Data-driven.** Adding a new good requires only a new `.tres` file -- no code changes.
- **Weight as strategy.** The three weight classes force cargo trade-offs: lightweight luxuries (silk, spices) yield high value-per-ton, while heavies (timber, iron) are cheap per unit but fill the hold fast.
- **Historical grounding.** The 12 goods reflect real Age of Sail trade commodities from the 1500s--1800s Caribbean and Atlantic.

## 2. Source Files

| File | Role |
|---|---|
| `systems/economy/trade_good.gd` | `TradeGood` Resource class definition |
| `data/goods/*.tres` | 12 individual good resource files |
| `systems/economy/economy_manager.gd` | Loads catalog via `_load_goods_catalog()` |

## 3. State Variables

TradeGood is a `Resource` subclass. All fields are `@export` and set in `.tres` files. They are read-only at runtime.

| Name | Type | Range | Default |
|---|---|---|---|
| `good_id` | `String` | Non-empty unique identifier | `""` |
| `good_name` | `String` | Human-readable display name | `""` |
| `base_price` | `int` | 1..999 | `0` |
| `weight` | `int` | 1..10 (tons per unit) | `1` |
| `weight_class` | `WeightClass` enum | LIGHT=0, MEDIUM=1, HEAVY=2 | `MEDIUM` (1) |
| `description` | `String` | Flavor text for UI tooltips | `""` |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|---|---|---|---|
| `WeightClass.LIGHT` | `0` | enum | Compact, high value-per-ton goods (typically 1--2 tons). Manually assigned per good. |
| `WeightClass.MEDIUM` | `1` | enum | Mid-range goods (typically 2--3 tons). Manually assigned per good. |
| `WeightClass.HEAVY` | `2` | enum | Bulk commodities (typically 4--5 tons). Manually assigned per good. |

The weight class enum exists to support future features (e.g., pirates preferring to steal LIGHT goods, crane costs at port for HEAVY goods) without needing to derive the class from weight at runtime.

## 5. Formulas and Algorithms

### 5.1 Catalog Loading

`EconomyManager._load_goods_catalog()` scans `res://data/goods/` for all `.tres` files, loads each as a `Resource`, checks `is TradeGood`, and inserts into `goods_catalog[resource.good_id]`.

No sorting or ordering is applied -- dictionary key order depends on filesystem enumeration.

### 5.2 Complete Goods Catalog

| good_id | good_name | base_price | weight | weight_class | description |
|---|---|---|---|---|---|
| `salt` | Salt | 5 | 3 | MEDIUM (1) | Sea salt harvested from coastal evaporation ponds. Cheap but universally needed. |
| `timber` | Timber | 6 | 5 | HEAVY (2) | Sturdy hardwood from tropical forests. Heavy but always in demand for shipbuilding. |
| `sugar` | Sugar | 8 | 4 | HEAVY (2) | Refined cane sugar from plantation colonies. A staple of the Atlantic trade. |
| `cotton` | Cotton | 10 | 3 | MEDIUM (1) | Raw cotton bales from New World plantations. Essential for textile mills. |
| `tobacco` | Tobacco | 12 | 2 | LIGHT (0) | Dried tobacco leaves bound for European markets. Lightweight and profitable. |
| `rum` | Rum | 15 | 3 | MEDIUM (1) | Caribbean spirit distilled from sugarcane. Popular with sailors and colonists alike. |
| `coffee` | Coffee | 18 | 2 | MEDIUM (1) | Roasted coffee beans from Caribbean plantations. Growing in popularity. |
| `iron` | Iron | 20 | 5 | HEAVY (2) | Smelted iron ingots. Essential for tools, weapons, and ship fittings. |
| `tea` | Tea | 30 | 1 | LIGHT (0) | Dried tea leaves from the East. A luxury commodity with steady demand. |
| `spices` | Spices | 45 | 1 | LIGHT (0) | Exotic spices from far-off lands. Cinnamon, nutmeg, and pepper command high prices. |
| `silk` | Silk | 60 | 1 | LIGHT (0) | Fine silk fabric from the Orient. The most valuable lightweight trade good. |
| `gold_ore` | Gold Ore | 80 | 4 | HEAVY (2) | Raw gold ore from New World mines. Extremely valuable but heavy. |

### 5.3 Value Density Analysis

Value density (gold per ton) determines trade efficiency:

| good_id | base_price / weight | Rank |
|---|---|---|
| `silk` | 60.0 | 1 |
| `spices` | 45.0 | 2 |
| `tea` | 30.0 | 3 |
| `gold_ore` | 20.0 | 4 |
| `coffee` | 9.0 | 5 |
| `tobacco` | 6.0 | 6 |
| `rum` | 5.0 | 7 |
| `iron` | 4.0 | 8 |
| `cotton` | 3.33 | 9 |
| `sugar` | 2.0 | 10 |
| `salt` | 1.67 | 11 |
| `timber` | 1.20 | 12 |

**Worked example:** A Sloop with 80 tons capacity (minus 30 provisions = 50 usable) can carry 50 units of silk (50 tons, value 50 x 60 = 3000g base) or 10 units of timber (50 tons, value 10 x 6 = 60g base). Silk is 50x more valuable per voyage.

### 5.4 Weight Class Distribution

| Weight Class | Count | Goods |
|---|---|---|
| LIGHT (0) | 4 | tobacco, tea, spices, silk |
| MEDIUM (1) | 4 | salt, cotton, rum, coffee |
| HEAVY (2) | 4 | timber, sugar, iron, gold_ore |

The even 4/4/4 split is intentional for balanced port inventories.

## 6. Signal Contract

TradeGood resources are passive data objects. They do not emit or subscribe to any signals.

| Direction | Signal | Notes |
|---|---|---|
| -- | -- | TradeGood is a Resource with no signal interaction |

Other systems reference TradeGood instances from the catalog:
- `EconomyManager` reads `base_price` and `weight` during buy/sell operations.
- `PortEconomy.calculate_price()` accepts a `TradeGood` parameter.
- `MarketScreen` reads `good_name` for display.

## 7. State Machines and Transitions

TradeGood has no state machine. It is an immutable data resource loaded once and never modified at runtime.

## 8. Edge Cases and Boundary Behavior

| Edge Case | Behavior |
|---|---|
| `.tres` file missing `good_id` | Loaded with default `""`, inserted into catalog as `goods_catalog[""]`. Would silently overwrite any other empty-id good. No runtime guard exists. |
| Duplicate `good_id` across files | Last-loaded file wins. Load order is filesystem-dependent (non-deterministic). |
| `base_price = 0` | Price calculations produce 0. Player can buy for free (ceili(0) = 0). Sell earns nothing. |
| `weight = 0` | Division by zero in value-density analysis. `max_by_weight` in `buy_good()` becomes division by zero (integer). Godot will produce an error. |
| `weight_class` does not match `weight` | No validation exists. A good with weight=5 and weight_class=LIGHT is legal but semantically wrong. |
| Non-TradeGood `.tres` in goods directory | Skipped by the `is TradeGood` type check in `_load_goods_catalog()`. |
| Goods directory does not exist | Warning printed, `goods_catalog` stays empty. All trade operations return 0. |

## 9. Data Format

### 9.1 `.tres` Resource Structure

```
[gd_resource type="Resource" script_class="TradeGood" load_steps=2 format=3]

[ext_resource type="Script" path="res://systems/economy/trade_good.gd" id="1"]

[resource]
script = ExtResource("1")
good_id = "rum"
good_name = "Rum"
base_price = 15
weight = 3
weight_class = 1
description = "Caribbean spirit distilled from sugarcane. Popular with sailors and colonists alike."
```

### 9.2 Field Encoding

| Field | .tres encoding | Notes |
|---|---|---|
| `good_id` | Bare string with quotes | Must be unique across all .tres files |
| `good_name` | Bare string with quotes | Display name, may contain spaces |
| `base_price` | Integer literal | No quotes |
| `weight` | Integer literal | Tons per unit |
| `weight_class` | Integer literal (0, 1, or 2) | Maps to `WeightClass` enum ordinal |
| `description` | Bare string with quotes | Flavor text |

### 9.3 In-Memory Representation

```
goods_catalog = {
    "rum": <TradeGood Resource>,
    "silk": <TradeGood Resource>,
    ...
}
```

Dictionary keyed by `good_id` (String). Values are loaded `TradeGood` Resource instances.

## 10. Configuration and Tuning Guide

### Adding a New Trade Good

1. Create `data/goods/new_good.tres` following the `.tres` template above.
2. Set a unique `good_id` (snake_case, no spaces).
3. Set `base_price` relative to the existing range (5--80). Values below 5 feel negligible; above 100 may break early-game affordability at STARTING_GOLD=500.
4. Set `weight` between 1 and 5. This directly determines how many units fit in cargo.
5. Set `weight_class` based on the good's nature: LIGHT (0) for compact luxuries, MEDIUM (1) for mid-range goods, HEAVY (2) for bulk commodities. This is a manual classification that generally correlates with weight but is not strictly derived from it (e.g., tobacco and coffee both weigh 2 tons but are classified LIGHT and MEDIUM respectively).
6. No code changes needed. The good is auto-discovered on next game start.

### Tuning Price Bands

The effective price at any port is `base_price * tier_multiplier * reputation_modifier`.

- Tier multipliers range from 0.4 (Surplus) to 2.0 (Scarce).
- Reputation modifiers range from 0.80 (max friendly) to 1.50 (max hostile).
- Therefore, effective price range is: `base_price * 0.4 * 0.80` to `base_price * 2.0 * 1.50`.
- For Silk (base 60): minimum 19g, maximum 180g.
- For Salt (base 5): minimum 1g (ceili rounds up from 1.6), maximum 15g.

### Weight Budget

With default cargo capacity of 120 tons and 30 tons provisions, 90 tons are available for trade. To carry 20 units of a good, `weight` must be at most 4.

## 11. Dependencies

| Dependency | Direction | Nature |
|---|---|---|
| `systems/economy/trade_good.gd` | Defines | The Resource class |
| `systems/economy/economy_manager.gd` | Consumes | Loads catalog, passes to PortEconomy |
| `systems/economy/port_economy.gd` | Consumes | Receives TradeGood in `calculate_price()` |
| `scenes/ui/market_screen.gd` | Consumes | Reads `good_name`, `weight` for display |
| `scenes/ui/cargo_panel.gd` | Consumes | Reads `good_name`, `weight` for display |

## 12. Known Limitations and Future Work

| Limitation | Impact | Future Direction |
|---|---|---|
| No validation of `good_id` uniqueness | Silent overwrites if two files share an ID | Add startup validation loop with error |
| No `weight = 0` guard | Runtime division-by-zero potential | Add `assert(weight > 0)` in `_init()` or `_validate_property()` |
| Weight class is not derived from weight | Can become inconsistent with manual edits | Consider computing weight_class from weight, or validating on load |
| No regional origin field | Cannot tie goods to source regions for trade route bonuses | Add `origin_region: String` field to TradeGood |
| No perishability or spoilage | All goods last indefinitely in cargo | Add `spoilage_rate: float` for food goods (rum, sugar, coffee) |
| No illegal/contraband flag | No smuggling mechanic possible | Add `is_contraband: bool` for faction-specific legality |
| Fixed catalog at startup | Cannot add goods mid-game via events or DLC | Would require catalog reload mechanism |
| No icon/sprite reference | UI shows text only | Add `@export var icon: Texture2D` field |

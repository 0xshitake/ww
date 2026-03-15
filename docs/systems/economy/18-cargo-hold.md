# 18 -- Cargo Hold

## 1. Purpose and Design Intent

The cargo hold tracks what the player is carrying, how much weight is used, and how much capacity remains. Cargo management is the central constraint of the trading game: the player must decide what to carry and what to leave behind based on limited hold space.

Design goals:

- **Weight-based, not slot-based.** Capacity is measured in tons, not item slots. A unit of silk (1 ton) takes less space than a unit of timber (5 tons), making weight class a strategic factor.
- **Provisions compete with cargo.** The ship's food supply consumes hold tonnage, creating tension between trade profit and crew survival.
- **Ship upgrades matter.** Different ship types have different cargo capacities, making ship choice a meaningful economic decision.

## 2. Source Files

| File | Role |
|---|---|
| `systems/economy/economy_manager.gd` | Owns `cargo`, `cargo_weight_used`, `provisions_weight`; implements buy/sell/remove |
| `systems/ship/ship_manager.gd` | Defines ship types with `cargo_capacity` values; syncs `provisions_weight` |
| `systems/ship/ship_stats.gd` | `ShipStats` resource with `cargo_capacity` field |
| `scenes/ui/cargo_panel.gd` | HUD display of cargo contents |
| `scenes/ui/market_screen.gd` | Shows remaining capacity during trades |

## 3. State Variables

| Name | Type | Range | Default | Location |
|---|---|---|---|---|
| `cargo` | `Dictionary` | `{ good_id: int }`, values >= 1 | `{}` | EconomyManager |
| `cargo_weight_used` | `int` | 0..capacity | `0` | EconomyManager |
| `provisions_weight` | `int` | 0..capacity | `30` | EconomyManager (written by ShipManager) |
| `cargo_capacity` | `int` | Ship-type dependent | 80 (Sloop) | ShipStats resource |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|---|---|---|---|
| `CARGO_CAPACITY` | `120` | tons | Default fallback if ShipManager is unavailable. Not used when ShipManager is loaded. |
| Sloop `cargo_capacity` | `80` | tons | Small, fast ship. Limited trade capacity. |
| Brigantine `cargo_capacity` | `150` | tons | Medium ship. Good trade capacity. |
| Frigate `cargo_capacity` | `200` | tons | Large ship. Maximum trade capacity. |
| Default `provisions_weight` | `30` | tons | Initial provisions (~30 days of food). Updated each frame by ShipManager. |

### Effective Trade Capacity by Ship Type

| Ship Type | Total Capacity | Provisions (30 days) | Available for Trade |
|---|---|---|---|
| Sloop | 80 | 30 | 50 |
| Brigantine | 150 | 30 | 120 |
| Frigate | 200 | 30 | 170 |

## 5. Formulas and Algorithms

### 5.1 Remaining Capacity

```
remaining_capacity = get_cargo_capacity() - cargo_weight_used - provisions_weight
```

Where `get_cargo_capacity()` queries ShipManager:

```gdscript
func get_cargo_capacity() -> int:
    var ship_mgr := get_node_or_null("/root/ShipManager")
    if ship_mgr and ship_mgr.current_stats:
        return ship_mgr.current_stats.cargo_capacity
    return CARGO_CAPACITY    # fallback: 120
```

**Worked example (Sloop, 30 provisions, carrying 10 Rum):**
- `get_cargo_capacity()` = 80
- `cargo_weight_used` = 10 units * 3 tons/unit = 30
- `provisions_weight` = 30
- `remaining_capacity` = 80 - 30 - 30 = **20 tons**

### 5.2 Maximum Units by Weight (Buy Constraint)

```
max_by_weight = remaining_capacity / weight_per_unit
```

Integer division (GDScript default for int/int).

**Worked example (20 tons remaining, buying Iron at 5 tons/unit):**
- `max_by_weight` = 20 / 5 = **4 units**

**Worked example (20 tons remaining, buying Silk at 1 ton/unit):**
- `max_by_weight` = 20 / 1 = **20 units**

**Worked example (20 tons remaining, buying Timber at 5 tons/unit, only 3 in stock):**
- `max_by_weight` = 20 / 5 = 4
- `available_stock` = 3
- `actual_qty = mini(4, 3)` = **3 units** (stock-limited, not weight-limited)

### 5.3 Weight Recalculation

Called after every cargo change (`_recalculate_cargo_weight()`):

```gdscript
func _recalculate_cargo_weight() -> void:
    cargo_weight_used = 0
    for good_id in cargo:
        var trade_good: TradeGood = goods_catalog.get(good_id)
        if trade_good:
            cargo_weight_used += trade_good.weight * cargo[good_id]
```

Full recalculation (not incremental). Iterates all cargo entries.

**Worked example:**
```
cargo = { "rum": 5, "silk": 10, "iron": 3 }
cargo_weight_used = (3 * 5) + (1 * 10) + (5 * 3)
                  = 15 + 10 + 15
                  = 40 tons
```

### 5.4 Adding Cargo (Buy)

```gdscript
cargo[good_id] = cargo.get(good_id, 0) + actual_qty
_recalculate_cargo_weight()
```

If the good is new (not in cargo dict), `cargo.get(good_id, 0)` returns 0. Creates the entry.

### 5.5 Removing Cargo (Sell)

```gdscript
cargo[good_id] = cargo.get(good_id, 0) - actual_qty
if cargo[good_id] <= 0:
    cargo.erase(good_id)
_recalculate_cargo_weight()
```

When all units of a good are sold, the key is erased from the dictionary (not left at 0).

### 5.6 Removing Cargo (Quest Consumption)

```gdscript
func remove_cargo(good_id: String, quantity: int) -> void:
    var current: int = cargo.get(good_id, 0)
    var removed := mini(quantity, current)
    if removed <= 0:
        return
    cargo[good_id] = current - removed
    if cargo[good_id] <= 0:
        cargo.erase(good_id)
    _recalculate_cargo_weight()
    GameEvents.cargo_changed.emit(cargo.duplicate())
```

Removes goods without selling them (no gold earned). Used by the quest system for delivery objectives.

**Worked example (Quest requires 5 Rum, player has 8):**
- `current` = 8
- `removed` = mini(5, 8) = 5
- `cargo["rum"]` = 8 - 5 = 3
- Weight recalculated: decreases by 5 * 3 = 15 tons

**Worked example (Quest requires 5 Rum, player has 3):**
- `current` = 3
- `removed` = mini(5, 3) = 3
- `cargo["rum"]` = 3 - 3 = 0 --> erased
- Only 3 consumed (partial fulfillment possible at caller's discretion)

### 5.7 Provisions Weight Sync

ShipManager updates EconomyManager's `provisions_weight` every frame:

```gdscript
func _sync_provisions_weight() -> void:
    var econ := get_node_or_null("/root/EconomyManager")
    if econ:
        econ.provisions_weight = int(ceilf(provisions.days_remaining))
```

`provisions_weight` is the ceiling of days remaining. As the ship sails, provisions are consumed, and the weight decreases, freeing cargo capacity.

**Worked example (at sea, provisions decreasing):**
- Day 0: provisions.days_remaining = 30.0, provisions_weight = 30
- Day 5: provisions.days_remaining = 25.0, provisions_weight = 25
- Day 25: provisions.days_remaining = 5.0, provisions_weight = 5
- Day 29.5: provisions.days_remaining = 0.5, provisions_weight = 1
- Day 30: provisions.days_remaining = 0.0, provisions_weight = 0

Cargo capacity increases as provisions are consumed, but the crew starts starving.

### 5.8 Can-Buy Check

```gdscript
func can_buy(good_id: String) -> bool:
    # ... null checks ...
    var stock := port_econ.get_stock(good_id)
    if stock <= 0:
        return false
    var price := ceili(port_econ.calculate_price(trade_good))
    if price > player_gold:
        return false
    if trade_good.weight > get_remaining_capacity():
        return false
    return true
```

All three conditions must pass: stock available, gold sufficient, weight fits.

## 6. Signal Contract

| Direction | Signal | Parameters | Context |
|---|---|---|---|
| Emits | `GameEvents.cargo_changed` | `(cargo: Dictionary)` | After buy, sell, or remove_cargo. Dictionary is a `duplicate()` to prevent external mutation. |
| Subscribes (CargoPanel) | `GameEvents.cargo_changed` | `(cargo: Dictionary)` | Triggers HUD refresh |
| Subscribes (CargoPanel) | `GameEvents.trade_completed` | `(port_id, good_id, quantity, is_buy)` | Also triggers HUD refresh |
| Subscribes (MarketScreen) | `GameEvents.cargo_changed` | `(cargo: Dictionary)` | Updates "Held" column and cargo bar |

## 7. State Machines and Transitions

### Cargo Capacity States

```
EMPTY (cargo_weight_used = 0)
  |
  | buy_good / quest_grant
  v
PARTIAL (0 < cargo_weight_used < capacity - provisions_weight)
  |
  | buy_good (fills remaining)
  v
FULL (cargo_weight_used >= capacity - provisions_weight)
  |
  | sell_good / remove_cargo
  v
PARTIAL
  |
  | sell all / remove all
  v
EMPTY
```

These are informal states -- there is no explicit state variable. The system derives status from `cargo_weight_used`, `get_cargo_capacity()`, and `provisions_weight`.

### Ship Switch Impact

When `ShipManager.switch_ship()` is called:
1. `current_stats.cargo_capacity` changes.
2. `cargo_weight_used` is NOT recalculated (no trigger).
3. `provisions_weight` continues to update each frame.
4. If the new ship has lower capacity, `remaining_capacity` may go negative (overloaded). No guard exists.

## 8. Edge Cases and Boundary Behavior

| Edge Case | Behavior |
|---|---|
| Buy when cargo is exactly full | `remaining_capacity = 0`, `max_by_weight = 0`, `actual_qty = 0`, returns 0. |
| Buy when remaining capacity < weight of 1 unit | Same as above -- cannot fit even 1 unit. |
| Sell all of a good | `cargo[good_id] = 0`, key is erased from dict. Weight recalculated. |
| `remove_cargo` with quantity > held | `removed = mini(quantity, current)` -- only removes what player has. |
| `remove_cargo` for a good not in cargo | `current = 0`, `removed = mini(qty, 0) = 0`, early return. |
| Ship switch to smaller ship while cargo is heavy | `remaining_capacity` can go negative. No overflow prevention. Player cannot buy but existing cargo is not ejected. |
| Provisions weight exceeds ship capacity | `remaining_capacity` goes negative. Same behavior as above. |
| `cargo.duplicate()` in signal emission | Prevents external handlers from mutating EconomyManager's internal state. |
| Good not in `goods_catalog` during weight calc | `trade_good` is null, weight not added. Cargo dict entry exists but contributes 0 weight. |
| provisions_weight during docking | Still updated by ShipManager each frame. Provisions are not consumed while docked, so the value stays stable. |

## 9. Data Format

### 9.1 Cargo Dictionary

```
{
    "rum": 5,
    "silk": 10,
    "iron": 3
}
```

- Keys: `good_id` (String)
- Values: quantity (int, always >= 1; entries at 0 are erased)
- Empty dict `{}` means hold is empty

### 9.2 Cargo Changed Signal Payload

```
cargo_changed(cargo: Dictionary)
```

The dictionary is a shallow duplicate of the internal cargo dict. It is safe to read but should not be stored long-term (it is a snapshot).

### 9.3 ShipStats Resource Fields (relevant)

```
@export var cargo_capacity: int  # tons
```

Defined per ship type in `ShipManager._define_ship_types()`:
```
Sloop:      cargo_capacity = 80
Brigantine: cargo_capacity = 150
Frigate:    cargo_capacity = 200
```

## 10. Configuration and Tuning Guide

### Adjusting Ship Capacities

| Ship | Current | Low-Trade (less cargo) | High-Trade (more cargo) |
|---|---|---|---|
| Sloop | 80 | 50 | 100 |
| Brigantine | 150 | 100 | 200 |
| Frigate | 200 | 150 | 300 |

Lowering capacities forces more frequent port stops and harder trade-offs. Raising them reduces the weight constraint's impact.

### Adjusting Provisions Weight

Provisions weight = `ceil(days_remaining)`. A 30-day supply = 30 tons.

To reduce provisions' impact on cargo:
- Lower the weight conversion factor (e.g., 1 ton per 2 days instead of 1 per 1)
- Reduce default provision days from 30 to 15

To increase provisions' impact:
- Raise the conversion factor (e.g., 2 tons per day)
- Or simply accept that longer voyages require more provisions and thus less cargo

### Adjusting Default Fallback Capacity

`CARGO_CAPACITY = 120` is only used when ShipManager is not available. This value should not be tuned for gameplay -- it is a safety fallback. Tune the ship-type capacities in ShipManager instead.

### Impact of Weight on Trade Strategy

| Good | Weight | Max units in 50 tons (Sloop after provisions) |
|---|---|---|
| Silk | 1 | 50 |
| Spices | 1 | 50 |
| Tea | 1 | 50 |
| Tobacco | 2 | 25 |
| Coffee | 2 | 25 |
| Salt | 3 | 16 |
| Cotton | 3 | 16 |
| Rum | 3 | 16 |
| Sugar | 4 | 12 |
| Gold Ore | 4 | 12 |
| Iron | 5 | 10 |
| Timber | 5 | 10 |

A Sloop trader should favor LIGHT goods for value density. A Frigate trader can profitably carry HEAVY goods in bulk.

## 11. Dependencies

| Dependency | Direction | Nature |
|---|---|---|
| `economy_manager.gd` | Owner | Holds cargo dict, weight, and capacity logic |
| `ship_manager.gd` | Provider | Supplies `cargo_capacity` via ShipStats, syncs `provisions_weight` |
| `ship_stats.gd` | Data | `cargo_capacity` field on ship type resource |
| `trade_good.gd` | Data | `weight` field used in weight recalculation |
| `cargo_panel.gd` | Consumer | Displays cargo contents and capacity |
| `market_screen.gd` | Consumer | Shows remaining capacity, disables buy when full |
| `quest_manager.gd` | Consumer | Calls `remove_cargo()` for delivery objectives |
| `game_events.gd` | Bus | `cargo_changed` signal |

## 12. Known Limitations and Future Work

| Limitation | Impact | Future Direction |
|---|---|---|
| No overload prevention on ship switch | Switching to a smaller ship with heavy cargo produces negative remaining capacity | Add cargo ejection or prevent switch when overloaded |
| No per-good stack limit | Player can carry 100 units of one good | Add optional stack limits per good |
| No cargo damage/spoilage | All cargo arrives in perfect condition | Add storm damage to cargo, food spoilage |
| No jettison mechanic | Player cannot dump cargo at sea | Add jettison action to free capacity in emergencies |
| Weight recalculation is O(n) over all cargo entries | Negligible for 12 goods, but not incremental | Consider incremental add/subtract if catalog grows large |
| `provisions_weight` synced every `_process` frame | Slight overhead but keeps values fresh | Consider syncing only on change |
| No visual cargo hold representation | Text list only | Add graphical cargo grid or ship cross-section view |
| `CARGO_CAPACITY` fallback (120) does not match any ship type | Could cause confusion if ShipManager fails to load | Align with Sloop (80) as the starting ship |

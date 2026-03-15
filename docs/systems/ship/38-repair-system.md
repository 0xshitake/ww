# 38 — Repair System

## 1. Purpose and Design Intent

The repair system is the primary gold sink in the ship management loop. All repair and restock actions are gated behind the `is_docked` flag, forcing the player to return to port to restore their ship. This creates the core gameplay tension: staying at sea longer earns more (trade routes, exploration) but accumulates damage and burns provisions, while docking costs gold and time.

Three repair actions are available:
1. **Hull section repair** -- restores one of four hull sections (2 gold per HP)
2. **Sail repair** -- restores sail condition (3 gold per percentage point)
3. **Provisions restock** -- adds days of provisions (5 gold per day)

All three support **partial repair**: if the player cannot afford a full repair, they spend all available gold to repair as much as possible. This prevents the frustrating scenario where a player is 1 gold short and gets nothing.

## 2. Source Files

| File | Role |
|------|------|
| `systems/ship/ship_manager.gd` | `repair_section()`, `repair_sails()`, `restock_provisions()` methods; `gold` property delegating to EconomyManager |
| `systems/ship/provisions.gd` | `restock()` method handles provision math; `get_restock_cost()` calculates gold cost |
| `systems/game_events.gd` | `ship_repaired` signal |
| `scenes/ui/crew_panel.gd` | Repair buttons and cost display; `_on_repair_section()`, `_on_repair_sails()`, `_on_restock_provisions()` callbacks |

## 3. State Variables

| Name | Type | Range | Default | Location |
|------|------|-------|---------|----------|
| `is_docked` | bool | true/false | false | ShipManager |
| `docked_port_id` | String | port ID or `""` | `""` | ShipManager |
| `gold` | int (property) | >= 0 | Delegated to EconomyManager | ShipManager (getter/setter) |
| `hull_sections[section]` | float | 0.0 to `section_max` | `section_max` | ShipManager |
| `sail_condition` | float | 0.0 to 100.0 | 100.0 | ShipManager |
| `days_remaining` | float | >= 0.0 | 30.0 | Provisions |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|------|-------|------|-----------|
| Hull repair cost | 2 | gold / HP | Base cost; hull is the least urgent repair since low hull has no gameplay penalty currently |
| Sail repair cost | 3 | gold / % | Higher than hull because sail damage directly reduces speed |
| Provisions restock cost | 5 | gold / day | Each day of provisions = 1 ton of cargo space; at 5 gold/day, restocking 30 days = 150 gold |
| Restock button increment | 5.0 | days | UI convenience; player buys 5 days at a time for 25 gold |

### Cost comparison table

| Repair Action | Unit | Cost per Unit | Full Repair from Zero (Sloop) | Full Repair from Zero (Frigate) |
|---------------|------|---------------|-------------------------------|----------------------------------|
| Hull section | HP | 2 gold | 25 HP * 2 = 50 gold/section, 200 gold total | 75 HP * 2 = 150 gold/section, 600 gold total |
| Sails | % | 3 gold | 100% * 3 = 300 gold | 100% * 3 = 300 gold (same for all types) |
| Provisions | day | 5 gold | 30 days * 5 = 150 gold | 30 days * 5 = 150 gold (same for all types) |

## 5. Formulas and Algorithms

### repair_section(section)

```
Guard: section must exist in hull_sections AND is_docked must be true

missing = section_max - hull_sections[section]
if missing <= 0: return 0  (already full)

hp_before = hull_sections[section]
cost = ceil(missing) * 2

if gold >= cost:
    # Full repair
    hull_sections[section] = section_max
    gold -= cost
else:
    # Partial repair
    affordable_hp = floor(gold / 2.0)
    if affordable_hp <= 0: return 0
    cost = int(affordable_hp) * 2
    hull_sections[section] = min(hull_sections[section] + affordable_hp, section_max)
    gold -= cost

repaired_amount = hull_sections[section] - hp_before
emit ship_repaired(section, repaired_amount)
return cost
```

**Worked example -- full hull section repair (Sloop bow):**
```
hull_sections["bow"] = 7.0, section_max = 25.0, gold = 200

missing = 25.0 - 7.0 = 18.0
cost = ceil(18.0) * 2 = 18 * 2 = 36 gold
gold (200) >= cost (36) → full repair

hull_sections["bow"] = 25.0
gold = 200 - 36 = 164
repaired_amount = 25.0 - 7.0 = 18.0
emit ship_repaired("bow", 18.0)
return 36
```

**Worked example -- partial hull section repair (Brigantine port):**
```
hull_sections["port"] = 10.0, section_max = 45.0, gold = 30

missing = 45.0 - 10.0 = 35.0
cost = ceil(35.0) * 2 = 35 * 2 = 70 gold
gold (30) < cost (70) → partial repair

affordable_hp = floor(30 / 2.0) = 15.0
cost = 15 * 2 = 30 gold
hull_sections["port"] = min(10.0 + 15.0, 45.0) = 25.0
gold = 30 - 30 = 0

repaired_amount = 25.0 - 10.0 = 15.0
emit ship_repaired("port", 15.0)
return 30
```

**Worked example -- cannot afford any repair:**
```
hull_sections["stern"] = 20.0, section_max = 45.0, gold = 1

missing = 25.0
cost = 25 * 2 = 50
gold (1) < cost (50) → partial repair

affordable_hp = floor(1 / 2.0) = floor(0.5) = 0.0
affordable_hp <= 0 → return 0 (no repair)
```

### repair_sails()

```
Guard: is_docked must be true

missing = 100.0 - sail_condition
if missing <= 0: return 0

sail_before = sail_condition
cost = ceil(missing) * 3

if gold >= cost:
    sail_condition = 100.0
    gold -= cost
else:
    affordable_pct = floor(gold / 3.0)
    if affordable_pct <= 0: return 0
    cost = int(affordable_pct) * 3
    sail_condition = min(sail_condition + affordable_pct, 100.0)
    gold -= cost

repaired_amount = sail_condition - sail_before
emit ship_repaired("sails", repaired_amount)
return cost
```

(See spec 36 for worked examples of sail repair.)

### restock_provisions(days)

```
Guard: is_docked must be true

# Delegate to Provisions.restock():
max_affordable = floor(gold / RESTOCK_COST_PER_DAY)  # floor(gold / 5)
actual = min(days_to_buy, max_affordable)
if actual <= 0: return 0.0

days_remaining += actual
reset depletion/low flags if thresholds are now cleared

# Back in ShipManager:
gold -= provisions.get_restock_cost(purchased)  # ceil(actual) * 5
return purchased
```

**Worked example -- restock 5 days with sufficient gold:**
```
days_remaining = 3.0, gold = 200

ShipManager.restock_provisions(5.0):
  provisions.restock(5.0, 200):
    max_affordable = floor(200 / 5) = 40.0
    actual = min(5.0, 40.0) = 5.0
    days_remaining = 3.0 + 5.0 = 8.0
    _depleted_fired = false (days > 0)
    _low_fired = false (days > LOW_THRESHOLD=5.0)
    return 5.0

  cost = provisions.get_restock_cost(5.0) = ceil(5.0) * 5 = 25 gold
  gold = 200 - 25 = 175
  return 5.0
```

**Worked example -- restock limited by gold:**
```
days_remaining = 0.0, gold = 12

ShipManager.restock_provisions(5.0):
  provisions.restock(5.0, 12):
    max_affordable = floor(12 / 5) = 2.0
    actual = min(5.0, 2.0) = 2.0
    days_remaining = 0.0 + 2.0 = 2.0
    return 2.0

  cost = provisions.get_restock_cost(2.0) = ceil(2.0) * 5 = 10 gold
  gold = 12 - 10 = 2
  return 2.0
```

### UI button cost calculation (crew_panel.gd)

The crew panel calculates display costs independently from the repair methods:

```
Hull:  cost = ceil(section_max - hull_sections[section]) * 2
Sails: cost = ceil(100.0 - sail_condition) * 3
Provisions: cost = RESTOCK_COST_PER_DAY * 5 = 25  (fixed, always 5 days)
```

Buttons are disabled when `cost > gold`.

## 6. Signal Contract

### Emits

| Signal | Parameters | When |
|--------|------------|------|
| `GameEvents.ship_repaired` | `section: String, amount: float` | After any successful repair. `section` is "bow", "port", "starboard", "stern", or "sails". `amount` is HP or percentage points restored. |

### Subscribes

| Signal | Handler | Effect |
|--------|---------|--------|
| `GameEvents.player_docked` | `_on_player_docked(port_id)` | Sets `is_docked = true`, enabling all repair methods. |
| `GameEvents.player_departed` | `_on_player_departed(port_id)` | Sets `is_docked = false`, disabling all repair methods. |

## 7. State Machines and Transitions

The repair system has a two-state availability gate:

```
                player_docked
  ┌──────────┐ ─────────────► ┌──────────────┐
  │ At Sea   │                │   Docked     │
  │ (locked) │ ◄───────────── │ (repairs OK) │
  └──────────┘  player_departed └──────────────┘
```

All three repair methods (`repair_section`, `repair_sails`, `restock_provisions`) check `is_docked` as their first guard and return 0 if false. The crew panel hides the entire repair section when not docked.

Within the docked state, each repair action follows this decision tree:

```
Is section already full?
  Yes → return 0 (no-op)
  No  → Calculate cost
        Can afford full repair?
          Yes → full repair, deduct full cost
          No  → Can afford at least 1 unit?
                Yes → partial repair, deduct partial cost
                No  → return 0 (no-op)
```

## 8. Edge Cases and Boundary Behavior

| Scenario | Behavior |
|----------|----------|
| Repair while not docked | All three methods return 0 immediately. UI hides repair buttons. |
| Repair a full section | `missing <= 0`, returns 0, no gold spent, no signal emitted. |
| Gold is exactly the cost | Full repair occurs. Gold goes to 0. |
| Gold is 0 | `affordable_hp = floor(0 / 2) = 0`, returns 0. |
| Gold is 1, hull repair cost per HP is 2 | `floor(1 / 2.0) = 0.0`, cannot afford even 1 HP. Returns 0. |
| Gold is 2, hull repair cost per HP is 2 | `floor(2 / 2.0) = 1.0`, repairs 1 HP for 2 gold. |
| Fractional missing HP (e.g., 17.3 HP missing) | `ceil(17.3) = 18`, cost = 36 gold. If affordable, section is set to `section_max` exactly. |
| Multiple rapid repair clicks | Each click processes fully before the next. No race conditions because GDScript is single-threaded. |
| Repair unknown section name | `hull_sections.has(section)` returns false, method returns 0. |
| Restock provisions beyond any cap | There is no max days cap on provisions. `days_remaining` can grow indefinitely. |

## 9. Data Format

### Gold delegation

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

Gold is not stored on ShipManager. The property delegates to EconomyManager's `player_gold`. This means:
- Reading `gold` during repair checks reflects the true current balance.
- Writing `gold` (via `gold -= cost`) updates EconomyManager directly.
- If EconomyManager does not exist (e.g., during testing), gold reads as 0 and writes are silently dropped.

### Repair return values

All repair methods return the gold spent (`int`), except `restock_provisions` which returns days purchased (`float`). The caller (crew_panel.gd) currently only uses the return value for debug print statements.

## 10. Configuration and Tuning Guide

| Parameter | Where to Change | Current Value | Effect of Change |
|-----------|-----------------|---------------|------------------|
| Hull repair cost | `repair_section()` hardcoded `* 2` | 2 gold/HP | Higher = repairs are a bigger gold sink; lower = hull damage is trivially cheap to fix |
| Sail repair cost | `repair_sails()` hardcoded `* 3` | 3 gold/% | Higher = speed loss from sail damage is more costly; lower = sails are cheap to maintain |
| Provisions restock cost | `Provisions.RESTOCK_COST_PER_DAY` | 5 gold/day | Higher = provisions become a significant recurring expense; lower = provisions are nearly free |
| UI restock increment | `_on_restock_provisions()` hardcoded `5.0` | 5 days | Smaller increments give more control; larger increments are more convenient |

### Full repair cost by ship type

| Ship Type | Hull (all sections) | Sails | 30 Days Provisions | Total |
|-----------|--------------------:|------:|-------------------:|------:|
| Sloop | 4 * 25 * 2 = 200 | 100 * 3 = 300 | 30 * 5 = 150 | 650 |
| Brigantine | 4 * 45 * 2 = 360 | 100 * 3 = 300 | 30 * 5 = 150 | 810 |
| Frigate | 4 * 75 * 2 = 600 | 100 * 3 = 300 | 30 * 5 = 150 | 1050 |

**Tuning insight:** Sail repair is the most expensive single action across all ship types (300 gold). For Sloops, sail repair costs more than repairing all four hull sections combined (200 gold). Consider whether this price ratio creates the intended incentive structure.

### Repair cost scaling relative to trade profits

To assess whether repair costs are balanced, compare against expected trade revenue per trip. If a single trade route yields 50-100 gold profit and a storm costs 35-75 gold in damage (17.5 HP * 2 = 35 hull + 10% * 3 = 30 sails = 65 average), then storms consume roughly 65-130% of one trade trip's profit. This makes storm avoidance meaningful without being punishing.

## 11. Dependencies

| Dependency | Direction | Nature |
|------------|-----------|--------|
| EconomyManager (autoload) | ShipManager reads/writes `player_gold` | Gold is the single source of truth in EconomyManager; ShipManager's `gold` property is a pass-through. |
| Provisions (RefCounted) | ShipManager delegates to `provisions.restock()` | Provisions handles its own restock math; ShipManager handles gold deduction. |
| GameEvents (autoload) | ShipManager emits `ship_repaired` | Signal bus for repair notifications. |
| crew_panel.gd (UI) | Calls `ShipManager.repair_section()`, `.repair_sails()`, `.restock_provisions()` | UI triggers repair actions via button callbacks. |
| is_docked state | ShipManager sets via `player_docked`/`player_departed` signals | Repair availability gate. |

## 12. Known Limitations and Future Work

- **No port-specific pricing.** All ports charge the same repair rates. Future work should vary costs by port size, faction, or available services.
- **No "repair all" button.** Players must click each section individually. A convenience action to repair everything affordable would improve UX.
- **No repair time.** Repairs are instant. A time-cost (game days spent in port) would add strategic depth -- do you rush out with partial repairs or wait for full restoration?
- **No crew hiring at port.** The repair system handles hull, sails, and provisions but not crew replacement. Lost crew cannot currently be replaced.
- **Provisions have no max cap.** A player can stack unlimited days of provisions, which also implies unlimited cargo weight consumption (1 ton/day). A cap based on `cargo_capacity` would be more realistic.
- **Restock cost calculation has a subtle rounding issue.** `restock()` uses `floorf` for affordable days but `get_restock_cost()` uses `ceilf` for the final cost. If a player buys 2.0 days, cost is `ceil(2.0) * 5 = 10`. This is consistent, but fractional day purchases could theoretically create odd rounding (this does not occur in current code since the UI always passes whole numbers).
- **No feedback for repair failures.** If the player clicks a repair button and cannot afford it, nothing happens. A "not enough gold" toast would improve UX.
- **Repair costs are hardcoded, not data-driven.** Moving costs to a resource file or config would support modding and easier balancing.

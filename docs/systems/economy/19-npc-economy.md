# 19 -- NPC Economy

## 1. Purpose and Design Intent

The NPC economy simulates offscreen economic activity by drifting port stock levels toward equilibrium over time. Without this system, a port the player buys from would stay depleted forever, and a port the player sells to would stay saturated. The NPC tick creates a living world where prices recover and opportunities reset.

Design goals:

- **Invisible hand.** The player never sees NPC traders. The effect is abstract: stock levels drift toward the midpoint at a fixed rate.
- **Predictable recovery.** The drift is deterministic and uniform -- the same rate for all goods at all ports. Players can learn the recovery timing and plan around it.
- **Performance-safe.** A single timer ticks all ports at once. No per-port timers, no per-good timers.

## 2. Source Files

| File | Role |
|---|---|
| `systems/economy/economy_manager.gd` | Owns the NPC tick timer, calls `tick_recovery()` on all ports |
| `systems/economy/port_economy.gd` | Implements `tick_recovery()` with midpoint drift logic |

## 3. State Variables

| Name | Type | Range | Default | Location |
|---|---|---|---|---|
| `_npc_tick_timer` | `Timer` (Node) | -- | Created in `_setup_npc_timer()` | EconomyManager |
| `stocks[good_id]` | `int` | 0..100 | Set at port init | PortEconomy |

The NPC economy has no state of its own -- it operates on existing `PortEconomy.stocks` values.

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|---|---|---|---|
| `NPC_TICK_INTERVAL` | `30.0` | seconds | Time between recovery ticks. Roughly 2 ticks per real-time minute. Slow enough that player trades have lasting impact, fast enough that prices visibly recover during a play session. |
| `RECOVERY_PER_TICK` | `2` | stock units | Amount each good drifts toward midpoint per tick. At 2 units per 30 seconds, a good at stock=0 takes 25 ticks (12.5 minutes) to reach midpoint=50. |
| `MAX_STOCK` | `100` | units | Defined in PortEconomy. Used to calculate midpoint. |
| Midpoint | `MAX_STOCK / 2 = 50` | units | The equilibrium stock level. All goods drift toward this value. |

## 5. Formulas and Algorithms

### 5.1 Timer Setup

```gdscript
func _setup_npc_timer() -> void:
    _npc_tick_timer = Timer.new()
    _npc_tick_timer.wait_time = NPC_TICK_INTERVAL   # 30.0 seconds
    _npc_tick_timer.autostart = true
    _npc_tick_timer.timeout.connect(_on_npc_tick)
    add_child(_npc_tick_timer)
```

The timer is a child of EconomyManager (autoload). It starts immediately and fires every 30 seconds for the lifetime of the game.

### 5.2 Tick Dispatch

```gdscript
func _on_npc_tick() -> void:
    for port_id in port_economies:
        var port_econ: PortEconomy = port_economies[port_id]
        port_econ.tick_recovery(RECOVERY_PER_TICK)

        # Emit price updates for the port the player is currently at
        if port_id == _current_port_id:
            _emit_price_updates(port_id)
```

All ports are ticked in a single pass. Price update signals are ONLY emitted for the port the player is currently docked at (`_current_port_id`). Other ports update silently.

### 5.3 Midpoint Drift Algorithm

```gdscript
func tick_recovery(recovery_amount: int = 2) -> void:
    var midpoint := MAX_STOCK / 2    # = 50
    for good_id in stocks:
        var stock: int = stocks[good_id]
        if stock < midpoint:
            stocks[good_id] = mini(stock + recovery_amount, midpoint)
        elif stock > midpoint:
            stocks[good_id] = maxi(stock - recovery_amount, midpoint)
```

Key properties:
- Stock below 50 increases by `recovery_amount` per tick (capped at 50).
- Stock above 50 decreases by `recovery_amount` per tick (floored at 50).
- Stock exactly at 50 is unchanged.
- `mini()` and `maxi()` prevent overshoot past the midpoint.

**Worked example -- Stock recovering from 10 (Scarce):**

| Tick | Stock Before | Delta | Stock After | Tier |
|---|---|---|---|---|
| 0 | 10 | -- | 10 | Scarce |
| 1 | 10 | +2 | 12 | Scarce |
| 2 | 12 | +2 | 14 | Scarce |
| ... | ... | ... | ... | ... |
| 5 | 18 | +2 | 20 | Scarce |
| 6 | 20 | +2 | 22 | Low |
| ... | ... | ... | ... | ... |
| 10 | 28 | +2 | 30 | Low |
| ... | ... | ... | ... | ... |
| 15 | 38 | +2 | 40 | Normal |
| ... | ... | ... | ... | ... |
| 20 | 48 | +2 | 50 | Normal |
| 21 | 50 | 0 | 50 | Normal |

**20 ticks from stock=10 to midpoint=50 at 2 per tick. At 30s per tick, that is 10 minutes real time.**

**Worked example -- Stock recovering from 90 (Surplus):**

| Tick | Stock Before | Delta | Stock After | Tier |
|---|---|---|---|---|
| 0 | 90 | -- | 90 | Surplus |
| 1 | 90 | -2 | 88 | Surplus |
| ... | ... | ... | ... | ... |
| 5 | 80 | -2 | 78 | Abundant |
| ... | ... | ... | ... | ... |
| 10 | 70 | -2 | 68 | Abundant |
| ... | ... | ... | ... | ... |
| 15 | 60 | -2 | 58 | Normal |
| ... | ... | ... | ... | ... |
| 20 | 50 | 0 | 50 | Normal |

Same 20-tick recovery from the opposite extreme.

**Worked example -- Overshoot prevention:**
- Stock = 49, recovery_amount = 2
- `mini(49 + 2, 50)` = `mini(51, 50)` = **50** (capped, does not overshoot to 51)

- Stock = 51, recovery_amount = 2
- `maxi(51 - 2, 50)` = `maxi(49, 50)` = **50** (capped, does not undershoot to 49)

### 5.4 Recovery Time Table

| Starting Stock | Distance from Midpoint | Ticks to Midpoint | Real Time |
|---|---|---|---|
| 0 | 50 | 25 | 12m 30s |
| 15 | 35 | 18 | 9m 00s |
| 30 | 20 | 10 | 5m 00s |
| 40 | 10 | 5 | 2m 30s |
| 50 | 0 | 0 | 0s |
| 60 | 10 | 5 | 2m 30s |
| 70 | 20 | 10 | 5m 00s |
| 85 | 35 | 18 | 9m 00s |
| 100 | 50 | 25 | 12m 30s |

### 5.5 Price Impact of NPC Recovery

Recovery changes stock, which changes the pricing tier, which changes the price.

**Worked example -- Rum recovery from stock=10 (player bought heavily):**

| Tick | Stock | Tier | Multiplier | Price (base=15, neutral) |
|---|---|---|---|---|
| 0 | 10 | Scarce | 2.0 | 30.0 |
| 5 | 20 | Scarce/Low boundary | 2.0 | 30.0 |
| 6 | 22 | Low | 1.4 | 21.0 |
| 10 | 30 | Low | 1.4 | 21.0 |
| 15 | 40 | Normal (boundary) | 1.0 | 15.0 |
| 20 | 50 | Normal | 1.0 | 15.0 |

Prices step down as stock recovers through tier boundaries.

### 5.6 Price Update Emission

After recovery, `_emit_price_updates()` is called ONLY for the player's current port:

```gdscript
func _emit_price_updates(port_id: String) -> void:
    var port_econ: PortEconomy = port_economies.get(port_id)
    if not port_econ:
        return
    for good_id in port_econ.stocks:
        var trade_good: TradeGood = goods_catalog.get(good_id)
        if trade_good:
            var price := port_econ.calculate_price(trade_good)
            GameEvents.price_updated.emit(port_id, good_id, price)
```

This means:
- The market UI updates in real time while the player is docked.
- Ports the player is not at recover silently (no signal overhead).

## 6. Signal Contract

| Direction | Signal | Parameters | Context |
|---|---|---|---|
| Emits | `GameEvents.price_updated` | `(port_id, good_id, new_price)` | Only for `_current_port_id` after each tick |
| Subscribes (indirect) | Timer.timeout | -- | `_npc_tick_timer.timeout` connected to `_on_npc_tick()` |

No external signals trigger NPC ticks. The timer is self-contained.

## 7. State Machines and Transitions

### Per-Good Recovery State

```
BELOW_MIDPOINT (stock < 50)
    |
    | tick_recovery: stock += RECOVERY_PER_TICK
    | until stock >= 50
    v
AT_MIDPOINT (stock == 50)
    ^
    | tick_recovery: stock -= RECOVERY_PER_TICK
    | until stock <= 50
    |
ABOVE_MIDPOINT (stock > 50)
```

Player actions (buy/sell) push stock away from midpoint. NPC recovery pulls it back. The system oscillates between player disruption and NPC restoration.

### Timer Lifecycle

```
_ready()
  |
  v
Timer created (autostart=true)
  |
  +---> timeout every 30s ---> _on_npc_tick() ---> tick all ports ---> emit price_updated (current port only)
  |                                                                          |
  +--------------------------------------------------------------------------+
```

The timer runs forever. There is no pause, stop, or rate change mechanism.

## 8. Edge Cases and Boundary Behavior

| Edge Case | Behavior |
|---|---|
| Stock exactly at midpoint (50) | Neither `< midpoint` nor `> midpoint`. No change. |
| Stock 1 unit from midpoint (49 or 51) | Drift of 2 is capped to 1 by `mini`/`maxi`. Reaches exactly 50. |
| Stock at 0 | Recovers by +2 per tick. 25 ticks to midpoint. |
| Stock at MAX_STOCK (100) | Recovers by -2 per tick. 25 ticks to midpoint. |
| Player buys during the same frame as NPC tick | Timer callback and player input are both on main thread. The order depends on Godot's frame processing order. No race condition, but the result is frame-dependent. |
| Player not docked at any port | `_current_port_id = ""`. No price_updated signals emitted. Ports still recover silently. |
| Port with no goods | `stocks` is empty. `tick_recovery` iterates nothing. No effect. |
| `RECOVERY_PER_TICK = 0` | All drift stops. Ports never recover. Player actions have permanent effect. |
| `RECOVERY_PER_TICK > 50` | A single tick brings any stock to midpoint. Effectively instant recovery. |

## 9. Data Format

### 9.1 Timer Configuration

```
Timer node:
    wait_time: 30.0
    autostart: true
    one_shot: false (default)
    parent: EconomyManager (autoload)
```

### 9.2 Recovery Parameters

```
NPC_TICK_INTERVAL = 30.0   # seconds
RECOVERY_PER_TICK = 2      # stock units
midpoint = MAX_STOCK / 2   # = 50
```

All values are constants. No runtime configuration.

### 9.3 Stock Before/After Tick (per good)

```
Before: stocks["rum"] = 35
After:  stocks["rum"] = min(35 + 2, 50) = 37
```

## 10. Configuration and Tuning Guide

### Recovery Speed

| RECOVERY_PER_TICK | NPC_TICK_INTERVAL | Time from 0 to 50 | Player Impact |
|---|---|---|---|
| 1 | 30s | 25m 00s | Very slow. Player trades have lasting impact. |
| 2 (current) | 30s | 12m 30s | Moderate. Prices recover within a play session. |
| 5 | 30s | 5m 00s | Fast. Hard to maintain price advantages. |
| 2 | 15s | 6m 15s | Doubling tick rate halves recovery time. |
| 2 | 60s | 25m 00s | Halving tick rate doubles recovery time. |

### Design Trade-offs

**Faster recovery:**
- Pros: Ports feel alive. Players cannot permanently drain a port.
- Cons: Arbitrage opportunities vanish quickly. Player impact feels impermanent.

**Slower recovery:**
- Pros: Player choices matter more. Strategic long-term planning rewarded.
- Cons: Ports can stay depleted for entire sessions. New players may find no goods to buy.

### Recommended Starting Values

The current values (2 units per 30 seconds) are a good balance for early development. A good at stock=15 (near Scarce) recovers to Normal in about 6 minutes. A depleted good (stock=0) recovers in 12.5 minutes.

### Future: Variable Recovery Rate

Consider making recovery rate proportional to distance from midpoint (faster when far, slower when near):

```
recovery = max(1, abs(stock - midpoint) / 10)
```

This would create exponential decay toward equilibrium rather than linear. Not currently implemented.

## 11. Dependencies

| Dependency | Direction | Nature |
|---|---|---|
| `economy_manager.gd` | Owner | Timer lifecycle, tick dispatch, signal emission |
| `port_economy.gd` | Target | `tick_recovery()` method modifies stocks |
| `game_events.gd` | Bus | `price_updated` signal for UI refresh |
| Godot `Timer` | Engine | Built-in timer node |
| `_current_port_id` | Context | Determines which port gets price_updated signals |

## 12. Known Limitations and Future Work

| Limitation | Impact | Future Direction |
|---|---|---|
| Uniform recovery rate | All goods at all ports recover identically | Add per-good or per-port production/consumption rates |
| Recovery toward fixed midpoint | No per-port equilibrium personality | Allow ports to have custom midpoints (e.g., rum-producing port has midpoint of 70 for rum) |
| Timer cannot be paused | NPC economy ticks during pause menus, cutscenes | Connect to game pause state |
| No NPC trader entities | No visual representation of trade happening | Add NPC ships docking at ports for flavor |
| All ports tick even when player is far away | Minor performance concern with many ports | Consider only ticking ports within a radius, or reduce tick frequency for distant ports |
| No randomness in recovery | Perfectly predictable | Add small random variation: `recovery = randi_range(1, 3)` |
| No supply/demand differentiation | Recovery is symmetric (buy depletion and sell saturation recover at same rate) | Different rates for supply recovery vs demand absorption |
| No events that disrupt NPC economy | Economy is purely mechanical | Add random events (pirate raids, storms) that affect port stocks |

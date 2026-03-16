# 43 -- Signal Bus (GameEvents)

## 1. Purpose and Design Intent

GameEvents is the single communication backbone for every inter-system message in Windward World. It is an autoload singleton that extends `Node` and declares all cross-system signals in one place. No system ever calls another system's methods directly; all coordination happens through emitting and subscribing to signals on this bus.

Design goals:

- **Decoupled architecture.** Systems can be developed, tested, and loaded independently. A system that emits a signal does not need to know who listens, and a subscriber does not need to know who emits.
- **Single source of truth for the signal API.** Every signal name, parameter name, and parameter type is declared in one file, making the contract auditable.
- **Autoload-first initialization.** GameEvents is loaded before every other autoload, guaranteeing that all signals exist by the time any system's `_ready()` runs.
- **Zero logic.** The file contains only signal declarations. It owns no state, runs no code, and performs no validation. This keeps it trivially correct.

## 2. Source Files

| File | Role |
|---|---|
| `systems/game_events.gd` | Signal declarations (the only file) |

## 3. State Variables

None. GameEvents holds no state. It is a pure signal relay.

## 4. Constants and Magic Numbers

None.

## 5. Formulas and Algorithms

None. GameEvents performs no computation.

## 6. Signal Contract

All 26 signals are listed below, organized by category. For each signal the table shows: the exact GDScript declaration, which systems **emit** it, and which systems **subscribe** to it.

Emitter and subscriber abbreviations:
- **Ship** = `scenes/ship/ship.gd` (the player ship node)
- **Port** = `scenes/port/port.gd` (port dock-zone node)
- **Econ** = `EconomyManager` autoload
- **Faction** = `FactionManager` autoload
- **Quest** = `QuestManager` autoload
- **Explore** = `ExplorationManager` autoload
- **Wind** = `WindManager` autoload
- **ShipMgr** = `ShipManager` autoload
- **FogOfWar** = `systems/exploration/fog_of_war.gd` (child of ExplorationManager)
- **HUD** = `scenes/ui/hud.gd`
- **WindHUD** = `scenes/ui/wind_hud.gd`
- **Market** = `scenes/ui/market_screen.gd`
- **Cargo** = `scenes/ui/cargo_panel.gd`
- **Journal** = `scenes/ui/quest_journal.gd`
- **ShipUI** = `scenes/ui/ship_status.gd`
- **CrewUI** = `scenes/ui/crew_panel.gd`

### 6.1 Navigation (3 signals)

| # | Signal Declaration | Emitters | Subscribers |
|---|---|---|---|
| 1 | `player_docked(port_id: String)` | Port | Econ, Quest, Explore, ShipMgr, Market, Cargo, CrewUI |
| 2 | `player_departed(port_id: String)` | Port | Econ, Quest, ShipMgr, Market, Cargo, Journal |
| 3 | `player_moved(position: Vector2, cell: Vector2i)` | Ship | Explore, Wind, HUD |

**`player_docked`** is emitted when the ship enters a port's dock zone and the player confirms docking. The `port_id` is a snake_case string matching the port's identity (e.g., `"port_royal"`). Every system that cares about location context subscribes: the economy tracks which port the player is at, the quest system checks delivery objectives, the ship manager toggles `is_docked`, and several UI panels show/hide themselves.

**`player_departed`** is the inverse -- emitted when the ship leaves dock. The economy snapshots prices for trend tracking, the quest system clears its current-port state, and UI panels close.

**`player_moved`** fires every physics frame when the ship moves to a new tile cell. The `position` is the ship's `global_position` in pixels; `cell` is the tile-map coordinate from `TileMapLayer.local_to_map()`. ExplorationManager uses it to update fog of war and check port discovery. WindManager uses it to determine latitude-based wind zones. HUD uses it to display coordinates.

### 6.2 Exploration (3 signals)

| # | Signal Declaration | Emitters | Subscribers |
|---|---|---|---|
| 4 | `tile_revealed(cell: Vector2i)` | FogOfWar | *(no current subscribers)* |
| 5 | `port_discovered(port_id: String)` | Explore | Quest |
| 6 | `region_entered(region_id: String)` | *(not yet emitted)* | Explore |

**`tile_revealed`** is emitted by the `FogOfWar` system each time a previously hidden tile enters the player's vision radius. The `cell` is the tile-map coordinate. No system currently subscribes, but it exists for future minimap updates and exploration-percentage tracking.

**`port_discovered`** fires when a port's tile falls within the fog-of-war vision radius for the first time. ExplorationManager makes the port's visual and label visible, records the event in the logbook, and emits this signal. QuestManager subscribes to check explore-type quest objectives.

**`region_entered`** is declared and subscribed to by ExplorationManager (for logbook recording), but no system currently emits it. It is reserved for when the world is divided into named geographic regions and the player crosses a boundary.

### 6.3 Economy (4 signals)

| # | Signal Declaration | Emitters | Subscribers |
|---|---|---|---|
| 7 | `gold_changed(new_amount: int)` | Econ (setter on `player_gold`) | Journal, Cargo |
| 8 | `trade_completed(port_id: String, good_id: String, quantity: int, is_buy: bool)` | Econ | Quest, Explore, Cargo |
| 9 | `cargo_changed(cargo: Dictionary)` | Econ, Quest *(debug)* | Market, Cargo |
| 10 | `price_updated(port_id: String, good_id: String, new_price: float)` | Econ | Market |

**`gold_changed`** fires whenever `player_gold` is mutated, via its setter on EconomyManager. `new_amount` is the new gold balance after the change. This enables reactive UI updates for any gold mutation -- trades, quest rewards, repairs, and provision restocks -- without piggybacking on unrelated signals.

**`trade_completed`** fires after a buy or sell transaction succeeds. `is_buy` is `true` for purchases, `false` for sales. `quantity` is the number of units actually transacted (may be less than requested). QuestManager uses it to track cargo for delivery objectives. ExplorationManager records the trade in the logbook. CargoPanel refreshes its display.

**`cargo_changed`** carries a `Dictionary` snapshot of the player's entire cargo hold (`good_id -> quantity`). Emitted after every trade and after quest-objective cargo consumption. The dictionary is a `.duplicate()` of the authoritative cargo in EconomyManager, so subscribers cannot mutate it. QuestManager's debug helper (`F2`) also emits this after injecting test cargo.

**`price_updated`** fires for each good at the current port whenever prices change -- after a trade (supply/demand shift), after an NPC economy tick (stock recovery), or after a reputation tier change. `new_price` is the float price before rounding. MarketScreen uses it to refresh the price column in real time.

### 6.4 Quests (5 signals)

| # | Signal Declaration | Emitters | Subscribers |
|---|---|---|---|
| 11 | `quest_available(quest_id: String, port_id: String)` | Quest | Journal |
| 12 | `quest_accepted(quest_id: String)` | Quest | Explore, Journal |
| 13 | `quest_objective_completed(quest_id: String, objective_id: String)` | Quest | Journal |
| 14 | `quest_completed(quest_id: String)` | Quest | Explore, Journal |
| 15 | `quest_failed(quest_id: String)` | *(not yet emitted)* | *(no current subscribers)* |

**`quest_available`** is emitted when the player docks at a port and a quest definition's `available_at` matches the port, its prerequisites are met, and the quest has not already been accepted/completed/failed. It informs the QuestJournal UI to display an "available quest" indicator.

**`quest_accepted`** fires when `accept_quest()` succeeds. ExplorationManager records it in the logbook; QuestJournal moves the quest from "available" to "active" in its UI.

**`quest_objective_completed`** fires when a single objective (delivery or exploration) crosses its required threshold. The `objective_id` is the string ID from the quest definition JSON. QuestJournal updates the progress display.

**`quest_completed`** fires after all objectives are met and rewards are granted. ExplorationManager records it in the logbook; QuestJournal moves the quest to the "completed" tab.

**`quest_failed`** is declared but not emitted anywhere yet. It is reserved for future timed quests, reputation-lock failures, or explicit abandonment mechanics.

### 6.5 Factions (1 signal)

| # | Signal Declaration | Emitters | Subscribers |
|---|---|---|---|
| 16 | `reputation_changed(faction_id: String, old_tier: int, new_tier: int)` | Faction | Econ, Journal |

**`reputation_changed`** fires only when a faction tier boundary is crossed (not on every fractional reputation change). Tier values are integers 0-7. EconomyManager uses it to update `reputation_modifier` on all ports belonging to that faction and re-emit `price_updated`. QuestJournal refreshes the faction reputation display. Note: FactionManager may emit this signal twice per `change_reputation()` call -- once for the primary faction and once for each rival via conflict transmission.

### 6.6 Wind and Weather (4 signals)

| # | Signal Declaration | Emitters | Subscribers |
|---|---|---|---|
| 17 | `wind_changed(direction: float, strength: float)` | Wind | Ship, HUD, WindHUD |
| 18 | `weather_changed(weather_type: String, intensity: float)` | Wind | *(no current subscribers)* |
| 19 | `weather_event_started(event_type: String)` | Wind | ShipMgr, Explore, WindHUD |
| 20 | `weather_event_ended(event_type: String)` | Wind | WindHUD |

**`wind_changed`** is emitted every `_process()` frame by WindManager. `direction` is in radians (0 = East, PI/2 = South). `strength` is in knots (0.0-30.0). Ship.gd uses it to calculate wind-relative speed modifiers. HUD and WindHUD display it to the player.

**`weather_changed`** fires when a weather event starts (`weather_type` = "storm"/"calm"/"fog", `intensity` = 1.0) and when it ends (`weather_type` = "clear", `intensity` = 0.0). No system currently subscribes; it is available for future ambient audio or visual effects.

**`weather_event_started`** fires at the moment a storm, calm, or fog event begins. ShipManager responds by applying hull and sail damage if the event is a storm and the ship is at sea. ExplorationManager records the event in the logbook. WindHUD updates its weather indicator.

**`weather_event_ended`** fires when the weather event's timer expires. WindHUD clears its weather indicator.

### 6.7 Ship and Crew (6 signals)

| # | Signal Declaration | Emitters | Subscribers |
|---|---|---|---|
| 21 | `ship_damaged(section: String, amount: float)` | ShipMgr | ShipUI |
| 22 | `ship_repaired(section: String, amount: float)` | ShipMgr | ShipUI |
| 23 | `crew_morale_changed(new_tier: int)` | ShipMgr | ShipUI |
| 24 | `crew_count_changed(new_count: int, max_count: int)` | ShipMgr | *(no current subscribers)* |
| 25 | `provisions_low(days_remaining: int)` | ShipMgr | ShipUI |
| 26 | `provisions_depleted()` | ShipMgr | ShipUI |

**`ship_damaged`** fires after `apply_damage()` reduces a hull section's HP. `section` is one of `"bow"`, `"port"`, `"starboard"`, `"stern"`. `amount` is the actual HP lost (clamped to available HP). ShipStatus UI updates the hull diagram.

**`ship_repaired`** fires after a repair action at port. `section` can also be `"sails"` for sail repairs. `amount` is HP or percentage restored. ShipStatus UI updates the hull diagram.

**`crew_morale_changed`** fires when morale crosses a tier boundary (not on every fractional change). `new_tier` is an integer from the CrewManager tier system. ShipStatus UI updates the morale indicator.

**`crew_count_changed`** fires on ship switch (initial crew) and on starvation deaths. `new_count` is the current crew; `max_count` is the ship type's crew capacity. No UI currently subscribes (the CrewPanel reads ShipManager directly).

**`provisions_low`** fires when provisions drop below a warning threshold. `days_remaining` is the integer floor of remaining provision days. ShipStatus UI displays a warning.

**`provisions_depleted`** fires when provisions reach zero. ShipStatus UI displays a critical alert. ShipManager begins starvation ticks internally (crew deaths and morale penalties) without needing a signal.

### Signal Count Summary

The file declares **26 signals** in the GDScript source (`game_events.gd`, lines 6-43).

| Category | Count |
|---|---|
| Navigation | 3 |
| Exploration | 3 |
| Economy | 4 |
| Quests | 5 |
| Factions | 1 |
| Wind & Weather | 4 |
| Ship & Crew | 6 |
| **Total** | **26** |

## 7. State Machines and Transitions

Not applicable. GameEvents has no state.

## 8. Edge Cases and Boundary Behavior

**Signal ordering within a frame.** When a single action triggers multiple signals (e.g., a buy transaction emits `gold_changed` via the setter, then `trade_completed`, then `cargo_changed`, then `price_updated`), they fire synchronously in that exact order within the same frame. Subscribers that depend on seeing `trade_completed` before `cargo_changed` can rely on this ordering because EconomyManager calls them sequentially.

**No subscribers.** A signal with zero subscribers emits silently. This is by Godot design. Signals like `tile_revealed`, `quest_failed`, and `weather_changed` currently have no subscribers and that is safe.

**Double emission.** `reputation_changed` can fire twice in a single `change_reputation()` call -- once for the direct faction and once per rival via conflict transmission. Subscribers must handle receiving multiple `reputation_changed` signals in the same frame for different `faction_id` values.

**Frame-rate coupled signals.** `wind_changed` and `player_moved` emit every `_process()` frame. Subscribers should not assume these fire at any fixed rate. They should treat each emission as the current-frame snapshot.

**Signal during `_ready()`.** Some autoloads emit signals in `_ready()` (e.g., WindManager emits `wind_changed` with initial values, ShipManager emits `crew_count_changed` and `crew_morale_changed`). Because autoloads initialize in order, only systems loaded *before* the emitter will receive these initial signals. Systems loaded after the emitter will miss them and must query state directly on first use.

## 9. Data Format

The signal bus has no persistent data format. All parameters are transient values passed by Godot's signal system. Parameter types are documented in the signal declarations:

- `String` -- identifiers like `port_id`, `good_id`, `quest_id`, `faction_id`, `section`, `event_type`, `weather_type`, `objective_id`, `region_id`
- `int` -- counts and tiers like `quantity`, `old_tier`, `new_tier`, `new_count`, `max_count`, `days_remaining`
- `float` -- continuous values like `amount`, `new_price`, `direction`, `strength`, `intensity`
- `bool` -- `is_buy` (true = purchase, false = sale)
- `Vector2` -- `position` (pixel coordinates)
- `Vector2i` -- `cell` (tile-map coordinates)
- `Dictionary` -- `cargo` (snapshot of `good_id -> quantity`)

## 10. Configuration and Tuning Guide

There is nothing to configure. To add a new signal:

1. Add the `signal` declaration to `systems/game_events.gd` under the appropriate category comment.
2. Choose parameter names and types that are self-documenting.
3. Have the emitting system call `GameEvents.<signal_name>.emit(...)`.
4. Have subscribing systems call `GameEvents.<signal_name>.connect(<callable>)` in their `_ready()`.
5. Update this specification document.

**Naming conventions:**
- Signals use past tense for events that have happened (`player_docked`, `trade_completed`).
- Signals use present/descriptive tense for state notifications (`wind_changed`, `provisions_low`).
- Parameter names match the domain entity they refer to (`port_id`, not `id` or `name`).

## 11. Dependencies

GameEvents depends on nothing. Every other system depends on GameEvents.

| Depends on | Depended on by |
|---|---|
| *(none)* | EconomyManager, FactionManager, QuestManager, ExplorationManager, WindManager, ShipManager, Ship, Port, HUD, WindHUD, MarketScreen, CargoPanel, QuestJournal, ShipStatus, CrewPanel |

## 12. Known Limitations and Future Work

- **No signal validation.** GameEvents does not validate parameter values. A caller can emit `player_docked("")` with an empty port_id and no error is raised. Validation is the emitter's responsibility.
- **No signal history or replay.** There is no mechanism to query past signals. Systems that start late (e.g., UI scenes loaded after autoloads) miss initial emissions and must query state directly.
- **`quest_failed` is unused.** Declared but never emitted. Needs implementation when timed quests or quest abandonment are added.
- **`region_entered` is unused.** Declared and subscribed to (by ExplorationManager for logbook) but never emitted. Needs a region boundary detection system.
- **`tile_revealed` has no subscribers.** Emitted by FogOfWar but not consumed. Planned for minimap incremental updates and exploration percentage calculation.
- **`weather_changed` has no subscribers.** Emitted by WindManager but not consumed. Planned for ambient audio and visual overlay systems.
- **`crew_count_changed` has no UI subscriber.** CrewPanel reads ShipManager state directly instead of reacting to this signal. Should be refactored for consistency.
- **Frame-rate signals are noisy.** `wind_changed` emits every frame unconditionally. A delta-threshold check (only emit when direction or strength changed beyond a tolerance) would reduce unnecessary subscriber work.
- **No typed signal parameters.** Godot 4 signals use dynamic typing at runtime despite the type hints. A malformed emit will not fail at compile time.

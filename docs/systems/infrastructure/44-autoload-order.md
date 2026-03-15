# 44 -- Autoload Initialization Order

## 1. Purpose and Design Intent

Godot 4 initializes autoload singletons in the order they appear in the `[autoload]` section of `project.godot`. This order is not arbitrary -- it determines which systems are available when each subsequent system's `_ready()` runs. This document specifies the exact load sequence, what each autoload does during initialization, and why the order matters.

The guiding principle: **a system must never reference another autoload that has not yet been initialized.** GameEvents must exist before anyone connects to it. EconomyManager must hold gold before QuestManager tries to grant rewards. FactionManager must have reputation data before QuestManager checks prerequisites.

## 2. Source Files

| File | Role |
|---|---|
| `project.godot` | `[autoload]` section defines load order (lines 17-25) |
| `systems/game_events.gd` | Autoload #1 |
| `systems/economy/economy_manager.gd` | Autoload #2 |
| `systems/quests/faction_manager.gd` | Autoload #3 |
| `systems/quests/quest_manager.gd` | Autoload #4 |
| `systems/exploration/exploration_manager.gd` | Autoload #5 |
| `systems/wind/wind_manager.gd` | Autoload #6 |
| `systems/ship/ship_manager.gd` | Autoload #7 |

## 3. State Variables

Each autoload's initialization state is described in section 5 (per-system breakdown). This section covers the shared timing model.

| Variable/Concept | Description |
|---|---|
| Autoload `_ready()` | Runs synchronously in load order. Autoload N's `_ready()` completes before autoload N+1's `_ready()` begins. |
| `call_deferred()` | Deferred calls run after the entire scene tree is ready (after the main scene's `_ready()` and all autoloads). They execute in the order they were registered. |
| `get_tree().current_scene` | Returns `null` during autoload `_ready()` if the main scene has not finished loading. This is why world-dependent initialization must be deferred. |

## 4. Constants and Magic Numbers

| Constant | Location | Value | Meaning |
|---|---|---|---|
| `STARTING_GOLD` | EconomyManager | `500` | Initial player gold set during `_ready()` |
| `CARGO_CAPACITY` | EconomyManager | `120` | Default cargo capacity in tons (fallback if ShipManager unavailable) |
| `NPC_TICK_INTERVAL` | EconomyManager | `30.0` | Seconds between NPC economy ticks; timer starts in `_ready()` |
| `STARTING_REPUTATION` | FactionManager | `0.0` | All factions start at Neutral (tier 3) |
| `MORALE_TICK_INTERVAL` | ShipManager | `10.0` | Seconds between morale ticks in `_process()` |
| `STARVATION_INTERVAL` | ShipManager | `30.0` | Seconds between starvation crew deaths |

## 5. Formulas and Algorithms

This section documents the exact initialization sequence. The Godot engine processes autoloads top-to-bottom from `project.godot`, calling `_ready()` on each before proceeding to the next. After all autoloads and the main scene are ready, deferred calls execute.

### Load Order and Per-System Breakdown

---

### Position 1: GameEvents

**Singleton name:** `GameEvents`
**Script:** `res://systems/game_events.gd`
**Extends:** `Node`

**What happens in `_ready()`:** Nothing. The script has no `_ready()` function. The node simply exists with its 22 signal declarations available.

**What it defers:** Nothing.

**Why it must be first:** Every other autoload calls `GameEvents.<signal>.connect(...)` in its own `_ready()`. If GameEvents were loaded later, those `connect()` calls would fail with a null reference. This is the foundational constraint of the entire architecture.

**Signals emitted during init:** None.

**Signals subscribed during init:** None (GameEvents does not subscribe to anything).

---

### Position 2: EconomyManager

**Singleton name:** `EconomyManager`
**Script:** `res://systems/economy/economy_manager.gd`
**Extends:** `Node`

**What happens in `_ready()`:**

1. `_load_goods_catalog()` -- Opens `res://data/goods/` directory, iterates all `.tres` files, loads each as a `TradeGood` resource, and populates `goods_catalog: Dictionary` (keyed by `good_id`). This is synchronous file I/O.
2. `_setup_npc_timer()` -- Creates a `Timer` child node with `wait_time = 30.0`, `autostart = true`, connected to `_on_npc_tick()`. The timer starts ticking immediately.
3. Connects to `GameEvents.player_docked`, `GameEvents.player_departed`, and `GameEvents.reputation_changed`.
4. `call_deferred("_initialize_port_economies")` -- Defers port economy setup because port nodes do not exist yet (the main scene's `WorldGenerator._ready()` has not run).

**What it defers:** `_initialize_port_economies()` -- Finds the `Ports` node in the scene tree, reads the `world_seed` from the World root node, and creates a `PortEconomy` object for each port with a deterministic random selection of goods and starting stock levels.

**Why it must be at position 2 (before FactionManager, QuestManager, ShipManager):**
- QuestManager accesses `EconomyManager.player_gold` to display gold and grant quest rewards. If EconomyManager loaded later, QuestManager's `get_gold()` would return 0 or crash.
- QuestManager calls `EconomyManager.cargo` to check delivery objectives and `EconomyManager.remove_cargo()` to consume delivered goods.
- ShipManager's `gold` property delegates to `EconomyManager.player_gold`. ShipManager emits initial signals in `_ready()` and the gold accessor must work.
- EconomyManager subscribes to `reputation_changed` (from FactionManager), but FactionManager does not emit this signal during its own `_ready()`, so the ordering between positions 2 and 3 is safe in both directions for signal subscription. However, EconomyManager must exist before QuestManager, which is the binding constraint.

**Signals emitted during init:** None (deferred init emits no signals; the NPC timer has not ticked yet).

**Signals subscribed during init:** `player_docked`, `player_departed`, `reputation_changed`.

---

### Position 3: FactionManager

**Singleton name:** `FactionManager`
**Script:** `res://systems/quests/faction_manager.gd`
**Extends:** `Node`

**What happens in `_ready()`:**

1. `_define_factions()` -- Hardcodes four factions (Spain, England, Netherlands, Pirates) with their rival relationships. Creates `Faction` objects and stores them in `_factions: Dictionary`.
2. `_initialize_reputation()` -- Sets all faction reputations to `STARTING_REPUTATION` (0.0, Neutral / tier 3). Prints initialization message.

**What it defers:** Nothing.

**Why it must be at position 3 (before QuestManager):**
- QuestManager calls `FactionManager.get_reputation()` to check quest prerequisites (`_check_prerequisites()`).
- QuestManager calls `FactionManager.change_reputation()` to grant reputation rewards on quest completion.
- If FactionManager loaded after QuestManager, any quest-available check at startup would fail or return incorrect results.

**Signals emitted during init:** None. `reputation_changed` is only emitted when `change_reputation()` is called and a tier boundary is crossed, which does not happen during `_ready()`.

**Signals subscribed during init:** None. FactionManager does not subscribe to any GameEvents signals. It is a purely reactive system -- other systems call its `change_reputation()` method directly (QuestManager), and it emits `reputation_changed` through GameEvents.

---

### Position 4: QuestManager

**Singleton name:** `QuestManager`
**Script:** `res://systems/quests/quest_manager.gd`
**Extends:** `Node`

**What happens in `_ready()`:**

1. `_load_all_quests()` -- Opens `res://data/quests/` directory, reads all `.json` files, parses each into a `QuestDefinition` via `QuestDefinition.from_json()`, and populates `_definitions: Dictionary` (keyed by `quest_id`).
2. `_connect_signals()` -- Subscribes to `GameEvents.player_docked`, `GameEvents.player_departed`, `GameEvents.trade_completed`, and `GameEvents.port_discovered`.
3. Prints the count of loaded quest definitions.

**What it defers:** Nothing.

**Why it must be at position 4 (after EconomyManager and FactionManager):**
- QuestManager references `EconomyManager` by path (`/root/EconomyManager`) to read and modify `player_gold` and `cargo`. EconomyManager must be initialized with its goods catalog loaded.
- QuestManager references `FactionManager` by path (`/root/FactionManager`) to check reputation prerequisites and grant reputation rewards. FactionManager must have its faction definitions and initial reputation values set.
- QuestManager has no ordering dependency with ExplorationManager, WindManager, or ShipManager. It could theoretically load after them, but loading it early (position 4) ensures quest data is available if any later system ever queries it.

**Signals emitted during init:** None. Quest signals only fire when the player docks, trades, or discovers ports.

**Signals subscribed during init:** `player_docked`, `player_departed`, `trade_completed`, `port_discovered`.

---

### Position 5: ExplorationManager

**Singleton name:** `ExplorationManager`
**Script:** `res://systems/exploration/exploration_manager.gd`
**Extends:** `Node`

**What happens in `_ready()`:**

1. Creates a `Logbook` instance (`LogbookScript.new()`).
2. Connects to seven GameEvents signals: `player_moved`, `player_docked`, `trade_completed`, `quest_accepted`, `quest_completed`, `weather_event_started`, `region_entered`.
3. `call_deferred("_setup_world")` -- Defers world setup because the main scene has not finished initializing.

**What it defers:** `_setup_world()` -- Finds the World root node, creates a `FogOfWar` TileMapLayer, inserts it into the scene tree after the Terrain node, caches all port nodes and hides their visuals (for fog-of-war discovery), and performs an initial fog reveal if the ship already has a position.

**Why it must be at position 5 (after QuestManager):**
- ExplorationManager subscribes to `quest_accepted` and `quest_completed` (emitted by QuestManager) for logbook recording. While signal subscription order does not strictly matter (signals are not emitted during init), placing ExplorationManager after QuestManager follows the principle that subscribers load after emitters.
- ExplorationManager subscribes to `weather_event_started` (emitted by WindManager, position 6). However, WindManager does not emit `weather_event_started` during its `_ready()`, so this cross-dependency is safe.
- ExplorationManager subscribes to `trade_completed` (emitted by EconomyManager, position 2), so it must come after position 2.

**Signals emitted during init:** None (deferred setup may emit `port_discovered` if the ship starts near an undiscovered port, but this happens after all autoloads are ready).

**Signals subscribed during init:** `player_moved`, `player_docked`, `trade_completed`, `quest_accepted`, `quest_completed`, `weather_event_started`, `region_entered`.

---

### Position 6: WindManager

**Singleton name:** `WindManager`
**Script:** `res://systems/wind/wind_manager.gd`
**Extends:** `Node`

**What happens in `_ready()`:**

1. `_setup_noise()` -- Creates a `FastNoiseLite` instance with `TYPE_SIMPLEX_SMOOTH`, frequency 0.5, 3 fractal octaves, and a random seed.
2. `_setup_wind_zones()` -- Defines 5 wind zones (Northern Westerlies, Horse Latitudes, Trade Winds, Doldrums, Southern Trades) with latitude boundaries and wind parameters.
3. `_setup_weather_overlay()` -- Creates a `CanvasLayer` (layer 90) with a `ColorRect` for weather visual effects (storm darkness, fog whiteness).
4. Sets initial wind state: `_current_zone` = Trade Winds, `wind_direction` and `wind_strength` set to zone defaults.
5. Schedules first weather event: `_next_weather_timer` = random value between 60-180 seconds.
6. Subscribes to `GameEvents.player_moved`.
7. **Emits `GameEvents.wind_changed.emit(wind_direction, wind_strength)`** with initial values.

**What it defers:** Nothing.

**Why it must be at position 6 (after ExplorationManager, before ShipManager -- but flexible):**
- WindManager's only subscription is `player_moved` (emitted by Ship scene node, not an autoload), so it has no strict autoload ordering dependency.
- WindManager emits `wind_changed` during `_ready()`. Any autoload loaded *before* position 6 that subscribes to `wind_changed` will receive this initial emission. Currently no autoload subscribes to `wind_changed` (only UI nodes and the Ship scene node do), so this is safe.
- WindManager emits `weather_event_started` during gameplay. ShipManager (position 7) subscribes to this signal. ShipManager loads after WindManager, ensuring the subscription is established before any weather event can fire (the first event is timer-delayed by 60-180 seconds).

**Signals emitted during init:** `wind_changed` (one emission with initial wind direction and strength).

**Signals subscribed during init:** `player_moved`.

---

### Position 7: ShipManager

**Singleton name:** `ShipManager`
**Script:** `res://systems/ship/ship_manager.gd`
**Extends:** `Node`

**What happens in `_ready()`:**

1. Creates a `RandomNumberGenerator` and randomizes its seed.
2. `_define_ship_types()` -- Creates three `ShipStats` resources (Sloop, Brigantine, Frigate) with speed, acceleration, turn speed, cargo capacity, hull max, and crew capacity values. Stores them in `ship_types: Dictionary`.
3. Creates `CrewManager` and `Provisions` instances.
4. `switch_ship("Sloop")` -- Sets the starting ship type. Resets hull sections to full, resets sail condition to 100%, sets up crew for the Sloop's capacity, sets up 30 days of provisions. **Emits `crew_count_changed` and `crew_morale_changed`.**
5. Subscribes to `GameEvents.weather_event_started`, `GameEvents.player_docked`, `GameEvents.player_departed`.

**What it defers:** Nothing.

**Why it must be last (position 7):**
- ShipManager's `gold` property delegates to `EconomyManager.player_gold` via `get_node_or_null("/root/EconomyManager")`. EconomyManager must exist (position 2).
- ShipManager subscribes to `weather_event_started` (emitted by WindManager, position 6). WindManager must be loaded so the signal declaration on GameEvents is connected before any weather event timer fires.
- ShipManager emits `crew_count_changed` and `crew_morale_changed` during `_ready()`. No autoload subscribes to these signals (only ShipStatus UI does), so emission during init is safe.
- ShipManager accesses `EconomyManager.provisions_weight` in `_process()` via `_sync_provisions_weight()`. This runs every frame after initialization, so EconomyManager must be fully ready.

**Signals emitted during init:** `crew_count_changed(crew.current_crew, crew.max_crew)`, `crew_morale_changed(crew.current_tier)`.

**Signals subscribed during init:** `weather_event_started`, `player_docked`, `player_departed`.

---

### Deferred Call Execution Order

After all 7 autoloads complete their `_ready()` calls, and after the main scene (`world.tscn`) finishes its own `_ready()` (which triggers `WorldGenerator._ready()` -- terrain generation, port placement, ship positioning, camera configuration), deferred calls execute in registration order:

1. **EconomyManager.`_initialize_port_economies()`** -- Reads `world_seed` from the World node, finds all port nodes under `Ports`, creates `PortEconomy` objects with deterministic random goods and stock. This depends on WorldGenerator having placed the ports.
2. **ExplorationManager.`_setup_world()`** -- Finds the World node, creates and inserts the FogOfWar TileMapLayer, caches port nodes, hides their visuals, performs initial fog reveal. This depends on WorldGenerator having built the terrain and placed ports. If the World node is not found (edge case), it re-defers itself for the next frame.

This ordering ensures that port economies are initialized before ExplorationManager tries to interact with ports, though in practice they do not directly depend on each other.

## 6. Signal Contract

See [43-signal-bus.md](43-signal-bus.md) for the complete signal contract. This section documents only the signals emitted or subscribed during the autoload initialization phase.

### Signals Emitted During `_ready()`

| Autoload | Signal | When |
|---|---|---|
| WindManager (#6) | `wind_changed(direction, strength)` | End of `_ready()`, after initial wind state is set |
| ShipManager (#7) | `crew_count_changed(current, max)` | Inside `switch_ship("Sloop")` call in `_ready()` |
| ShipManager (#7) | `crew_morale_changed(tier)` | Inside `switch_ship("Sloop")` call in `_ready()` |

### Signals Subscribed During `_ready()`

| Autoload | Signals Connected |
|---|---|
| GameEvents (#1) | *(none)* |
| EconomyManager (#2) | `player_docked`, `player_departed`, `reputation_changed` |
| FactionManager (#3) | *(none)* |
| QuestManager (#4) | `player_docked`, `player_departed`, `trade_completed`, `port_discovered` |
| ExplorationManager (#5) | `player_moved`, `player_docked`, `trade_completed`, `quest_accepted`, `quest_completed`, `weather_event_started`, `region_entered` |
| WindManager (#6) | `player_moved` |
| ShipManager (#7) | `weather_event_started`, `player_docked`, `player_departed` |

## 7. State Machines and Transitions

The autoload lifecycle has three phases:

```
[Engine Boot]
    |
    v
[Phase 1: Autoload _ready() -- sequential]
    GameEvents._ready()       --> signals exist
    EconomyManager._ready()   --> goods loaded, timer started, signals connected
    FactionManager._ready()   --> factions defined, reputation initialized
    QuestManager._ready()     --> quests loaded, signals connected
    ExplorationManager._ready() --> logbook created, signals connected
    WindManager._ready()       --> noise/zones/overlay set up, initial wind emitted
    ShipManager._ready()       --> ship types defined, Sloop selected, signals emitted
    |
    v
[Phase 2: Main Scene _ready()]
    WorldGenerator._ready()   --> terrain generated, ports placed, ship positioned, camera configured
    |
    v
[Phase 3: Deferred Calls -- sequential]
    EconomyManager._initialize_port_economies()  --> port economies created
    ExplorationManager._setup_world()             --> fog of war injected, ports hidden
    |
    v
[Phase 4: Game Loop]
    _process() / _physics_process() begin running on all nodes
```

## 8. Edge Cases and Boundary Behavior

**Missing data directories.** If `res://data/goods/` or `res://data/quests/` do not exist, EconomyManager and QuestManager print warnings but do not crash. The goods catalog and quest definitions will be empty dictionaries. The game runs but with no tradeable goods and no quests.

**World node not found during deferred init.** ExplorationManager's `_setup_world()` checks for the World node. If `get_tree().current_scene` is null or not named "World", it prints a warning and re-defers itself (`call_deferred("_setup_world")`). This creates a one-frame retry loop that resolves once the scene tree is fully loaded.

**EconomyManager deferred init with no ports.** If WorldGenerator places zero ports (extremely unlikely but possible with pathological seeds), `_initialize_port_economies()` iterates an empty `Ports` node and creates no port economies. The NPC tick timer still runs but has nothing to tick.

**Autoload accessing a later autoload.** ShipManager (position 7) accesses EconomyManager (position 2) via `get_node_or_null("/root/EconomyManager")`. This is safe because position 2 is loaded before position 7. If the order were reversed, `get_node_or_null` would return null and the `gold` property getter would return 0 instead of the real gold value.

**Signals emitted before subscribers exist.** WindManager emits `wind_changed` at the end of its `_ready()`. At that point, autoloads 1-5 have been initialized but autoload 7 (ShipManager) has not. ShipManager does not subscribe to `wind_changed`, so this is not a problem. However, the Ship scene node (which does subscribe to `wind_changed`) has not loaded yet either, so it misses this initial emission. The Ship handles this by not depending on the initial emission -- WindManager emits `wind_changed` every `_process()` frame, so the Ship gets the current wind state on the first frame after the scene loads.

**Circular dependency prevention.** FactionManager does not subscribe to any signal and does not reference any other autoload. This breaks what would otherwise be a circular dependency: QuestManager needs FactionManager for prerequisites, and FactionManager's `reputation_changed` triggers EconomyManager price updates, and EconomyManager's `trade_completed` triggers QuestManager objective checks. The cycle is broken because FactionManager is a passive authority -- it is called directly, not via signals.

## 9. Data Format

The `[autoload]` section in `project.godot` uses Godot's INI-style format:

```ini
[autoload]

GameEvents="*res://systems/game_events.gd"
EconomyManager="*res://systems/economy/economy_manager.gd"
FactionManager="*res://systems/quests/faction_manager.gd"
QuestManager="*res://systems/quests/quest_manager.gd"
ExplorationManager="*res://systems/exploration/exploration_manager.gd"
WindManager="*res://systems/wind/wind_manager.gd"
ShipManager="*res://systems/ship/ship_manager.gd"
```

The `*` prefix means the autoload is enabled (will be instantiated at startup). The key is the singleton's global name (accessible via `get_node("/root/<Name>")`). The value is the script path.

## 10. Configuration and Tuning Guide

**Adding a new autoload:**

1. Create the script extending `Node`.
2. Add it to `project.godot` under `[autoload]` at the correct position based on its dependencies.
3. If it subscribes to GameEvents signals, it must load after GameEvents (position 1).
4. If it references another autoload by path, it must load after that autoload.
5. If it emits signals during `_ready()` that another autoload subscribes to, it must load after that subscriber.

**Reordering autoloads:** Do not reorder without verifying:
- No `_ready()` method references a later-loaded autoload by path.
- No `_ready()` method emits a signal that an earlier-loaded autoload subscribes to and expects to receive.
- All `call_deferred` methods still have valid scene tree references.

**Testing initialization:** Godot's output panel prints initialization messages in order. Look for:
```
EconomyManager: Loaded N trade goods
FactionManager: initialized 4 factions at Neutral
QuestManager: loaded N quest definitions
World seed: NNNN
Placed N ports
EconomyManager: Initialized economies for N ports
Weather event started: ...  (only after 60-180 seconds)
```

## 11. Dependencies

Dependency graph (arrows mean "must load before"):

```
GameEvents (#1)
    |
    +---> EconomyManager (#2) --+
    |                           |
    +---> FactionManager (#3) --+
    |                           |
    +---> QuestManager (#4) <---+  (needs Econ + Faction)
    |
    +---> ExplorationManager (#5)  (needs Quest signals to exist)
    |
    +---> WindManager (#6)
    |
    +---> ShipManager (#7)  (needs Econ for gold delegation)
```

Hard dependencies (will crash or produce incorrect behavior if violated):
- GameEvents must be position 1 (everything connects to it).
- EconomyManager must load before QuestManager (gold and cargo access).
- FactionManager must load before QuestManager (reputation checks).
- EconomyManager must load before ShipManager (gold property delegation).

Soft dependencies (current code tolerates violation but design intent requires order):
- ExplorationManager after QuestManager (logbook recording of quest events).
- WindManager before ShipManager (weather event subscription).

## 12. Known Limitations and Future Work

- **No dependency declaration mechanism.** The load order is implicit in `project.godot` line order. There is no way to declare "this autoload depends on X" in the script itself. A reorder in the editor could silently break initialization.
- **Direct path references.** QuestManager, ShipManager, and EconomyManager use `get_node_or_null("/root/<Name>")` to access other autoloads. This creates coupling that is not visible through the signal bus. Future refactoring could route all cross-system data through signals or a shared state resource.
- **Deferred init retry loop.** ExplorationManager's `_setup_world()` retries via `call_deferred` if the World node is not found. In pathological cases (e.g., a test scene without a World node), this would retry every frame indefinitely, printing a warning each time. A retry limit should be added.
- **No teardown order.** There is no explicit shutdown sequence. If autoloads need to save state in the future (e.g., save game), teardown order matters and is currently undefined.
- **Signal emissions during `_ready()` are invisible to UI.** ShipManager emits `crew_count_changed` and `crew_morale_changed` during init, but no UI node has loaded yet. UI nodes must query initial state manually rather than relying on signal-driven updates. This pattern is fragile and should be documented per-UI-node.
- **NPC timer starts before port economies exist.** EconomyManager's NPC tick timer (30-second interval) starts in `_ready()`, but `_initialize_port_economies()` is deferred. The first tick could fire before port economies are initialized, causing `_on_npc_tick()` to iterate an empty `port_economies` dictionary. This is harmless (the loop body simply does not execute) but conceptually incorrect.

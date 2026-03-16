# Windward World -- System Atlas

> Last updated: 2026-03-16

Top-down 2D Age of Sail game built in Godot 4.3 (GDScript). The architecture comprises 8 autoload singletons, 1 signal bus with 26 signals, 34 scripts, and 13 scenes. All inter-system communication flows through the `GameEvents` signal bus -- no system ever calls another system's methods directly.

---

## 1. System Map

```mermaid
graph LR
    subgraph World
        WG[World Generation]
        TS[Terrain]
        PP[Port Placement]
        MB[Map Boundaries]
    end

    subgraph Navigation
        SM[Ship Movement]
        PS[Points of Sail]
        CS[Collision]
        CA[Camera]
        WK[Wake Trail]
    end

    subgraph Wind
        WS[Wind State]
        WZ[Wind Zones]
        WE[Weather Events]
        WV[Weather Visuals]
    end

    subgraph Economy
        TG[Trade Goods]
        PE[Port Economy]
        PD[Price Dynamics]
        PW[Player Wallet]
        CH[Cargo Hold]
        NE[NPC Economy]
        MU[Market UI]
    end

    subgraph Quests
        QS[Quest System]
        QM[State Machine]
        QO[Objectives]
        QR[Rewards]
        QU[Quest UI]
    end

    subgraph Factions
        FS[Faction System]
        RM[Reputation]
        RE[Rep Effects]
    end

    subgraph Exploration
        FW[Fog of War]
        PO[Port Discovery]
        MM[Minimap]
        WM[World Map]
        LB[Logbook]
        LU[Logbook UI]
    end

    subgraph Ship
        HD[Hull & Damage]
        SC[Sail Condition]
        ST[Ship Types]
        RP[Repair]
        CR[Crew]
        MO[Morale]
        PR[Provisions]
        SP[Speed Modifiers]
    end

    Navigation -->|player_moved, docked, departed| Wind
    Navigation -->|player_moved, docked, departed| Economy
    Navigation -->|player_moved, docked, departed| Quests
    Navigation -->|player_moved, docked, departed| Exploration
    Navigation -->|player_moved, docked, departed| Ship
    Wind -->|wind_changed, weather_*| Navigation
    Wind -->|weather_event_started| Ship
    Wind -->|weather_event_started| Exploration
    Economy -->|trade_completed, cargo_changed| Quests
    Economy -->|trade_completed| Exploration
    Quests -->|quest_accepted, quest_completed| Exploration
    Factions -->|reputation_changed| Economy
```

---

## 2. Signal Flow

```mermaid
graph TD
    subgraph "Navigation Signals"
        port.gd -- "player_docked(port_id)" --> GE((GameEvents))
        port.gd -- "player_departed(port_id)" --> GE
        ship.gd -- "player_moved(pos, cell)" --> GE
    end

    subgraph "Subscribers: Navigation"
        GE -- player_docked --> EconMgr[EconomyManager]
        GE -- player_docked --> QuestMgr[QuestManager]
        GE -- player_docked --> ExplMgr[ExplorationManager]
        GE -- player_docked --> ShipMgr[ShipManager]
        GE -- player_departed --> EconMgr
        GE -- player_departed --> QuestMgr
        GE -- player_departed --> ShipMgr
        GE -- player_moved --> WindMgr[WindManager]
        GE -- player_moved --> ExplMgr
    end

    subgraph "Wind & Weather Signals"
        WindMgr -- "wind_changed(dir, str)" --> GE
        WindMgr -- "weather_changed(type, intensity)" --> GE
        WindMgr -- "weather_event_started(type)" --> GE
        WindMgr -- "weather_event_ended(type)" --> GE
    end

    subgraph "Subscribers: Wind"
        GE -- wind_changed --> ship.gd
        GE -- weather_event_started --> ShipMgr
        GE -- weather_event_started --> ExplMgr
    end

    subgraph "Economy Signals"
        EconMgr -- "gold_changed(amount)" --> GE
        EconMgr -- "trade_completed(port, good, qty, buy)" --> GE
        EconMgr -- "cargo_changed(cargo)" --> GE
        EconMgr -- "price_updated(port, good, price)" --> GE
    end

    subgraph "Subscribers: Economy"
        GE -- trade_completed --> QuestMgr
        GE -- trade_completed --> ExplMgr
        GE -- reputation_changed --> EconMgr
    end

    subgraph "Quest Signals"
        QuestMgr -- "quest_available(quest, port)" --> GE
        QuestMgr -- "quest_accepted(quest)" --> GE
        QuestMgr -- "quest_objective_completed(quest, obj)" --> GE
        QuestMgr -- "quest_completed(quest)" --> GE
        QuestMgr -- "quest_failed(quest)" --> GE
    end

    subgraph "Subscribers: Quests"
        GE -- quest_accepted --> ExplMgr
        GE -- quest_completed --> ExplMgr
        GE -- port_discovered --> QuestMgr
    end

    subgraph "Faction Signals"
        FacMgr[FactionManager] -- "reputation_changed(faction, old, new)" --> GE
    end

    subgraph "Exploration Signals"
        ExplMgr -- "tile_revealed(cell)" --> GE
        ExplMgr -- "port_discovered(port_id)" --> GE
        ExplMgr -- "region_entered(region_id)" --> GE
    end

    subgraph "Ship Signals"
        ShipMgr -- "ship_damaged(section, amount)" --> GE
        ShipMgr -- "ship_repaired(section, amount)" --> GE
        ShipMgr -- "crew_morale_changed(tier)" --> GE
        ShipMgr -- "crew_count_changed(count, max)" --> GE
        ShipMgr -- "provisions_low(days)" --> GE
        ShipMgr -- "provisions_depleted()" --> GE
    end
```

---

## 3. Autoload Initialization Sequence

```mermaid
graph TD
    A["1. GameEvents"] -->|"Declares 26 signals"| B["2. EconomyManager"]
    B -->|"_ready: loads goods catalog, starts NPC timer<br>defers: _initialize_port_economies"| C["3. FactionManager"]
    C -->|"_ready: defines 4 factions,<br>initializes reputation at Neutral"| D["4. QuestManager"]
    D -->|"_ready: loads quest JSON,<br>connects 4 GameEvents signals"| E["5. ExplorationManager"]
    E -->|"_ready: creates Logbook,<br>connects 7 signals<br>defers: _setup_world (fog, ports)"| F["6. WindManager"]
    F -->|"_ready: noise + 5 zones + overlay,<br>connects player_moved,<br>emits initial wind_changed"| G["7. ShipManager"]
    G -->|"_ready: defines 3 ship types,<br>creates crew + provisions,<br>connects 3 signals"| H["8. DebugDashboard"]
    H -->|"_ready: builds 12-tab UI,<br>defers: signal logger connect"| I[/"Scene Tree loads world.tscn"/]
    I -->|"WorldGenerator._ready:<br>generates terrain, places ports,<br>positions ship, configures camera"| J[/"Game Running"/]
```

---

## 4. Scene Tree Hierarchy

```mermaid
graph TD
    W["World (Node2D)<br>script: world_generator.gd"] --> T["Terrain (TileMapLayer)"]
    W --> P["Ports (Node2D, z:2)"]
    W --> FOG["FogOfWar (TileMapLayer)<br>injected at runtime"]
    W --> S["Ship (CharacterBody2D)<br>ship.tscn"]
    S --> CAM["Camera2D"]
    S --> WAKE["Line2D (wake trail)"]
    W --> HUD["HUD (hud.tscn)"]
    W --> WHUD["WindHUD (wind_hud.tscn)"]
    W --> MKT["MarketScreen (market_screen.tscn)"]
    W --> CGO["CargoPanel (cargo_panel.tscn)"]
    W --> QJ["QuestJournal (quest_journal.tscn)"]
    W --> MML["MinimapLayer (CanvasLayer, layer:10)"]
    MML --> MM["Minimap (minimap.tscn)"]
    W --> WML["WorldMapLayer (CanvasLayer, layer:20)"]
    WML --> WMP["WorldMap (world_map.tscn)"]
    W --> LBL["LogbookLayer (CanvasLayer, layer:21)"]
    LBL --> LBP["LogbookPanel (logbook_panel.tscn)"]
    W --> SS["ShipStatus (ship_status.tscn)"]
    W --> CP["CrewPanel (crew_panel.tscn)"]
```

---

## 5. Spec Index

| # | Spec | Domain | Key Concepts | Source Files |
|---|------|--------|-------------|--------------|
| 01 | [World Generation](world/01-world-generation.md) | World | Simplex noise, domain warping, island archipelago | `world_generator.gd` |
| 02 | [Terrain System](world/02-terrain-system.md) | World | Tile types, physics layers, custom data | `world_generator.gd` |
| 03 | [Port Placement](world/03-port-placement.md) | World | Coastal selection, min-distance, dock zones | `world_generator.gd`, `port.gd` |
| 04 | [Map Boundaries](world/04-map-boundaries.md) | World | Position clamping, camera limits | `world_generator.gd`, `ship.gd` |
| 05 | [Ship Movement Physics](navigation/05-ship-movement-physics.md) | Navigation | CharacterBody2D, momentum, drag, throttle | `ship.gd` |
| 06 | [Points of Sail](navigation/06-points-of-sail.md) | Navigation | Wind angle zones, speed multiplier curve | `ship.gd` |
| 07 | [Collision and Sliding](navigation/07-collision-and-sliding.md) | Navigation | move_and_slide, safe_margin, physics layers | `ship.gd` |
| 08 | [Camera System](navigation/08-camera-system.md) | Navigation | Smooth follow, zoom, velocity lookahead | `ship.gd` |
| 09 | [Wake Trail](navigation/09-wake-trail.md) | Navigation | Line2D, width curve, gradient fade | `ship.gd` |
| 10 | [Wind System](wind/10-wind-system.md) | Wind | WindManager autoload, noise drift, smoothing | `wind_manager.gd` |
| 11 | [Wind Zones](wind/11-wind-zones.md) | Wind | 5 latitude bands, trade winds, doldrums | `wind_manager.gd`, `wind_zone.gd` |
| 12 | [Weather Events](wind/12-weather-events.md) | Wind | Storm/calm/fog, 15-45s duration, 60-180s interval | `wind_manager.gd`, `weather_event.gd` |
| 13 | [Weather Visuals](wind/13-weather-visuals.md) | Wind | ColorRect overlay, CanvasLayer 90 | `wind_manager.gd` |
| 14 | [Trade Goods](economy/14-trade-goods.md) | Economy | Resource .tres catalog, weight classes | `trade_good.gd` |
| 15 | [Port Economy](economy/15-port-economy.md) | Economy | Per-port stock, 5 supply tiers, price multipliers | `port_economy.gd` |
| 16 | [Price Dynamics](economy/16-price-dynamics.md) | Economy | Buy-up/sell-down, reputation modifier, trends | `port_economy.gd`, `economy_manager.gd` |
| 17 | [Player Wallet](economy/17-player-wallet.md) | Economy | Gold on EconomyManager, delegation pattern | `economy_manager.gd`, `ship_manager.gd` |
| 18 | [Cargo Hold](economy/18-cargo-hold.md) | Economy | Weight-based capacity, provisions weight | `economy_manager.gd` |
| 19 | [NPC Economy](economy/19-npc-economy.md) | Economy | Timer-based stock recovery toward midpoint | `economy_manager.gd` |
| 20 | [Market UI](economy/20-market-ui.md) | Economy | Modal overlay, buy/sell, trend arrows | `market_screen.gd` |
| 21 | [Quest System](quests/21-quest-system.md) | Quests | QuestManager autoload, JSON definitions | `quest_manager.gd`, `quest_definition.gd` |
| 22 | [Quest State Machine](quests/22-quest-state-machine.md) | Quests | 4 states: Available, Active, Completed, Failed | `quest_manager.gd` |
| 23 | [Quest Objectives](quests/23-quest-objectives.md) | Quests | deliver + explore types, reactive evaluation | `quest_manager.gd` |
| 24 | [Quest Rewards](quests/24-quest-rewards.md) | Quests | Gold + reputation, conflict transmission | `quest_manager.gd`, `faction_manager.gd` |
| 25 | [Quest UI](quests/25-quest-ui.md) | Quests | Offer panel, journal (J key), notifications | `quest_journal.gd` |
| 26 | [Faction System](factions/26-faction-system.md) | Factions | 4 factions, Faction data class, FactionManager | `faction_manager.gd`, `faction.gd` |
| 27 | [Reputation Mechanics](factions/27-reputation-mechanics.md) | Factions | Float to 8-tier, conflict transmission (0.5x) | `faction_manager.gd`, `faction.gd` |
| 28 | [Reputation Effects](factions/28-reputation-effects.md) | Factions | Price modifiers per tier, quest gating | `economy_manager.gd`, `quest_manager.gd` |
| 29 | [Fog of War](exploration/29-fog-of-war.md) | Exploration | 3-tier visibility, TileMapLayer overlay, radius 8 | `fog_of_war.gd`, `exploration_manager.gd` |
| 30 | [Port Discovery](exploration/30-port-discovery.md) | Exploration | Hidden until vision radius, reveal + signal | `exploration_manager.gd` |
| 31 | [Minimap](exploration/31-minimap.md) | Exploration | 200px corner display, CanvasLayer 10 | `minimap.gd` |
| 32 | [World Map](exploration/32-world-map.md) | Exploration | Full-screen sea chart (M key), CanvasLayer 20 | `world_map.gd` |
| 33 | [Logbook](exploration/33-logbook.md) | Exploration | Captain's journal, 5 entry types, 3 templates each | `logbook.gd` |
| 34 | [Logbook UI](exploration/34-logbook-ui.md) | Exploration | Scrollable panel (L key), filter by type | `logbook_panel.gd` |
| 35 | [Hull and Damage](ship/35-hull-and-damage.md) | Ship | 4 directional sections, HP per section | `ship_manager.gd` |
| 36 | [Sail Condition](ship/36-sail-condition.md) | Ship | 0-100% scalar, modulates max speed | `ship_manager.gd` |
| 37 | [Ship Types](ship/37-ship-types.md) | Ship | Sloop / Brigantine / Frigate archetypes | `ship_manager.gd`, `ship_stats.gd` |
| 38 | [Repair System](ship/38-repair-system.md) | Ship | Docked-only, gold sink, per-section cost | `ship_manager.gd` |
| 39 | [Crew Management](ship/39-crew-management.md) | Ship | Headcount, named officers, skill system | `crew_manager.gd` |
| 40 | [Morale System](ship/40-morale-system.md) | Ship | 4 tiers, decays at sea, recovers docked | `ship_manager.gd`, `crew_manager.gd` |
| 41 | [Provisions](ship/41-provisions.md) | Ship | Days remaining, 60s/day, starvation loop | `provisions.gd`, `ship_manager.gd` |
| 42 | [Speed Modifiers](ship/42-ship-speed-modifiers.md) | Ship | Sail x morale x navigator chain | `ship_manager.gd` |
| 43 | [Signal Bus](infrastructure/43-signal-bus.md) | Infra | GameEvents autoload, 26 signals, 6 categories | `game_events.gd` |
| 44 | [Autoload Order](infrastructure/44-autoload-order.md) | Infra | 8 singletons, load sequence, deferred init | `project.godot` |
| 45 | [Scene Composition](infrastructure/45-scene-composition.md) | Infra | world.tscn node tree, CanvasLayer ordering | `world.tscn` |

---

## 6. Completeness Matrix

| Domain | Specs | Total Lines | Signals Emitted | Signals Consumed | Autoloads | UI Scenes |
|--------|-------|-------------|-----------------|------------------|-----------|-----------|
| World | 4 (01-04) | 1,014 | 0 | 0 | 0 | 0 |
| Navigation | 5 (05-09) | 1,569 | 3 (moved, docked, departed) | 1 (wind_changed) | 0 | 0 |
| Wind | 4 (10-13) | 1,225 | 4 (wind_changed, weather_*) | 1 (player_moved) | 1 (WindManager) | 1 (wind_hud) |
| Economy | 7 (14-20) | 2,231 | 4 (gold, trade, cargo, price) | 3 (docked, departed, rep_changed) | 1 (EconomyManager) | 3 (market, cargo, hud) |
| Quests | 5 (21-25) | 1,515 | 5 (available, accepted, obj, completed, failed) | 4 (docked, departed, trade, discovered) | 1 (QuestManager) | 1 (quest_journal) |
| Factions | 3 (26-28) | 950 | 1 (reputation_changed) | 0 | 1 (FactionManager) | 0 |
| Exploration | 6 (29-34) | 2,130 | 3 (tile_revealed, port_discovered, region_entered) | 7 (moved, docked, trade, quest_*, weather, region) | 1 (ExplorationManager) | 3 (minimap, world_map, logbook) |
| Ship | 8 (35-42) | 2,720 | 6 (damaged, repaired, morale, crew_count, provisions_*) | 3 (weather_started, docked, departed) | 1 (ShipManager) | 2 (ship_status, crew_panel) |
| Infra | 3 (43-45) | 1,037 | 0 (declares all) | 0 (declares all) | 2 (GameEvents, DebugDashboard) | 0 |
| **Total** | **45** | **14,391** | **26 unique** | -- | **8** | **10** |

---

## 7. Cross-Reference: Signal to Specs

| Signal | Category | Emitter | Subscriber Specs | Emitter Spec |
|--------|----------|---------|-----------------|-------------|
| `player_docked` | Navigation | port.gd | 15, 17, 20, 21, 23, 28, 30, 38, 40, 41 | 03 |
| `player_departed` | Navigation | port.gd | 15, 19, 20, 21, 38, 40 | 03 |
| `player_moved` | Navigation | ship.gd | 10, 11, 29, 30, 31, 32 | 05 |
| `tile_revealed` | Exploration | fog_of_war.gd | 31, 32 | 29 |
| `port_discovered` | Exploration | exploration_manager.gd | 21, 23, 30, 31, 33 | 30 |
| `region_entered` | Exploration | exploration_manager.gd | 33 | 30 |
| `gold_changed` | Economy | economy_manager.gd | 17, 20, 25 | 17 |
| `trade_completed` | Economy | economy_manager.gd | 16, 20, 21, 23, 33 | 16 |
| `cargo_changed` | Economy | economy_manager.gd | 18, 20 | 18 |
| `price_updated` | Economy | economy_manager.gd | 16, 20 | 16 |
| `quest_available` | Quests | quest_manager.gd | 25 | 21 |
| `quest_accepted` | Quests | quest_manager.gd | 25, 33 | 21 |
| `quest_objective_completed` | Quests | quest_manager.gd | 25 | 23 |
| `quest_completed` | Quests | quest_manager.gd | 24, 25, 33 | 24 |
| `quest_failed` | Quests | quest_manager.gd | 25 | 22 |
| `reputation_changed` | Factions | faction_manager.gd | 16, 28 | 27 |
| `wind_changed` | Wind | wind_manager.gd | 05, 06 | 10 |
| `weather_changed` | Wind | wind_manager.gd | 13 | 12 |
| `weather_event_started` | Wind | wind_manager.gd | 12, 33, 35 | 12 |
| `weather_event_ended` | Wind | wind_manager.gd | 12, 13 | 12 |
| `ship_damaged` | Ship | ship_manager.gd | 35, 36 | 35 |
| `ship_repaired` | Ship | ship_manager.gd | 38 | 38 |
| `crew_morale_changed` | Ship | ship_manager.gd | 40, 42 | 40 |
| `crew_count_changed` | Ship | ship_manager.gd | 39 | 39 |
| `provisions_low` | Ship | ship_manager.gd | 41 | 41 |
| `provisions_depleted` | Ship | ship_manager.gd | 41 | 41 |

---

## 8. Cross-Reference: Source File to Specs

| Source File | Type | Specs |
|-------------|------|-------|
| `systems/game_events.gd` | Autoload | 43 |
| `systems/world_generator.gd` | Scene script | 01, 02, 03, 04 |
| `systems/economy/economy_manager.gd` | Autoload | 14, 15, 16, 17, 18, 19, 28 |
| `systems/economy/port_economy.gd` | RefCounted | 15, 16, 19 |
| `systems/economy/trade_good.gd` | Resource | 14 |
| `systems/quests/quest_manager.gd` | Autoload | 21, 22, 23, 24 |
| `systems/quests/quest_definition.gd` | Resource | 21 |
| `systems/quests/faction_manager.gd` | Autoload | 26, 27, 28 |
| `systems/quests/faction.gd` | Resource | 26, 27 |
| `systems/exploration/exploration_manager.gd` | Autoload | 29, 30, 33 |
| `systems/exploration/fog_of_war.gd` | TileMapLayer | 29 |
| `systems/exploration/logbook.gd` | RefCounted | 33 |
| `systems/wind/wind_manager.gd` | Autoload | 10, 11, 12, 13 |
| `systems/wind/wind_zone.gd` | Resource | 11 |
| `systems/wind/weather_event.gd` | Resource | 12 |
| `systems/ship/ship_manager.gd` | Autoload | 35, 36, 37, 38, 40, 41, 42 |
| `systems/ship/ship_stats.gd` | Resource | 37 |
| `systems/ship/crew_manager.gd` | RefCounted | 39, 40 |
| `systems/ship/provisions.gd` | RefCounted | 41 |
| `systems/debug/debug_dashboard.gd` | Autoload | 44 |
| `systems/debug/debug_signal_logger.gd` | RefCounted | 43 |
| `scenes/ship/ship.gd` | CharacterBody2D | 05, 06, 07, 08, 09 |
| `scenes/port/port.gd` | Area2D | 03 |
| `scenes/ui/market_screen.gd` | CanvasLayer | 20 |
| `scenes/ui/cargo_panel.gd` | Control | 18 |
| `scenes/ui/quest_journal.gd` | CanvasLayer | 25 |
| `scenes/ui/minimap.gd` | Control | 31 |
| `scenes/ui/world_map.gd` | Control | 32 |
| `scenes/ui/logbook_panel.gd` | Control | 34 |
| `scenes/ui/hud.gd` | CanvasLayer | 17 |
| `scenes/ui/wind_hud.gd` | Control | 10 |
| `scenes/ui/ship_status.gd` | Control | 35, 36 |
| `scenes/ui/crew_panel.gd` | Control | 39 |

---

## 9. Constants Quick Reference

### World & Navigation

| Constant | Value | Location |
|----------|-------|----------|
| `map_size` | 256 tiles | `world_generator.gd` |
| `tile_size` | 64 px | `world_generator.gd` |
| `MIN_PORT_DISTANCE` | 30 tiles | `world_generator.gd` |
| `map_bound` (pixel) | 8192 px | `ship.gd` |
| `max_speed` (Sloop) | 250 px/s | `ship_manager.gd` |
| `acceleration` (Sloop) | 120 px/s^2 | `ship_manager.gd` |
| `friction` | 40 | `ship.gd` |
| `drag_coefficient` | 0.02 | `ship.gd` |
| `WAKE_MAX_POINTS` | 40 | `ship.gd` |

### Wind & Weather

| Constant | Value | Location |
|----------|-------|----------|
| `DIRECTION_SMOOTH_SPEED` | 0.15 rad/s | `wind_manager.gd` |
| `STRENGTH_SMOOTH_SPEED` | 1.5 kn/s | `wind_manager.gd` |
| `MIN_EVENT_INTERVAL` | 60 s | `wind_manager.gd` |
| `MAX_EVENT_INTERVAL` | 180 s | `wind_manager.gd` |
| `MIN_EVENT_DURATION` | 15 s | `wind_manager.gd` |
| `MAX_EVENT_DURATION` | 45 s | `wind_manager.gd` |
| Trade Winds strength | 14 kn | `wind_manager.gd` |
| Doldrums strength | 3 kn | `wind_manager.gd` |

### Economy

| Constant | Value | Location |
|----------|-------|----------|
| `STARTING_GOLD` | 500 | `economy_manager.gd` |
| `CARGO_CAPACITY` (default) | 120 tons | `economy_manager.gd` |
| `NPC_TICK_INTERVAL` | 30 s | `economy_manager.gd` |
| `RECOVERY_PER_TICK` | 2 stock | `economy_manager.gd` |
| `MAX_STOCK` | 100 | `port_economy.gd` |
| Supply tier multipliers | 2.0 / 1.4 / 1.0 / 0.7 / 0.4 | `port_economy.gd` |
| Reputation price mods (tier 0-7) | 1.50 ... 0.80 | `economy_manager.gd` |

### Ship & Crew

| Constant | Value | Location |
|----------|-------|----------|
| Sloop hull max | 100 HP | `ship_manager.gd` |
| Brigantine hull max | 180 HP | `ship_manager.gd` |
| Frigate hull max | 300 HP | `ship_manager.gd` |
| Hull repair cost | 2 gold/HP | `ship_manager.gd` |
| Sail repair cost | 3 gold/% | `ship_manager.gd` |
| `MORALE_TICK_INTERVAL` | 10 s | `ship_manager.gd` |
| Morale decay (sea) | -1.0/tick | `ship_manager.gd` |
| Morale recovery (dock) | +2.0/tick | `ship_manager.gd` |
| Starvation morale penalty | -5.0/tick | `ship_manager.gd` |
| `SECONDS_PER_DAY` (provisions) | 60 s | `provisions.gd` |
| `LOW_THRESHOLD` (provisions) | 5 days | `provisions.gd` |
| `RESTOCK_COST_PER_DAY` | 5 gold | `provisions.gd` |
| `STARVATION_INTERVAL` | 30 s | `ship_manager.gd` |

### Factions

| Constant | Value | Location |
|----------|-------|----------|
| `CONFLICT_TRANSMISSION_RATE` | 0.5 | `faction_manager.gd` |
| Reputation range | -100 to +100 | `faction_manager.gd` |
| `STARTING_REPUTATION` | 0.0 (Neutral) | `faction_manager.gd` |
| 8 tier thresholds | -100, -75, -50, -25, 25, 50, 75, 90 | `faction.gd` |

### Exploration

| Constant | Value | Location |
|----------|-------|----------|
| `VISION_RADIUS` | 8 tiles | `fog_of_war.gd` |
| Minimap CanvasLayer | 10 | `world.tscn` |
| World Map CanvasLayer | 20 | `world.tscn` |
| Logbook CanvasLayer | 21 | `world.tscn` |
| Weather overlay CanvasLayer | 90 | `wind_manager.gd` |
| Debug dashboard CanvasLayer | 200 | `debug_dashboard.gd` |

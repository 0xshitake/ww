# Windward World — Research Index

> 20 parallel research agents explored every major system domain for the game.
> Each file below contains detailed analysis, historical grounding, reference game breakdowns, and concrete implementation recommendations.

## Development Paths (synthesized from all research)

### Path A: Core Sailing Loop (build first)
1. **Top-down TileMap world** (`18-godot-tilemaps.md`) — set up tile layers, coordinate system, basic ocean rendering (top-down simplifies: no Y-sort, no coordinate transforms)
2. **Ship movement** (`14-movement.md`) — CharacterBody2D, arrow key controls, momentum physics (top-down: input maps directly, no iso rotation needed)
3. **Wind system** (`08-wind-weather.md`) — wind direction HUD, points-of-sail speed multiplier, visual indicators
4. **Fog of war** (`11-fog-of-war.md`) — three-tier visibility, shader-based fog texture, vision calculation
5. **Camera system** (`01-rendering.md`) — smooth follow, zoom, standard 2D panning

### Path B: World Generation
1. **Procedural landmasses** (`02-world-generation.md`) — noise-based heightmaps, island generation, coastline autotiling
2. **Port placement** (`10-port-city-design.md`) — suitability scoring, tier system, archetype templates
3. **Historical geography** (`09-historical-trade-routes.md`) — trade route inspiration, port gazetteer, regional goods tables
4. **Wind zones & weather** (`08-wind-weather.md`) — trade wind belts, monsoons, seasonal storms

### Path C: Economy & Trading
1. **Trading system** (`03-trading-economy.md`) — 5-tier pricing, supply/demand, NPC traders
2. **Cargo/inventory** (`13-cargo-inventory.md`) — weight classes, spoilage, contraband, provisions-as-cargo
3. **Port interactions** (`10-port-city-design.md`) — market UI, building types, prosperity dynamics
4. **Progression curves** (`15-progression-systems.md`) — three-act economic arc, wealth sinks

### Path D: Narrative & Quests
1. **Quest system** (`05-quest-systems.md`) — data-driven quests, QuestManager architecture, radiant templates
2. **Faction reputation** (`06-faction-reputation.md`) — tiered standing, conflict transmission, faction identity
3. **Logbook/journal** (`17-logbook-journal.md`) — captain's voice entries, map integration, encyclopedia
4. **Sea encounters** (`16-sea-hazards.md`) — event budget system, encounter types, risk/reward routes

### Path E: Ship & Crew
1. **Ship mechanics** (`07-ship-mechanics.md`) — ship types, stats, upgrades, locational damage
2. **Crew management** (`12-crew-management.md`) — two-tier model (anonymous crew + named officers), morale
3. **Progression** (`15-progression-systems.md`) — ship tiers, reputation axes, captain milestones

### Path F: Infrastructure
1. **Save system** (`19-save-system.md`) — Custom Resources, bitfield map state, autosave-on-dock
2. **Audio** (`20-audio-sound.md`) — layered ambience, AudioStreamInteractive, shanty integration
3. **Isometric rendering** (`01-isometric-rendering.md`) — z-sorting, MultiMesh ocean, chunk streaming

---

## Research Files

| # | Topic | File | Key Insight |
|---|-------|------|-------------|
| 01 | Isometric Rendering (Godot 4) | `01-isometric-rendering.md` | Use TileMapLayer stack with selective Y-sort; MultiMesh for ocean; chunk streaming for large maps |
| 02 | Procedural World Generation | `02-world-generation.md` | Domain-warped fBm for coastlines; hex grid substrate; template regions with procedural fill |
| 03 | Trading & Economy | `03-trading-economy.md` | 5-tier discrete pricing (Port Royale style); NPC traders as natural balance; 12-good starting set |
| 04 | Reference Games Analysis | `../reference-games-analysis.md` | Every port needs authored identity; discovery items fund exploration; question-mark micro-loop |
| 05 | Quest Systems | `05-quest-systems.md` | Hybrid: authored chains + radiant templates; data-driven JSON quests; QuestManager singleton |
| 06 | Faction & Reputation | `06-faction-reputation.md` | 8-tier named standing; conflict transmission matrix; notoriety separate from faction standing |
| 07 | Ship Mechanics | `07-ship-mechanics.md` | 12 ship classes with real tradeoffs; wind angle is the core differentiator; crew scarcity > gold scarcity |
| 08 | Wind & Weather | `08-wind-weather.md` | Global wind belts as geographic zones; 5-zone angle model; telegraph hazards 2-5 turns ahead |
| 09 | Historical Trade Routes | `09-historical-trade-routes.md` | 8 major routes with cargo tables; 40+ port gazetteer; pirate havens; power succession timeline |
| 10 | Port/City Design | `10-port-city-design.md` | 5 port archetypes; 5-tier size system; prosperity as living number; information scarcity drives visits |
| 11 | Fog of War | `11-fog-of-war.md` | Three-tier model; shader-based fog texture; cartography as mechanic; chart buying/selling |
| 12 | Crew Management | `12-crew-management.md` | Two-tier: anonymous crew (resource) + named officers (narrative); morale as 4-tier band |
| 13 | Cargo & Inventory | `13-cargo-inventory.md` | Weight classes not precise weights; spoilage decay curve; provisions occupy hold space |
| 14 | Isometric Movement | `14-isometric-movement.md` | CharacterBody2D FLOATING mode; speed-dependent turning; AStarGrid2D for AI pathfinding |
| 15 | Progression Systems | `15-progression-systems.md` | 5 axes (ship/reputation/wealth/map/story); diegetic gating only; legacy/generational system |
| 16 | Sea Hazards & Encounters | `16-sea-hazards.md` | Event budget per voyage leg; 4-tier hazard taxonomy; cascading survival consequences |
| 17 | Logbook & Journal | `17-logbook-journal.md` | Captain's voice auto-entries; logbook as knowledge management + literary artifact; Outer Wilds rumor web |
| 18 | Godot 4 TileMaps | `18-godot-tilemaps.md` | 128x64 tiles; terrain autotiling for coastlines; custom data layers; chunk streaming at 32x32 |
| 19 | Save System | `19-save-system.md` | Custom Resource tree; PackedByteArray bitfield for map; atomic write; commit-on-dock model |
| 20 | Audio & Sound Design | `20-audio-sound.md` | Layered ambience stack; AudioStreamInteractive for music states; shanties as transition markers |

---

## Recommended Build Order

Based on dependencies across all 20 research areas:

**Phase 1 — Sailboat on Water**
- Godot project setup, TileMap layers, basic ocean tiles
- Ship scene (CharacterBody2D), arrow key movement with momentum
- Wind direction indicator + speed multiplier
- Camera follow

**Phase 2 — A World to Explore**
- Procedural island generation (noise + terrain autotiling)
- Fog of war (shader-based, persistent)
- Port placement (scored coastal tiles)
- Basic port interaction (dock, view goods)

**Phase 3 — Trade Loop**
- Trading system (5-tier pricing, buy/sell UI)
- Cargo hold (weight classes, capacity bar)
- 6-8 trade goods with regional production
- Gold economy + ship repairs

**Phase 4 — The Living World**
- Faction system (3-4 factions, reputation tiers)
- Quest system (data-driven, 5 hand-authored quests)
- Logbook (auto-entries on discovery/trade/quest)
- NPC traders (virtual, price equilibrium)

**Phase 5 — Depth**
- Weather events (storms, calms, fog)
- Sea encounters (pirates, derelicts, castaways)
- Crew system (anonymous + 2 named officers)
- Ship upgrades (hull, sails, cargo)

**Phase 6 — Polish**
- Audio (ambient layers, one exploration theme, UI sounds)
- Save/load system
- Progression milestones
- Additional ship types, goods, quests, ports

# Windward World — Development Plan

## Overview
Build the full prototype in three phases using parallel Claude Code agents.
Each team owns a folder, communicates only through the shared signal bus, and works in an isolated worktree.

---

## Phase 1 — Shell (Team 1, built directly)

Build the shared foundation everything else plugs into.

### Deliverables
- [ ] Godot 4 project setup + folder structure
- [ ] `GameEvents` autoload (signal bus — the contract all teams use)
- [ ] `TileMapLayer` stack (deep ocean, shallow water, coastline, land)
- [ ] Procedural world generation (noise → water/land/coastlines)
- [ ] Port markers (placeholder positions on coastal tiles)
- [ ] Ship scene (`CharacterBody2D`, FLOATING mode, momentum movement)
- [ ] Arrow key controls (throttle + rudder, speed-dependent turning)
- [ ] Wind stub (direction variable, no gameplay effect yet — Team 2 fills this in)
- [ ] Camera2D follow with smoothing + zoom
- [ ] Port docking detection (Area2D overlap → emits `player_docked`)
- [ ] Basic port UI placeholder (panel that opens on dock)

### Folder Structure
```
project.godot
CLAUDE.md
scenes/
  world.tscn              # main scene
  ship/
    ship.tscn
    ship.gd
  port/
    port.tscn
    port.gd
  ui/
    hud.tscn
systems/
  game_events.gd          # autoload signal bus
  world_generator.gd      # procedural map
  wind/                   # Team 2
  economy/                # Team 3
  quests/                 # Team 4
  exploration/            # Team 5
  ship/                   # Team 6
data/
  goods/                  # trade good definitions
  quests/                 # quest JSON files
  ports/                  # port definitions
assets/
  tiles/
  ships/
  ui/
```

### Signal Contract (GameEvents autoload)
```gdscript
# === Navigation ===
signal player_docked(port_id: String)
signal player_departed(port_id: String)
signal player_moved(position: Vector2, cell: Vector2i)

# === Exploration ===
signal tile_revealed(cell: Vector2i)
signal port_discovered(port_id: String)
signal region_entered(region_id: String)

# === Economy ===
signal trade_completed(port_id: String, good_id: String, quantity: int, is_buy: bool)
signal cargo_changed(cargo: Dictionary)
signal price_updated(port_id: String, good_id: String, new_price: float)

# === Quests ===
signal quest_available(quest_id: String, port_id: String)
signal quest_accepted(quest_id: String)
signal quest_objective_completed(quest_id: String, objective_id: String)
signal quest_completed(quest_id: String)
signal quest_failed(quest_id: String)

# === Factions ===
signal reputation_changed(faction_id: String, old_tier: int, new_tier: int)

# === Wind & Weather ===
signal wind_changed(direction: float, strength: float)
signal weather_changed(weather_type: String, intensity: float)
signal weather_event_started(event_type: String)
signal weather_event_ended(event_type: String)

# === Ship & Crew ===
signal ship_damaged(section: String, amount: float)
signal ship_repaired(section: String, amount: float)
signal crew_morale_changed(new_tier: int)
signal crew_count_changed(new_count: int, max_count: int)
signal provisions_low(days_remaining: int)
signal provisions_depleted()
```

---

## Phase 2 — Parallel Teams (5 agents in worktrees)

All launched simultaneously after Phase 1 is committed.
Each agent gets the Phase 1 shell + its specific prompt.

### Team 2 — Wind & Navigation
**Folder:** `systems/wind/`
**Files to create:**
- `systems/wind/wind_manager.gd` (autoload)
- `systems/wind/wind_zone.gd` (resource)
- `scenes/ui/wind_hud.tscn` + `.gd`
- `systems/wind/weather_event.gd`

**Responsibilities:**
- Wind direction + strength as global state, updated over time
- Wind zones on tilemap (trade winds, doldrums, westerlies) via custom data
- Points-of-sail speed modifier (ship reads wind, adjusts speed)
- Wind HUD (compass rose with animated arrow, Beaufort indicator)
- Weather events: storms (speed boost but damage risk), calms (speed near zero), fog (visibility reduction)
- Wake trail visual (Line2D sibling of ship)

**Reads:** Ship heading, ship position
**Emits:** `wind_changed`, `weather_changed`, `weather_event_started/ended`
**Subscribes to:** `player_moved`

---

### Team 3 — Economy & Trading
**Folder:** `systems/economy/`
**Files to create:**
- `systems/economy/economy_manager.gd` (autoload)
- `systems/economy/trade_good.gd` (resource class)
- `systems/economy/port_economy.gd` (per-port stock/pricing)
- `scenes/ui/market_screen.tscn` + `.gd`
- `scenes/ui/cargo_panel.tscn` + `.gd`
- `data/goods/*.tres` (12 starting goods)

**Responsibilities:**
- 12 trade goods with weight classes (Light/Medium/Heavy)
- Per-port stock levels + 5-tier pricing (red/orange/white/blue/deep blue)
- Market UI: buy/sell screen with price, stock bar, trend indicator
- Cargo hold: tonnage-based, capacity bar, weight class display
- Player gold tracking
- NPC trader tick (virtual — rebalances port stocks periodically)
- Port-size affects stock recovery speed

**Reads:** Port ID from docking event
**Emits:** `trade_completed`, `cargo_changed`, `price_updated`
**Subscribes to:** `player_docked`, `player_departed`

---

### Team 4 — Quests & Factions
**Folder:** `systems/quests/`
**Files to create:**
- `systems/quests/quest_manager.gd` (autoload)
- `systems/quests/quest_definition.gd` (resource)
- `systems/quests/faction_manager.gd` (autoload)
- `systems/quests/faction.gd` (resource)
- `scenes/ui/quest_journal.tscn` + `.gd`
- `data/quests/*.json` (5 starter quests)

**Responsibilities:**
- Load quest definitions from JSON
- Quest state tracking (available/active/completed/failed)
- 5 hand-authored delivery/exploration quests
- Quest journal UI (active quests, completed log)
- Faction system: 4 factions (Spain, England, Netherlands, Pirates)
- 8-tier reputation per faction
- Conflict transmission (helping one faction can hurt rival)
- NPC quest givers at ports (show available quests on dock)

**Reads:** Port ID, cargo state, player position
**Emits:** `quest_available/accepted/completed/failed`, `reputation_changed`
**Subscribes to:** `player_docked`, `trade_completed`, `port_discovered`, `tile_revealed`

---

### Team 5 — Exploration & Map
**Folder:** `systems/exploration/`
**Files to create:**
- `systems/exploration/exploration_manager.gd` (autoload)
- `systems/exploration/fog_of_war.gd`
- `systems/exploration/logbook.gd`
- `scenes/ui/logbook_panel.tscn` + `.gd`
- `scenes/ui/minimap.tscn` + `.gd`
- `scenes/ui/world_map.tscn` + `.gd`

**Responsibilities:**
- Fog of war: three-tier (unexplored/explored/visible), shader or tile-based
- Vision calculation: flood fill from ship position, range modifiable
- Persistent exploration state (bitfield, survives save/load)
- Port discovery states (unknown → rumored → visited)
- Minimap (corner HUD, shows explored terrain + ship position)
- World map (full-screen, parchment style, toggle with M key)
- Logbook: auto-generated captain's voice entries on discovery, trade, quest events
- Logbook UI: chronological scroll with filter

**Reads:** Ship position, tile data
**Emits:** `tile_revealed`, `port_discovered`, `region_entered`
**Subscribes to:** `player_moved`, `player_docked`, `trade_completed`, `quest_completed`, `weather_event_started`

---

### Team 6 — Ship & Crew
**Folder:** `systems/ship/`
**Files to create:**
- `systems/ship/ship_manager.gd` (autoload)
- `systems/ship/ship_stats.gd` (resource)
- `systems/ship/crew_manager.gd`
- `systems/ship/provisions.gd`
- `scenes/ui/ship_status.tscn` + `.gd`
- `scenes/ui/crew_panel.tscn` + `.gd`

**Responsibilities:**
- Ship stats: hull HP (sectional: bow/port/starboard/stern), sail condition (0-100%), speed modifier
- Ship types: sloop (starter), brigantine, frigate (data-driven, switchable)
- Damage model: storms/combat reduce hull/sails, affects speed
- Repair at ports (costs gold, takes time)
- Crew: headcount + max capacity, morale (4-tier band)
- Named officers (2 starter slots): navigator, quartermaster
- Provisions: consumed daily from cargo hold, tracked as days remaining
- Ship status HUD: hull bar, sail condition, crew count, provisions indicator
- Crew panel UI: roster, morale state, officer details

**Reads:** Wind data, weather events, cargo state
**Emits:** `ship_damaged/repaired`, `crew_morale_changed`, `crew_count_changed`, `provisions_low/depleted`
**Subscribes to:** `weather_event_started`, `cargo_changed`, `player_docked`, `trade_completed`

---

## Phase 3 — Integration (built directly after all agents complete)

- [ ] Merge all 5 worktree branches into main dev branch
- [ ] Resolve any merge conflicts (minimal — each team owns separate folders)
- [ ] Wire cross-system interactions:
  - Wind speed modifier → ship movement
  - Weather damage → ship hull
  - Provisions consumption → cargo hold depletion
  - Quest completion → reputation changes → port price modifiers
  - Fog reveal → logbook auto-entries
- [ ] Add main scene composition (all UI panels in correct CanvasLayer)
- [ ] Playtest the full loop: sail → discover port → dock → trade → accept quest → sail to destination → deliver → earn reputation
- [ ] Fix integration bugs

---

## Art Strategy (Current: Placeholders)

All teams use colored primitives and shapes:
- Ship: colored polygon (triangle pointing up = bow)
- Ocean: blue ColorRect or simple tile
- Land: green/brown tiles
- Ports: circle marker with label
- UI: Godot default theme panels

Real art is swapped in later without code changes (sprite textures, tile atlases).

---

## Test Plans

### Phase 1 Tests — Shell

**T1.1 — Project Loads**
- [ ] Open project in Godot 4 without errors
- [ ] Main scene runs without crash
- [ ] No script errors in Output panel

**T1.2 — World Generation**
- [ ] Map generates ocean and land tiles from noise
- [ ] Coastline transitions are visible (not hard pixel edges)
- [ ] At least 3-5 distinct landmasses appear on a default seed
- [ ] Changing the seed produces a different map
- [ ] Port markers appear on coastal tiles (not in open ocean, not inland)

**T1.3 — Ship Movement**
- [ ] Ship appears on water at game start
- [ ] Up arrow accelerates, ship moves forward
- [ ] Down arrow decelerates / reverses slowly
- [ ] Left/Right arrows turn the ship (arcing, not pivoting)
- [ ] Ship has momentum — releasing up arrow doesn't stop instantly
- [ ] Turning is sluggish at low speed, responsive at high speed
- [ ] Ship cannot move through land (collision works)
- [ ] Ship slides along coastline (not stuck on collision)

**T1.4 — Camera**
- [ ] Camera follows the ship smoothly
- [ ] Scroll wheel zooms in/out
- [ ] Camera doesn't show beyond map edges

**T1.5 — Port Docking**
- [ ] Sailing near a port triggers detection (visual indicator)
- [ ] `player_docked` signal fires (verify in console/debugger)
- [ ] A placeholder UI panel opens on dock
- [ ] Sailing away from port emits `player_departed`

**T1.6 — Signal Bus**
- [ ] `GameEvents` autoload is accessible from any script
- [ ] Signals can be emitted and received across scenes (test with print statements)

---

### Phase 2 Tests — Per Team

#### Team 2 — Wind & Navigation

**T2.1 — Wind System**
- [ ] Wind direction and strength exist as global state
- [ ] Wind direction changes gradually over time
- [ ] Wind HUD shows current direction (arrow rotates correctly)
- [ ] Wind HUD shows strength indicator

**T2.2 — Points of Sail**
- [ ] Ship moves fastest on broad reach (~100-150° from wind)
- [ ] Ship moves slowest close-hauled (~30-50° from wind)
- [ ] Ship stalls in irons (heading directly into wind)
- [ ] Running downwind is slower than broad reach
- [ ] Speed difference is noticeable (not just 5% — at least 2x between best and worst)

**T2.3 — Weather Events**
- [ ] Storm event triggers (can be forced for testing)
- [ ] Storm has visual indication (particles, color change, or screen effect)
- [ ] Storm emits `weather_event_started` / `weather_event_ended`
- [ ] Calm event reduces ship speed to near-zero
- [ ] Fog event reduces visibility (if fog of war exists, else visual overlay)

**T2.4 — Wake Trail**
- [ ] Ship leaves a visible wake behind it
- [ ] Wake fades over time/distance
- [ ] Wake doesn't rotate with ship (stays in world space)

---

#### Team 3 — Economy & Trading

**T3.1 — Trade Goods**
- [ ] 12 goods defined with name, base price, weight class
- [ ] Goods load correctly at startup

**T3.2 — Port Economy**
- [ ] Each port has stock levels for available goods
- [ ] Prices follow 5-tier system (scarce = expensive, surplus = cheap)
- [ ] Buying goods reduces port stock → price rises
- [ ] Selling goods increases port stock → price falls
- [ ] Different ports have different goods / different prices

**T3.3 — Market UI**
- [ ] Market screen opens when docked at port
- [ ] Shows available goods with price, stock level, trend indicator
- [ ] Player can buy goods (gold deducted, cargo added)
- [ ] Player can sell goods (gold added, cargo removed)
- [ ] Cannot buy more than cargo hold capacity allows
- [ ] Cannot buy more than player can afford
- [ ] `trade_completed` signal fires on each transaction

**T3.4 — Cargo Hold**
- [ ] Cargo capacity displayed (e.g., "87/120 tons")
- [ ] Weight classes affect capacity correctly (heavy goods fill faster)
- [ ] Cargo persists between port visits

**T3.5 — NPC Economy Tick**
- [ ] Port stocks change over time even without player interaction
- [ ] Prices at a depleted port gradually recover

---

#### Team 4 — Quests & Factions

**T4.1 — Quest Loading**
- [ ] Quest JSON files parse without errors
- [ ] QuestManager loads all quest definitions on startup
- [ ] Quest availability checks work (prerequisites, faction requirements)

**T4.2 — Quest Flow**
- [ ] Docking at a port with available quests shows quest offers
- [ ] Accepting a quest adds it to active quests
- [ ] Quest objective tracking works (e.g., deliver good X to port Y)
- [ ] Completing objective emits `quest_objective_completed`
- [ ] Completing all objectives emits `quest_completed`
- [ ] Rewards granted on completion (gold, reputation)
- [ ] At least one quest is completable end-to-end

**T4.3 — Quest Journal**
- [ ] Journal UI shows active quests with descriptions
- [ ] Completed quests move to completed section
- [ ] Quest descriptions are readable and make sense

**T4.4 — Faction Reputation**
- [ ] 4 factions exist with starting reputation (Neutral)
- [ ] Completing a quest changes reputation with relevant faction
- [ ] Conflict transmission: helping one faction reduces standing with rivals
- [ ] `reputation_changed` signal fires with correct values
- [ ] Reputation tier names display correctly in UI

---

#### Team 5 — Exploration & Map

**T5.1 — Fog of War**
- [ ] Game starts with map covered in fog (unexplored state)
- [ ] Area around ship is revealed (visible state)
- [ ] Moving the ship reveals new tiles
- [ ] Previously visited tiles remain visible but dimmed (explored state)
- [ ] Fog state persists (sailing away and back shows explored, not unexplored)

**T5.2 — Port Discovery**
- [ ] Ports are hidden until player sails near them
- [ ] Discovering a port emits `port_discovered`
- [ ] Discovered ports show on minimap
- [ ] Undiscovered ports are invisible on minimap

**T5.3 — Minimap**
- [ ] Minimap visible in corner of screen
- [ ] Shows explored terrain vs fog
- [ ] Ship position visible on minimap
- [ ] Discovered ports marked on minimap

**T5.4 — World Map**
- [ ] Toggles open/closed with a key (M)
- [ ] Shows full explored map at reduced scale
- [ ] Unexplored areas are blank/dark
- [ ] Player can close map and return to game

**T5.5 — Logbook**
- [ ] Entry auto-generated when discovering a new port
- [ ] Entry auto-generated when completing a trade
- [ ] Entry auto-generated when a quest event occurs
- [ ] Logbook UI shows entries in chronological order
- [ ] Entries are in captain's voice (first person, past tense)

---

#### Team 6 — Ship & Crew

**T6.1 — Ship Stats**
- [ ] Ship has hull HP, sail condition, speed modifier
- [ ] Hull HP displayed in UI
- [ ] Sail condition displayed (percentage or bar)
- [ ] Damaged sails reduce ship speed proportionally

**T6.2 — Damage & Repair**
- [ ] Ship can take damage (triggered by weather event or debug command)
- [ ] `ship_damaged` signal fires with section and amount
- [ ] Docking at port allows repair (costs gold)
- [ ] `ship_repaired` signal fires
- [ ] Repairing restores hull HP / sail condition

**T6.3 — Crew**
- [ ] Crew headcount displayed (e.g., "24/30")
- [ ] Morale displayed as tier (High Spirits / Content / Disgruntled / Mutinous)
- [ ] Morale decreases over time at sea without port visits
- [ ] Morale recovers when docked at port
- [ ] `crew_morale_changed` fires when tier changes

**T6.4 — Provisions**
- [ ] Provisions tracked as days remaining
- [ ] Provisions decrease each game-day
- [ ] `provisions_low` fires when below threshold (e.g., 5 days)
- [ ] `provisions_depleted` fires at zero
- [ ] Provisions can be restocked at port (costs gold, uses cargo space)

**T6.5 — Ship Types**
- [ ] At least 2 ship types defined (sloop, brigantine)
- [ ] Different stats (speed, cargo, hull) per type
- [ ] Stats affect gameplay visibly (sloop is faster, brig carries more)

---

### Phase 3 Tests — Integration

**T3.1 — Full Loop**
- [ ] Start game → ship on ocean → fog everywhere
- [ ] Sail with wind affecting speed → discover first port through fog
- [ ] Dock → market opens → buy goods
- [ ] Accept a delivery quest → sail to destination port
- [ ] Dock at destination → sell goods (profit!) → complete quest
- [ ] Reputation changes → logbook records the voyage

**T3.2 — Cross-System Wiring**
- [ ] Wind speed modifier actually changes ship movement speed
- [ ] Storm event damages ship hull and/or sails
- [ ] Provisions consumption reduces cargo hold (provisions are cargo)
- [ ] Quest completion triggers reputation change
- [ ] Fog reveal triggers logbook auto-entry
- [ ] Trading at port updates economy prices for next visit

**T3.3 — UI Composition**
- [ ] All HUD elements visible and non-overlapping (wind rose, ship status, minimap)
- [ ] Market screen opens/closes cleanly over gameplay
- [ ] Quest journal opens/closes cleanly
- [ ] Logbook opens/closes cleanly
- [ ] World map overlays correctly
- [ ] No UI element blocks ship controls

**T3.4 — Edge Cases**
- [ ] Ship at map edge doesn't crash or escape bounds
- [ ] Selling all cargo then buying works correctly
- [ ] Accepting quest with full cargo hold is handled
- [ ] Zero provisions doesn't crash (triggers event, not exception)
- [ ] Docking/undocking rapidly doesn't break signals
- [ ] All ports are reachable by water (no landlocked ports)

**T3.5 — Performance**
- [ ] Game runs at 60fps on the generated map
- [ ] No visible lag when sailing across the map
- [ ] Fog of war updates don't cause frame drops
- [ ] UI panels open without delay

---

## Success Criteria for Prototype

The prototype is done when a player can:
1. Sail a ship on procedurally generated ocean with wind affecting speed
2. Discover new ports through fog of war
3. Dock at a port and trade goods (buy low, sell high)
4. Accept and complete a delivery quest
5. See their reputation with a faction change
6. Watch crew morale and provisions tick down on long voyages
7. Survive (or not) a storm event
8. Read their logbook and see the story of their voyage

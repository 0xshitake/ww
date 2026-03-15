# 45 -- Scene Composition (world.tscn)

## 1. Purpose and Design Intent

`world.tscn` is the main scene and sole entry point for Windward World. It defines the complete node hierarchy that the engine loads at startup. The scene follows two structural rules:

1. **Gameplay nodes are Node2D children of the World root.** They share the same coordinate space and are affected by the ship's Camera2D.
2. **UI elements are CanvasLayer children of the World root.** Each CanvasLayer renders independently of the 2D camera, staying fixed on screen. CanvasLayers are ordered by their `layer` property to control which UI draws on top of which.

The World root node has the `world_generator.gd` script attached, which procedurally generates the terrain, places ports, positions the ship, and configures the camera during `_ready()`.

## 2. Source Files

| File | Role |
|---|---|
| `scenes/world.tscn` | Main scene definition (13 load steps, 12 external resources) |
| `systems/world_generator.gd` | Script on the World root node; procedural generation |
| `scenes/ship/ship.tscn` | Ship packed scene (CharacterBody2D with Camera2D, collision, sprite) |
| `scenes/port/port.tscn` | Port packed scene (instantiated dynamically by WorldGenerator) |
| `scenes/ui/hud.tscn` | HUD overlay |
| `scenes/ui/wind_hud.tscn` | Wind and weather HUD |
| `scenes/ui/market_screen.tscn` | Trading interface |
| `scenes/ui/cargo_panel.tscn` | Cargo inventory |
| `scenes/ui/quest_journal.tscn` | Quest tracking interface |
| `scenes/ui/minimap.tscn` | Corner minimap |
| `scenes/ui/world_map.tscn` | Full-screen world map |
| `scenes/ui/logbook_panel.tscn` | Logbook / journal |
| `scenes/ui/ship_status.tscn` | Ship hull and condition display |
| `scenes/ui/crew_panel.tscn` | Crew management interface |

## 3. State Variables

The World root node (`world_generator.gd`) holds the following state:

| Variable | Type | Default | Description |
|---|---|---|---|
| `world_seed` | `int` (exported) | `0` | World generation seed. 0 = random seed at runtime. |
| `map_size` | `int` (exported) | `256` | Map dimensions in tiles (square: 256x256). |
| `tile_size` | `int` (exported) | `64` | Pixel size of each tile. |
| `_tileset` | `TileSet` | *(created)* | Programmatically generated tileset with 4 tile types. |
| `_source_id` | `int` | `0` | Atlas source ID within the tileset. |
| `_port_cells` | `Array[Vector2i]` | `[]` | Tile coordinates where ports were placed. |
| `terrain_layer` | `TileMapLayer` | `@onready $Terrain` | Reference to the Terrain child node. |
| `ports_node` | `Node2D` | `@onready $Ports` | Reference to the Ports container node. |
| `ship` | `CharacterBody2D` | `@onready $Ship` | Reference to the Ship instance. |

## 4. Constants and Magic Numbers

| Constant | Value | Location | Meaning |
|---|---|---|---|
| `DEEP_OCEAN` | `Vector2i(0, 0)` | world_generator.gd | Atlas coords for deep ocean tile |
| `SHALLOW_WATER` | `Vector2i(1, 0)` | world_generator.gd | Atlas coords for shallow water tile |
| `COASTLINE` | `Vector2i(2, 0)` | world_generator.gd | Atlas coords for coastline tile |
| `LAND` | `Vector2i(3, 0)` | world_generator.gd | Atlas coords for land tile |
| `PORT_NAMES` | 8 strings | world_generator.gd | Fixed list of port names |
| `MIN_PORT_DISTANCE` | `30.0` | world_generator.gd | Minimum distance in tiles between ports |
| `PORT_DOCK_RADIUS` | `80.0` | world_generator.gd | Dock interaction radius in pixels |

## 5. Formulas and Algorithms

### 5.1 Full Node Tree

The complete node tree as defined in `world.tscn`, including nodes added at runtime by autoloads:

```
World (Node2D)                          [script: world_generator.gd]
|
+-- Terrain (TileMapLayer)              [procedurally filled; 256x256 grid]
|
+-- FogOfWar (TileMapLayer)             [injected at runtime by ExplorationManager]
|
+-- Ports (Node2D)                      [z_index = 2]
|   +-- <port instances>                [added at runtime by WorldGenerator._place_ports()]
|       +-- Visual (Sprite2D/Node2D)
|       +-- Label (Label)
|       +-- DockZone (Area2D)
|
+-- Ship (CharacterBody2D)              [instance of ship.tscn]
|   +-- Camera2D
|   +-- CollisionShape2D
|   +-- Sprite2D (or equivalent visual)
|
+-- HUD (CanvasLayer)                   [layer = 1 (default)]
|       [script: hud.gd]
|
+-- WindHUD (CanvasLayer)               [layer = 100]
|       [script: wind_hud.gd]
|
+-- MarketScreen (CanvasLayer)          [layer = 1 (default)]
|       [script: market_screen.gd]
|
+-- CargoPanel (CanvasLayer)            [layer = 1 (default)]
|       [script: cargo_panel.gd]
|
+-- QuestJournal (CanvasLayer)          [layer = 1 (default)]
|       [script: quest_journal.gd]
|
+-- MinimapLayer (CanvasLayer)          [layer = 10]
|   +-- Minimap (Control)              [anchored bottom-right, 204x204px]
|       [script: minimap.gd]
|
+-- WorldMapLayer (CanvasLayer)         [layer = 20]
|   +-- WorldMap (Control)             [full-screen, anchors_preset = FULL_RECT]
|       [script: world_map.gd]
|
+-- LogbookLayer (CanvasLayer)          [layer = 21]
|   +-- LogbookPanel (Control)         [full-screen, anchors_preset = FULL_RECT]
|       [script: logbook_panel.gd]
|
+-- ShipStatus (CanvasLayer)            [layer = 1 (default)]
|       [script: ship_status.gd]
|
+-- CrewPanel (CanvasLayer)             [layer = 1 (default)]
        [script: crew_panel.gd]
```

**Runtime-injected nodes (not in world.tscn):**
- `FogOfWar` TileMapLayer is created by ExplorationManager's deferred `_setup_world()` and inserted into the World node after Terrain.
- Port instances (scenes from `scenes/port/port.tscn`) are instantiated by WorldGenerator's `_place_ports()` and added as children of the Ports node.
- WindManager creates its own `CanvasLayer` (layer 90) as a child of itself (the autoload node under `/root/`), not as a child of World. This overlay is for weather visual effects (storm/fog tinting).

### 5.2 Node Categories

The tree divides into three categories:

**Gameplay nodes** (affected by Camera2D, participate in the 2D physics world):
- `Terrain` -- The tile-based map. TileMapLayer with procedurally generated tiles.
- `FogOfWar` -- Semi-transparent overlay hiding unexplored tiles. Injected after Terrain.
- `Ports` -- Container for all port instances. `z_index = 2` ensures ports render above terrain and fog.
- `Ship` -- The player's vessel. CharacterBody2D with physics collision, camera, and sprite.

**CanvasLayer UI nodes** (fixed on screen, not affected by Camera2D):
- All nodes from HUD through CrewPanel.

**Autoload-owned nodes** (not in the World tree; live under `/root/`):
- WindManager's weather overlay CanvasLayer (layer 90).

## 6. Signal Contract

The World root node (`world_generator.gd`) does not emit or subscribe to any GameEvents signals. It is a pure initialization script that runs once in `_ready()` and then becomes inert.

Signals relevant to scene composition:

| Signal | How It Relates to Scene Tree |
|---|---|
| `player_moved` | Emitted by `Ship` node (child of World). Passes `global_position` and tile `cell`. |
| `player_docked` | Emitted by port instances (children of `Ports`). |
| `player_departed` | Emitted by port instances (children of `Ports`). |
| `tile_revealed` | Emitted by `FogOfWar` node (runtime child of World). |
| `port_discovered` | Emitted by ExplorationManager after checking port proximity to ship (uses `Ports` children). |

## 7. State Machines and Transitions

### 7.1 CanvasLayer Hierarchy and Z-Ordering

CanvasLayers render in order of their `layer` property. Higher values render on top of lower values. When two CanvasLayers share the same `layer` value, they render in scene-tree order (later siblings render on top).

The current layer assignments:

| Layer Value | Node(s) | Visibility Pattern | Purpose |
|---|---|---|---|
| 1 (default) | HUD, MarketScreen, CargoPanel, QuestJournal, ShipStatus, CrewPanel | HUD always visible; others toggle on interaction | Base UI layer |
| 10 | MinimapLayer | Always visible (corner overlay) | Minimap sits above base HUD |
| 20 | WorldMapLayer | Toggle (M key or button) | Full-screen map covers everything below |
| 21 | LogbookLayer | Toggle (L key or button) | Logbook renders above world map if both open |
| 90 | *(WindManager weather overlay)* | Visible during storm/fog events | Weather tinting above game, below all UI |
| 100 | WindHUD | Always visible | Wind indicator renders above everything |

**Rendering stack from bottom to top:**

```
Bottom (drawn first)
  |
  |  [2D World]  Terrain -> FogOfWar -> Ports (z=2) -> Ship
  |
  |  [Layer 1]   HUD, MarketScreen, CargoPanel, QuestJournal, ShipStatus, CrewPanel
  |              (scene-tree order within same layer:
  |               HUD < MarketScreen < CargoPanel < QuestJournal < ShipStatus < CrewPanel)
  |
  |  [Layer 10]  MinimapLayer -> Minimap
  |
  |  [Layer 20]  WorldMapLayer -> WorldMap
  |
  |  [Layer 21]  LogbookLayer -> LogbookPanel
  |
  |  [Layer 90]  Weather overlay (storm/fog tinting; owned by WindManager autoload)
  |
  |  [Layer 100] WindHUD (wind direction/speed indicator)
  |
Top (drawn last)
```

### 7.2 Visibility States

UI panels fall into three visibility categories:

**Always visible:**
- HUD -- Displays coordinates, gold, basic info. Always on screen.
- WindHUD (layer 100) -- Wind direction and speed. Always on screen.
- Minimap (layer 10) -- Corner minimap. Always on screen.

**Contextually visible (shown/hidden by game events):**
- MarketScreen -- Shown when docked at a port, hidden when departed.
- CargoPanel -- Shown when docked, hidden when departed.
- CrewPanel -- Shown when docked, hidden when departed.
- ShipStatus -- Shown when docked or when damage occurs; may auto-hide.

**Toggle visible (shown/hidden by player input):**
- WorldMap (layer 20) -- Toggled by player. Full-screen overlay.
- LogbookPanel (layer 21) -- Toggled by player. Full-screen overlay.
- QuestJournal -- Toggled by player or shown on quest event.

### 7.3 Z-Index Within the 2D World

For nodes that are not CanvasLayers (i.e., gameplay nodes rendered in the 2D world), Godot uses `z_index` for draw ordering:

| Node | z_index | Effect |
|---|---|---|
| Terrain | 0 (default) | Drawn first (bottom layer) |
| FogOfWar | 0 (default) | Drawn above terrain by scene-tree order (inserted after Terrain) |
| Ports | 2 | Drawn above fog of war and terrain |
| Ship | 0 (default) | Drawn by scene-tree order (after Ports in the tree, so above them by default) |

Note: The Ship renders after Ports in scene-tree order despite having the default z_index of 0, because scene-tree order is the tiebreaker. Ports have `z_index = 2` to explicitly ensure they render above the FogOfWar layer regardless of tree position.

## 8. Edge Cases and Boundary Behavior

**Empty Ports container.** If WorldGenerator finds no valid coastline-adjacent-to-water tiles (pathological seed), the Ports node has zero children. UI panels that rely on port data (MarketScreen, CargoPanel) will never activate because `player_docked` is never emitted. The game is playable but featureless.

**Ship starting position fallback.** If no port cells exist, the ship is positioned at the nearest water tile to map center `(0, 0)`. If no water exists at all (map is entirely land -- nearly impossible with the noise parameters), the ship is placed at `Vector2.ZERO`, which may be inside a land tile. The ship's collision will prevent movement, effectively softlocking the game. This edge case is not handled.

**FogOfWar insertion order.** ExplorationManager inserts FogOfWar after Terrain in the tree using `move_child(fog_of_war, terrain.get_index() + 1)`. If Terrain's index changes (e.g., another system inserts a node before it), FogOfWar could end up in the wrong position. This is fragile but unlikely given the current architecture.

**Multiple CanvasLayers at layer 1.** Six CanvasLayer UI nodes share `layer = 1`: HUD, MarketScreen, CargoPanel, QuestJournal, ShipStatus, CrewPanel. When multiple panels are visible simultaneously, their draw order follows scene-tree order. CrewPanel (last in tree) renders on top of ShipStatus, which renders on top of QuestJournal, and so on. This is correct for the current UI design where panels do not overlap, but could cause visual issues if panel layouts are changed to overlap.

**WorldMap and Logbook overlap.** WorldMap (layer 20) and LogbookPanel (layer 21) are both full-screen overlays. If both are open simultaneously, LogbookPanel renders on top of WorldMap. The current UI logic may not prevent both from being open at once, which would be confusing but not broken.

**Camera limits.** WorldGenerator sets the Camera2D's limits to `+/- (map_size/2 * tile_size)` = +/- 8192 pixels for the default 256-tile, 64px-per-tile map. The camera cannot scroll beyond the generated terrain.

**Weather overlay CanvasLayer is outside the World tree.** WindManager's weather overlay (layer 90) lives under the WindManager autoload node at `/root/WindManager/`, not under the World node. This means it is not affected by scene changes -- if the main scene were swapped (e.g., to a menu scene), the weather overlay would persist. This is acceptable for the current single-scene architecture but would need cleanup for a multi-scene design.

## 9. Data Format

### 9.1 world.tscn Structure

The scene file uses Godot's `.tscn` text format with 13 load steps and 12 external resources:

| Resource ID | Type | Path | Used By |
|---|---|---|---|
| `1_wgen` | Script | `res://systems/world_generator.gd` | World root node |
| `2_ship` | PackedScene | `res://scenes/ship/ship.tscn` | Ship instance |
| `3_hud` | PackedScene | `res://scenes/ui/hud.tscn` | HUD instance |
| `4_whud` | PackedScene | `res://scenes/ui/wind_hud.tscn` | WindHUD instance |
| `5_market` | PackedScene | `res://scenes/ui/market_screen.tscn` | MarketScreen instance |
| `6_cargo` | PackedScene | `res://scenes/ui/cargo_panel.tscn` | CargoPanel instance |
| `7_quest` | PackedScene | `res://scenes/ui/quest_journal.tscn` | QuestJournal instance |
| `8_minimap` | PackedScene | `res://scenes/ui/minimap.tscn` | Minimap instance |
| `9_worldmap` | PackedScene | `res://scenes/ui/world_map.tscn` | WorldMap instance |
| `10_logbook` | PackedScene | `res://scenes/ui/logbook_panel.tscn` | LogbookPanel instance |
| `11_shipstatus` | PackedScene | `res://scenes/ui/ship_status.tscn` | ShipStatus instance |
| `12_crewpanel` | PackedScene | `res://scenes/ui/crew_panel.tscn` | CrewPanel instance |

### 9.2 Tile Atlas

The terrain tileset is generated programmatically (not loaded from a file). It creates a single `Image` (256x64 pixels for the default tile_size=64) with four solid-color tiles side by side:

| Atlas Coords | Tile Name | Color (RGB) | Navigable | Water Depth | Has Collision |
|---|---|---|---|---|---|
| `(0, 0)` | Deep Ocean | `(0.06, 0.10, 0.28)` | true | 2 | No |
| `(1, 0)` | Shallow Water | `(0.12, 0.25, 0.50)` | true | 1 | No |
| `(2, 0)` | Coastline | `(0.76, 0.70, 0.50)` | false | 0 | Yes |
| `(3, 0)` | Land | `(0.20, 0.42, 0.15)` | false | 0 | Yes |

Collision polygons are full-tile squares (`-half` to `+half` on both axes). The physics layer uses collision layer 2 and mask 0.

### 9.3 Port Scene Instances

Port scenes are not defined in `world.tscn` -- they are instantiated at runtime by `WorldGenerator._place_ports()`. Each instance receives:
- `port_id` -- snake_case identifier derived from the port name (e.g., `"port_royal"`)
- `port_name` -- display name (e.g., `"Port Royal"`)
- `position` -- pixel position from `terrain_layer.map_to_local(cell)`

### 9.4 UI Scene Root Types

| Scene File | Root Node Type | Notes |
|---|---|---|
| `hud.tscn` | `CanvasLayer` | Default layer (1) |
| `wind_hud.tscn` | `CanvasLayer` | Layer 100 |
| `market_screen.tscn` | `CanvasLayer` | Default layer (1) |
| `cargo_panel.tscn` | `CanvasLayer` | Default layer (1) |
| `quest_journal.tscn` | `CanvasLayer` | Default layer (1) |
| `minimap.tscn` | `Control` | Instanced inside MinimapLayer (layer 10) |
| `world_map.tscn` | `Control` | Instanced inside WorldMapLayer (layer 20) |
| `logbook_panel.tscn` | `Control` | Instanced inside LogbookLayer (layer 21) |
| `ship_status.tscn` | `CanvasLayer` | Default layer (1) |
| `crew_panel.tscn` | `CanvasLayer` | Default layer (1) |

Note the two patterns: some UI scenes have `CanvasLayer` as their root (they bring their own layer), while minimap, world_map, and logbook_panel have `Control` as their root and are wrapped in a `CanvasLayer` defined in `world.tscn`. The wrapper pattern is used when a specific `layer` value must be set at the scene-composition level.

## 10. Configuration and Tuning Guide

### 10.1 Adjusting the CanvasLayer Stack

To change which UI renders on top of which:
1. For UI scenes with `CanvasLayer` roots (HUD, WindHUD, MarketScreen, CargoPanel, QuestJournal, ShipStatus, CrewPanel): edit the `layer` property in the respective `.tscn` file.
2. For wrapped UI scenes (Minimap, WorldMap, LogbookPanel): edit the `layer` property on the wrapper `CanvasLayer` node in `world.tscn`.
3. Ensure no two semantically distinct UI groups share a layer value unless their overlap behavior is intentional.

**Current allocation strategy:**
- Layer 1: Base HUD and docked-state panels.
- Layer 10-29: Persistent overlays (minimap, world map, logbook).
- Layer 90: Weather effects (reserved by WindManager).
- Layer 100: Always-on-top indicators (wind HUD).

### 10.2 Adjusting World Generation

| Parameter | Location | Effect |
|---|---|---|
| `world_seed` | World node export | Set to a specific value for reproducible maps. 0 = random. |
| `map_size` | World node export | Tiles per axis. 256 = 256x256 grid. Larger values increase generation time quadratically. |
| `tile_size` | World node export | Pixel size of tiles. Affects all coordinate math. |
| Noise `frequency` | `_generate_terrain()` | Lower = larger landmasses, higher = more fragmented. Current: 0.008. |
| Noise `fractal_octaves` | `_generate_terrain()` | More octaves = more detail. Current: 5. |
| Edge gradient `0.35` | `_generate_terrain()` | Higher values push more edge tiles to ocean, making the map more island-like. |
| Elevation thresholds | `_generate_terrain()` | `< 0.35` = deep ocean, `< 0.48` = shallow, `< 0.53` = coast, else = land. |
| `MIN_PORT_DISTANCE` | world_generator.gd | Minimum tile distance between ports. Lower = ports can cluster. |

### 10.3 Adding a New UI Panel

1. Create the scene in `scenes/ui/` with either a `CanvasLayer` root (if it manages its own layer) or a `Control` root (if it needs a wrapper).
2. Add an `[ext_resource]` entry in `world.tscn`.
3. Add the node as a child of World in `world.tscn`.
4. If using a wrapper, create a `CanvasLayer` node first with the desired `layer` value, then instance the scene as its child.
5. Connect to GameEvents signals in the script's `_ready()` to react to game state changes.
6. Update this document's node tree and layer table.

## 11. Dependencies

### Scene Dependencies

```
world.tscn
    |
    +-- world_generator.gd (script on root)
    |       depends on: Terrain, Ports, Ship child nodes
    |       depends on: scenes/port/port.tscn (loaded at runtime)
    |
    +-- scenes/ship/ship.tscn
    |       depends on: GameEvents (signal emission)
    |       depends on: WindManager (wind_changed subscription)
    |
    +-- scenes/ui/hud.tscn
    |       depends on: GameEvents (wind_changed, player_moved)
    |
    +-- scenes/ui/wind_hud.tscn
    |       depends on: GameEvents (wind_changed, weather events)
    |       depends on: WindManager (direct API calls for display names)
    |
    +-- scenes/ui/market_screen.tscn
    |       depends on: GameEvents (docked, departed, price_updated, cargo_changed)
    |       depends on: EconomyManager (buy_good, sell_good, can_buy, can_sell)
    |
    +-- scenes/ui/cargo_panel.tscn
    |       depends on: GameEvents (docked, departed, cargo_changed, trade_completed)
    |       depends on: EconomyManager (cargo, goods_catalog)
    |
    +-- scenes/ui/quest_journal.tscn
    |       depends on: GameEvents (quest signals, reputation_changed, player_departed)
    |       depends on: QuestManager (accept_quest, get_*, definitions)
    |       depends on: FactionManager (get_tier_name_for, get_all_faction_ids)
    |
    +-- scenes/ui/minimap.tscn
    |       depends on: ExplorationManager (fog_of_war reference)
    |
    +-- scenes/ui/world_map.tscn
    |       depends on: ExplorationManager (discovered_ports)
    |
    +-- scenes/ui/logbook_panel.tscn
    |       depends on: ExplorationManager (logbook)
    |
    +-- scenes/ui/ship_status.tscn
    |       depends on: GameEvents (ship_damaged, ship_repaired, morale, provisions)
    |       depends on: ShipManager (hull_sections, sail_condition, repair methods)
    |
    +-- scenes/ui/crew_panel.tscn
            depends on: GameEvents (player_docked, player_departed)
            depends on: ShipManager (crew, provisions, restock, hire/fire)
```

### Autoload Dependencies at Runtime

The scene tree relies on all 7 autoloads being initialized before `_process()` begins:
- Ship node reads wind state from WindManager (via `wind_changed` signal).
- UI panels read state from EconomyManager, QuestManager, FactionManager, ExplorationManager, ShipManager.
- WorldGenerator's deferred init (port economies, fog of war) is triggered by EconomyManager and ExplorationManager autoloads.

## 12. Known Limitations and Future Work

- **Single scene architecture.** The entire game runs in `world.tscn`. There is no main menu, pause menu, or game-over scene. Scene transitions will require extracting autoload state preservation logic.
- **No loading screen.** World generation (terrain noise over 256x256 = 65,536 tiles) runs synchronously in `_ready()`. On slow hardware, this may cause a visible freeze at startup. Moving generation to a thread with a loading indicator would improve the experience.
- **Hardcoded port names.** The 8 port names are constants in `world_generator.gd`. Adding new ports requires modifying the source array. This should move to a data file.
- **Layer value gaps.** The layer allocation jumps from 1 to 10 to 20 to 21 to 90 to 100. While gaps allow room for future panels, there is no formal allocation scheme. A constants file or enum for layer values would prevent collisions.
- **Mixed CanvasLayer patterns.** Some UI scenes own their CanvasLayer (root node is CanvasLayer), while others are wrapped in a CanvasLayer defined in world.tscn. Standardizing on one pattern would simplify maintenance. The wrapper pattern is more flexible (layer value controlled at composition level) and should be preferred.
- **No input focus management.** When multiple CanvasLayer panels at layer 1 are visible simultaneously, there is no system to manage which panel receives input. Godot's `mouse_filter` on individual Controls provides partial isolation, but keyboard input (e.g., Escape to close panels) is not centrally managed.
- **UI nodes reference autoloads directly.** UI scripts call autoload methods directly (e.g., `EconomyManager.buy_good()`). This violates the "UI reads state, never owns it" principle for write operations. A command pattern or action signals would provide better separation.
- **Port visual hiding is fragile.** ExplorationManager hides port visuals by finding children named "Visual" and "Label" on each port node. If port scenes change their child node names, discovery visuals will break silently.
- **No scene-tree validation.** There is no runtime check that all expected child nodes exist. If a UI scene file is missing or renamed, the engine will error on load. A graceful fallback (skip missing UI panels) would improve robustness during development.
- **Weather overlay is outside World tree.** WindManager creates its weather CanvasLayer as a child of the autoload node (`/root/WindManager/`), not the World scene. This is architecturally inconsistent with other overlays and would persist across scene changes. It should be moved into the World tree or managed explicitly on scene transitions.

# Save System Architecture (Godot 4)

## What's Saved (Dynamic State Only)

| Category | Save Contents |
|----------|--------------|
| Ship | Current hull, condition, upgrades, name |
| Cargo | Hold contents, quantities |
| Map | Explored tiles (bitfield), visited ports |
| Quests | Active/completed/failed states, objective progress |
| Economy | Price deltas from baseline (only modified ports) |
| Factions | Player reputation per faction |
| Crew | Roster, individual states, morale |
| Logbook | All entries with timestamps |
| World time | In-game date, elapsed days |

## Format: Custom Resources (.res)
```gdscript
class_name SaveGame extends Resource

@export var version: int = 1
@export var ship: ShipSaveData
@export var cargo: CargoSaveData
@export var map: MapSaveData
@export var quests: QuestSaveData
@export var economy: EconomySaveData
@export var factions: FactionSaveData
@export var crew: CrewSaveData
@export var logbook: LogbookSaveData
```

## Map State: PackedByteArray Bitfield
2000x2000 grid → 500KB bitfield. Compress with ZSTD → ~50-100KB.
```gdscript
var bit_index = y * map_width + x
explored_bits[bit_index / 8] |= (1 << (bit_index % 8))
```

## Economy: Delta-Only Storage
Only save ports with non-baseline prices:
```gdscript
@export var price_deltas: Dictionary = {}  # port_id → {good_id: modifier}
```

## Save Manager Pattern
```
SaveManager (Autoload)
├── save(slot) → serialize all systems → write temp → atomic rename
├── load(slot) → read → migrate → deserialize all systems
└── Signals: save_completed, load_completed
```

Each game system exposes `serialize() → SaveData` and `deserialize(data)`.

## Autosave Triggers
- Player docks at port
- Player departs port
- Quest objective completed
- Every N in-game days (periodic fallback)
- App focus lost / quit

## Crash Safety
Write to `.tmp` file first, then atomic rename to `.res`:
```gdscript
ResourceSaver.save(data, temp_path)
DirAccess.rename_absolute(temp_path, final_path)
```

## Version Migration
```gdscript
static func migrate(data: SaveGame) -> SaveGame:
    if data.version < 2: data = _v1_to_v2(data)
    if data.version < 3: data = _v2_to_v3(data)
    return data
```
Adding new @export fields with defaults is non-breaking. Renaming/removing requires migration.

## Save Slots
```
user://saves/slot_0/save.res + thumbnail.png + meta.json  (autosave)
user://saves/slot_1/...  (manual)
```
meta.json: lightweight manifest for save-slot UI (never loads heavy .res).

## Anti-Scumming: Commit-on-Dock
Game saves on dock/quit. Mid-sea quit creates suspend save (deleted on load). Genre-appropriate, low friction.

## Target Save Size
All systems combined: 200-500KB uncompressed, <100KB compressed.

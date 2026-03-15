# 33 — Logbook

## 1. Purpose and Design Intent

The Logbook is the captain's journal — a narrative record of the player's journey written in first-person past tense. It records port discoveries, trades, quest milestones, weather events, and region entries. Each event generates a prose entry selected randomly from 3 thematic templates, giving the journal a living, authored quality rather than a mechanical event log.

The Logbook is a pure data object (`RefCounted`, not a Node) that stores entries and emits a signal when new entries are added. It has no scene tree presence, no UI, and no awareness of the game world. It receives structured data from `ExplorationManager` (which acts as the journaling orchestrator) and transforms it into captain's-voice prose.

This separation of concerns — data generation in Logbook, orchestration in ExplorationManager, display in LogbookPanel — keeps each component focused and testable in isolation.

## 2. Source Files

| File | Role |
|------|------|
| `systems/exploration/logbook.gd` | The Logbook data class: entry storage, template generation, signal emission |
| `systems/exploration/exploration_manager.gd` | Creates the Logbook instance, calls recording methods in response to GameEvents signals |
| `scenes/ui/logbook_panel.gd` | UI consumer that reads entries and displays them (see spec 34) |

## 3. State Variables

| Name | Type | Range | Default |
|------|------|-------|---------|
| `entries` | `Array[Dictionary]` | 0 to unbounded entries. Newest first (entries are prepended). Each dict contains `timestamp`, `text`, and `type`. | `[]` (empty) |
| `_discovered_ports` | `Dictionary[String, bool]` | Keys are port_id strings, values always `true`. Monotonically grows. | `{}` (empty) |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|------|-------|------|-----------|
| `TYPE_DISCOVERY` | `"discovery"` | string | Entry type for port discoveries. |
| `TYPE_TRADE` | `"trade"` | string | Entry type for buy/sell transactions. |
| `TYPE_QUEST` | `"quest"` | string | Entry type for quest accepted/completed events. |
| `TYPE_WEATHER` | `"weather"` | string | Entry type for weather changes. |
| `TYPE_REGION` | `"region"` | string | Entry type for entering a new sea region. |
| Templates per event | `3` | count | Each recording method has exactly 3 template variations. Random selection via `randi() % 3` provides variety without excessive text content. |
| Timestamp divisor | `1000.0` | ms-to-seconds | `Time.get_ticks_msec()` returns milliseconds; dividing by 1000.0 converts to seconds with fractional precision. |

## 5. Formulas and Algorithms

### 5.1 Entry Creation (`add_entry`)

The core method all recording functions call:

```
entry = {
    "timestamp": Time.get_ticks_msec() / 1000.0,    # seconds since engine start
    "text": text,                                      # prose string
    "type": type,                                      # one of the TYPE_ constants
}
entries.push_front(entry)    # Newest first
entry_added.emit(entry)      # Notify UI
```

**Worked example:** Entry added 2 minutes 30.5 seconds after engine start:
- `Time.get_ticks_msec()` returns `150500`
- `timestamp = 150500 / 1000.0 = 150.5`
- Entry dict: `{ "timestamp": 150.5, "text": "Land ahead! ...", "type": "discovery" }`
- Prepended to `entries` array (now at index 0).

### 5.2 Port Discovery Deduplication

```
func record_port_discovery(port_name, port_id):
    if _discovered_ports.has(port_id):
        return                              # Already recorded — skip
    _discovered_ports[port_id] = true       # Mark as recorded

    templates = [
        "I spotted the port of %s on the horizon. A promising discovery.",
        "Land ahead! The port of %s emerged from the mist.",
        "We sighted %s today. The crew cheered at the prospect of solid ground.",
    ]
    text = templates[randi() % 3] % port_name
    add_entry(text, TYPE_DISCOVERY)
```

Note: ExplorationManager also has its own `discovered_ports` dictionary for the visibility/signal system. The Logbook's `_discovered_ports` is a separate dedup mechanism specifically for journal entries. This double-dedup is intentional — it ensures no duplicate logbook entries even if `record_port_discovery` is called multiple times for the same port.

### 5.3 Trade Entry Templates

Trade entries are more complex because they use multiple substitution values:

```
func record_trade(port_name, good_id, quantity, is_buy):
    action = "Purchased" if is_buy else "Sold"
    good_display = good_id.replace("_", " ").capitalize()   # "raw_sugar" → "Raw Sugar"

    templates = [
        "%s %d units of %s at %s. The local merchants seemed eager.",
        "Completed trade at %s. %s %d crates of %s.",
        "Business concluded in %s — %s %d %s at a fair price.",
    ]

    # Each template has different argument order:
    match randi() % 3:
        0: text = template[0] % [action, quantity, good_display, port_name]
        1: text = template[1] % [port_name, action, quantity, good_display]
        2: text = template[2] % [port_name, action.to_lower(), quantity, good_display]
```

**Worked example:** Buying 15 units of raw_sugar at Havana:
- `action = "Purchased"`, `good_display = "Raw Sugar"`
- Template 0: `"Purchased 15 units of Raw Sugar at Havana. The local merchants seemed eager."`
- Template 1: `"Completed trade at Havana. Purchased 15 crates of Raw Sugar."`
- Template 2: `"Business concluded in Havana — purchased 15 Raw Sugar at a fair price."`

### 5.4 Quest Entry Templates

Two separate functions handle quest acceptance and completion:

**Quest Accepted:**
```
templates = [
    "Accepted a new commission: %s. May fortune favor the bold.",
    "I have taken on a new task — %s. The crew awaits orders.",
    "A new undertaking lies before us: %s.",
]
```

**Quest Completed:**
```
templates = [
    "Successfully completed the task. %s is behind me now.",
    "Mission accomplished: %s. The crew can rest easy tonight.",
    "We have fulfilled our obligation — %s is done.",
]
```

Quest titles are derived from quest_id by replacing underscores with spaces and capitalizing: `"find_lost_cargo"` becomes `"Find Lost Cargo"`. This transformation is done in ExplorationManager, not in Logbook.

### 5.5 Weather Event Entries

Weather uses a `match` statement with hardcoded prose for known types:

```
match event_type:
    "storm":  text = "A fierce storm descended upon us. The sea turned violent..."
    "fog":    text = "A thick fog rolled in, swallowing the horizon..."
    "calm":   text = "The winds died entirely. We sit becalmed..."
    _:        text = "The weather shifted — %s conditions have set in." % event_type.capitalize()
```

The fallback (`_`) handles any future weather types not yet anticipated, using the event type name directly.

### 5.6 Region Entry Templates

```
region_display = region_id.replace("_", " ").capitalize()

templates = [
    "We've sailed into unfamiliar waters. The charts call this region %s.",
    "The sea changed colour as we entered %s. Unknown territory.",
    "New waters ahead — %s stretches before us, uncharted and vast.",
]
```

### 5.7 Filtered Retrieval (`get_entries`)

```
func get_entries(filter_type: String = "") -> Array[Dictionary]:
    if filter_type.is_empty():
        return entries                      # All entries, no copy
    filtered = []
    for entry in entries:
        if entry.type == filter_type:
            filtered.append(entry)
    return filtered
```

Returns a new array for filtered results, but the SAME array reference for unfiltered. This means external code modifying the returned unfiltered array would corrupt internal state. In practice, the UI only reads entries, never modifies them.

## 6. Signal Contract

### Emits

| Signal | Declared On | Payload | When |
|--------|-------------|---------|------|
| `entry_added` | Logbook instance (not GameEvents) | `entry: Dictionary` with keys `timestamp`, `text`, `type` | Every time `add_entry()` is called successfully |

Note: This signal is declared on the Logbook `RefCounted` instance itself, not on the GameEvents bus. This means only code with a direct reference to the Logbook instance can connect to it. Currently, only `LogbookPanel` connects.

### Subscribes

None. Logbook is a passive data object. It does not connect to any signals itself. ExplorationManager calls its recording methods imperatively.

## 7. State Machines and Transitions

### Entry Lifecycle

```
    Event occurs (trade, discovery, etc.)
           │
           ▼
    ExplorationManager receives GameEvents signal
           │
           ▼
    ExplorationManager calls logbook.record_*()
           │
           ├── Dedup check (port discovery only)
           │   ├── Already recorded → return (no entry)
           │   └── New → continue
           │
           ▼
    Template selected (randi() % 3)
           │
           ▼
    add_entry(text, type)
           │
           ├── Create entry dict with timestamp
           ├── Prepend to entries array
           └── Emit entry_added signal
                  │
                  ▼
           LogbookPanel._on_entry_added()
                  │
                  └── If panel visible → _rebuild_entries()
```

### Entries Array Ordering

```
entries[0] = newest entry (most recently added)
entries[1] = second newest
...
entries[n-1] = oldest entry (first one ever added)
```

This ordering is maintained by `push_front()` and means the UI can iterate the array in order to display newest-first without sorting.

## 8. Edge Cases and Boundary Behavior

| Edge Case | Behavior |
|-----------|----------|
| `record_port_discovery` called twice for same port_id | Second call returns immediately — `_discovered_ports.has(port_id)` is true. No duplicate entry. |
| `record_port_discovery` with empty port_id | ExplorationManager filters these out before calling (ports with empty IDs are skipped). If somehow called directly, an entry would be created with the empty string substituted into the template. |
| `record_trade` with quantity 0 | Entry is created with "0 units of..." — no validation. The economy system is expected to prevent zero-quantity trades. |
| `record_weather_event` with unknown type | Falls through to the default match arm: `"The weather shifted — [Type] conditions have set in."` |
| `get_entries` with non-existent filter type | Returns an empty array (no entries match). |
| `get_entries("")` returns internal array reference | Callers that modify the returned array corrupt internal state. Currently safe because LogbookPanel only reads. |
| Very long play session (thousands of entries) | The entries array grows unboundedly. Each entry is a small Dictionary (~3 keys), so memory is not a concern for realistic play times. Performance of `get_entries` with filter degrades linearly. |
| `randi()` produces biased selection | GDScript's `randi()` is a pseudo-random number generator. The modulo-3 operation introduces negligible bias. Templates will appear roughly equally often over many entries. |
| Timestamp precision | `Time.get_ticks_msec() / 1000.0` gives millisecond precision as a float. At very large tick counts (days of runtime), floating-point precision decreases, but this is well beyond realistic play sessions. |
| Template with wrong format specifiers | If a template has mismatched `%s`/`%d` specifiers vs the provided arguments, GDScript throws an error at runtime. All current templates are correct. |

## 9. Data Format

### Entry Dictionary

```
{
    "timestamp": 150.5,                    # float: seconds since engine start
    "text": "Land ahead! The port of Havana emerged from the mist.",
    "type": "discovery"                    # one of: "discovery", "trade", "quest", "weather", "region"
}
```

### Entry Types and Their Templates

| Type | Event | Template Count | Template Arguments |
|------|-------|---------------|-------------------|
| `"discovery"` | Port discovered | 3 | `port_name` (String) |
| `"trade"` | Trade completed | 3 | `action` (String), `quantity` (int), `good_display` (String), `port_name` (String) — order varies by template |
| `"quest"` | Quest accepted | 3 | `quest_title` (String) |
| `"quest"` | Quest completed | 3 | `quest_title` (String) |
| `"weather"` | Weather event | 3 hardcoded + 1 fallback | `event_type` (String) — only used in fallback |
| `"region"` | Region entered | 3 | `region_display` (String) |

Note: Quest accepted and quest completed share the same type constant `"quest"`. They cannot be distinguished by type alone — only by reading the text content.

### Full Template Catalog

**Discovery:**
1. `"I spotted the port of %s on the horizon. A promising discovery."`
2. `"Land ahead! The port of %s emerged from the mist."`
3. `"We sighted %s today. The crew cheered at the prospect of solid ground."`

**Trade (template 0):**
`"%s %d units of %s at %s. The local merchants seemed eager."`
Args: `[action, quantity, good_display, port_name]`

**Trade (template 1):**
`"Completed trade at %s. %s %d crates of %s."`
Args: `[port_name, action, quantity, good_display]`

**Trade (template 2):**
`"Business concluded in %s — %s %d %s at a fair price."`
Args: `[port_name, action.to_lower(), quantity, good_display]`

**Quest Accepted:**
1. `"Accepted a new commission: %s. May fortune favor the bold."`
2. `"I have taken on a new task — %s. The crew awaits orders."`
3. `"A new undertaking lies before us: %s."`

**Quest Completed:**
1. `"Successfully completed the task. %s is behind me now."`
2. `"Mission accomplished: %s. The crew can rest easy tonight."`
3. `"We have fulfilled our obligation — %s is done."`

**Weather (hardcoded):**
- `"storm"`: `"A fierce storm descended upon us. The sea turned violent and the masts groaned under the strain."`
- `"fog"`: `"A thick fog rolled in, swallowing the horizon. We sailed blind, guided only by compass and prayer."`
- `"calm"`: `"The winds died entirely. We sit becalmed, the sails hanging limp under a merciless sun."`
- Default: `"The weather shifted — %s conditions have set in."`

**Region:**
1. `"We've sailed into unfamiliar waters. The charts call this region %s."`
2. `"The sea changed colour as we entered %s. Unknown territory."`
3. `"New waters ahead — %s stretches before us, uncharted and vast."`

### _discovered_ports Dictionary

```
{
    "havana": true,
    "nassau": true,
    "port_royal": true,
}
```

## 10. Configuration and Tuning Guide

### Adding New Entry Types

To add a new entry type (e.g., "combat"):
1. Add a constant: `const TYPE_COMBAT := "combat"`.
2. Add a recording method: `func record_combat(...)` with templates.
3. Add a handler in ExplorationManager that calls the new method.
4. Update LogbookPanel's filter buttons to include the new type.

### Template Writing Guidelines

- Use first-person past tense ("I spotted...", "We sailed...").
- Keep entries to 1-2 sentences. The UI has autowrap but long entries push other entries down.
- Use `%s` for string substitution, `%d` for integers.
- Vary sentence structure across the 3 templates for a given event.
- Avoid references to specific game mechanics (HP, stats). The logbook is diegetic — the captain writes what they experienced.

### Deduplication Scope

Currently only port discovery has deduplication. If other events should also be deduplicated:
- Add a `_completed_quests` dictionary for quest completion dedup.
- Add a `_visited_regions` dictionary for region entry dedup.
- Weather events are inherently non-unique (storms can happen many times), so dedup is not appropriate.

### Timestamp Format

The raw timestamp is engine time in seconds. The UI (LogbookPanel) formats it as `"X min YY sec"`. If real-world time is preferred, use `Time.get_datetime_dict_from_system()` instead of `get_ticks_msec()`. If in-game calendar time is desired, this would need integration with a time/calendar system.

### Entry Limit

There is currently no maximum entry count. For very long play sessions, consider:
- Capping at 500-1000 entries with oldest-first eviction.
- Archiving old entries to a separate "past voyages" collection.
- Paginating the UI (LogbookPanel handles this by rebuilding all entries, which gets expensive at high counts).

## 11. Dependencies

### Upstream (this system depends on)

| Dependency | Type | Used For |
|------------|------|----------|
| `Time` (Godot singleton) | Engine API | `Time.get_ticks_msec()` for entry timestamps |
| `randi()` (GDScript built-in) | Engine API | Random template selection |

The Logbook has minimal dependencies by design. It's a pure data object with no scene tree or engine-system requirements.

### Downstream (depends on this system)

| Consumer | Relationship |
|----------|-------------|
| `ExplorationManager` | Creates the Logbook instance, calls all `record_*` methods |
| `LogbookPanel` | Connects to `entry_added` signal, calls `get_entries()` for display |

### Creation and Ownership

The Logbook is created by ExplorationManager in its `_ready()` method:
```
logbook = LogbookScript.new()
```
It is stored as a property on ExplorationManager. LogbookPanel accesses it via:
```
_exploration_mgr = get_node_or_null("/root/ExplorationManager")
_logbook = _exploration_mgr.get("logbook")
```

## 12. Known Limitations and Future Work

| Limitation | Impact | Potential Fix |
|------------|--------|---------------|
| No save/load support | All logbook entries are lost when the game closes. | Serialize `entries` array to JSON in save data. Each entry is already a simple Dictionary, making serialization straightforward. |
| No entry deletion or editing | Once added, entries cannot be removed or modified. | Add `remove_entry(index)` and `clear()` methods. Useful for debug tools or a "new game" reset. |
| Quest accepted and completed share the same type | Cannot filter to show only "accepted" or only "completed" quests. | Add subtypes: `TYPE_QUEST_ACCEPTED` and `TYPE_QUEST_COMPLETED`, or add a `subtype` field to the entry dict. |
| `get_entries("")` returns internal array reference | External code could corrupt the entries list. | Return `entries.duplicate()` for the unfiltered case. Minor performance cost. |
| No entry metadata | Entries have timestamp, text, type — but no structured data (e.g., port_id, good_id). UI can only display text, not link back to game objects. | Add an optional `metadata` dictionary field to entries. `record_port_discovery` would include `{ "port_id": pid }`. |
| Weather entries are not templated | Storm, fog, and calm have single hardcoded strings. No variety on repeated weather events of the same type. | Add 3 template variations per weather type, matching the pattern used for other entry types. |
| Template selection is uniform random | The same template can be selected twice in a row, which may feel repetitive. | Track last-used template index per event type and exclude it from the next selection. |
| No localization support | All templates are English strings hardcoded in the script. | Move templates to a resource file or translation table using Godot's `tr()` system. |
| Unbounded entry growth | The entries array grows indefinitely. At ~200 bytes per entry, 10,000 entries is ~2 MB — negligible, but iteration cost in `get_entries` with filter scales linearly. | Cap entries or use indexed storage per type. |

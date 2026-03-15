# Quest System Design

## Architecture: Hybrid Approach
```
Authored layer:     faction chains + branching story quests
Semi-authored:      discovery quests (authored trigger + procedural details)
Procedural layer:   delivery/escort/supply radiant quests (template-driven)
```

## Quest Types for Naval Exploration
- **Delivery:** Standard, urgent (timed), covert (avoid faction), fragile (no damage)
- **Exploration/Survey:** Visit coordinates, reveal map region, chart coastline
- **Treasure Hunt:** Multi-step clue chains, diegetic clues in logbook
- **Diplomacy:** Carry letters/gifts, branching choices (read/deliver/betray)
- **Smuggling:** Carry contraband past inspection zones, tension without combat
- **Rescue/Salvage:** Time-sensitive, discovery-triggered

## Faction-Gated Quest Lines
```
Tier 0 (neutral, 0+):   basic delivery/trade
Tier 1 (friendly, 25+): faction-specific, named NPCs
Tier 2 (trusted, 50+):  branching story, covert missions
Tier 3 (allied, 75+):   high-stakes storyline, unique rewards
```

## Reward Design (Complement, Don't Trivialize Trade)
- **Gold:** Moderate, roughly equal to trade gold-per-hour
- **Reputation:** Primary long-term driver
- **Map Knowledge:** Charts revealing new regions
- **Ship Upgrades:** Rare, memorable unique items
- **Crew Members:** Named crew with special abilities

## Data-Driven Quest System (Godot 4)
```json
{
  "quest_id": "quest_delgado_letter_001",
  "title": "The Sealed Letter",
  "description": "Delgado wants a letter delivered...",
  "giver_npc_id": "npc_delgado_lisbon",
  "giver_port_id": "port_lisbon",
  "quest_type": "DELIVERY",
  "prerequisites": [],
  "faction_requirement": { "faction": "merchants_guild", "min_standing": 10 },
  "objectives": [...],
  "rewards": { "gold": 150, "reputation": [...] },
  "next_quest_id": "quest_delgado_letter_002",
  "logbook_entries": { "accepted": "...", "completed": "...", "failed": "..." }
}
```

## QuestManager Architecture
```
QuestManager (Autoload singleton)
├── Loads from /data/quests/*.json
├── Maintains quest_state Dictionary
├── Subscribes to: Inventory, Navigation, NPC signals
└── Emits: quest_available, quest_accepted, quest_completed, quest_failed
```

## Narrative Techniques
- Logbook-voice text (first person, diegetic)
- Quest-triggered world changes (visible, not just mechanical)
- Named NPCs with continuity across quests
- No quest markers on map — text descriptions guide navigation
- Some quests hidden until player takes a revealing action

## Implementation Sequence
1. QuestDefinition JSON schema + loader
2. QuestManager with state tracking + signals
3. Wire to Inventory/Navigation signals
4. Journal UI (active quests, then log tab)
5. 3-5 hand-written delivery quests to validate pipeline
6. Faction prerequisite checking
7. Branching quest support
8. Radiant quest template generation (last)

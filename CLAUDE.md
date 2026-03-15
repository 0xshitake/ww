# Windward World (ww)

Age of Sail exploration meets trading sim with narrative quests. Top-down 2D naval game set in historically-inspired locations from the 1500s–1800s. Realistic but simplified — grounded in real geography and trade dynamics, not simulation-heavy.

## Core Pillars

- **Exploration is its own reward.** Discovering new ports, coastlines, and sea routes should feel meaningful even without combat or quests. Map revelation, logbook entries, and environmental storytelling carry the experience.
- **Player-driven economy.** Trade prices, supply, and demand respond to player actions. The economy is not decorative — it's the main progression system alongside quests.
- **Narrative through missions.** Story unfolds through quests tied to locations and factions. Quests give purpose to exploration and trading, not the other way around.

## Tech Stack

- **Engine:** Godot 4 (GDScript)
- **Language:** English (code, comments, docs, in-game text)
- **View:** Top-down 2D
- **Input:** Keyboard arrows for ship movement

## Architecture

- Follow Godot's node/scene tree model. Composition over deep inheritance.
- Each game system (navigation, trading, quests, inventory) should be its own scene/node tree that communicates via signals.
- Game data (ports, goods, quests, maps) lives in resource files (.tres/.res) or JSON — not hardcoded in scripts.
- Keep UI scenes separate from gameplay scenes. UI reads game state, never owns it.

## Scope

- Single-player only. Party system is a future consideration — do not design for it now, but don't make decisions that would make it impossible later.
- This is a long-term serious project. Favor clean architecture and maintainability over speed.
- Build systems incrementally: get one thing working well before adding the next.

## Player Journey Entities

These are the core domain objects the player interacts with. Use these names consistently in code and design docs.

- **Ship** — the player's vessel. Has hull, cargo capacity, crew, speed, condition.
- **Port** — a dockable location. Has a name, coordinates, available goods, quests, and services.
- **Good** — a tradeable commodity (spices, timber, silk, rum, etc.). Has base price, weight, origin region.
- **Route** — a path between ports. Can be known or undiscovered. Has distance, danger level, wind patterns.
- **Quest** — a narrative mission. Tied to ports/factions. Has objectives, rewards, prerequisites.
- **Map** — an explorable area. Revealed progressively as the player sails. Contains ports, hazards, points of interest.
- **Logbook** — the player's record of discoveries, trade history, and quest progress.
- **Faction** — a political/trade group with reputation toward the player. Affects prices, quest access, port entry.
- **Crew** — the people on the ship. Affects ship performance and unlocks certain quest options.

## Development Workflow

- Specs and design docs go in `docs/`.
- When starting a new system or feature, write a brief spec before coding.
- Commit working increments. Don't let branches grow stale.

## Development Plan

**The full build plan is in `docs/development-plan.md`. Read it before any implementation work.**

Three phases:
1. **Phase 1 — Shell:** Project setup, tilemap, ship movement, signal bus, port docking (built directly)
2. **Phase 2 — Parallel Teams:** 5 agents in worktrees building wind, economy, quests, exploration, ship/crew simultaneously
3. **Phase 3 — Integration:** Merge all worktrees, wire cross-system signals, playtest

### System Ownership (each team owns its folder, communicates via GameEvents signals only)
- `systems/wind/` — Wind & Navigation (Team 2)
- `systems/economy/` — Economy & Trading (Team 3)
- `systems/quests/` — Quests & Factions (Team 4)
- `systems/exploration/` — Exploration & Map (Team 5)
- `systems/ship/` — Ship & Crew (Team 6)

### Signal Contract
All inter-system communication goes through the `GameEvents` autoload singleton. No system ever calls another system's methods directly. See `docs/development-plan.md` for the full signal list.

# Logbook & Journal Systems

## What the Logbook Tracks
- **Navigation:** ports discovered, regions charted, landmarks, wind/current observations
- **Trade:** transaction log per port, price trends, running profit/loss
- **Quests:** active commissions, completed/failed with outcomes, rumors
- **Crew:** roster, deaths/promotions, crew events
- **Captain's Record:** reputation timeline, ship history, milestones

## The Captain's Log Pattern
First person, past tense, spare prose. Dated entries with weather preamble.

```
12th March, Year of Our Lord 1689
Wind: NNE, moderate. Sea: choppy.

Put into Port Nassau at dawn. The harbormaster demanded twice
the usual mooring fee — plague quarantine, he said. Sold the
indigo at 280, a poor return. Heard talk of a Portuguese
galleon wrecked off Exuma with its cargo intact.
```

## Auto-Generated vs Player-Written
- **Auto-generated entries** fire on: first port visit, trade, storm survived, crew death, quest events, discovery
- **Player annotations** as a secondary layer: margin notes on port entries, map pins, quest bookmarks
- Same captain voice across all auto entries for coherent reading

## UI Structure
```
[ VOYAGE LOG ] [ PORTS ] [ TRADE ] [ CREW ] [ QUESTS ] [ SEA CHARTS ]
```

- **Voyage Log:** chronological scroll, reverse order, filter bar
- **Ports:** discovered encyclopedia (Outer Wilds card model)
- **Trade:** ledger with price sparklines, best-price records
- **Crew:** active roster + event log + In Memoriam
- **Quests:** active/completed/failed columns
- **Sea Charts:** integrated map with bidirectional linking

## Gameplay Value
- Trade memory: logbook is the ONLY persistent price record
- Port capability tracking: what each port offers
- Quest hint review: re-read clues you may have missed
- Danger warnings: hazards from previous passages
- No quest markers on map — text descriptions guide navigation

## Rumor-Map System (Outer Wilds Model)
- Unverified rumors appear on map as question marks/dotted outlines
- Player investigates → confirms (solid marker) or refutes (crossed out)
- Creates treasure-hunt dynamic where map reflects knowledge state

## Statistics & Records
Track: distance sailed, ports visited, profit, ships defeated, crew lost, discoveries, wrecks found. Log milestones as entries in captain's voice (not pop-up achievements).

## Physical Artifact Feel
- Parchment texture, period typefaces, ink-style fonts
- Pages turn (not slide); book opens/closes with audio
- Older entries look slightly faded
- Volume system ("Volume II of the Logbook of Captain...")
- Water damage from storms affects recent pages aesthetically

## Legacy System (Sunless Sea Model)
On captain death: final auto-entry, logbook becomes historical document, new captain can read previous log, some knowledge transfers (ports), some doesn't (prices stale, crew gone).

## Implementation Priority
1. Chronological voyage log with dated auto-entries
2. Port encyclopedia (builds on visit)
3. Trade ledger with price history
4. Quest log with clue sub-entries
5. Map bidirectional linking
6. Player annotations
7. Visual aging/texture polish

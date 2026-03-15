# Port/City Generation & Design

## Core Buildings

| Building | Function | Min Port Tier |
|----------|----------|---------------|
| Docks/Wharf | Arrival, departure | All |
| Market/Exchange | Buy/sell goods | All |
| Tavern/Inn | Crew hire, rumors, rest | All |
| Shipyard | Repairs, upgrades, ships | Town (3) |
| Warehouse | Cargo storage | Town (3) |
| Governor's Mansion | Quests, letters of marque | City (4) |
| Guild Hall | Contracts, licenses | City (4) |
| Cartographer | Maps, route info | City (4) |
| Black Market/Fence | Contraband, stolen goods | Pirate haven |

## 5 Port Archetypes

1. **Trading Hub** (Amsterdam, Batavia): broad goods, guild hall, counting house
2. **Military/Naval** (Havana, Cartagena): admiralty, fort, dry dock, strict entry
3. **Colonial Outpost** (Portobelo, Goa): one primary export, governor, grid streets
4. **Pirate Haven** (Tortuga, Nassau): black market, no governor, ramshackle
5. **Fishing Village**: tiny, provisions, one unique local good

## Port Size Tiers

| Tier | Pop | Buildings | Ships at Dock |
|------|-----|-----------|---------------|
| 1 Hamlet | <500 | Dock, Tavern | 1-2 |
| 2 Village | 500-2K | + Chandler, market | 2-4 |
| 3 Town | 2K-8K | + Shipyard, warehouse | 4-8 |
| 4 City | 8K-25K | + Guild, Governor | 8-15 |
| 5 Major Port | 25K+ | + Counting House, Admiralty | 15-30 |

## Procedural Generation Layers
1. **Geographic seed:** harbor type → port archetype
2. **Colonial ownership:** nation template (goods, style, faction)
3. **Size tier:** building count, dock capacity
4. **Specialization:** timber yard, sugar plantation, naval station, etc.
5. **Prosperity score (1-100):** drives visual state, prices, NPC density

## Prosperity Dynamics
- Rises: player trade, completed quests, peace, investment
- Falls: raids, blockades, market exploitation, disease
- Visual: scaffolding/growth vs crumbling/empty stalls
- Cascading: low prosperity → services close → harder to recover

## Port Discovery
- **Unknown:** visible as faint geographic feature at close range
- **Rumored:** tavern info, partial direction
- **Charted:** on standard maps, known goods

## Key Design Principles
1. Each port legible from sea approach (fortress = military, skull flags = pirates)
2. Prosperity visible and consequential
3. Information scarcity drives port visits (rumors, partial maps)
4. Player investment creates attachment (your port vs. a port)
5. Differentiate through denial (no black market at military ports)

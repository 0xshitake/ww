# Faction & Reputation Systems

## Historical Factions (1500-1800)
Spain, Portugal, England, France, Netherlands, Ottoman Empire, Pirates, Merchant Guilds/Trading Companies

## Recommended Model: Hybrid Tiered + Numeric

| Level | Name | Effects |
|-------|------|---------|
| 1 | Enemy | Attacked on sight |
| 2 | Outlaw | Port access denied |
| 3 | Suspicious | Watched, inflated prices |
| 4 | Neutral | Standard access |
| 5 | Known | Fair prices, minor missions |
| 6 | Trusted | Good prices, governor access |
| 7 | Honored | Elite missions, letter of marque |
| 8 | Celebrated | Title, estate, highest missions |

Numeric score drives tier transitions; tiers are the player-facing interface.

## Conflict Transmission
When player gains +X with Faction A:
```
Faction B reaction = -(X * relationship_coefficient_AB)
```
Example: +20 England, Spain-England coefficient = -0.7 → Spain loses 14.

Show cascading tooltip on every action: "+15 England | -8 Spain | -5 Portugal"

## Separate Notoriety from Standing
- **Faction Standing:** Relationship with specific power (improvable)
- **Piracy Notoriety:** Global infamy from unlawful acts (fades slowly, attracts bounty hunters)

## Faction Identity (Mechanically Distinct)
| Faction | Unique Benefit |
|---------|---------------|
| Spain | Treasure Fleet intelligence, largest port network |
| Portugal | Spice routes (highest-value goods), African trade |
| England | Best Letter of Marque terms, EIC contacts |
| France | Tortuga tolerance, Mediterranean access |
| Netherlands | VOC contracts, best ship prices, financial instruments |
| Ottomans | Red Sea/Indian Ocean routes, Barbary network |
| Pirates | No port fees, black market, plunder sharing |
| Merchant Guilds | Cross-faction licenses, price intelligence |

## Recovery Paths (No Permanent Locks)
- Governor's Pardon (expensive, requires Neutral+ elsewhere)
- Amnesty Quest (dangerous "prove yourself" mission)
- Time decay (negative standing drifts toward neutral)
- Political upheaval events (wars ending, new governors)

## Design Principles
1. You cannot please everyone — that's a feature
2. Faction choice = playstyle choice
3. World reacts visibly to standing
4. Political landscape must be legible to players
5. Faction benefits must be exclusive and desirable

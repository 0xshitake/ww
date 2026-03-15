# Cargo & Inventory Systems

## Hybrid Weight System (Recommended)
Hold has tonnage capacity. Goods have weight classes (not precise weights):
- **Light (0.5t/unit):** spices, gems, silk, dye, medicine
- **Medium (1t/unit):** cloth, rum, tobacco, preserved food
- **Heavy (2t/unit):** grain, salt, timber, metals, cannonballs
- **Oversized:** livestock, cannons, special cargo (fixed fraction of hold)

UI shows: "Hold: 87/120 tons" with capacity bar.

## Cargo Categories
- **Bulk Commodities:** grain, salt, timber, iron — stable, low margin, teaches the loop
- **Manufactured Goods:** cloth, tools, rum, wine — mid-tier, regional specificity
- **Luxury Goods:** silk, spices, gems, porcelain — light, high value, exploration reward
- **Perishables:** fresh fruit, fish, medicines — time pressure via decay curve
- **Contraband:** faction-relative illegality, high profit + inspection risk
- **Quest Cargo:** unique, non-tradeable, protected from most loss events
- **Military Supplies:** faction-sensitive, diplomatic consequences

## Spoilage: Decay Curve (Not Hard Expiry)
Freshness states: Fresh (100%) → Good (85%) → Aging (60%) → Stale (30%) → Spoiled (unsellable)

Preservation upgrades: ice-lined hold (-50% spoilage), salting station (converts to preserved), sealed lockers.

Special case: wine/spirits **increase** in value over time (inverted decay, capped).

## Contraband Mechanics
- Faction-relative: illegal in one faction's ports, legitimate in another's
- Inspection probability = f(reputation, cargo amount, ship type, concealment upgrades)
- Concealment: false-bottom hold, diplomatic flag, guild membership
- Detection outcomes: waved through → brief inspection → full inspection → seizure
- Concealment upgrades only from smuggler contacts, never legitimate shipwrights

## Provisions as Cargo Constraint
- Crew consumes 1 provision unit/day from cargo hold (Medium weight)
- Long voyages = more provisions = less trade cargo space
- Running out = crew health crisis, morale collapse
- Creates hidden cost for distance; finding resupply ports is genuinely valuable

## Cargo Loss Events
- **Storms:** light cargo washed overboard, luxury goods damaged
- **Pirates:** take most valuable visible cargo first; concealment helps
- **Spoilage:** notification + decision point (sell now or continue?)
- **Seizure:** contraband confiscated at inspection (no insurance, no recovery)
- **Jettison:** player choice to dump cargo to save ship in crisis

## Insurance
- Available at major ports, 3-8% of cargo value per voyage
- Contraband uninsurable
- Repeated payouts increase premiums
- Payout at next broker port (not instant)

## Ship Hold Upgrades
- **Capacity:** Extended deck (+20%), reinforced hull, second hold level
- **Preservation:** Ice-lined, salting station, sealed lockers
- **Concealment:** False bottom, armored strongbox, hidden deck
- **Efficiency:** Mechanical loading gear, cargo manifest system

Capacity upgrades reduce ship speed — always a tradeoff.

## Trade UI Design
- Left panel: port goods (icon, name, weight class, price, trend, quantity)
- Right panel: player cargo (icon, name, quantity, buy price, sell price here)
- Bottom: hold capacity bar, estimated profit/loss
- Show relative value: current price vs "normal price", color-coded
- Supply level: 5-level bar (Surplus/Ample/Normal/Scarce/Critical)
- Logbook remembers last-seen prices at all visited ports

## Elite-Style Rare Goods
Specific luxury goods only purchasable at specific ports. Value increases proportional to distance from origin. Directly rewards exploration.

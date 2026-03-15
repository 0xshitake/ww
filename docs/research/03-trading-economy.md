# Trading & Economy Systems

## Pricing Model: 5-Tier Discrete (Recommended)

| Tier | Stock Level | Price Multiplier | UI Color |
|------|-------------|-----------------|----------|
| 1 | 0-10% | 2.0x | Red |
| 2 | 10-30% | 1.4x | Orange |
| 3 | 30-70% | 1.0x | White |
| 4 | 70-90% | 0.6x | Light Blue |
| 5 | 90-100% | 0.3x | Blue |

Each port has: `stock[good]`, `demand_rate[good]`, `production_rate[good]`, `base_price[good]`.

## Starting Trade Goods (12 core)
1. Rum — Caribbean, universal demand, mid-value
2. Sugar — Caribbean/Brazil, feeds rum chain
3. Spices — East Indies only, luxury, extreme margin
4. Silk — Far East, luxury, long route required
5. Tobacco — Americas, medium value, broad demand
6. Timber — Baltic/N. America, heavy bulk, universal need
7. Salt — Mediterranean, universal demand, low margin
8. Iron Goods — European manufacturing, high colonial demand
9. Grain — Mediterranean/Baltic, perishable, bulk
10. Coffee — Arabian/Caribbean, medium luxury
11. Cotton — Americas/India, feeds textile chains
12. Gunpowder — restricted, high value, faction-gated

## Price Fluctuation Drivers
- **Regional scarcity:** port archetype determines production/consumption
- **Events:** hurricanes (+50% lumber), wars (+100% military), pirate raids (local spike)
- **Seasons:** 4-season cycle with modifiers per good per region
- **Player impact:** buying depletes stock → price rises; selling saturates → price falls
- **Port autonomy:** production/consumption ticks even when player absent; NPC traders rebalance

## Production Chains (Simple)
```
Sugar Cane → Sugar → (+ Molasses) → Rum
Cotton → Raw Cotton → (at Textile Mill) → Cloth
Timber → (+ Iron) → Ship Parts
```

## Anti-Exploit Measures
- Dynamic pricing degrades profitable loops after 3-4 runs
- NPC traders compete on profitable routes
- Demand satisfaction counter prevents dump-and-wait
- Port stock has a floor (reserved for town consumption)
- Travel time is the natural throttle

## Key Principles
1. Price volatility rewards information asymmetry (scouting, rumors)
2. Distance is the balancing variable (best margins on longest/most dangerous routes)
3. Player actions matter but don't break the world
4. NPC competition as natural balance
5. The economy must be readable — show production/consumption, not just prices

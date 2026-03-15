# Ship Mechanics & Navigation

## Ship Classes (1-10 scale)

| Ship | Speed | Cargo | Hull | Maneuver | Role |
|------|-------|-------|------|----------|------|
| Pinnace | 10 | 2 | 1 | 10 | Scout/courier |
| Sloop | 9 | 3 | 2 | 9 | Fast raider |
| Schooner | 8 | 5 | 3 | 8 | Coastal trader |
| Brigantine | 8 | 4 | 4 | 8 | Speed/cargo hybrid |
| Snow/Brig | 7 | 5 | 4 | 7 | Mid-tier workhorse |
| Fluyt | 5 | 10 | 3 | 4 | Pure cargo hauler |
| Frigate | 7 | 5 | 7 | 6 | Fast cruiser |
| Galleon | 5 | 8 | 8 | 4 | Treasure ship |
| Man-of-War | 4 | 3 | 10 | 2 | Fleet warship |

## Points of Sail (Speed Multiplier)

| Angle | Square-Rig | Fore-Aft Rig |
|-------|-----------|--------------|
| 0-30° (in irons) | 0% | 0% |
| 30-50° (close-hauled) | 30-40% | 60-70% |
| 80-100° (beam reach) | 75-85% | 85-95% |
| 100-150° (broad reach) | **95-100%** | 90-100% |
| 150-180° (running) | 70-85% | 65-75% |

Key: broad reach is fastest, not directly downwind.

## Keyboard Controls
- `←/→`: Rudder (arc, not pivot)
- `↑`: Trim sails (accelerate)
- `↓`: Reduce sail (decelerate)
- `Space`: Drop anchor (shallow water only)
- `Q/E`: Snap-to-tack (auto turn through wind)

## Movement Feel
- Speed-dependent turning (faster = wider turn)
- Ships take 3-5x longer to stop than accelerate
- No lateral velocity (ships don't strafe)
- Predictive turn ghost showing projected path
- Visual/audio feedback for sail state

## Damage Model (Locational)
- Hull: bow/port/starboard/stern/keel sections
- Sails/Rigging: 0-100%, directly affects speed
- Mast integrity: losing a mast = -30-60% speed
- Crew casualties: cascading capability degradation

## Upgrade Categories
- **Hull:** Plating, copper sheathing, watertight compartments
- **Sails:** Reinforced canvas, lateen hybrid, studding sails
- **Armament:** Cannon tiers, carronades, chain shot
- **Cargo:** Extended hold, hidden compartments, medical stores

## Progression Tiers
1. **Scout** (Sloop): learn wind mechanics, run from threats
2. **Opportunist** (Brigantine): fight, trade, and explore
3. **Commander** (Frigate): escort missions, naval contracts
4. **Fleet Admiral** (Galleon): expensive, maximum power, minimum flexibility

Key: larger ships are NOT strictly better. A master sloop player should outmaneuver a galleon. Different expressions of mastery, not a ladder.

## Core Priorities
1. Build the wind system first — everything depends on it
2. Momentum is the soul of naval feel (2-3 second physicality)
3. Crew scarcity > gold scarcity as pressure system
4. Keep controls learnable but deep

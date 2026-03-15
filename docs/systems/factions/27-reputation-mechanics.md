# 27 — Reputation Mechanics

## 1. Purpose and Design Intent

The reputation mechanics translate a continuous floating-point value into a discrete 8-tier system that drives gameplay consequences. The tier system provides clear breakpoints for pricing, quest access, and player feedback, while the underlying float preserves granularity for incremental changes. Conflict transmission ensures that faction choices have cascading consequences — helping one faction automatically harms its rivals.

Design principles:

- **Continuous internally, discrete externally.** The float value provides smooth accumulation. The tier system provides clear, communicable states for game mechanics.
- **Conflict transmission creates dilemmas.** At `CONFLICT_TRANSMISSION_RATE = 0.5`, every point of reputation gained costs half a point with each rival faction. Players must strategize about which factions to prioritize.
- **Signals fire only on tier changes.** To avoid signal spam, `reputation_changed` only emits when crossing a tier boundary, not on every float adjustment.

## 2. Source Files

| File | Role |
|---|---|
| `systems/quests/faction.gd` | `TIER_THRESHOLDS`, `TIER_NAMES`, `get_tier_for_value()`, `get_tier_name()`. |
| `systems/quests/faction_manager.gd` | `change_reputation()`, `_apply_rival_penalty()`, clamping, tier comparison. |

## 3. State Variables

| Name | Type | Range / Domain | Default | Description |
|---|---|---|---|---|
| `_reputation[faction_id]` | `float` | [-100.0, 100.0] | `0.0` | The raw reputation value for each faction. Clamped by `change_reputation()`. |

Derived values (not stored, computed on demand):

| Derived Value | Computation | Range |
|---|---|---|
| Tier (int) | `Faction.get_tier_for_value(reputation)` | 0..7 |
| Tier name (String) | `Faction.get_tier_name(tier)` | One of 8 strings |

## 4. Constants and Magic Numbers

### Tier Thresholds

| Constant | Index | Threshold | Tier Name | Reputation Range |
|---|---|---|---|---|
| `TIER_THRESHOLDS[0]` | 0 | -100.0 | Hostile | -100.0 to -75.0 |
| `TIER_THRESHOLDS[1]` | 1 | -75.0 | Unfriendly | -75.0 to -50.0 |
| `TIER_THRESHOLDS[2]` | 2 | -50.0 | Wary | -50.0 to -25.0 |
| `TIER_THRESHOLDS[3]` | 3 | -25.0 | Neutral | -25.0 to 25.0 |
| `TIER_THRESHOLDS[4]` | 4 | 25.0 | Acquainted | 25.0 to 50.0 |
| `TIER_THRESHOLDS[5]` | 5 | 50.0 | Friendly | 50.0 to 75.0 |
| `TIER_THRESHOLDS[6]` | 6 | 75.0 | Trusted | 75.0 to 90.0 |
| `TIER_THRESHOLDS[7]` | 7 | 90.0 | Allied | 90.0 to 100.0 |

### Tier Width Analysis

| Tier | Name | Width (points) | % of Range | Design Notes |
|---|---|---|---|---|
| 0 | Hostile | 25 | 12.5% | Hard to reach — requires sustained antagonism. |
| 1 | Unfriendly | 25 | 12.5% | Warning zone. |
| 2 | Wary | 25 | 12.5% | Mild negative — trade penalties start. |
| 3 | Neutral | 50 | 25.0% | **Widest tier.** Default zone. Hard to leave accidentally. |
| 4 | Acquainted | 25 | 12.5% | First positive tier. Unlocks some quests. |
| 5 | Friendly | 25 | 12.5% | Trade discounts become meaningful. |
| 6 | Trusted | 15 | 7.5% | Narrower — requires dedication. |
| 7 | Allied | 10 | 5.0% | **Narrowest tier.** Elite status, hard to achieve and easy to lose. |

### Reputation Constants

| Name | Value | Unit | Rationale |
|---|---|---|---|
| `STARTING_REPUTATION` | `0.0` | points | Center of Neutral tier. Equidistant from Acquainted (25) and Wary (-25). |
| `CONFLICT_TRANSMISSION_RATE` | `0.5` | multiplier | Rivals lose half of what the primary faction gains. Aggressive enough to matter, mild enough not to doom the player. |
| `MIN_REPUTATION` | `-100.0` | points | Absolute floor. Cannot go below Hostile. |
| `MAX_REPUTATION` | `100.0` | points | Absolute ceiling. Cannot exceed Allied. |

## 5. Formulas and Algorithms

### 5.1 Tier Lookup (`get_tier_for_value`)

```
get_tier_for_value(value: float) -> int:
  for i in range(7, -1, -1):        # 7, 6, 5, 4, 3, 2, 1, 0
    if value >= TIER_THRESHOLDS[i]:
      return i
  return 0                           # fallback (should never reach)
```

The function walks from the highest threshold (90.0) down to the lowest (-100.0), returning the first tier whose threshold the value meets or exceeds.

**Worked examples:**

| Input Value | Walk | Result |
|---|---|---|
| `95.0` | `95 >= 90` (Tier 7) | **7 (Allied)** |
| `90.0` | `90 >= 90` (Tier 7) | **7 (Allied)** — boundary inclusive |
| `89.9` | `89.9 < 90` (skip), `89.9 >= 75` (Tier 6) | **6 (Trusted)** |
| `50.0` | skip 7, skip 6 (`50 < 75`), `50 >= 50` (Tier 5) | **5 (Friendly)** |
| `0.0` | skip 7-4, `0 >= -25` (Tier 3) | **3 (Neutral)** |
| `-25.0` | skip 7-4, `-25 >= -25` (Tier 3) | **3 (Neutral)** — boundary inclusive |
| `-25.1` | skip 7-3, `-25.1 >= -50` (Tier 2) | **2 (Wary)** |
| `-100.0` | skip 7-1, `-100 >= -100` (Tier 0) | **0 (Hostile)** |
| `-150.0` | All thresholds fail (clamped before reaching here in practice) | **0 (Hostile)** — fallback |

### 5.2 Reputation Change (`change_reputation`)

```
change_reputation(faction_id, amount):
  1. Validate faction_id exists in _reputation.
  2. Record old_value, old_tier.
  3. new_value = clamp(old_value + amount, -100.0, 100.0)
  4. _reputation[faction_id] = new_value
  5. Compute new_tier from new_value.
  6. If old_tier != new_tier:
       Emit reputation_changed(faction_id, old_tier, new_tier)
       Print tier change log.
  7. If amount > 0:
       For each rival_id in faction.rivals:
         penalty = -amount * CONFLICT_TRANSMISSION_RATE
         _apply_rival_penalty(rival_id, penalty)
```

**Key behaviors:**
- Clamping happens before tier comparison. The stored value is always in [-100, 100].
- Conflict transmission only fires for **positive** amounts. Losing reputation with one faction does not benefit its rivals.
- `_apply_rival_penalty` uses the same clamp-and-compare logic but does not trigger further conflict transmission (no recursion).

### 5.3 Conflict Transmission

```
_apply_rival_penalty(rival_id, penalty):
  1. Validate rival_id exists.
  2. Record old_value, old_tier.
  3. new_value = clamp(old_value + penalty, -100.0, 100.0)
  4. _reputation[rival_id] = new_value
  5. Compute new_tier.
  6. If old_tier != new_tier:
       Emit reputation_changed(rival_id, old_tier, new_tier)
```

**Worked example:** Player gains +20 Spain reputation. Spain's rivals are England and Pirates.

1. Spain: `0.0 + 20.0 = 20.0`. Old tier: 3 (Neutral). New tier: 3 (Neutral, since 20 < 25). No signal.
2. Conflict transmission: `penalty = -20.0 * 0.5 = -10.0`.
3. England: `0.0 + (-10.0) = -10.0`. Old tier: 3. New tier: 3 (since -10 >= -25). No signal.
4. Pirates: `0.0 + (-10.0) = -10.0`. Old tier: 3. New tier: 3. No signal.

**Worked example with tier change:** Player gains +30 Spain reputation (from 0).

1. Spain: `0.0 + 30.0 = 30.0`. Old tier: 3 (Neutral). New tier: 4 (Acquainted, since 30 >= 25). **Signal emitted: `reputation_changed("spain", 3, 4)`**.
2. Conflict: `penalty = -30.0 * 0.5 = -15.0`.
3. England: `0.0 + (-15.0) = -15.0`. Tier 3 -> Tier 3. No signal.
4. Pirates: `0.0 + (-15.0) = -15.0`. Tier 3 -> Tier 3. No signal.

**Worked example with rival tier change:** Player gains +60 Spain reputation (from 0).

1. Spain: `0.0 + 60.0 = 60.0`. Tier 3 -> Tier 5 (Friendly). **Signal: `("spain", 3, 5)`**.
2. Conflict: `penalty = -60.0 * 0.5 = -30.0`.
3. England: `0.0 + (-30.0) = -30.0`. Tier 3 -> Tier 2 (Wary, since -30 < -25). **Signal: `("england", 3, 2)`**.
4. Pirates: `0.0 + (-30.0) = -30.0`. Tier 3 -> Tier 2. **Signal: `("pirates", 3, 2)`**.

### 5.4 No Recursive Transmission

Conflict transmission is single-hop only. When England loses reputation due to Spain's gain, England's rivals (Spain, Netherlands) are NOT penalized. This prevents infinite loops and keeps the system predictable.

```
Spain gains +20 --> England gets -10 (rival of Spain)
                --> Pirates gets -10 (rival of Spain)
                    England's loss does NOT trigger:
                      Spain gaining (England's rival)
                      Netherlands gaining (England's rival)
```

### 5.5 Reaching Each Tier from Neutral (0.0)

| Target Tier | Direct Gain Needed | Cost to Each Rival |
|---|---|---|
| 4 (Acquainted, 25.0) | +25 | -12.5 |
| 5 (Friendly, 50.0) | +50 | -25.0 (pushes rivals to Wary) |
| 6 (Trusted, 75.0) | +75 | -37.5 |
| 7 (Allied, 90.0) | +90 | -45.0 |

| Target Tier (Negative) | Direct Loss Needed | No cost to rivals |
|---|---|---|
| 2 (Wary, -25.0) | -25 | (negative changes don't transmit) |
| 1 (Unfriendly, -75.0) | -75 | — |
| 0 (Hostile, -100.0) | -100 | — |

## 6. Signal Contract

### Signals Emitted

| Signal | Arguments | When |
|---|---|---|
| `reputation_changed` | `faction_id: String, old_tier: int, new_tier: int` | Only when a `change_reputation()` or `_apply_rival_penalty()` call causes the tier to change. Not emitted for float changes within the same tier. |

### Emission Frequency Analysis

Given the starter quest rewards:
- `governors_cargo`: +15 Spain. At 0.0, stays Tier 3. **No signal.**
- `smugglers_run`: +25 Pirates. If pirates at -7.5, goes to 17.5. Still Tier 3. **No signal.**
- After multiple quests, cumulative gains may cross tier boundaries.

The first tier change a player is likely to see is reaching Acquainted (25.0) with a single faction, which requires ~2 quests for that faction.

## 7. State Machines and Transitions

### Tier Transition Diagram

```
  Hostile (0) <-> Unfriendly (1) <-> Wary (2) <-> Neutral (3) <-> Acquainted (4) <-> Friendly (5) <-> Trusted (6) <-> Allied (7)
```

Transitions are bidirectional. A single `change_reputation()` call can skip multiple tiers (e.g., 0 -> 5 with a +90 change from -100).

### Tier Boundary Behavior

Tier boundaries are **inclusive at the lower end**:
- Value exactly at a threshold belongs to that tier.
- `25.0` is Tier 4 (Acquainted), not Tier 3 (Neutral).
- `-25.0` is Tier 3 (Neutral), not Tier 2 (Wary).

This means:
- Entering a tier: value increases to >= threshold.
- Leaving a tier upward: value increases to >= next threshold.
- Leaving a tier downward: value decreases to < current threshold.

### Clamping at Boundaries

- At `100.0` (MAX_REPUTATION), value cannot increase. Tier stays at 7 (Allied).
- At `-100.0` (MIN_REPUTATION), value cannot decrease. Tier stays at 0 (Hostile).
- Conflict transmission that would push below -100 is clamped. The penalty is "absorbed" by the floor.

**Worked example:** Faction at -95.0 (Hostile). Rival penalty of -10.0 applied.
- `clamp(-95.0 + (-10.0), -100.0, 100.0) = clamp(-105.0, ...) = -100.0`.
- Stored value: -100.0. No tier change (already Hostile). 5 points of penalty "lost" to clamping.

## 8. Edge Cases and Boundary Behavior

| Scenario | Behavior |
|---|---|
| Reputation exactly at tier boundary (e.g., 25.0) | Belongs to the higher tier (Acquainted, not Neutral). Inclusive lower bound. |
| Reputation changes by 0.0 | `old_value + 0.0 = old_value`. No tier change. No signal. No conflict transmission (amount not > 0). |
| Negative reputation change to own faction | `amount < 0`, so conflict transmission does not fire. Only the primary faction is affected. |
| Conflict transmission pushes rival below MIN_REPUTATION | Clamped to -100.0. Penalty partially absorbed. |
| Two tier boundaries crossed in one change | Single `reputation_changed` signal with `old_tier` and `new_tier` reflecting the full jump. Intermediate tiers are not signaled individually. |
| Unknown faction_id passed to change_reputation | `push_warning`, early return. No state change. |
| Multiple change_reputation calls in same frame | Each processes independently. Conflict transmission from the first call completes before the second call begins (synchronous). |
| Conflict transmission and direct change to same faction in one quest | If a quest grants +10 Spain and +10 England, and Spain rivals England: first call gives Spain +10 (England gets -5 from transmission), second call gives England +10 (Spain gets -5). Net: Spain +5, England +5. Order matters for tier boundary crossings. |

## 9. Data Format

### Runtime Reputation State

```
_reputation = {
  "spain": 15.0,
  "england": -7.5,
  "netherlands": 0.0,
  "pirates": -7.5
}
```

### Tier Lookup Table (Precomputed Reference)

| Value Range | Tier Index | Tier Name |
|---|---|---|
| [-100.0, -75.0) | 0 | Hostile |
| [-75.0, -50.0) | 1 | Unfriendly |
| [-50.0, -25.0) | 2 | Wary |
| [-25.0, 25.0) | 3 | Neutral |
| [25.0, 50.0) | 4 | Acquainted |
| [50.0, 75.0) | 5 | Friendly |
| [75.0, 90.0) | 6 | Trusted |
| [90.0, 100.0] | 7 | Allied |

Note: brackets indicate inclusive, parentheses indicate exclusive. The `get_tier_for_value` algorithm makes lower bounds inclusive and upper bounds exclusive (except Tier 7 which includes 100.0 since no higher tier exists).

### Future Save Format (Proposed)

```json
{
  "reputation": {
    "spain": 15.0,
    "england": -7.5,
    "netherlands": 0.0,
    "pirates": -7.5
  }
}
```

## 10. Configuration and Tuning Guide

| What to tune | Where | Impact |
|---|---|---|
| Tier thresholds | `TIER_THRESHOLDS` in `faction.gd` | Adjusts how much reputation is needed to reach each tier. Widening Neutral (increasing the gap between -25 and 25) makes it harder to leave the starting zone. |
| Tier names | `TIER_NAMES` in `faction.gd` | Pure flavor text. Must have exactly 8 entries matching TIER_THRESHOLDS count. |
| Conflict transmission rate | `CONFLICT_TRANSMISSION_RATE` in `faction_manager.gd` | Higher values (0.8-1.0) make faction choices more consequential. Lower values (0.1-0.3) allow more balanced reputations. Zero disables transmission entirely. |
| Starting reputation | `STARTING_REPUTATION` in `faction_manager.gd` | Non-zero starts can create asymmetric openings. E.g., starting at 10 Spain would make Spanish quests available sooner. |
| Reputation bounds | `MIN_REPUTATION`, `MAX_REPUTATION` | Expanding the range (e.g., -200 to 200) requires rebalancing all tier thresholds, quest reputation rewards, and price modifiers. |
| Add more tiers | `TIER_THRESHOLDS` and `TIER_NAMES` arrays | Must keep arrays the same length. Must also update `REPUTATION_PRICE_MODIFIERS` in EconomyManager (indexed by tier). |
| Per-faction transmission rates | Currently global | Could add per-Faction `transmission_rate` field for asymmetric faction dynamics (e.g., pirates more vengeful than Spain). |

## 11. Dependencies

| Dependency | Direction | Purpose |
|---|---|---|
| `Faction` (Resource) | Reads | Tier constants, tier lookup algorithm, rival lists. |
| `GameEvents` | Emits | `reputation_changed` signal on tier transitions. |
| `QuestManager` | Called by | `change_reputation()` called during quest reward granting. |
| `EconomyManager` | Consumed by | Uses tier index to look up `REPUTATION_PRICE_MODIFIERS`. |

## 12. Known Limitations and Future Work

- **No reputation decay.** Reputation values are permanent. A time-based drift toward 0 (or toward a "natural stance") would add temporal dynamics.
- **No reputation gain from trading.** Currently only quest rewards grant reputation. Trading at a faction's ports could provide small incremental reputation gains.
- **Single-hop conflict transmission.** Only direct rivals are affected. A chain reaction (rival-of-rival benefits) could create richer dynamics but would be harder to reason about.
- **No asymmetric transmission rates.** All factions use the same `CONFLICT_TRANSMISSION_RATE`. Per-faction rates would allow pirates to be more reactive than colonial powers.
- **No tier-specific events.** Crossing a tier boundary only emits a signal. There could be gameplay events: port access denied at Hostile, special quests at Allied, etc.
- **No reputation cap per source.** A single quest can grant arbitrarily large reputation changes. Diminishing returns or per-source caps could prevent reputation spikes.
- **No visual reputation history.** Players cannot see how their reputation has changed over time. A graph or history log would help with strategic planning.
- **Tier skip notifications.** If a single change jumps multiple tiers (e.g., Neutral to Friendly), only one signal fires. The UI shows the final tier but not intermediate tiers passed through.

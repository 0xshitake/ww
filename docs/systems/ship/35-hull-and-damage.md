# 35 — Hull and Damage System

## 1. Purpose and Design Intent

The hull is the ship's primary durability resource, divided into four directional sections (bow, port, starboard, stern). Sectional damage creates tactical asymmetry: a ship with a destroyed bow section but healthy stern is still afloat but structurally compromised. This model supports future directional combat (broadside vs. bow-rake) while keeping the current implementation simple -- all sections contribute equally to overall hull percentage, and total destruction of any combination of sections does not sink the ship outright (sinking is not yet implemented).

Damage sources in the current build are limited to storms (random section, random magnitude). The system is designed so that future damage sources (combat, reef collisions, ramming) can call the same `apply_damage()` interface without modification.

## 2. Source Files

| File | Role |
|------|------|
| `systems/ship/ship_manager.gd` | Owns `hull_sections` dictionary, `section_max`, all damage/repair methods, storm handler |
| `systems/game_events.gd` | Declares `ship_damaged` and `ship_repaired` signals |
| `scenes/ui/ship_status.gd` | Reads `get_hull_percentage()`, subscribes to damage/repair signals for flash feedback |
| `scenes/ui/crew_panel.gd` | Reads per-section HP for detailed hull display, hosts per-section repair buttons |

## 3. State Variables

| Name | Type | Range | Default | Location |
|------|------|-------|---------|----------|
| `hull_sections` | Dictionary (String -> float) | Each value 0.0 to `section_max` | All values = `section_max` | ShipManager |
| `section_max` | float | > 0.0 (derived from ship type) | `hull_max / 4.0` | ShipManager |
| `hull_sections["bow"]` | float | 0.0 to `section_max` | `section_max` | ShipManager |
| `hull_sections["port"]` | float | 0.0 to `section_max` | `section_max` | ShipManager |
| `hull_sections["starboard"]` | float | 0.0 to `section_max` | `section_max` | ShipManager |
| `hull_sections["stern"]` | float | 0.0 to `section_max` | `section_max` | ShipManager |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|------|-------|------|-----------|
| Section count | 4 | sections | Matches cardinal ship directions (bow/port/starboard/stern) |
| Storm hull damage min | 10.0 | HP | Low end of storm severity; survivable but not ignorable |
| Storm hull damage max | 25.0 | HP | High end; a Sloop section_max is 25.0 so one bad storm can destroy a section |
| HUD color threshold (green) | > 60% | hull % | Visual comfort zone |
| HUD color threshold (yellow) | > 30% | hull % | Warning zone |
| HUD color threshold (red) | <= 30% | hull % | Danger zone |

## 5. Formulas and Algorithms

### Section maximum

```
section_max = hull_max / 4.0
```

`switch_ship()` resets all hull sections to full, restores `sail_condition` to 100%, and resets all timers (`_morale_timer`, `_starvation_timer`, `_starvation_morale_timer`) to 0.0, ensuring a clean state when the player changes ship type.

**Worked example -- Sloop:**
```
hull_max = 100.0
section_max = 100.0 / 4.0 = 25.0
Each section starts at 25.0 HP.
```

**Worked example -- Frigate:**
```
hull_max = 300.0
section_max = 300.0 / 4.0 = 75.0
Each section starts at 75.0 HP.
```

### apply_damage(section, amount)

```
amount = max(amount, 0.0)                                 # Guard against negative values
actual = min(amount, hull_sections[section])
hull_sections[section] = max(hull_sections[section] - actual, 0.0)
emit ship_damaged(section, actual)
```

Negative amounts are clamped to 0.0 at the top of the method, preventing accidental healing via negative damage. The `actual` variable prevents over-subtraction. If a section has 10 HP remaining and takes 25 damage, `actual` = 10 and the section goes to 0.0, not -15.

**Worked example:**
```
Sloop, section_max = 25.0
bow = 25.0
apply_damage("bow", 18.0)
  actual = min(18.0, 25.0) = 18.0
  bow = max(25.0 - 18.0, 0.0) = 7.0
  emit ship_damaged("bow", 18.0)

apply_damage("bow", 15.0)
  actual = min(15.0, 7.0) = 7.0
  bow = max(7.0 - 7.0, 0.0) = 0.0
  emit ship_damaged("bow", 7.0)    # actual capped at remaining HP
```

### Total hull and hull percentage

```
total_hull = bow + port + starboard + stern
total_hull_max = section_max * 4.0
hull_percentage = (total_hull / total_hull_max) * 100.0
```

**Worked example -- Brigantine after storm:**
```
section_max = 45.0  (180.0 / 4.0)
bow = 45.0, port = 30.0, starboard = 45.0, stern = 45.0
total_hull = 45.0 + 30.0 + 45.0 + 45.0 = 165.0
total_hull_max = 45.0 * 4.0 = 180.0
hull_percentage = (165.0 / 180.0) * 100.0 = 91.67%
```

### Storm damage

When `weather_event_started("storm")` fires and `is_docked == false`:

```
target_section = hull_sections.keys()[ randi_range(0, 3) ]   # uniform random
hull_damage = randf_range(10.0, 25.0)
apply_damage(target_section, hull_damage)

sail_damage = randf_range(5.0, 15.0)
apply_sail_damage(sail_damage)
```

**Worked example -- Sloop in storm:**
```
section_max = 25.0, all sections full
RNG picks section index 2 → "starboard"
RNG picks hull_damage = 17.3
apply_damage("starboard", 17.3) → starboard = 7.7
RNG picks sail_damage = 11.2
sail_condition = 100.0 - 11.2 = 88.8%
```

## 6. Signal Contract

### Emits

| Signal | Parameters | When |
|--------|------------|------|
| `GameEvents.ship_damaged` | `section: String, amount: float` | After `apply_damage()` reduces a hull section's HP (`section` = "bow"/"port"/"starboard"/"stern"), or after `apply_sail_damage()` reduces sail condition (`section` = "sails"). `amount` is the actual damage dealt (may be less than requested if the section/sails were near zero). |
| `GameEvents.ship_repaired` | `section: String, amount: float` | After `repair_section()` restores HP to a section, or `repair_sails()` restores sail condition. `amount` is the value restored. |

### Subscribes

| Signal | Handler | Effect |
|--------|---------|--------|
| `GameEvents.weather_event_started` | `_on_weather_event_started(event_type)` | If `event_type == "storm"` and not docked, applies random hull and sail damage. |
| `GameEvents.player_docked` | `_on_player_docked(port_id)` | Sets `is_docked = true`, stores `docked_port_id`. Prevents storm damage while docked. |
| `GameEvents.player_departed` | `_on_player_departed(port_id)` | Sets `is_docked = false`, clears `docked_port_id`. Re-enables storm damage. |

## 7. State Machines and Transitions

The hull system does not use a formal state machine. Each section is a continuous float value clamped to [0.0, section_max]. However, the HUD applies visual thresholds:

```
Section condition:
  HP > 60% of section_max  →  Green (healthy)
  HP > 30% of section_max  →  Yellow (damaged)
  HP <= 30% of section_max →  Red (critical)
```

Overall hull percentage drives a separate color scheme on the hull bar in ship_status.gd using the same breakpoints.

## 8. Edge Cases and Boundary Behavior

| Scenario | Behavior |
|----------|----------|
| Damage exceeds remaining section HP | `actual` is clamped to remaining HP; section goes to 0.0; emitted `amount` reflects the actual damage dealt, not the requested amount. |
| Unknown section name passed to `apply_damage()` | `push_warning()` and return with no effect. |
| Storm fires while docked | No damage applied (guarded by `is_docked` check in `_on_weather_event_started`). |
| All four sections at 0.0 (0% hull) | Ship continues operating. There is no sinking or destruction mechanic yet. `hull_percentage` returns 0.0. |
| `hull_max` is 0.0 (impossible in practice) | `get_hull_percentage()` returns 0.0 due to the `max_hull <= 0.0` guard. |
| Negative damage amount | Both `apply_damage()` and `apply_sail_damage()` clamp the amount to `maxf(amount, 0.0)` at the top, so negative values are treated as zero damage. No HP change occurs and no signal is emitted (since `actual` would be 0.0). |

## 9. Data Format

Hull sections are stored as a plain Dictionary in ShipManager's instance state. There is no persistence layer yet.

```gdscript
hull_sections: Dictionary = {
    "bow": float,        # 0.0 to section_max
    "port": float,       # 0.0 to section_max
    "starboard": float,  # 0.0 to section_max
    "stern": float,      # 0.0 to section_max
}
```

String keys are lowercase. UI code calls `.capitalize()` for display (e.g., "bow" becomes "Bow").

## 10. Configuration and Tuning Guide

| Parameter | Where to Change | Effect of Increase | Effect of Decrease |
|-----------|-----------------|--------------------|--------------------|
| `hull_max` per ship type | `_define_ship_types()` in ship_manager.gd | Each section gets more HP; ship is tankier. | Less HP per section; ship is more fragile. |
| Storm damage range (10-25) | `_on_weather_event_started()` hardcoded | Storms are deadlier. A Sloop section (25 HP) can be one-shot at the upper bound. | Storms become a minor nuisance. |
| Section count (4) | `hull_sections` dictionary keys | Adding sections (e.g., "keel") dilutes damage across more segments and reduces `section_max`. Requires UI changes. | Fewer sections means coarser damage granularity. |
| HUD color thresholds (60/30) | `_update_display()` in ship_status.gd and `_refresh_hull_sections()` in crew_panel.gd | Higher thresholds make the HUD turn yellow/red sooner. | Lower thresholds delay visual warnings. |

## 11. Dependencies

| Dependency | Direction | Nature |
|------------|-----------|--------|
| ShipStats (Resource) | ShipManager reads `hull_max` | `section_max` is derived from `hull_max` during `switch_ship()`. |
| GameEvents (autoload) | ShipManager emits/subscribes | Signal bus for damage/repair/weather events. |
| EconomyManager (autoload) | ShipManager reads `gold` via property | Repair costs are paid through the gold property which delegates to EconomyManager. |
| ship_status.gd (UI) | Reads ShipManager state | Polls `get_hull_percentage()` every frame; subscribes to `ship_damaged`/`ship_repaired` for flash effects. |
| crew_panel.gd (UI) | Reads ShipManager state | Polls per-section HP for detailed display; hosts repair buttons that call `repair_section()`. |

## 12. Known Limitations and Future Work

- **No sinking mechanic.** A ship at 0% hull continues sailing. A future implementation should trigger a game-over or lifeboat sequence when total hull reaches zero.
- **No directional damage source.** Storm damage picks a random section. Future combat should calculate which section faces the attacker based on relative heading.
- **No damage-over-time effects.** There is no hull leak mechanic where a damaged section slowly worsens (e.g., taking on water). This would add depth to the repair decision.
- **No per-section repair priority.** The UI exposes individual section repair buttons, but there is no "repair all" convenience action.
- **No hull condition effect on gameplay.** Low hull has no mechanical consequence (no speed penalty, no crew morale impact). Future work could tie hull percentage to morale decay or movement penalties.

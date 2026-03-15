# Wind & Weather Systems

## Global Wind Belts
- **Doldrums (ITCZ):** 5°N-5°S, near-zero wind, calms, sudden squalls
- **Trade Winds:** 5-30° both hemispheres, NE/SE, steady 10-25 knots — the highway system
- **Horse Latitudes:** ~30°N/S, light variable winds, calms
- **Prevailing Westerlies:** 30-60°, stronger, variable, associated with storms
- **Roaring Forties/Fifties:** 40-60°S, continuous westerly gales, extreme seas

## Monsoons (Indian Ocean)
- **SW Monsoon (May-Sep):** blows toward India/SE Asia, heavy rain
- **NE Monsoon (Nov-Mar):** reverses, drier, lighter
- Creates hard seasonal gates — miss the window, wait months

## Speed Model (5-Zone)
Wind angle → speed multiplier per ship class (square-rig vs fore-and-aft). See ship-mechanics.md for table.

## Weather Events

| Event | Duration | Effect |
|-------|----------|--------|
| Squall | 1-3 turns | Moderate damage risk, speed boost if running |
| Gale | Hours/days | Reduced sail, crew fatigue, mast risk |
| Hurricane | 1-5 days | Dismasting, flooding, possible total loss |
| Fog | Variable | Reduced visibility, grounding risk near coast |
| Calm | d4+2 days | No movement, provision drain, morale drop |

All hazardous weather telegraphed 2-5 turns ahead (cloud buildup, barometric indicators).

## Visual Representation
- **HUD wind rose:** Permanent corner element, animated arrow, color-coded strength
- **On-map:** Animated particle streams drifting in wind direction
- **Ship sails:** Visually reflect sailing state (billowed, luffing, furled)
- **Weather zones:** Color overlays (hazy doldrums, dark storm, bright trades)
- **Ship performance gauge:** Current speed vs theoretical max, color-coded by point of sail

## Seasonal Implementation
Use fixed calendar seasons (reliable, plan-able) + short-term local variability layered on top. 12-month in-game calendar. Hurricane season, monsoon reversal, winter gales are scheduled, not procedural.

## Key Design Principles
- Wind creates decisions, not just constraints
- Safe route vs fast route is the core tradeoff
- Weather gauge (upwind position) gives combat initiative
- Calms are resource emergencies, not just speed penalties
- Expert players plan around the wind atlas
- New players understand "with wind = fast, against = slow" immediately

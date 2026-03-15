# Audio & Sound Design

## Layered Ambience Stack

| Layer | Sound | Control |
|-------|-------|---------|
| Base | Open ocean tone | Always at sea |
| Water | Wave intensity | Weather state |
| Weather | Wind | Weather intensity |
| Biological | Seabirds, whale calls | Region biome |
| Vessel | Hull creak, rigging | Ship speed/state |
| Distance | Port bells, cannon fire | Proximity |

Use `AudioStreamRandomizer` with 3-6 variants for all repeating sounds. Critical for creaks, birds, wave impacts.

## Music State Machine
States: OCEAN_CALM, OCEAN_STORM, APPROACHING_PORT, IN_PORT, TRADING, COMBAT, DISCOVERY, NIGHT_SAILING

Use `AudioStreamInteractive` for transitions at phrase boundaries. All music composed at compatible tempos.

Transition flow: exploration → approaching port stinger → port theme → trade music → back to port → departure → exploration.

## Sea Shanties as Transition Markers
- Capstan shanties: anchoring/departure sequences
- Halyard shanties: sail-setting
- Forecastle shanties: port ambience, idle moments
- Use as sonic bridges between game states (4-8 bars)

## Period Instruments
Fiddle, recorder, baroque guitar, concertina, tin whistle, bodhrán, fife, harpsichord (ports only). Avoid full orchestra for calm themes. Solo instruments define identity cheaply.

## Adaptive Audio
- **Weather:** `storm_layer_volume = lerp(-60, 0, weather_intensity)`
- **Night:** LowPassFilter on ambience bus, cutoff animated via Tween
- **Regions:** distinct ambient identity per ocean zone
- All transitions via Tween, 5-15 second duration

## Audio Bus Architecture
```
Master
├── Music (Exploration / Port / Combat sub-buses)
├── Ambience (Ocean / Weather / Port_Ambience)
├── SFX (Ship / World)
└── UI (no effects — always clear)
```

## SFX Priority
1. Ship movement (wake, creak, sail) — plays constantly
2. Port ambience bed
3. Ocean ambience layers
4. UI sounds (parchment, coins, quill)
5. Combat sounds
6. Anchor sequence

## UI Sounds (Diegetic Feel)
- Menu open/close: parchment unfurl/roll
- Button: coin clink / wooden tap
- Trade confirm: coin pour
- Quest accepted: solo horn fanfare
- Discovery: ascending 4-note motif
- Map: paper fold/unfold

## Implementation Order
1. **Phase 1 (Pre-Alpha):** Architecture only — bus setup, state machine, randomizer pools with CC0 placeholder assets
2. **Phase 2 (Alpha):** Core SFX — ship movement, port ambience, ocean layers, UI sounds
3. **Phase 3 (Beta):** Music — one exploration theme, one port theme, combat music, transition stingers
4. **Phase 4 (Polish):** Shanties, regional variants, night/fog, full weather audio, mix pass

## Key Principle
Trust silence. Following Sunless Sea: long stretches of ambient soundscape without music. Music punctuates events, doesn't annotate gameplay continuously. The contrast is what makes music moments powerful.

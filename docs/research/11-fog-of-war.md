# Fog of War & Map Revelation

## Three-Tier State Model
1. **Unexplored:** Never seen. Dark indigo animated water (not pure black).
2. **Explored (Shroud):** Previously visited. 30-40% brightness, desaturated. Terrain visible, dynamic entities hidden.
3. **Visible:** Within vision range. Full brightness, full detail.

Optional 4th state: **Charted but not visited** (from purchased charts).

## Implementation: Shader-Based (Recommended)
- Each cell's visibility written to a texture (R = visible, G = explored)
- Terrain shader reads texture: `lerp(0.25, 1.0, visibility)` for darkening
- Smooth transitions via float increment/decrement (255 units/sec)
- Fog edges: noise displacement on UVs for organic mist feel
- Single texture write per frame, scales to any map size

## Vision Calculation: Dijkstra Flood Fill
- Vision propagates outward to max range
- Cost = distance + neighbor elevation
- High terrain blocks vision behind it

Vision range modifiers:
- Base ship: 6 tiles
- Crow's nest upgrade: +2
- Storm: -3
- Night: -2
- Fog bank tile: blocks entirely

## Cartography as Game Mechanic
- **Buy charts** at ports: reveals coastlines at 40% opacity, possible inaccuracies
- **Sell charts:** player sells completed atlas sections for gold
- **Chart accuracy:** charted tiles shown in sepia/parchment; personally explored in full color
- **Map completeness:** track per-region percentage as progression
- **Inaccurate charts:** reef in wrong position, missing ports — firsthand exploration more valuable

## Making Revelation Rewarding
- One notable discovery per 10-15 tiles of new ocean
- Trailing coastlines/island chains as visual hooks into fog
- Audio cue on first sight of named location
- Named unexplored regions ("The Howling Shallows")
- Two-phase reveal: coastline first, then detailed features

## Minimap & World Map
- Minimap: real-time corner display, explored terrain at reduced scale
- World map: "painted chart" aesthetic, not zoomed-out game world
- Player annotations (pins, notes) on world map
- Consistent fog state between all views

## Performance
- 1000x1000 map → 1MB fog texture (trivial)
- Chunk dirty flags (32x32): only update changed chunks
- Recalculate vision on move events, not per frame
- LOD: reduce fog texture resolution at world-map zoom

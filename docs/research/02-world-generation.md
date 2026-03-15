# Procedural World Generation

## Map Representation
- **Hex grid** preferred for isometric naval (6 neighbors, no diagonal ambiguity)
- Store in axial coordinates (q, r); derive cube coords for distances
- Generate visual coastlines with Voronoi/noise, snap to hex grid for gameplay

## Noise Functions

### Octave Stacking (fBm)
```
elevation = sum of: noise(x*freq, y*freq) * amplitude
  frequency *= lacunarity (2.0)
  amplitude *= persistence (0.5)
  6-8 octaves typical
```

### Domain Warping (Key Technique)
```
warp1 = fbm(p + offset_A)
warp2 = fbm(p + warp1 + offset_B)
elevation = fbm(p + warp2)
```
Creates organic coves, peninsulas, fjords without manual authoring.

### Ridge Noise
`ridged = 2 * (0.5 - abs(0.5 - raw_noise))` — creates island mountain spines.

## Archipelago Generation
- **Multiple radial gradients** at Poisson-disc seed positions
- **Worley F2-F1 thresholding** creates arc-shaped island clusters
- **Flood-fill** labels connected land; remove regions below minimum tile count

## Biome/Climate Zones
Map latitude to temperature bands (Arctic → Temperate → Subtropical → Tropical → Equatorial). Blend with Perlin noise for irregular boundaries. Ocean types: tropical warm, temperate cold current, arctic ice field.

## Port Placement
Score coastal tiles by: deep water adjacency, shelter (bay/inlet), river mouth, low elevation, minimum spacing. Use weighted reservoir sampling + Poisson-disc separation.

## Trade Lane Generation
1. Assign sea tiles movement cost (wind, hazards, port distance)
2. Run Dijkstra from each port
3. Extract top-K paths between all port pairs
4. Threshold by usage count = main trade lanes

Wind-influenced routing: with-wind cost 0.5-0.7x, against-wind 2.0-3.5x. Historical routes emerge naturally.

## Generation Pipeline
1. Place 4-8 region archetypes on macro Voronoi grid
2. Domain-warped fBm heightmap per region
3. Island cleanup (flood-fill, remove tiny islands)
4. Elevation refinement + mountain spines
5. Biome assignment (latitude × moisture lookup)
6. River generation (downhill trace)
7. Port placement (scored coastal tiles)
8. Trade lane derivation (wind-modified Dijkstra)
9. Faction assignment (Voronoi of port positions)
10. Procedural state seeding (wealth, goods, patrols)

## Handcraft vs. Procedural Balance
- **Handcraft:** Regional structure, story locations, port names/culture, trade good categories
- **Procedural:** Minor island positions, faction state, treasure caches, weather patterns, ship encounters
- **Template + fill:** 5-10 region archetypes (TROPICAL_ARCHIPELAGO, TEMPERATE_COASTAL, ARCTIC_PASSAGE, etc.) with parameter ranges

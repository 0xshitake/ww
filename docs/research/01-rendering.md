# 2D Rendering in Godot 4 (Top-Down)

> Updated: switched from isometric to top-down. This dramatically simplifies
> rendering — no Y-sort issues, no coordinate transforms, standard square tiles.

## What Changes from Isometric

| Concern | Isometric | Top-Down |
|---------|-----------|----------|
| Tile shape | Diamond (128x64) | Square (64x64 or 128x128) |
| Sorting | Y-sort required on interactive layers | z_index alone handles draw order |
| Input mapping | Requires 45° rotation transform | Direct — screen axes = world axes |
| Tall objects | Must split base/top sprites | Just use z_index |
| Art angles | Assets drawn at ~30° angle | One top-down angle per asset |
| Coordinate conversion | `local_to_map` with iso math | `local_to_map` with simple grid |

## TileMapLayer Setup (Top-Down)
```
TileSet:
  tile_shape = TILE_SHAPE_SQUARE (default)
  tile_size = Vector2i(64, 64)  # or 128x128 for detail
```

No special layout or offset needed. Everything just works.

## Scene Structure
```
World (Node2D)
├── TileMapLayer "deep_ocean"      (z_index = -3)
├── TileMapLayer "shallow_water"   (z_index = -2)
├── TileMapLayer "coastline"       (z_index = -1)
├── TileMapLayer "land"            (z_index = 0)
├── TileMapLayer "land_features"   (z_index = 1)
├── Ships (Node2D)
│   ├── PlayerShip (z_index = 5)
│   └── EnemyShips
├── TileMapLayer "port_structures" (z_index = 2)
├── TileMapLayer "fog_of_war"      (z_index = 20)
└── CanvasLayer (HUD/UI)
```

No y_sort_enabled needed anywhere. z_index handles all layering.

## Camera System
```gdscript
camera.zoom = Vector2(2.0, 2.0)
camera.position_smoothing_enabled = true
camera.position_smoothing_speed = 6.0
camera.limit_left = 0
camera.limit_right = map_width_pixels
camera.limit_top = 0
camera.limit_bottom = map_height_pixels
```

Zoom-to-cursor for strategy feel:
```gdscript
func _unhandled_input(event):
    if event is InputEventMouseButton:
        if event.button_index == MOUSE_BUTTON_WHEEL_UP:
            camera.zoom = (camera.zoom * 1.1).clampf(0.5, 4.0) * Vector2.ONE
        elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
            camera.zoom = (camera.zoom * 0.9).clampf(0.5, 4.0) * Vector2.ONE
```

## Large Map Performance

### Quadrant Batching (Free in Top-Down)
`rendering_quadrant_size = 32` groups tiles into batched draw calls. In top-down this works on ALL layers (no Y-sort to disable it). Major performance win over isometric.

### Chunk Streaming (Maps > 500x500)
Same approach as isometric: load/unload 32x32 tile chunks around camera. But simpler because no iso coordinate math.

### MultiMeshInstance2D for Ocean
Single draw call for thousands of ocean tiles + shader-based wave animation. Even more effective in top-down since tiles are uniform squares.

## Art Style Considerations
Top-down naval games can look great with:
- **Painted/illustrated style** (Sunless Sea's dark atmospheric look)
- **Clean vector-like** (Windward's bright, readable approach)
- **Pixel art** (retro, low production cost, Godot's nearest-filter mode)
- **Stylized cartographic** (the map IS the game world — parchment textures, illustrated coastlines)

The cartographic style is particularly compelling: the game world looks like a naval chart come to life. This reinforces the exploration/discovery theme and reduces the need for detailed 3D-like art.

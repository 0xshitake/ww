class_name WindZone
extends Resource
## Wind zone data. Defines base wind characteristics for a latitude band.
## Zones are determined by map Y coordinate (latitude), not tile custom data.

## Display name for this wind zone (e.g., "Trade Winds", "Doldrums")
@export var zone_name: String = ""

## Base wind direction in radians. 0 = East, PI/2 = South, PI = West, -PI/2 = North
@export var base_direction: float = 0.0

## How much the wind direction can vary from base (radians)
@export var direction_variance: float = 0.3

## Base wind strength in knots
@export var base_strength: float = 12.0

## How much strength can vary from base (knots)
@export var strength_variance: float = 4.0

## Y coordinate range (in tile coordinates) where this zone applies
## min_latitude is the top (more negative Y = further north)
@export var min_latitude: int = -128
@export var max_latitude: int = 127

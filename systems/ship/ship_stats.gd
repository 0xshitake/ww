class_name ShipStats
extends Resource
## Defines a ship type's base statistics.
## Instances are created as .tres resources or in code.

@export var ship_type: String
@export var max_speed: float
@export var acceleration: float
@export var turn_speed: float
@export var cargo_capacity: int  # tons
@export var hull_max: float
@export var crew_capacity: int
@export var description: String

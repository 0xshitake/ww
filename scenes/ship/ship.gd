extends CharacterBody2D

@export var max_speed: float = 200.0
@export var acceleration: float = 80.0
@export var friction: float = 40.0
@export var drag_coefficient: float = 0.02
@export var turn_speed: float = 1.2

var current_speed: float = 0.0
var angular_velocity: float = 0.0

# Wind stub — Team 2 replaces with real wind system
var wind_direction: float = 0.0   # radians, 0 = East
var wind_strength: float = 10.0   # knots (no gameplay effect yet)

var _last_cell: Vector2i = Vector2i(999999, 999999)
var _terrain: TileMapLayer

const MAP_BOUND: float = 8192.0

func _ready() -> void:
	add_to_group("ship")
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING

func _physics_process(delta: float) -> void:
	var throttle := Input.get_axis("ui_down", "ui_up")
	var steer := Input.get_axis("ui_left", "ui_right")

	# Throttle: accelerate along ship's forward axis
	current_speed += throttle * acceleration * delta
	current_speed = clampf(current_speed, -max_speed * 0.3, max_speed)

	# Water drag: linear + quadratic
	var drag := (friction + drag_coefficient * absf(current_speed)) * delta
	current_speed = move_toward(current_speed, 0.0, drag)

	# Turning: faster at speed, sluggish when slow
	var speed_factor := clampf(absf(current_speed) / max_speed, 0.05, 1.0)
	var effective_turn := turn_speed * speed_factor
	angular_velocity = lerpf(angular_velocity, steer * effective_turn, 3.0 * delta)
	rotation += angular_velocity * delta

	# Velocity along forward axis (ships don't strafe)
	velocity = -transform.y * current_speed
	move_and_slide()

	# Keep ship inside map bounds
	global_position.x = clampf(global_position.x, -MAP_BOUND, MAP_BOUND)
	global_position.y = clampf(global_position.y, -MAP_BOUND, MAP_BOUND)

	# Camera lookahead offset
	var cam := $Camera2D as Camera2D
	if cam:
		var lookahead := velocity.normalized() * 40.0
		cam.offset = cam.offset.lerp(lookahead, 2.0 * delta)

	# Emit player_moved on cell change
	if not _terrain:
		_terrain = get_node_or_null("../Terrain")
	if _terrain:
		var cell := _terrain.local_to_map(global_position)
		if cell != _last_cell:
			_last_cell = cell
			GameEvents.player_moved.emit(global_position, cell)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var cam := $Camera2D as Camera2D
		if not cam:
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			var z := clampf(cam.zoom.x * 1.1, 0.5, 4.0)
			cam.zoom = Vector2(z, z)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			var z := clampf(cam.zoom.x * 0.9, 0.5, 4.0)
			cam.zoom = Vector2(z, z)

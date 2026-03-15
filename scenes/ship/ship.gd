extends CharacterBody2D

@export var max_speed: float = 200.0
@export var acceleration: float = 80.0
@export var friction: float = 40.0
@export var drag_coefficient: float = 0.02
@export var turn_speed: float = 1.2

var current_speed: float = 0.0
var angular_velocity: float = 0.0

# Wind state — updated by WindManager via GameEvents.wind_changed
var wind_direction: float = 0.0   # radians, 0 = East
var wind_strength: float = 10.0   # knots

# Points-of-sail speed modifier (0.0 to 1.3 based on wind angle)
var speed_modifier: float = 1.0

var _last_cell: Vector2i = Vector2i(999999, 999999)
var _terrain: TileMapLayer

# Wake trail
var _wake_trail: Line2D
var _last_wake_pos: Vector2 = Vector2.ZERO
const WAKE_MIN_DISTANCE: float = 8.0
const WAKE_MAX_POINTS: int = 40

var map_bound: float = 8192.0  # Set by WorldGenerator after generation

func _ready() -> void:
	add_to_group("ship")
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING

	# Subscribe to wind changes from WindManager
	GameEvents.wind_changed.connect(_on_wind_changed)

	# Create wake trail as child with top_level so it doesn't rotate with ship
	_setup_wake_trail()

func _physics_process(delta: float) -> void:
	var throttle := Input.get_axis("ui_down", "ui_up")
	var steer := Input.get_axis("ui_left", "ui_right")

	# Calculate points-of-sail modifier based on wind angle vs heading
	speed_modifier = _calculate_point_of_sail()

	# Throttle: accelerate along ship's forward axis, modulated by wind
	# Minimum 10% thrust even in irons so the player can always maneuver out
	var effective_modifier := maxf(speed_modifier, 0.1) if throttle > 0.0 else speed_modifier
	var wind_accel := acceleration * effective_modifier
	current_speed += throttle * wind_accel * delta

	# Max speed is also affected by wind: strong wind + good angle = faster
	var wind_speed_bonus := remap(wind_strength, 0.0, 30.0, 0.3, 1.0)
	var effective_max := max_speed * effective_modifier * wind_speed_bonus
	effective_max = clampf(effective_max, max_speed * 0.08, max_speed * 1.3)
	current_speed = clampf(current_speed, -max_speed * 0.3, effective_max)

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
	global_position.x = clampf(global_position.x, -map_bound, map_bound)
	global_position.y = clampf(global_position.y, -map_bound, map_bound)

	# Camera lookahead offset
	var cam := $Camera2D as Camera2D
	if cam:
		var lookahead := velocity.normalized() * 40.0
		cam.offset = cam.offset.lerp(lookahead, 2.0 * delta)

	# Update wake trail
	_update_wake_trail()

	# Emit player_moved on cell change
	if not _terrain:
		_terrain = get_node_or_null("../Terrain")
	if _terrain:
		var cell := _terrain.local_to_map(global_position)
		if cell != _last_cell:
			_last_cell = cell
			GameEvents.player_moved.emit(global_position, cell)


## Calculate the points-of-sail speed modifier.
## The angle between ship heading and wind direction determines sailing efficiency.
## Returns a multiplier from 0.0 (stalled) to 1.3 (optimal broad reach).
func _calculate_point_of_sail() -> float:
	# Ship's forward direction (heading). In Godot 2D, rotation 0 = right,
	# but ship faces -Y (up). So heading = rotation - PI/2.
	var heading := rotation - PI / 2.0

	# Angle between wind direction and ship heading
	# We want the angle the wind makes relative to the ship's bow
	var relative_angle := absf(angle_difference(heading, wind_direction))

	# relative_angle is 0 to PI (0 to 180 degrees)
	var degrees := rad_to_deg(relative_angle)

	# Points of sail speed multiplier curve:
	# 0-15 deg  (in irons):     0.0 (stalled, sailing directly into wind)
	# 15-45 deg (close-hauled): 0.3-0.5 (linear ramp)
	# 45-90 deg (close/beam reach): 0.6-0.9 (increasing)
	# 90-135 deg (broad reach):  1.0-1.3 (FASTEST, peak around 110 deg)
	# 135-180 deg (running):     0.9-0.7 (slower than broad reach)

	if degrees < 15.0:
		# In irons - stalled
		return 0.0
	elif degrees < 45.0:
		# Close-hauled: ramp from 0.3 to 0.5
		var t := (degrees - 15.0) / 30.0
		return lerpf(0.3, 0.5, t)
	elif degrees < 90.0:
		# Close reach to beam reach: ramp from 0.6 to 0.9
		var t := (degrees - 45.0) / 45.0
		return lerpf(0.6, 0.9, t)
	elif degrees < 135.0:
		# Broad reach: ramp from 1.0 to 1.3, peak around 110 deg
		# Use a curve that peaks at t=0.44 (about 110 degrees)
		var t := (degrees - 90.0) / 45.0
		var peak_t := 0.44
		var curve := 1.0 - ((t - peak_t) * (t - peak_t)) / (peak_t * peak_t + (1.0 - peak_t) * (1.0 - peak_t))
		return lerpf(1.0, 1.3, curve)
	else:
		# Running: ramp from 0.9 down to 0.7
		var t := (degrees - 135.0) / 45.0
		return lerpf(0.9, 0.7, t)


func _on_wind_changed(direction: float, strength: float) -> void:
	wind_direction = direction
	wind_strength = strength


# --- Wake Trail ---

func _setup_wake_trail() -> void:
	_wake_trail = Line2D.new()
	_wake_trail.top_level = true  # Don't inherit ship rotation/transform
	_wake_trail.z_index = 3  # Below ship (z_index 5) but above terrain
	_wake_trail.width = 6.0
	_wake_trail.default_color = Color(0.6, 0.75, 0.9, 0.5)
	_wake_trail.joint_mode = Line2D.LINE_JOINT_ROUND
	_wake_trail.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_wake_trail.end_cap_mode = Line2D.LINE_CAP_ROUND

	# Width curve: starts wider (near ship), tapers to nothing
	var width_curve := Curve.new()
	width_curve.add_point(Vector2(0.0, 1.0))   # newest point (near ship): full width
	width_curve.add_point(Vector2(0.5, 0.5))   # midway: half width
	width_curve.add_point(Vector2(1.0, 0.0))   # oldest point: zero width
	_wake_trail.width_curve = width_curve

	# Color gradient: fades from visible to transparent
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.6, 0.75, 0.9, 0.5))  # newest: visible
	gradient.set_color(1, Color(0.6, 0.75, 0.9, 0.0))  # oldest: transparent
	_wake_trail.gradient = gradient

	add_child(_wake_trail)
	_last_wake_pos = global_position


func _update_wake_trail() -> void:
	if not _wake_trail:
		return

	# Only add points when the ship has moved enough
	var dist := global_position.distance_to(_last_wake_pos)
	if dist >= WAKE_MIN_DISTANCE and absf(current_speed) > 5.0:
		# Insert at front (index 0 = newest = near the ship)
		_wake_trail.add_point(global_position, 0)
		_last_wake_pos = global_position

		# Remove oldest points beyond max
		while _wake_trail.get_point_count() > WAKE_MAX_POINTS:
			_wake_trail.remove_point(_wake_trail.get_point_count() - 1)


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

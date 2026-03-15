extends Node
## Global wind state manager. Registered as autoload.
## Provides wind direction/strength that changes gradually over time.
## Defines latitude-based wind zones (trade winds, westerlies, doldrums).
## Handles weather events (storms, calms, fog).

# --- Wind State ---
## Current global wind direction in radians. 0 = East, PI/2 = South.
var wind_direction: float = 0.0
## Current global wind strength in knots (0-30).
var wind_strength: float = 12.0

# --- Wind Zones ---
## Latitude-based wind zones. Index 0 = northernmost.
var wind_zones: Array[WindZone] = []

# --- Internal State ---
var _noise: FastNoiseLite
var _time_elapsed: float = 0.0
var _current_zone: WindZone
var _target_direction: float = 0.0
var _target_strength: float = 12.0

# Direction change smoothing speed (radians per second toward target)
const DIRECTION_SMOOTH_SPEED: float = 0.15
# Strength change smoothing speed (knots per second toward target)
const STRENGTH_SMOOTH_SPEED: float = 1.5
# How often we sample noise for new targets (seconds per noise cycle)
const NOISE_TIME_SCALE: float = 0.02

# --- Weather Event State ---
var _active_weather: String = ""  # "", "storm", "calm", "fog"
var _weather_timer: float = 0.0
var _weather_duration: float = 0.0
var _next_weather_timer: float = 0.0
var _pre_event_strength: float = 12.0
var _pre_event_direction: float = 0.0

# Weather event timing
const MIN_EVENT_INTERVAL: float = 60.0
const MAX_EVENT_INTERVAL: float = 180.0
const MIN_EVENT_DURATION: float = 15.0
const MAX_EVENT_DURATION: float = 45.0

# --- Weather Visual Overlay ---
var _weather_overlay: ColorRect
var _canvas_layer: CanvasLayer


func _ready() -> void:
	_setup_noise()
	_setup_wind_zones()
	_setup_weather_overlay()

	# Set initial wind from noise
	_current_zone = wind_zones[2]  # Default to trade winds (middle zone)
	_target_direction = _current_zone.base_direction
	_target_strength = _current_zone.base_strength
	wind_direction = _target_direction
	wind_strength = _target_strength

	# Schedule first weather event
	_next_weather_timer = randf_range(MIN_EVENT_INTERVAL, MAX_EVENT_INTERVAL)

	# Subscribe to player movement to update wind zone
	GameEvents.player_moved.connect(_on_player_moved)

	# Emit initial wind state
	GameEvents.wind_changed.emit(wind_direction, wind_strength)


func _process(delta: float) -> void:
	_time_elapsed += delta

	# Update wind targets from noise (gradual drift)
	_update_wind_targets()

	# Handle active weather events
	if _active_weather != "":
		_process_active_weather(delta)
	else:
		# Smooth wind toward targets
		_smooth_wind(delta)
		# Weather event timer
		_next_weather_timer -= delta
		if _next_weather_timer <= 0.0:
			_trigger_random_weather()

	# Emit signal when wind changes meaningfully
	GameEvents.wind_changed.emit(wind_direction, wind_strength)


func _setup_noise() -> void:
	_noise = FastNoiseLite.new()
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.5
	_noise.fractal_octaves = 3
	_noise.seed = randi()


func _setup_wind_zones() -> void:
	# Map is 256x256 tiles, Y from -128 to 127.
	# Negative Y = north, positive Y = south.
	# We define 5 latitude bands inspired by real-world wind patterns.

	# Zone 0: Northern Westerlies (top of map, strong westward winds)
	var northern_westerlies := WindZone.new()
	northern_westerlies.zone_name = "Westerlies"
	northern_westerlies.base_direction = PI  # blowing West (from East)
	northern_westerlies.direction_variance = 0.5
	northern_westerlies.base_strength = 16.0
	northern_westerlies.strength_variance = 5.0
	northern_westerlies.min_latitude = -128
	northern_westerlies.max_latitude = -52

	# Zone 1: Horse Latitudes (light, variable winds)
	var horse_latitudes_n := WindZone.new()
	horse_latitudes_n.zone_name = "Horse Latitudes"
	horse_latitudes_n.base_direction = PI * 0.75  # variable, mostly SW
	horse_latitudes_n.direction_variance = 1.0
	horse_latitudes_n.base_strength = 6.0
	horse_latitudes_n.strength_variance = 4.0
	horse_latitudes_n.min_latitude = -52
	horse_latitudes_n.max_latitude = -26

	# Zone 2: Trade Winds (steady NE winds — blowing toward SW)
	var trade_winds := WindZone.new()
	trade_winds.zone_name = "Trade Winds"
	trade_winds.base_direction = PI * 0.75  # blowing SW (from NE)
	trade_winds.direction_variance = 0.3
	trade_winds.base_strength = 14.0
	trade_winds.strength_variance = 3.0
	trade_winds.min_latitude = -26
	trade_winds.max_latitude = 26

	# Zone 3: Doldrums / ITCZ (near equator, very light winds)
	var doldrums := WindZone.new()
	doldrums.zone_name = "Doldrums"
	doldrums.base_direction = 0.0  # variable
	doldrums.direction_variance = PI  # fully variable
	doldrums.base_strength = 3.0
	doldrums.strength_variance = 2.0
	doldrums.min_latitude = 26
	doldrums.max_latitude = 52

	# Zone 4: Southern Trade Winds (SE winds — blowing toward NW)
	var southern_trades := WindZone.new()
	southern_trades.zone_name = "Southern Trades"
	southern_trades.base_direction = -PI * 0.75  # blowing NW (from SE)
	southern_trades.direction_variance = 0.3
	southern_trades.base_strength = 14.0
	southern_trades.strength_variance = 3.0
	southern_trades.min_latitude = 52
	southern_trades.max_latitude = 128

	wind_zones = [northern_westerlies, horse_latitudes_n, trade_winds, doldrums, southern_trades]


func _setup_weather_overlay() -> void:
	# Create a CanvasLayer + ColorRect for weather visual effects
	_canvas_layer = CanvasLayer.new()
	_canvas_layer.layer = 90  # Above game, below UI
	add_child(_canvas_layer)

	_weather_overlay = ColorRect.new()
	_weather_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weather_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_weather_overlay.size = Vector2(
		ProjectSettings.get_setting("display/window/size/viewport_width", 1280),
		ProjectSettings.get_setting("display/window/size/viewport_height", 720)
	)
	_weather_overlay.color = Color(0, 0, 0, 0)  # Fully transparent by default
	_weather_overlay.visible = false
	_canvas_layer.add_child(_weather_overlay)


func _update_wind_targets() -> void:
	if not _current_zone:
		return

	# Sample noise at current time for gradual drift
	var noise_dir := _noise.get_noise_1d(_time_elapsed * NOISE_TIME_SCALE)
	var noise_str := _noise.get_noise_1d(_time_elapsed * NOISE_TIME_SCALE + 1000.0)

	_target_direction = _current_zone.base_direction + noise_dir * _current_zone.direction_variance
	_target_strength = _current_zone.base_strength + noise_str * _current_zone.strength_variance
	_target_strength = clampf(_target_strength, 0.0, 30.0)


func _smooth_wind(delta: float) -> void:
	# Smoothly interpolate direction using angle_lerp to handle wrapping
	wind_direction = lerp_angle(wind_direction, _target_direction, DIRECTION_SMOOTH_SPEED * delta)
	# Smoothly interpolate strength
	wind_strength = lerpf(wind_strength, _target_strength, STRENGTH_SMOOTH_SPEED * delta)
	wind_strength = clampf(wind_strength, 0.0, 30.0)


func _on_player_moved(_position: Vector2, cell: Vector2i) -> void:
	# Determine wind zone from Y coordinate (latitude)
	var y := cell.y
	for zone in wind_zones:
		if y >= zone.min_latitude and y < zone.max_latitude:
			if zone != _current_zone:
				_current_zone = zone
			return
	# Fallback: keep current zone if outside all ranges


# --- Weather Events ---

func _trigger_random_weather() -> void:
	var event_types := ["storm", "calm", "fog"]
	var chosen: String = event_types[randi() % event_types.size()]
	start_weather_event(chosen)


## Start a weather event. Can be called externally for testing.
func start_weather_event(event_type: String) -> void:
	if _active_weather != "":
		end_weather_event()

	_active_weather = event_type
	_weather_duration = randf_range(MIN_EVENT_DURATION, MAX_EVENT_DURATION)
	_weather_timer = 0.0
	_pre_event_strength = wind_strength
	_pre_event_direction = wind_direction

	# Apply immediate weather effects
	match event_type:
		"storm":
			_weather_overlay.color = Color(0.05, 0.05, 0.1, 0.4)
			_weather_overlay.visible = true
		"calm":
			_target_strength = randf_range(0.0, 2.0)  # Set once, lerp toward it
		"fog":
			_weather_overlay.color = Color(0.7, 0.7, 0.7, 0.5)
			_weather_overlay.visible = true

	GameEvents.weather_event_started.emit(event_type)
	GameEvents.weather_changed.emit(event_type, 1.0)
	print("Weather event started: %s (duration: %.0fs)" % [event_type, _weather_duration])


func _process_active_weather(delta: float) -> void:
	_weather_timer += delta

	# Apply weather-specific wind modifications
	match _active_weather:
		"storm":
			# Storm: high wind 25-30 knots, direction shifts more rapidly
			var storm_noise := _noise.get_noise_1d(_time_elapsed * 0.1 + 500.0)
			wind_strength = lerpf(wind_strength, 25.0 + storm_noise * 5.0, 2.0 * delta)
			wind_strength = clampf(wind_strength, 25.0, 30.0)
			# Direction shifts more erratically during storms
			var dir_shift := _noise.get_noise_1d(_time_elapsed * 0.15 + 200.0) * 0.8
			wind_direction = lerp_angle(wind_direction, _target_direction + dir_shift, 0.5 * delta)
		"calm":
			# Calm: wind drops to near-zero (target set once in start_weather_event)
			wind_strength = lerpf(wind_strength, _target_strength, 1.5 * delta)
			wind_strength = clampf(wind_strength, 0.0, 2.0)
		"fog":
			# Fog: wind slightly reduced but mostly normal
			wind_strength = lerpf(wind_strength, _target_strength * 0.6, 1.0 * delta)
			wind_direction = lerp_angle(wind_direction, _target_direction, DIRECTION_SMOOTH_SPEED * delta)

	# Check if event is over
	if _weather_timer >= _weather_duration:
		end_weather_event()


func end_weather_event() -> void:
	if _active_weather == "":
		return

	var ended_type := _active_weather
	_active_weather = ""
	_weather_overlay.visible = false
	_weather_overlay.color = Color(0, 0, 0, 0)

	# Schedule next weather event
	_next_weather_timer = randf_range(MIN_EVENT_INTERVAL, MAX_EVENT_INTERVAL)

	GameEvents.weather_event_ended.emit(ended_type)
	GameEvents.weather_changed.emit("clear", 0.0)
	print("Weather event ended: %s" % ended_type)


# --- Public API ---

## Get the current wind zone name for the given tile Y coordinate.
func get_zone_name_at(tile_y: int) -> String:
	for zone in wind_zones:
		if tile_y >= zone.min_latitude and tile_y < zone.max_latitude:
			return zone.zone_name
	return "Unknown"


## Get Beaufort scale name from wind speed in knots.
func get_beaufort_name(knots: float) -> String:
	if knots < 1.0:
		return "Calm"
	elif knots < 4.0:
		return "Light Air"
	elif knots < 7.0:
		return "Light Breeze"
	elif knots < 11.0:
		return "Gentle Breeze"
	elif knots < 17.0:
		return "Moderate Breeze"
	elif knots < 22.0:
		return "Fresh Breeze"
	elif knots < 28.0:
		return "Strong Breeze"
	else:
		return "Near Gale"


## Get compass direction name from radians.
func get_compass_name(radians: float) -> String:
	# Wind comes FROM this direction, but our radians represent the direction
	# the wind is blowing TO. Nautical convention: wind named by origin.
	# We flip 180 degrees to get the "from" direction.
	var from_angle := fmod(radians + PI, TAU)
	if from_angle < 0:
		from_angle += TAU

	# Convert to 0-360 degrees
	var degrees := rad_to_deg(from_angle)
	if degrees < 0:
		degrees += 360.0

	var directions := ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]
	var index := int(round(degrees / 45.0)) % 8
	return directions[index]


## Get the active weather event type, or empty string if clear.
func get_active_weather() -> String:
	return _active_weather


## Force-trigger a weather event (for testing). Bind to key presses.
func debug_trigger_storm() -> void:
	start_weather_event("storm")

func debug_trigger_calm() -> void:
	start_weather_event("calm")

func debug_trigger_fog() -> void:
	start_weather_event("fog")

func debug_end_weather() -> void:
	end_weather_event()


func _unhandled_input(event: InputEvent) -> void:
	# Debug keys for testing weather events
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_F5:
				debug_trigger_storm()
			KEY_F6:
				debug_trigger_calm()
			KEY_F7:
				debug_trigger_fog()
			KEY_F8:
				debug_end_weather()

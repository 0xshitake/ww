extends CanvasLayer
## Wind HUD — compass rose with wind direction arrow and strength indicator.
## Positioned in the top-right corner of the screen.

var _compass_container: Control
var _compass_bg: Polygon2D
var _wind_arrow: Polygon2D
var _strength_label: Label
var _zone_label: Label
var _weather_label: Label

var _current_direction: float = 0.0
var _current_strength: float = 12.0
var _display_direction: float = 0.0  # Smoothed for display

const COMPASS_SIZE: float = 60.0
const COMPASS_MARGIN: float = 16.0


func _ready() -> void:
	layer = 100  # Above weather overlay
	_create_compass_ui()
	GameEvents.wind_changed.connect(_on_wind_changed)
	GameEvents.weather_event_started.connect(_on_weather_started)
	GameEvents.weather_event_ended.connect(_on_weather_ended)


func _process(delta: float) -> void:
	# Smooth the arrow rotation for visual polish
	_display_direction = lerp_angle(_display_direction, _current_direction, 4.0 * delta)
	# Wind arrow points in the direction wind is blowing (rotation in radians)
	# Subtract PI/2 because Polygon2D "up" is -Y, and rotation 0 = right (east)
	_wind_arrow.rotation = _display_direction + PI / 2.0


func _on_wind_changed(direction: float, strength: float) -> void:
	_current_direction = direction
	_current_strength = strength

	# Update strength text with Beaufort name
	var beaufort := _get_beaufort_name(strength)
	var compass_dir := _get_compass_from_name()
	_strength_label.text = "%s %.0f kt" % [compass_dir, strength]
	_zone_label.text = beaufort


func _on_weather_started(event_type: String) -> void:
	var display_name := event_type.capitalize()
	_weather_label.text = display_name
	match event_type:
		"storm":
			_weather_label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
		"calm":
			_weather_label.add_theme_color_override("font_color", Color(0.5, 0.7, 1.0))
		"fog":
			_weather_label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))


func _on_weather_ended(_event_type: String) -> void:
	_weather_label.text = ""


func _create_compass_ui() -> void:
	# Main container anchored to top-right
	_compass_container = Control.new()
	_compass_container.anchors_preset = Control.PRESET_TOP_RIGHT
	_compass_container.position = Vector2(-COMPASS_SIZE * 2 - COMPASS_MARGIN, COMPASS_MARGIN)
	_compass_container.size = Vector2(COMPASS_SIZE * 2, COMPASS_SIZE * 2 + 80)
	add_child(_compass_container)

	# Compass background circle (dark semi-transparent)
	_compass_bg = Polygon2D.new()
	_compass_bg.color = Color(0.1, 0.12, 0.18, 0.7)
	_compass_bg.polygon = _make_circle_polygon(COMPASS_SIZE, 24)
	_compass_bg.position = Vector2(COMPASS_SIZE, COMPASS_SIZE)
	_compass_container.add_child(_compass_bg)

	# Compass tick marks (N, S, E, W)
	_add_compass_ticks()

	# Cardinal direction labels
	_add_cardinal_labels()

	# Wind direction arrow (triangle pointing in wind direction)
	_wind_arrow = Polygon2D.new()
	_wind_arrow.color = Color(0.9, 0.85, 0.3, 0.95)
	# Arrow shape: triangle pointing up (will be rotated)
	var arrow_size := COMPASS_SIZE * 0.6
	_wind_arrow.polygon = PackedVector2Array([
		Vector2(0, -arrow_size),        # tip
		Vector2(-arrow_size * 0.3, arrow_size * 0.3),  # bottom-left
		Vector2(0, arrow_size * 0.1),   # notch
		Vector2(arrow_size * 0.3, arrow_size * 0.3),    # bottom-right
	])
	_wind_arrow.position = Vector2(COMPASS_SIZE, COMPASS_SIZE)
	_compass_container.add_child(_wind_arrow)

	# Small center dot
	var center_dot := Polygon2D.new()
	center_dot.color = Color(0.8, 0.8, 0.8, 0.9)
	center_dot.polygon = _make_circle_polygon(4.0, 8)
	center_dot.position = Vector2(COMPASS_SIZE, COMPASS_SIZE)
	_compass_container.add_child(center_dot)

	# Strength label below compass
	_strength_label = Label.new()
	_strength_label.text = "N 12 kt"
	_strength_label.add_theme_font_size_override("font_size", 14)
	_strength_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_strength_label.position = Vector2(0, COMPASS_SIZE * 2 + 4)
	_strength_label.size = Vector2(COMPASS_SIZE * 2, 20)
	_compass_container.add_child(_strength_label)

	# Beaufort / zone label
	_zone_label = Label.new()
	_zone_label.text = "Moderate Breeze"
	_zone_label.add_theme_font_size_override("font_size", 12)
	_zone_label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	_zone_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zone_label.position = Vector2(0, COMPASS_SIZE * 2 + 22)
	_zone_label.size = Vector2(COMPASS_SIZE * 2, 18)
	_compass_container.add_child(_zone_label)

	# Weather event label
	_weather_label = Label.new()
	_weather_label.text = ""
	_weather_label.add_theme_font_size_override("font_size", 13)
	_weather_label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
	_weather_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weather_label.position = Vector2(0, COMPASS_SIZE * 2 + 40)
	_weather_label.size = Vector2(COMPASS_SIZE * 2, 18)
	_compass_container.add_child(_weather_label)


func _add_compass_ticks() -> void:
	# Draw tick marks at N, S, E, W positions as small Line2D segments
	var center := Vector2(COMPASS_SIZE, COMPASS_SIZE)
	var tick_inner := COMPASS_SIZE * 0.82
	var tick_outer := COMPASS_SIZE * 0.95

	var directions := [
		Vector2(0, -1),  # N
		Vector2(1, 0),   # E
		Vector2(0, 1),   # S
		Vector2(-1, 0),  # W
	]

	for dir in directions:
		var tick := Line2D.new()
		tick.width = 2.0
		tick.default_color = Color(0.7, 0.7, 0.7, 0.8)
		tick.add_point(center + dir * tick_inner)
		tick.add_point(center + dir * tick_outer)
		_compass_container.add_child(tick)


func _add_cardinal_labels() -> void:
	var center := Vector2(COMPASS_SIZE, COMPASS_SIZE)
	var label_dist := COMPASS_SIZE * 0.65

	# N, E, S, W labels
	var cardinals := [
		["N", Vector2(0, -1)],
		["E", Vector2(1, 0)],
		["S", Vector2(0, 1)],
		["W", Vector2(-1, 0)],
	]

	for pair in cardinals:
		var lbl := Label.new()
		lbl.text = pair[0]
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6, 0.8))
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var pos: Vector2 = center + pair[1] * label_dist
		lbl.position = pos - Vector2(10, 8)
		lbl.size = Vector2(20, 16)
		_compass_container.add_child(lbl)


func _make_circle_polygon(radius: float, segments: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in segments:
		var angle := (float(i) / float(segments)) * TAU
		points.append(Vector2(cos(angle), sin(angle)) * radius)
	return points


func _get_beaufort_name(knots: float) -> String:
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


func _get_compass_from_name() -> String:
	# Wind blows TO _current_direction. Nautical convention names wind by origin.
	var from_angle := fmod(_current_direction + PI, TAU)
	if from_angle < 0:
		from_angle += TAU

	var degrees := rad_to_deg(from_angle)
	if degrees < 0:
		degrees += 360.0

	var directions := ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]
	var index := int(round(degrees / 45.0)) % 8
	return directions[index]

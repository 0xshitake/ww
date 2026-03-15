class_name WeatherEvent
extends Resource
## Data definition for a weather event type.
## Used by WindManager to configure event behavior.
## This resource describes a single weather event archetype (storm, calm, fog).

## Unique identifier for this event type
@export var event_type: String = ""

## Display name shown to the player
@export var display_name: String = ""

## Wind strength range during this event (knots)
@export var min_wind_strength: float = 0.0
@export var max_wind_strength: float = 30.0

## How much the wind direction can shift during this event (radians)
@export var direction_instability: float = 0.3

## Duration range in seconds
@export var min_duration: float = 15.0
@export var max_duration: float = 45.0

## Visual overlay color (applied as ColorRect over the viewport)
@export var overlay_color: Color = Color(0, 0, 0, 0)

## Whether this event has a visual overlay
@export var has_overlay: bool = false

## Description text for the logbook
@export var description: String = ""


## Create a storm event preset.
static func create_storm() -> WeatherEvent:
	var event := WeatherEvent.new()
	event.event_type = "storm"
	event.display_name = "Storm"
	event.min_wind_strength = 25.0
	event.max_wind_strength = 30.0
	event.direction_instability = 0.8
	event.min_duration = 15.0
	event.max_duration = 45.0
	event.overlay_color = Color(0.05, 0.05, 0.1, 0.4)
	event.has_overlay = true
	event.description = "A fierce storm batters your vessel."
	return event


## Create a calm event preset.
static func create_calm() -> WeatherEvent:
	var event := WeatherEvent.new()
	event.event_type = "calm"
	event.display_name = "Doldrums"
	event.min_wind_strength = 0.0
	event.max_wind_strength = 2.0
	event.direction_instability = 0.1
	event.min_duration = 15.0
	event.max_duration = 45.0
	event.overlay_color = Color(0, 0, 0, 0)
	event.has_overlay = false
	event.description = "The wind dies completely. Your sails hang limp."
	return event


## Create a fog event preset.
static func create_fog() -> WeatherEvent:
	var event := WeatherEvent.new()
	event.event_type = "fog"
	event.display_name = "Fog"
	event.min_wind_strength = 4.0
	event.max_wind_strength = 10.0
	event.direction_instability = 0.2
	event.min_duration = 15.0
	event.max_duration = 45.0
	event.overlay_color = Color(0.7, 0.7, 0.7, 0.5)
	event.has_overlay = true
	event.description = "A thick fog rolls in, obscuring your vision."
	return event

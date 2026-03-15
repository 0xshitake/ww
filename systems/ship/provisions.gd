class_name Provisions
extends RefCounted
## Tracks provisions as "days remaining" and handles consumption.
## Owned by ShipManager — not an autoload on its own.

## How many real seconds equal one game-day of provisions consumed.
const SECONDS_PER_DAY: float = 60.0

## Threshold below which provisions_low is fired.
const LOW_THRESHOLD: float = 5.0

## Gold cost per day of provisions when restocking.
const RESTOCK_COST_PER_DAY: int = 5

## Each day of provisions costs 1 ton of cargo space (tracked externally).
const CARGO_PER_DAY: int = 1

var days_remaining: float = 30.0
var _elapsed: float = 0.0
var _low_fired: bool = false
var _depleted_fired: bool = false


func setup(starting_days: float = 30.0) -> void:
	days_remaining = starting_days
	_elapsed = 0.0
	_low_fired = false
	_depleted_fired = false


## Call every frame while at sea.  Returns a Dictionary of events that fired:
## { "low": bool, "depleted": bool }
func tick(delta: float) -> Dictionary:
	var events := { "low": false, "depleted": false }
	if days_remaining <= 0.0:
		# Already depleted — keep signaling each tick for starvation logic
		events.depleted = true
		return events

	_elapsed += delta
	if _elapsed >= SECONDS_PER_DAY:
		var consumed_days := floorf(_elapsed / SECONDS_PER_DAY)
		_elapsed -= consumed_days * SECONDS_PER_DAY
		days_remaining = maxf(days_remaining - consumed_days, 0.0)

	# Check thresholds
	if days_remaining <= LOW_THRESHOLD and not _low_fired:
		events.low = true
		_low_fired = true

	if days_remaining <= 0.0 and not _depleted_fired:
		events.depleted = true
		_depleted_fired = true

	return events


## Restock provisions at a port.  Returns the number of days actually purchased.
func restock(days_to_buy: float, gold_available: int) -> float:
	var max_affordable := floorf(float(gold_available) / float(RESTOCK_COST_PER_DAY))
	var actual := minf(days_to_buy, max_affordable)
	if actual <= 0.0:
		return 0.0
	days_remaining += actual
	# Reset depletion flags since we restocked
	if days_remaining > 0.0:
		_depleted_fired = false
	if days_remaining > LOW_THRESHOLD:
		_low_fired = false
	return actual


func get_restock_cost(days: float) -> int:
	return int(ceilf(days)) * RESTOCK_COST_PER_DAY


func is_depleted() -> bool:
	return days_remaining <= 0.0

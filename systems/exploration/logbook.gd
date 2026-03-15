extends RefCounted
## Logbook — captain's journal of discoveries, trades, quests, and events.
## Each entry is recorded in first-person past tense (captain's voice).
## Stores entries as an Array of Dictionaries.

## Emitted when a new entry is added, so the UI can update.
signal entry_added(entry: Dictionary)

## Entry type constants.
const TYPE_DISCOVERY := "discovery"
const TYPE_TRADE := "trade"
const TYPE_QUEST := "quest"
const TYPE_WEATHER := "weather"
const TYPE_REGION := "region"

## All logbook entries, newest first.
var entries: Array[Dictionary] = []

## Ports we already have discovery entries for (prevent duplicates).
var _discovered_ports: Dictionary = {}


## Add a raw entry. Timestamp is engine time (seconds since start).
func add_entry(text: String, type: String) -> void:
	var entry := {
		"timestamp": Time.get_ticks_msec() / 1000.0,
		"text": text,
		"type": type,
	}
	entries.push_front(entry)
	entry_added.emit(entry)


## --- Template generators called by ExplorationManager ---

func record_port_discovery(port_name: String, port_id: String) -> void:
	if _discovered_ports.has(port_id):
		return
	_discovered_ports[port_id] = true
	var templates: Array[String] = [
		"I spotted the port of %s on the horizon. A promising discovery.",
		"Land ahead! The port of %s emerged from the mist.",
		"We sighted %s today. The crew cheered at the prospect of solid ground.",
	]
	var text: String = templates[randi() % templates.size()] % port_name
	add_entry(text, TYPE_DISCOVERY)


func record_trade(port_name: String, good_id: String, quantity: int, is_buy: bool) -> void:
	var action := "Purchased" if is_buy else "Sold"
	var good_display := good_id.replace("_", " ").capitalize()
	var templates: Array[String] = [
		"%s %d units of %s at %s. The local merchants seemed eager.",
		"Completed trade at %s. %s %d crates of %s.",
		"Business concluded in %s — %s %d %s at a fair price.",
	]
	var text: String
	match randi() % templates.size():
		0:
			text = templates[0] % [action, quantity, good_display, port_name]
		1:
			text = templates[1] % [port_name, action, quantity, good_display]
		2:
			text = templates[2] % [port_name, action.to_lower(), quantity, good_display]
	add_entry(text, TYPE_TRADE)


func record_quest_accepted(quest_title: String) -> void:
	var templates: Array[String] = [
		"Accepted a new commission: %s. May fortune favor the bold.",
		"I have taken on a new task — %s. The crew awaits orders.",
		"A new undertaking lies before us: %s.",
	]
	var text: String = templates[randi() % templates.size()] % quest_title
	add_entry(text, TYPE_QUEST)


func record_quest_completed(quest_title: String) -> void:
	var templates: Array[String] = [
		"Successfully completed the task. %s is behind me now.",
		"Mission accomplished: %s. The crew can rest easy tonight.",
		"We have fulfilled our obligation — %s is done.",
	]
	var text: String = templates[randi() % templates.size()] % quest_title
	add_entry(text, TYPE_QUEST)


func record_weather_event(event_type: String) -> void:
	var text: String
	match event_type:
		"storm":
			text = "A fierce storm descended upon us. The sea turned violent and the masts groaned under the strain."
		"fog":
			text = "A thick fog rolled in, swallowing the horizon. We sailed blind, guided only by compass and prayer."
		"calm":
			text = "The winds died entirely. We sit becalmed, the sails hanging limp under a merciless sun."
		_:
			text = "The weather shifted — %s conditions have set in." % event_type.capitalize()
	add_entry(text, TYPE_WEATHER)


func record_region_entered(region_id: String) -> void:
	var region_display := region_id.replace("_", " ").capitalize()
	var templates: Array[String] = [
		"We've sailed into unfamiliar waters. The charts call this region %s.",
		"The sea changed colour as we entered %s. Unknown territory.",
		"New waters ahead — %s stretches before us, uncharted and vast.",
	]
	var text: String = templates[randi() % templates.size()] % region_display
	add_entry(text, TYPE_REGION)


## Get entries filtered by type. Empty string returns all.
func get_entries(filter_type: String = "") -> Array[Dictionary]:
	if filter_type.is_empty():
		return entries
	var filtered: Array[Dictionary] = []
	for entry in entries:
		if entry.type == filter_type:
			filtered.append(entry)
	return filtered

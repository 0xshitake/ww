extends Node
## ExplorationManager — autoload singleton that orchestrates fog of war,
## port discovery, and logbook entries.
##
## Listens to GameEvents signals and delegates to FogOfWar and Logbook.
## Other systems should NOT reference this directly; all communication
## flows through GameEvents.

const FogOfWarScript := preload("res://systems/exploration/fog_of_war.gd")
const LogbookScript := preload("res://systems/exploration/logbook.gd")

## The fog-of-war TileMapLayer instance (added to the World scene tree).
var fog_of_war: TileMapLayer

## The logbook data object.
var logbook: RefCounted  # Logbook type

## Discovered port IDs — tracks which ports have been revealed.
var discovered_ports: Dictionary = {}

## Cached references resolved after the scene tree is ready.
var _ports_node: Node2D
var _port_id_to_node: Dictionary = {}

## Flag to defer initial setup until the world is ready.
var _world_ready: bool = false


func _ready() -> void:
	# Create the logbook instance.
	logbook = LogbookScript.new()

	# Connect to GameEvents signals.
	GameEvents.player_moved.connect(_on_player_moved)
	GameEvents.player_docked.connect(_on_player_docked)
	GameEvents.trade_completed.connect(_on_trade_completed)
	GameEvents.quest_accepted.connect(_on_quest_accepted)
	GameEvents.quest_completed.connect(_on_quest_completed)
	GameEvents.weather_event_started.connect(_on_weather_event_started)
	GameEvents.region_entered.connect(_on_region_entered)

	# Defer world setup to let world_generator finish first.
	call_deferred("_setup_world")


## Runs after the scene tree has finished loading. Finds the World node,
## injects the FogOfWar layer, and hides undiscovered ports.
func _setup_world() -> void:
	var world := _find_world_node()
	if not world:
		push_warning("ExplorationManager: World node not found. Retrying next frame.")
		call_deferred("_setup_world")
		return

	# Create and inject the FogOfWar TileMapLayer into the world scene.
	fog_of_war = TileMapLayer.new()
	fog_of_war.name = "FogOfWar"
	fog_of_war.set_script(FogOfWarScript)

	# Insert FogOfWar after Terrain but before Ship in the scene tree.
	# We add it to the world root so it shares the same coordinate space.
	var terrain := world.get_node_or_null("Terrain")
	if terrain:
		var fog_idx := terrain.get_index() + 1
		world.add_child(fog_of_war)
		world.move_child(fog_of_war, fog_idx)
	else:
		world.add_child(fog_of_war)

	# Cache ports and hide them initially.
	_ports_node = world.get_node_or_null("Ports")
	if _ports_node:
		for port in _ports_node.get_children():
			# Ports have port_id and port_name exported vars.
			var pid: String = port.get("port_id") if port.get("port_id") else ""
			if not pid.is_empty():
				_port_id_to_node[pid] = port
				# Hide port visual and label until discovered.
				var visual := port.get_node_or_null("Visual")
				var label := port.get_node_or_null("Label")
				if visual:
					visual.visible = false
				if label:
					label.visible = false

	_world_ready = true

	# If the ship already has a position, do an initial fog reveal.
	var ship := get_tree().get_first_node_in_group("ship")
	if ship and terrain:
		var cell: Vector2i = terrain.local_to_map(ship.global_position)
		_on_player_moved(ship.global_position, cell)


func _find_world_node() -> Node:
	# The World node is the main scene root.
	var root := get_tree().current_scene
	if root and root.name == "World":
		return root
	return null


# === Signal handlers ===

func _on_player_moved(_position: Vector2, cell: Vector2i) -> void:
	if not _world_ready or not fog_of_war:
		return

	# Update fog of war vision.
	fog_of_war.update_vision(cell)

	# Check if any undiscovered ports are now within the revealed area.
	_check_port_discovery(cell)


func _on_player_docked(_port_id: String) -> void:
	# Docking is handled by port.gd; nothing extra needed here.
	pass


func _on_trade_completed(port_id: String, good_id: String, quantity: int, is_buy: bool) -> void:
	var port_name := _get_port_name(port_id)
	logbook.record_trade(port_name, good_id, quantity, is_buy)


func _on_quest_accepted(quest_id: String) -> void:
	# Use quest_id as title (proper title would come from quest system).
	var title := quest_id.replace("_", " ").capitalize()
	logbook.record_quest_accepted(title)


func _on_quest_completed(quest_id: String) -> void:
	var title := quest_id.replace("_", " ").capitalize()
	logbook.record_quest_completed(title)


func _on_weather_event_started(event_type: String) -> void:
	logbook.record_weather_event(event_type)


func _on_region_entered(region_id: String) -> void:
	logbook.record_region_entered(region_id)


# === Port Discovery ===

## Check all ports to see if any fall within the currently revealed fog area.
func _check_port_discovery(ship_cell: Vector2i) -> void:
	if not _ports_node:
		return

	var terrain := _find_terrain()
	if not terrain:
		return

	var vision_r_sq: int = fog_of_war.VISION_RADIUS * fog_of_war.VISION_RADIUS

	for port in _ports_node.get_children():
		var pid: String = port.get("port_id") if port.get("port_id") else ""
		if pid.is_empty() or discovered_ports.has(pid):
			continue

		var port_cell := terrain.local_to_map(port.global_position)
		var diff := port_cell - ship_cell
		var dist_sq := diff.x * diff.x + diff.y * diff.y

		if dist_sq <= vision_r_sq:
			_discover_port(port, pid)


func _discover_port(port: Node, port_id: String) -> void:
	discovered_ports[port_id] = true

	# Make the port visible.
	var visual := port.get_node_or_null("Visual")
	var label := port.get_node_or_null("Label")
	if visual:
		visual.visible = true
	if label:
		label.visible = true

	# Emit the discovery signal.
	GameEvents.port_discovered.emit(port_id)

	# Record in logbook.
	var port_name: String = port.get("port_name") if port.get("port_name") else port_id
	logbook.record_port_discovery(port_name, port_id)


## Helper to find terrain layer.
func _find_terrain() -> TileMapLayer:
	var world := _find_world_node()
	if world:
		return world.get_node_or_null("Terrain") as TileMapLayer
	return null


## Look up a port's display name from its ID.
func _get_port_name(port_id: String) -> String:
	if _port_id_to_node.has(port_id):
		var port = _port_id_to_node[port_id]
		var pname: String = port.get("port_name") if port.get("port_name") else ""
		if not pname.is_empty():
			return pname
	return port_id.replace("_", " ").capitalize()

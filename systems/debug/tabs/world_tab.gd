extends DebugTab
## World tab — shows static world generation info: seed, map_size, tile_size, port count.


func _ready() -> void:
	super._ready()

	_add_section("World Generation")
	_add_label_row("Seed")
	_add_label_row("Map Size")
	_add_label_row("Tile Size")
	_add_separator()

	_add_section("Ports")
	_add_label_row("Port Count")
	_add_label_row("Port List")


func update_tab() -> void:
	var world := _get_world_node()
	if not world:
		_labels["Seed"].text = "N/A"
		_labels["Map Size"].text = "N/A"
		_labels["Tile Size"].text = "N/A"
		_labels["Port Count"].text = "N/A"
		_labels["Port List"].text = "N/A"
		return

	_labels["Seed"].text = str(world.world_seed) if "world_seed" in world else "?"
	_labels["Map Size"].text = "%d x %d" % [world.map_size, world.map_size] if "map_size" in world else "?"
	_labels["Tile Size"].text = "%d px" % world.tile_size if "tile_size" in world else "?"

	# Count ports
	var ports_node := world.get_node_or_null("Ports")
	if ports_node:
		var count := ports_node.get_child_count()
		_labels["Port Count"].text = str(count)

		var names: Array[String] = []
		for port in ports_node.get_children():
			var pname: String = port.get("port_name") if port.get("port_name") else ""
			if not pname.is_empty():
				names.append(pname)
		_labels["Port List"].text = ", ".join(names) if names.size() > 0 else "None"
	else:
		_labels["Port Count"].text = "0"
		_labels["Port List"].text = "None"


func _get_world_node() -> Node:
	var tree := get_tree()
	if not tree:
		return null
	var root := tree.current_scene
	if root and root.name == "World":
		return root
	return null

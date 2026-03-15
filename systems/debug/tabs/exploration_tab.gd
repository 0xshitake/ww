extends DebugTab
## Exploration tab — fog of war stats, discovered ports, and logbook info.

const TOTAL_CELLS: int = 256 * 256  # 65536


func _ready() -> void:
	super._ready()

	_add_section("Fog of War")
	_add_label_row("Revealed Cells")
	_add_label_row("Percentage")
	_add_separator()

	_add_section("Ports")
	_add_label_row("Discovered")
	_add_label_row("Port List")
	_add_separator()

	_add_section("Logbook")
	_add_label_row("Entry Count")


func update_tab() -> void:
	var em := _get_exploration_manager()
	if not em:
		for key in _labels:
			_labels[key].text = "N/A"
		return

	# Fog of war
	var revealed_count := 0
	if em.fog_of_war and "cell_states" in em.fog_of_war:
		revealed_count = em.fog_of_war.cell_states.size()
	_labels["Revealed Cells"].text = str(revealed_count)

	var percentage := (float(revealed_count) / float(TOTAL_CELLS)) * 100.0
	_labels["Percentage"].text = "%.2f%%" % percentage

	# Discovered ports
	var discovered: Dictionary = em.discovered_ports if "discovered_ports" in em else {}
	_labels["Discovered"].text = "%d" % discovered.size()

	var port_names: Array[String] = []
	for port_id in discovered:
		port_names.append(port_id.replace("_", " ").capitalize())
	_labels["Port List"].text = ", ".join(port_names) if port_names.size() > 0 else "None"

	# Logbook
	if em.logbook and "entries" in em.logbook:
		_labels["Entry Count"].text = str(em.logbook.entries.size())
	else:
		_labels["Entry Count"].text = "0"


func _get_exploration_manager() -> Node:
	return Engine.get_main_loop().root.get_node_or_null("ExplorationManager") if Engine.get_main_loop() else null

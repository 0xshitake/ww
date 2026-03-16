extends DebugTab
## Economy tab — gold, cargo, capacity info and interactive controls.


func _ready() -> void:
	super._ready()

	_add_section("Player Economy")
	_add_label_row("Gold")
	_add_separator()

	_add_section("Cargo Hold")
	_add_label_row("Total Weight")
	_add_label_row("Capacity")
	_add_label_row("Remaining")
	_add_label_row("Provisions Wt")
	_add_separator()

	_add_section("Cargo Items")
	_add_label_row("Items")
	_add_separator()

	_add_section("Controls")
	_add_button("Add 100 Gold", _on_add_gold)
	_add_button("Remove 100 Gold", _on_remove_gold)
	_add_button("Add Test Cargo", _on_add_test_cargo)


func update_tab() -> void:
	var econ := _get_economy_manager()
	if not econ:
		for key in _labels:
			_labels[key].text = "N/A"
		return

	_labels["Gold"].text = str(econ.player_gold)

	var weight: int = econ.cargo_weight_used if "cargo_weight_used" in econ else 0
	var capacity: int = econ.get_cargo_capacity() if econ.has_method("get_cargo_capacity") else 120
	var remaining: int = econ.get_remaining_capacity() if econ.has_method("get_remaining_capacity") else 0
	var prov_weight: int = econ.provisions_weight if "provisions_weight" in econ else 0

	_labels["Total Weight"].text = "%d t" % weight
	_labels["Capacity"].text = "%d t" % capacity
	_labels["Remaining"].text = "%d t" % remaining
	_labels["Provisions Wt"].text = "%d t" % prov_weight

	# List cargo items
	var cargo: Dictionary = econ.cargo if "cargo" in econ else {}
	if cargo.is_empty():
		_labels["Items"].text = "Empty"
	else:
		var parts: Array[String] = []
		for good_id in cargo:
			parts.append("%s: %d" % [good_id, cargo[good_id]])
		_labels["Items"].text = "\n".join(parts)


func _on_add_gold() -> void:
	var econ := _get_economy_manager()
	if econ:
		econ.player_gold += 100


func _on_remove_gold() -> void:
	var econ := _get_economy_manager()
	if econ:
		econ.player_gold = maxi(econ.player_gold - 100, 0)


func _on_add_test_cargo() -> void:
	var econ := _get_economy_manager()
	if not econ:
		return

	# Add 10 of each common good
	var test_goods := ["rum", "silk", "spices", "timber", "cotton"]
	for good_id in test_goods:
		econ.cargo[good_id] = econ.cargo.get(good_id, 0) + 10
	econ._recalculate_cargo_weight()

	var ge: Node = Engine.get_main_loop().root.get_node_or_null("GameEvents") if Engine.get_main_loop() else null
	if ge:
		ge.cargo_changed.emit(econ.cargo.duplicate())


func _get_economy_manager() -> Node:
	return Engine.get_main_loop().root.get_node_or_null("EconomyManager") if Engine.get_main_loop() else null

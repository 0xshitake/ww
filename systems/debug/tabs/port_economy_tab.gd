extends DebugTab
## Port Economy tab — shows current port's goods, stock, prices, and tiers when docked.

## Dynamic labels for port goods (rebuilt when docking at a new port).
var _port_good_labels: Dictionary = {}  # good_id -> { "stock": Label, "price": Label, "tier": Label }
var _goods_container: VBoxContainer
var _last_port_id: String = ""


func _ready() -> void:
	super._ready()

	_add_section("Port Economy")
	_add_label_row("Port Name")
	_add_label_row("Status")
	_add_separator()

	_add_section("Goods")
	_goods_container = VBoxContainer.new()
	_goods_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_goods_container)


func update_tab() -> void:
	var econ := _get_economy_manager()
	if not econ:
		_labels["Port Name"].text = "N/A"
		_labels["Status"].text = "Economy unavailable"
		_clear_goods()
		return

	var port_econ = econ.get_current_port_economy() if econ.has_method("get_current_port_economy") else null

	if not port_econ:
		_labels["Port Name"].text = "—"
		_labels["Status"].text = "Not docked"
		_clear_goods()
		_last_port_id = ""
		return

	var port_id: String = port_econ.port_id if "port_id" in port_econ else ""
	_labels["Port Name"].text = port_id.replace("_", " ").capitalize()
	_labels["Status"].text = "Docked"

	# Rebuild goods display if port changed
	if port_id != _last_port_id:
		_last_port_id = port_id
		_rebuild_goods_display(port_econ, econ)

	# Update values
	_update_goods_values(port_econ, econ)


func _rebuild_goods_display(port_econ: RefCounted, econ: Node) -> void:
	_clear_goods()

	var stocks: Dictionary = port_econ.stocks if "stocks" in port_econ else {}
	for good_id in stocks:
		var hbox := HBoxContainer.new()
		hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		# Good name
		var name_label := Label.new()
		name_label.text = good_id.replace("_", " ").capitalize()
		name_label.add_theme_font_size_override("font_size", 11)
		name_label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
		name_label.custom_minimum_size.x = 80
		hbox.add_child(name_label)

		# Stock
		var stock_label := Label.new()
		stock_label.add_theme_font_size_override("font_size", 13)
		stock_label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
		stock_label.custom_minimum_size.x = 50
		hbox.add_child(stock_label)

		# Price
		var price_label := Label.new()
		price_label.add_theme_font_size_override("font_size", 13)
		price_label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
		price_label.custom_minimum_size.x = 60
		hbox.add_child(price_label)

		# Tier
		var tier_label := Label.new()
		tier_label.add_theme_font_size_override("font_size", 11)
		tier_label.custom_minimum_size.x = 70
		hbox.add_child(tier_label)

		_goods_container.add_child(hbox)
		_port_good_labels[good_id] = {
			"stock": stock_label,
			"price": price_label,
			"tier": tier_label,
		}


func _update_goods_values(port_econ: RefCounted, econ: Node) -> void:
	var stocks: Dictionary = port_econ.stocks if "stocks" in port_econ else {}
	var catalog: Dictionary = econ.goods_catalog if "goods_catalog" in econ else {}

	for good_id in _port_good_labels:
		var labels: Dictionary = _port_good_labels[good_id]
		var stock: int = stocks.get(good_id, 0)
		labels["stock"].text = "x%d" % stock

		var trade_good = catalog.get(good_id)
		if trade_good and port_econ.has_method("calculate_price"):
			var price: float = port_econ.calculate_price(trade_good)
			labels["price"].text = "%d g" % ceili(price)
		else:
			labels["price"].text = "? g"

		if port_econ.has_method("get_price_tier"):
			var tier: Dictionary = port_econ.get_price_tier(good_id)
			if not tier.is_empty():
				labels["tier"].text = tier.get("name", "?")
				var tier_color: Color = tier.get("color", Color(0.9, 0.9, 0.9))
				labels["tier"].add_theme_color_override("font_color", tier_color)
			else:
				labels["tier"].text = "?"
		else:
			labels["tier"].text = "?"


func _clear_goods() -> void:
	for child in _goods_container.get_children():
		child.queue_free()
	_port_good_labels.clear()


func _get_economy_manager() -> Node:
	return Engine.get_main_loop().root.get_node_or_null("EconomyManager") if Engine.get_main_loop() else null

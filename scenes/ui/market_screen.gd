extends CanvasLayer
## Market trading UI. Opens automatically when the player docks at a port.
## Shows available goods with prices, stock levels, trends, and buy/sell controls.

const FONT_SIZE_TITLE: int = 22
const FONT_SIZE_NORMAL: int = 15
const FONT_SIZE_SMALL: int = 13
const ROW_HEIGHT: int = 36
const PANEL_WIDTH: int = 700
const PANEL_HEIGHT: int = 520

var _port_id: String = ""
var _is_open: bool = false

# UI references
var _panel: PanelContainer
var _title_label: Label
var _gold_label: Label
var _cargo_label: Label
var _cargo_bar: ProgressBar
var _goods_container: VBoxContainer
var _close_button: Button
var _good_rows: Dictionary = {}  # good_id -> Dictionary of row controls


func _ready() -> void:
	layer = 10  # Above HUD
	_create_ui()
	_panel.visible = false

	GameEvents.player_docked.connect(_on_player_docked)
	GameEvents.player_departed.connect(_on_player_departed)
	GameEvents.price_updated.connect(_on_price_updated)
	GameEvents.cargo_changed.connect(_on_cargo_changed)


func _unhandled_input(event: InputEvent) -> void:
	if _is_open and event.is_action_pressed("ui_cancel"):
		_close_market()
		get_viewport().set_input_as_handled()


func _create_ui() -> void:
	# Full-screen semi-transparent backdrop
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.0, 0.0, 0.0, 0.5)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	# Center panel
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, PANEL_HEIGHT)
	center.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	_panel.add_child(margin)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 8)
	margin.add_child(main_vbox)

	# Title row
	var title_row := HBoxContainer.new()
	main_vbox.add_child(title_row)

	_title_label = Label.new()
	_title_label.text = "Market"
	_title_label.add_theme_font_size_override("font_size", FONT_SIZE_TITLE)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(_title_label)

	_close_button = Button.new()
	_close_button.text = "X"
	_close_button.custom_minimum_size = Vector2(32, 32)
	_close_button.pressed.connect(_close_market)
	title_row.add_child(_close_button)

	# Separator
	main_vbox.add_child(HSeparator.new())

	# Column headers
	var header_row := _create_header_row()
	main_vbox.add_child(header_row)

	# Scrollable goods list
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 300)
	main_vbox.add_child(scroll)

	_goods_container = VBoxContainer.new()
	_goods_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_goods_container.add_theme_constant_override("separation", 2)
	scroll.add_child(_goods_container)

	# Separator
	main_vbox.add_child(HSeparator.new())

	# Bottom status bar
	var bottom_bar := HBoxContainer.new()
	bottom_bar.add_theme_constant_override("separation", 24)
	main_vbox.add_child(bottom_bar)

	_gold_label = Label.new()
	_gold_label.text = "Gold: 500"
	_gold_label.add_theme_font_size_override("font_size", FONT_SIZE_NORMAL)
	_gold_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	bottom_bar.add_child(_gold_label)

	var cargo_hbox := HBoxContainer.new()
	cargo_hbox.add_theme_constant_override("separation", 8)
	cargo_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_bar.add_child(cargo_hbox)

	_cargo_label = Label.new()
	_cargo_label.text = "Cargo: 0/120 tons"
	_cargo_label.add_theme_font_size_override("font_size", FONT_SIZE_NORMAL)
	cargo_hbox.add_child(_cargo_label)

	_cargo_bar = ProgressBar.new()
	_cargo_bar.min_value = 0
	_cargo_bar.max_value = EconomyManager.get_cargo_capacity()
	_cargo_bar.value = 0
	_cargo_bar.custom_minimum_size = Vector2(150, 18)
	_cargo_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_cargo_bar.show_percentage = false
	cargo_hbox.add_child(_cargo_bar)

	var esc_hint := Label.new()
	esc_hint.text = "[Esc to close]"
	esc_hint.add_theme_font_size_override("font_size", FONT_SIZE_SMALL)
	esc_hint.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
	esc_hint.size_flags_horizontal = Control.SIZE_SHRINK_END
	bottom_bar.add_child(esc_hint)


func _create_header_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)

	var headers: Array[Array] = [
		["Good", 120],
		["Price", 70],
		["Stock", 110],
		["Trend", 45],
		["", 60],  # Buy
		["", 60],  # Sell
		["Held", 50],
	]

	for h in headers:
		var label := Label.new()
		label.text = h[0]
		label.custom_minimum_size = Vector2(h[1], 0)
		label.add_theme_font_size_override("font_size", FONT_SIZE_SMALL)
		label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
		row.add_child(label)

	return row


func _populate_goods() -> void:
	# Clear existing rows
	for child in _goods_container.get_children():
		child.queue_free()
	_good_rows.clear()

	var port_econ: PortEconomy = EconomyManager.get_current_port_economy()
	if not port_econ:
		return

	# Sort goods by name for consistent display
	var good_ids: Array = port_econ.stocks.keys()
	good_ids.sort_custom(func(a, b):
		var ga: TradeGood = EconomyManager.goods_catalog.get(a)
		var gb: TradeGood = EconomyManager.goods_catalog.get(b)
		if ga and gb:
			return ga.good_name < gb.good_name
		return a < b
	)

	for good_id in good_ids:
		var trade_good: TradeGood = EconomyManager.goods_catalog.get(good_id)
		if not trade_good:
			continue
		_create_good_row(good_id, trade_good, port_econ)

	_update_all_rows()


func _create_good_row(good_id: String, trade_good: TradeGood, port_econ: PortEconomy) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	_goods_container.add_child(row)

	# Good name
	var name_label := Label.new()
	name_label.text = trade_good.good_name
	name_label.custom_minimum_size = Vector2(120, 0)
	name_label.add_theme_font_size_override("font_size", FONT_SIZE_NORMAL)
	row.add_child(name_label)

	# Price
	var price_label := Label.new()
	price_label.custom_minimum_size = Vector2(70, 0)
	price_label.add_theme_font_size_override("font_size", FONT_SIZE_NORMAL)
	row.add_child(price_label)

	# Stock bar
	var stock_hbox := HBoxContainer.new()
	stock_hbox.custom_minimum_size = Vector2(110, 0)
	stock_hbox.add_theme_constant_override("separation", 4)
	row.add_child(stock_hbox)

	var stock_bar := ProgressBar.new()
	stock_bar.min_value = 0
	stock_bar.max_value = PortEconomy.MAX_STOCK
	stock_bar.custom_minimum_size = Vector2(70, 16)
	stock_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stock_bar.show_percentage = false
	stock_hbox.add_child(stock_bar)

	var stock_label := Label.new()
	stock_label.add_theme_font_size_override("font_size", FONT_SIZE_SMALL)
	stock_hbox.add_child(stock_label)

	# Trend arrow
	var trend_label := Label.new()
	trend_label.custom_minimum_size = Vector2(45, 0)
	trend_label.add_theme_font_size_override("font_size", FONT_SIZE_NORMAL)
	trend_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(trend_label)

	# Buy button
	var buy_btn := Button.new()
	buy_btn.text = "Buy"
	buy_btn.custom_minimum_size = Vector2(60, 28)
	buy_btn.pressed.connect(_on_buy_pressed.bind(good_id, 1))
	row.add_child(buy_btn)

	# Sell button
	var sell_btn := Button.new()
	sell_btn.text = "Sell"
	sell_btn.custom_minimum_size = Vector2(60, 28)
	sell_btn.pressed.connect(_on_sell_pressed.bind(good_id, 1))
	row.add_child(sell_btn)

	# Player held quantity
	var held_label := Label.new()
	held_label.custom_minimum_size = Vector2(50, 0)
	held_label.add_theme_font_size_override("font_size", FONT_SIZE_NORMAL)
	row.add_child(held_label)

	_good_rows[good_id] = {
		"price_label": price_label,
		"stock_bar": stock_bar,
		"stock_label": stock_label,
		"trend_label": trend_label,
		"buy_btn": buy_btn,
		"sell_btn": sell_btn,
		"held_label": held_label,
	}


func _update_all_rows() -> void:
	var port_econ: PortEconomy = EconomyManager.get_current_port_economy()
	if not port_econ:
		return

	for good_id in _good_rows:
		var trade_good: TradeGood = EconomyManager.goods_catalog.get(good_id)
		if not trade_good:
			continue

		var row_data: Dictionary = _good_rows[good_id]
		var stock: int = port_econ.get_stock(good_id)
		var price: float = port_econ.calculate_price(trade_good)
		var tier: Dictionary = port_econ.get_price_tier(good_id)
		var trend: int = port_econ.get_trend(trade_good)

		# Price (colored by tier)
		var price_label: Label = row_data.price_label
		price_label.text = "%d g" % ceili(price)
		if not tier.is_empty():
			price_label.add_theme_color_override("font_color", tier.color)

		# Stock bar
		var stock_bar: ProgressBar = row_data.stock_bar
		stock_bar.value = stock

		var stock_label: Label = row_data.stock_label
		stock_label.text = str(stock)

		# Trend arrow
		var trend_label: Label = row_data.trend_label
		if trend > 0:
			trend_label.text = "^"
			trend_label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
		elif trend < 0:
			trend_label.text = "v"
			trend_label.add_theme_color_override("font_color", Color(0.3, 1.0, 0.3))
		else:
			trend_label.text = "-"
			trend_label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))

		# Buy button state
		var buy_btn: Button = row_data.buy_btn
		buy_btn.disabled = not EconomyManager.can_buy(good_id)

		# Sell button state
		var sell_btn: Button = row_data.sell_btn
		sell_btn.disabled = not EconomyManager.can_sell(good_id)

		# Player held quantity
		var held_label: Label = row_data.held_label
		var held_qty: int = EconomyManager.cargo.get(good_id, 0)
		held_label.text = str(held_qty) if held_qty > 0 else ""

	_update_status_bar()


func _update_status_bar() -> void:
	_gold_label.text = "Gold: %d" % EconomyManager.player_gold
	var used: int = EconomyManager.cargo_weight_used
	var cap: int = EconomyManager.get_cargo_capacity()
	_cargo_label.text = "Cargo: %d/%d tons" % [used, cap]
	_cargo_bar.max_value = cap
	_cargo_bar.value = used


func _open_market(port_id: String) -> void:
	_port_id = port_id

	# Get port display name
	var port_name := port_id.replace("_", " ").capitalize()
	_title_label.text = "%s Market" % port_name

	_populate_goods()
	_panel.visible = true
	_is_open = true


func _close_market() -> void:
	_panel.visible = false
	_is_open = false
	_port_id = ""


# --- Button Handlers ---

func _on_buy_pressed(good_id: String, base_qty: int) -> void:
	var qty := base_qty
	# Shift for bulk buy (5 units)
	if Input.is_key_pressed(KEY_SHIFT):
		qty = 5
	EconomyManager.buy_good(good_id, qty)
	_update_all_rows()


func _on_sell_pressed(good_id: String, base_qty: int) -> void:
	var qty := base_qty
	if Input.is_key_pressed(KEY_SHIFT):
		qty = 5
	EconomyManager.sell_good(good_id, qty)
	_update_all_rows()


# --- Signal Handlers ---

func _on_player_docked(port_id: String) -> void:
	_open_market(port_id)


func _on_player_departed(port_id: String) -> void:
	_close_market()


func _on_price_updated(port_id: String, _good_id: String, _new_price: float) -> void:
	if _is_open and port_id == _port_id:
		_update_all_rows()


func _on_cargo_changed(_cargo: Dictionary) -> void:
	if _is_open:
		_update_all_rows()

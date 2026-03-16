extends CanvasLayer
## Cargo hold display panel. Shows current gold, cargo capacity, and carried goods.
## Visible when NOT in the market screen. Acts as a persistent HUD element.

const FONT_SIZE_TITLE: int = 16
const FONT_SIZE_NORMAL: int = 14
const FONT_SIZE_SMALL: int = 12
const PANEL_WIDTH: int = 200
const PANEL_MAX_HEIGHT: int = 300

var _panel: PanelContainer
var _gold_label: Label
var _cargo_label: Label
var _cargo_bar: ProgressBar
var _goods_list: VBoxContainer
var _empty_label: Label

var _market_open: bool = false


func _ready() -> void:
	layer = 5  # Below market screen
	_create_ui()

	GameEvents.player_docked.connect(_on_player_docked)
	GameEvents.player_departed.connect(_on_player_departed)
	GameEvents.cargo_changed.connect(_on_cargo_changed)
	GameEvents.trade_completed.connect(_on_trade_completed)
	GameEvents.gold_changed.connect(_on_gold_changed)

	# Initial update deferred to let EconomyManager initialize
	call_deferred("_update_display")


func _create_ui() -> void:
	# Anchor to bottom-right
	var anchor := Control.new()
	anchor.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	anchor.position = Vector2(-PANEL_WIDTH - 16, -PANEL_MAX_HEIGHT - 16)
	add_child(anchor)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	_panel.position = Vector2(0, 0)
	anchor.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	# Title
	var title := Label.new()
	title.text = "Cargo Hold"
	title.add_theme_font_size_override("font_size", FONT_SIZE_TITLE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	# Gold display
	_gold_label = Label.new()
	_gold_label.text = "Gold: 500"
	_gold_label.add_theme_font_size_override("font_size", FONT_SIZE_NORMAL)
	_gold_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	vbox.add_child(_gold_label)

	# Cargo capacity
	var cargo_hbox := HBoxContainer.new()
	cargo_hbox.add_theme_constant_override("separation", 6)
	vbox.add_child(cargo_hbox)

	_cargo_label = Label.new()
	_cargo_label.text = "0/120 tons"
	_cargo_label.add_theme_font_size_override("font_size", FONT_SIZE_SMALL)
	cargo_hbox.add_child(_cargo_label)

	_cargo_bar = ProgressBar.new()
	_cargo_bar.min_value = 0
	_cargo_bar.max_value = EconomyManager.get_cargo_capacity()
	_cargo_bar.value = 0
	_cargo_bar.custom_minimum_size = Vector2(80, 14)
	_cargo_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_cargo_bar.show_percentage = false
	cargo_hbox.add_child(_cargo_bar)

	vbox.add_child(HSeparator.new())

	# Goods list
	_goods_list = VBoxContainer.new()
	_goods_list.add_theme_constant_override("separation", 2)
	vbox.add_child(_goods_list)

	_empty_label = Label.new()
	_empty_label.text = "Empty hold"
	_empty_label.add_theme_font_size_override("font_size", FONT_SIZE_SMALL)
	_empty_label.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_goods_list.add_child(_empty_label)


func _update_display() -> void:
	_gold_label.text = "Gold: %d" % EconomyManager.player_gold

	var used: int = EconomyManager.cargo_weight_used
	var cap: int = EconomyManager.get_cargo_capacity()
	_cargo_label.text = "%d/%d tons" % [used, cap]
	_cargo_bar.max_value = cap
	_cargo_bar.value = used

	# Rebuild goods list
	for child in _goods_list.get_children():
		child.queue_free()

	if EconomyManager.cargo.is_empty():
		_empty_label = Label.new()
		_empty_label.text = "Empty hold"
		_empty_label.add_theme_font_size_override("font_size", FONT_SIZE_SMALL)
		_empty_label.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
		_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_goods_list.add_child(_empty_label)
	else:
		# Sort by good name
		var sorted_ids: Array = EconomyManager.cargo.keys()
		sorted_ids.sort_custom(func(a, b):
			var ga: TradeGood = EconomyManager.goods_catalog.get(a)
			var gb: TradeGood = EconomyManager.goods_catalog.get(b)
			if ga and gb:
				return ga.good_name < gb.good_name
			return a < b
		)

		for good_id in sorted_ids:
			var qty: int = EconomyManager.cargo[good_id]
			var trade_good: TradeGood = EconomyManager.goods_catalog.get(good_id)
			if not trade_good or qty <= 0:
				continue

			var row := HBoxContainer.new()
			_goods_list.add_child(row)

			var name_label := Label.new()
			name_label.text = trade_good.good_name
			name_label.add_theme_font_size_override("font_size", FONT_SIZE_SMALL)
			name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(name_label)

			var qty_label := Label.new()
			qty_label.text = "x%d" % qty
			qty_label.add_theme_font_size_override("font_size", FONT_SIZE_SMALL)
			qty_label.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
			row.add_child(qty_label)

			var weight_label := Label.new()
			weight_label.text = "(%dt)" % (trade_good.weight * qty)
			weight_label.add_theme_font_size_override("font_size", FONT_SIZE_SMALL)
			weight_label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
			row.add_child(weight_label)


func _on_player_docked(_port_id: String) -> void:
	_market_open = true
	_panel.visible = false


func _on_player_departed(_port_id: String) -> void:
	_market_open = false
	_panel.visible = true
	_update_display()


func _on_cargo_changed(_cargo: Dictionary) -> void:
	if not _market_open:
		_update_display()


func _on_gold_changed(_new_amount: int) -> void:
	if not _market_open:
		_update_display()


func _on_trade_completed(_port_id: String, _good_id: String, _quantity: int, _is_buy: bool) -> void:
	# Always update when a trade happens, even if market is open,
	# so cargo panel is fresh when market closes
	_update_display()

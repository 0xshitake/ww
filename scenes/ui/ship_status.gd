extends CanvasLayer
## Ship Status HUD — compact panel in the bottom-left corner.
## Shows hull bar, sail condition, crew count, morale tier, provisions days.

var _panel: PanelContainer
var _hull_bar: ProgressBar
var _hull_label: Label
var _sail_label: Label
var _crew_label: Label
var _morale_label: Label
var _provisions_label: Label
var _ship_type_label: Label
var _gold_label: Label


func _ready() -> void:
	layer = 10
	_create_ui()

	# Listen for signals to flash/highlight changes
	GameEvents.ship_damaged.connect(_on_ship_damaged)
	GameEvents.ship_repaired.connect(_on_ship_repaired)
	GameEvents.crew_morale_changed.connect(_on_morale_changed)
	GameEvents.provisions_low.connect(_on_provisions_low)
	GameEvents.provisions_depleted.connect(_on_provisions_depleted)


func _process(_delta: float) -> void:
	if not ShipManager:
		return
	_update_display()


func _update_display() -> void:
	var hull_pct := ShipManager.get_hull_percentage()
	_hull_bar.value = hull_pct
	_hull_label.text = "Hull: %d%%" % int(hull_pct)

	# Hull bar color: green > yellow > red
	var bar_style := _hull_bar.get("theme_override_styles/fill") as StyleBoxFlat
	if bar_style:
		if hull_pct > 60.0:
			bar_style.bg_color = Color(0.2, 0.75, 0.2)
		elif hull_pct > 30.0:
			bar_style.bg_color = Color(0.85, 0.75, 0.15)
		else:
			bar_style.bg_color = Color(0.85, 0.2, 0.15)

	_sail_label.text = "Sails: %d%%" % int(ShipManager.sail_condition)

	var cm := ShipManager.crew
	_crew_label.text = "Crew: %d/%d" % [cm.current_crew, cm.max_crew]
	_morale_label.text = "Morale: %s" % cm.get_tier_name()

	# Color morale label based on tier
	match cm.current_tier:
		CrewManager.MoraleTier.HIGH_SPIRITS:
			_morale_label.add_theme_color_override("font_color", Color(0.3, 0.85, 0.3))
		CrewManager.MoraleTier.CONTENT:
			_morale_label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
		CrewManager.MoraleTier.DISGRUNTLED:
			_morale_label.add_theme_color_override("font_color", Color(0.9, 0.7, 0.2))
		CrewManager.MoraleTier.MUTINOUS:
			_morale_label.add_theme_color_override("font_color", Color(0.9, 0.2, 0.2))

	var prov := ShipManager.provisions
	_provisions_label.text = "Provisions: %.1f days" % prov.days_remaining
	if prov.days_remaining <= Provisions.LOW_THRESHOLD:
		_provisions_label.add_theme_color_override("font_color", Color(0.9, 0.3, 0.2))
	else:
		_provisions_label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))

	_ship_type_label.text = ShipManager.current_stats.ship_type
	_gold_label.text = "Gold: %d" % ShipManager.gold


func _create_ui() -> void:
	# Anchor panel to bottom-left
	var anchor := Control.new()
	anchor.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	anchor.grow_horizontal = Control.GROW_DIRECTION_END
	anchor.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(anchor)

	_panel = PanelContainer.new()
	_panel.position = Vector2(12, -180)
	_panel.custom_minimum_size = Vector2(200, 160)

	# Panel background
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.1, 0.1, 0.15, 0.85)
	bg.border_color = Color(0.4, 0.4, 0.5, 0.6)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(4)
	bg.set_content_margin_all(8)
	_panel.add_theme_stylebox_override("panel", bg)
	anchor.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	_panel.add_child(vbox)

	# Ship type header
	_ship_type_label = Label.new()
	_ship_type_label.text = "Sloop"
	_ship_type_label.add_theme_font_size_override("font_size", 14)
	_ship_type_label.add_theme_color_override("font_color", Color(0.8, 0.75, 0.5))
	_ship_type_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_ship_type_label)

	# Hull bar
	_hull_bar = ProgressBar.new()
	_hull_bar.max_value = 100.0
	_hull_bar.value = 100.0
	_hull_bar.show_percentage = false
	_hull_bar.custom_minimum_size = Vector2(0, 12)

	var fill_style := StyleBoxFlat.new()
	fill_style.bg_color = Color(0.2, 0.75, 0.2)
	fill_style.set_corner_radius_all(2)
	_hull_bar.add_theme_stylebox_override("fill", fill_style)

	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.2, 0.2, 0.2)
	bar_bg.set_corner_radius_all(2)
	_hull_bar.add_theme_stylebox_override("background", bar_bg)
	vbox.add_child(_hull_bar)

	# Hull label
	_hull_label = Label.new()
	_hull_label.text = "Hull: 100%"
	_hull_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_hull_label)

	# Sail condition
	_sail_label = Label.new()
	_sail_label.text = "Sails: 100%"
	_sail_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_sail_label)

	# Crew count
	_crew_label = Label.new()
	_crew_label.text = "Crew: 0/0"
	_crew_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_crew_label)

	# Morale
	_morale_label = Label.new()
	_morale_label.text = "Morale: Content"
	_morale_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_morale_label)

	# Provisions
	_provisions_label = Label.new()
	_provisions_label.text = "Provisions: 30.0 days"
	_provisions_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_provisions_label)

	# Gold
	_gold_label = Label.new()
	_gold_label.text = "Gold: 200"
	_gold_label.add_theme_font_size_override("font_size", 13)
	_gold_label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.3))
	vbox.add_child(_gold_label)


# === Signal callbacks for visual feedback ===

func _on_ship_damaged(section: String, _amount: float) -> void:
	var target_label := _sail_label if section == "sails" else _hull_label
	target_label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
	get_tree().create_timer(0.5).timeout.connect(
		func(): target_label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	)


func _on_ship_repaired(section: String, _amount: float) -> void:
	var target_label := _sail_label if section == "sails" else _hull_label
	target_label.add_theme_color_override("font_color", Color(0.3, 1.0, 0.3))
	get_tree().create_timer(0.5).timeout.connect(
		func(): target_label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	)


func _on_morale_changed(_new_tier: int) -> void:
	pass  # Color update happens in _update_display()


func _on_provisions_low(_days: int) -> void:
	pass  # Color update happens in _update_display()


func _on_provisions_depleted() -> void:
	pass  # Color update happens in _update_display()

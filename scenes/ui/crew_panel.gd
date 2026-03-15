extends CanvasLayer
## Crew Panel — toggled with C key.
## Shows detailed crew info, officer roster, provisions, and repair controls (when docked).

var _panel: PanelContainer
var _visible: bool = false

# Labels
var _crew_count_label: Label
var _morale_bar: ProgressBar
var _morale_tier_label: Label
var _provisions_label: Label
var _provisions_detail_label: Label
var _ship_type_label: Label
var _ship_desc_label: Label

# Officers
var _officers_container: VBoxContainer

# Repair section (only visible when docked)
var _repair_section: VBoxContainer
var _repair_buttons: Dictionary = {}  # section_name -> Button
var _repair_sails_button: Button
var _restock_button: Button
var _gold_label: Label

# Hull section displays
var _hull_section_labels: Dictionary = {}  # section_name -> Label


func _ready() -> void:
	layer = 11
	_create_ui()
	_panel.visible = false

	GameEvents.player_docked.connect(_on_docked)
	GameEvents.player_departed.connect(_on_departed)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_C:
			_toggle_panel()


func _toggle_panel() -> void:
	_visible = not _visible
	_panel.visible = _visible
	if _visible:
		_refresh()


func _process(_delta: float) -> void:
	if _visible and ShipManager:
		_refresh()


func _refresh() -> void:
	if not ShipManager:
		return

	var cm := ShipManager.crew
	var prov := ShipManager.provisions

	_crew_count_label.text = "Crew: %d / %d" % [cm.current_crew, cm.max_crew]

	_morale_bar.value = cm.morale
	_morale_tier_label.text = "%s (%.0f)" % [cm.get_tier_name(), cm.morale]

	# Morale bar color
	var fill_style := _morale_bar.get("theme_override_styles/fill") as StyleBoxFlat
	if fill_style:
		match cm.current_tier:
			CrewManager.MoraleTier.HIGH_SPIRITS:
				fill_style.bg_color = Color(0.3, 0.85, 0.3)
			CrewManager.MoraleTier.CONTENT:
				fill_style.bg_color = Color(0.4, 0.6, 0.8)
			CrewManager.MoraleTier.DISGRUNTLED:
				fill_style.bg_color = Color(0.9, 0.7, 0.2)
			CrewManager.MoraleTier.MUTINOUS:
				fill_style.bg_color = Color(0.9, 0.2, 0.2)

	# Provisions
	_provisions_label.text = "Provisions: %.1f days remaining" % prov.days_remaining
	var rate_text := "Consumption: 1 day / %.0f sec" % Provisions.SECONDS_PER_DAY
	if ShipManager.is_docked:
		rate_text += " (paused - docked)"
	_provisions_detail_label.text = rate_text

	# Ship info
	_ship_type_label.text = "Ship: %s" % ShipManager.current_stats.ship_type
	_ship_desc_label.text = ShipManager.current_stats.description

	# Officers
	_refresh_officers()

	# Hull sections
	_refresh_hull_sections()

	# Repair section visibility
	_repair_section.visible = ShipManager.is_docked

	# Gold
	_gold_label.text = "Gold: %d" % ShipManager.gold

	# Update repair button states
	if ShipManager.is_docked:
		_update_repair_buttons()


func _refresh_officers() -> void:
	# Clear old officer labels
	for child in _officers_container.get_children():
		child.queue_free()

	for officer in ShipManager.crew.officers:
		var label := Label.new()
		label.text = "%s — %s (Skill: %d)" % [officer.name, officer.role, officer.skill]
		label.add_theme_font_size_override("font_size", 13)
		_officers_container.add_child(label)


func _refresh_hull_sections() -> void:
	for section_name in ShipManager.hull_sections.keys():
		if _hull_section_labels.has(section_name):
			var hp: float = ShipManager.hull_sections[section_name]
			var max_hp: float = ShipManager.section_max
			var pct := 0.0
			if max_hp > 0.0:
				pct = hp / max_hp * 100.0
			_hull_section_labels[section_name].text = "%s: %.0f / %.0f (%.0f%%)" % [
				section_name.capitalize(), hp, max_hp, pct
			]

			# Color based on condition
			if pct > 60.0:
				_hull_section_labels[section_name].add_theme_color_override("font_color", Color(0.3, 0.85, 0.3))
			elif pct > 30.0:
				_hull_section_labels[section_name].add_theme_color_override("font_color", Color(0.9, 0.7, 0.2))
			else:
				_hull_section_labels[section_name].add_theme_color_override("font_color", Color(0.9, 0.2, 0.2))


func _update_repair_buttons() -> void:
	for section_name in _repair_buttons.keys():
		var hp: float = ShipManager.hull_sections[section_name]
		var missing := ShipManager.section_max - hp
		var cost := int(ceilf(missing)) * 2
		var btn: Button = _repair_buttons[section_name]
		if missing <= 0.0:
			btn.text = "Repair %s: OK" % section_name.capitalize()
			btn.disabled = true
		else:
			btn.text = "Repair %s: %d gold" % [section_name.capitalize(), cost]
			btn.disabled = cost > ShipManager.gold

	# Sails
	var sail_missing := 100.0 - ShipManager.sail_condition
	var sail_cost := int(ceilf(sail_missing)) * 3
	if sail_missing <= 0.0:
		_repair_sails_button.text = "Repair Sails: OK"
		_repair_sails_button.disabled = true
	else:
		_repair_sails_button.text = "Repair Sails: %d gold" % sail_cost
		_repair_sails_button.disabled = sail_cost > ShipManager.gold

	# Restock provisions
	var restock_cost := Provisions.RESTOCK_COST_PER_DAY * 5
	_restock_button.text = "Restock +5 days: %d gold" % restock_cost
	_restock_button.disabled = ShipManager.gold < restock_cost


func _create_ui() -> void:
	# Center panel
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.custom_minimum_size = Vector2(420, 500)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.08, 0.12, 0.95)
	bg.border_color = Color(0.5, 0.45, 0.3, 0.8)
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(6)
	bg.set_content_margin_all(16)
	_panel.add_theme_stylebox_override("panel", bg)
	add_child(_panel)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(400, 480)
	_panel.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(vbox)

	# Title
	var title := Label.new()
	title.text = "Ship & Crew"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.85, 0.78, 0.5))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	_add_separator(vbox)

	# Ship info
	_ship_type_label = Label.new()
	_ship_type_label.text = "Ship: Sloop"
	_ship_type_label.add_theme_font_size_override("font_size", 14)
	vbox.add_child(_ship_type_label)

	_ship_desc_label = Label.new()
	_ship_desc_label.text = ""
	_ship_desc_label.add_theme_font_size_override("font_size", 12)
	_ship_desc_label.add_theme_color_override("font_color", Color(0.65, 0.65, 0.65))
	_ship_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_ship_desc_label)

	_add_separator(vbox)

	# Crew section
	var crew_header := Label.new()
	crew_header.text = "Crew"
	crew_header.add_theme_font_size_override("font_size", 16)
	crew_header.add_theme_color_override("font_color", Color(0.75, 0.72, 0.55))
	vbox.add_child(crew_header)

	_crew_count_label = Label.new()
	_crew_count_label.text = "Crew: 0 / 0"
	_crew_count_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_crew_count_label)

	# Morale bar
	var morale_row := HBoxContainer.new()
	vbox.add_child(morale_row)

	var morale_prefix := Label.new()
	morale_prefix.text = "Morale: "
	morale_prefix.add_theme_font_size_override("font_size", 13)
	morale_row.add_child(morale_prefix)

	_morale_bar = ProgressBar.new()
	_morale_bar.max_value = 100.0
	_morale_bar.value = 60.0
	_morale_bar.show_percentage = false
	_morale_bar.custom_minimum_size = Vector2(120, 14)
	_morale_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var m_fill := StyleBoxFlat.new()
	m_fill.bg_color = Color(0.4, 0.6, 0.8)
	m_fill.set_corner_radius_all(2)
	_morale_bar.add_theme_stylebox_override("fill", m_fill)

	var m_bg := StyleBoxFlat.new()
	m_bg.bg_color = Color(0.2, 0.2, 0.2)
	m_bg.set_corner_radius_all(2)
	_morale_bar.add_theme_stylebox_override("background", m_bg)
	morale_row.add_child(_morale_bar)

	_morale_tier_label = Label.new()
	_morale_tier_label.text = " Content (60)"
	_morale_tier_label.add_theme_font_size_override("font_size", 13)
	morale_row.add_child(_morale_tier_label)

	_add_separator(vbox)

	# Officers
	var officers_header := Label.new()
	officers_header.text = "Officers"
	officers_header.add_theme_font_size_override("font_size", 16)
	officers_header.add_theme_color_override("font_color", Color(0.75, 0.72, 0.55))
	vbox.add_child(officers_header)

	_officers_container = VBoxContainer.new()
	_officers_container.add_theme_constant_override("separation", 2)
	vbox.add_child(_officers_container)

	_add_separator(vbox)

	# Provisions
	var prov_header := Label.new()
	prov_header.text = "Provisions"
	prov_header.add_theme_font_size_override("font_size", 16)
	prov_header.add_theme_color_override("font_color", Color(0.75, 0.72, 0.55))
	vbox.add_child(prov_header)

	_provisions_label = Label.new()
	_provisions_label.text = "Provisions: 30.0 days remaining"
	_provisions_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_provisions_label)

	_provisions_detail_label = Label.new()
	_provisions_detail_label.text = ""
	_provisions_detail_label.add_theme_font_size_override("font_size", 12)
	_provisions_detail_label.add_theme_color_override("font_color", Color(0.55, 0.55, 0.55))
	vbox.add_child(_provisions_detail_label)

	_add_separator(vbox)

	# Hull sections
	var hull_header := Label.new()
	hull_header.text = "Hull Sections"
	hull_header.add_theme_font_size_override("font_size", 16)
	hull_header.add_theme_color_override("font_color", Color(0.75, 0.72, 0.55))
	vbox.add_child(hull_header)

	for section_name in ["bow", "port", "starboard", "stern"]:
		var label := Label.new()
		label.text = "%s: 0 / 0" % section_name.capitalize()
		label.add_theme_font_size_override("font_size", 13)
		vbox.add_child(label)
		_hull_section_labels[section_name] = label

	_add_separator(vbox)

	# Gold display
	_gold_label = Label.new()
	_gold_label.text = "Gold: 200"
	_gold_label.add_theme_font_size_override("font_size", 14)
	_gold_label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.3))
	vbox.add_child(_gold_label)

	_add_separator(vbox)

	# Repair section (only shown when docked)
	_repair_section = VBoxContainer.new()
	_repair_section.add_theme_constant_override("separation", 4)
	_repair_section.visible = false
	vbox.add_child(_repair_section)

	var repair_header := Label.new()
	repair_header.text = "Port Services"
	repair_header.add_theme_font_size_override("font_size", 16)
	repair_header.add_theme_color_override("font_color", Color(0.75, 0.72, 0.55))
	_repair_section.add_child(repair_header)

	# Repair buttons for each hull section
	for section_name in ["bow", "port", "starboard", "stern"]:
		var btn := Button.new()
		btn.text = "Repair %s" % section_name.capitalize()
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(_on_repair_section.bind(section_name))
		_repair_section.add_child(btn)
		_repair_buttons[section_name] = btn

	# Repair sails button
	_repair_sails_button = Button.new()
	_repair_sails_button.text = "Repair Sails"
	_repair_sails_button.add_theme_font_size_override("font_size", 13)
	_repair_sails_button.pressed.connect(_on_repair_sails)
	_repair_section.add_child(_repair_sails_button)

	# Restock provisions button
	_restock_button = Button.new()
	_restock_button.text = "Restock +5 days"
	_restock_button.add_theme_font_size_override("font_size", 13)
	_restock_button.pressed.connect(_on_restock_provisions)
	_repair_section.add_child(_restock_button)

	# Close hint
	_add_separator(vbox)
	var close_hint := Label.new()
	close_hint.text = "Press C to close"
	close_hint.add_theme_font_size_override("font_size", 12)
	close_hint.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
	close_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(close_hint)


func _add_separator(parent: VBoxContainer) -> void:
	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 4)
	parent.add_child(sep)


# === Port service callbacks ===

func _on_repair_section(section_name: String) -> void:
	var spent := ShipManager.repair_section(section_name)
	if spent > 0:
		print("Repaired %s for %d gold" % [section_name, spent])


func _on_repair_sails() -> void:
	var spent := ShipManager.repair_sails()
	if spent > 0:
		print("Repaired sails for %d gold" % spent)


func _on_restock_provisions() -> void:
	var purchased := ShipManager.restock_provisions(5.0)
	if purchased > 0.0:
		print("Restocked %.0f days of provisions" % purchased)


# === Signal handlers ===

func _on_docked(_port_id: String) -> void:
	if _visible:
		_refresh()


func _on_departed(_port_id: String) -> void:
	if _visible:
		_refresh()

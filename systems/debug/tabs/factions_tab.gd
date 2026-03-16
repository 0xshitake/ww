extends DebugTab
## Factions tab — reputation values and tiers for all 4 factions.

## Tier colors for visual feedback.
const TIER_COLORS: Array = [
	Color(1.0, 0.2, 0.2),   # Hostile (red)
	Color(1.0, 0.5, 0.2),   # Unfriendly (orange)
	Color(0.9, 0.7, 0.3),   # Wary (yellow)
	Color(0.8, 0.8, 0.8),   # Neutral (grey)
	Color(0.6, 0.8, 0.6),   # Acquainted (light green)
	Color(0.3, 0.9, 0.3),   # Friendly (green)
	Color(0.3, 0.7, 1.0),   # Trusted (blue)
	Color(1.0, 0.85, 0.2),  # Allied (gold)
]

var _faction_labels: Dictionary = {}  # faction_id -> { "value": Label, "tier": Label }


func _ready() -> void:
	super._ready()

	_add_section("Faction Reputation")

	# We build the rows dynamically for all factions.
	# Do a deferred setup so FactionManager is available.
	call_deferred("_build_faction_rows")


func _build_faction_rows() -> void:
	var fm := _get_faction_manager()
	if not fm:
		_add_label_row("Status")
		_labels["Status"].text = "FactionManager unavailable"
		return

	var faction_ids: Array = fm.get_all_faction_ids() if fm.has_method("get_all_faction_ids") else []

	for faction_id in faction_ids:
		var faction = fm.get_faction(faction_id) if fm.has_method("get_faction") else null
		var display_name: String = faction_id.capitalize()
		if faction and "display_name" in faction:
			display_name = faction.display_name

		# Section per faction
		_add_separator()

		var hbox := HBoxContainer.new()
		hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		# Name
		var name_label := Label.new()
		name_label.text = display_name
		name_label.add_theme_font_size_override("font_size", 13)
		name_label.add_theme_color_override("font_color", Color(0.8, 0.7, 0.3))
		name_label.custom_minimum_size.x = 100
		hbox.add_child(name_label)

		# Value
		var value_label := Label.new()
		value_label.add_theme_font_size_override("font_size", 13)
		value_label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
		value_label.custom_minimum_size.x = 60
		hbox.add_child(value_label)

		# Tier name
		var tier_label := Label.new()
		tier_label.add_theme_font_size_override("font_size", 13)
		tier_label.custom_minimum_size.x = 100
		hbox.add_child(tier_label)

		add_child(hbox)
		_faction_labels[faction_id] = {
			"value": value_label,
			"tier": tier_label,
		}


func update_tab() -> void:
	var fm := _get_faction_manager()
	if not fm:
		return

	for faction_id in _faction_labels:
		var labels: Dictionary = _faction_labels[faction_id]
		var rep: float = fm.get_reputation(faction_id) if fm.has_method("get_reputation") else 0.0
		var tier: int = fm.get_tier(faction_id) if fm.has_method("get_tier") else 3
		var tier_name: String = fm.get_tier_name_for(faction_id) if fm.has_method("get_tier_name_for") else "?"

		labels["value"].text = "%.1f" % rep
		labels["tier"].text = tier_name

		# Apply tier color
		var color_idx := clampi(tier, 0, TIER_COLORS.size() - 1)
		labels["tier"].add_theme_color_override("font_color", TIER_COLORS[color_idx])


func _get_faction_manager() -> Node:
	return Engine.get_main_loop().root.get_node_or_null("FactionManager") if Engine.get_main_loop() else null

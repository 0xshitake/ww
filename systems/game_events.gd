extends Node
## Global signal bus. Every inter-system message goes through here.
## No system ever calls another system's methods directly.

# === Navigation ===
signal player_docked(port_id: String)
signal player_departed(port_id: String)
signal player_moved(position: Vector2, cell: Vector2i)

# === Exploration ===
signal tile_revealed(cell: Vector2i)
signal port_discovered(port_id: String)
signal region_entered(region_id: String)

# === Economy ===
signal gold_changed(new_amount: int)
signal trade_completed(port_id: String, good_id: String, quantity: int, is_buy: bool)
signal cargo_changed(cargo: Dictionary)
signal price_updated(port_id: String, good_id: String, new_price: float)

# === Quests ===
signal quest_available(quest_id: String, port_id: String)
signal quest_accepted(quest_id: String)
signal quest_objective_completed(quest_id: String, objective_id: String)
signal quest_completed(quest_id: String)
signal quest_failed(quest_id: String)

# === Factions ===
signal reputation_changed(faction_id: String, old_tier: int, new_tier: int)

# === Wind & Weather ===
signal wind_changed(direction: float, strength: float)
signal weather_changed(weather_type: String, intensity: float)
signal weather_event_started(event_type: String)
signal weather_event_ended(event_type: String)

# === Ship & Crew ===
signal ship_damaged(section: String, amount: float)
signal ship_repaired(section: String, amount: float)
signal crew_morale_changed(new_tier: int)
signal crew_count_changed(new_count: int, max_count: int)
signal provisions_low(days_remaining: int)
signal provisions_depleted()

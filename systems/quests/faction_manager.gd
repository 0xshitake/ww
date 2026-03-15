extends Node
## Autoload singleton managing faction reputation.
## Tracks reputation values, computes tiers, and handles conflict transmission.
## Communicates exclusively through GameEvents signals.

const CONFLICT_TRANSMISSION_RATE: float = 0.5  # rival penalty = gain * this
const MIN_REPUTATION: float = -100.0
const MAX_REPUTATION: float = 100.0
const STARTING_REPUTATION: float = 0.0  # Tier 3 (Neutral)

# faction_id -> Faction resource
var _factions: Dictionary = {}
# faction_id -> current reputation float value
var _reputation: Dictionary = {}


func _ready() -> void:
	_define_factions()
	_initialize_reputation()


# --- Public API (read-only, for UI and QuestManager) ---

func get_reputation(faction_id: String) -> float:
	return _reputation.get(faction_id, 0.0)


func get_tier(faction_id: String) -> int:
	return Faction.get_tier_for_value(get_reputation(faction_id))


func get_tier_name_for(faction_id: String) -> String:
	return Faction.get_tier_name(get_tier(faction_id))


func get_faction(faction_id: String) -> Faction:
	return _factions.get(faction_id, null)


func get_all_faction_ids() -> Array:
	return _factions.keys()


# --- Reputation Modification ---

func change_reputation(faction_id: String, amount: float) -> void:
	if not _reputation.has(faction_id):
		push_warning("FactionManager: unknown faction '%s'" % faction_id)
		return

	var old_value: float = _reputation[faction_id]
	var old_tier: int = Faction.get_tier_for_value(old_value)

	_reputation[faction_id] = clampf(old_value + amount, MIN_REPUTATION, MAX_REPUTATION)
	var new_tier: int = Faction.get_tier_for_value(_reputation[faction_id])

	if old_tier != new_tier:
		GameEvents.reputation_changed.emit(faction_id, old_tier, new_tier)
		print("FactionManager: %s reputation tier %s -> %s (%s -> %s)" % [
			faction_id,
			Faction.get_tier_name(old_tier),
			Faction.get_tier_name(new_tier),
			"%.1f" % old_value,
			"%.1f" % _reputation[faction_id],
		])

	# Conflict transmission: penalize rivals
	var faction: Faction = _factions.get(faction_id, null)
	if faction and amount > 0.0:
		var penalty: float = -amount * CONFLICT_TRANSMISSION_RATE
		for rival_id in faction.rivals:
			_apply_rival_penalty(rival_id, penalty)


func _apply_rival_penalty(rival_id: String, penalty: float) -> void:
	if not _reputation.has(rival_id):
		return

	var old_value: float = _reputation[rival_id]
	var old_tier: int = Faction.get_tier_for_value(old_value)

	_reputation[rival_id] = clampf(old_value + penalty, MIN_REPUTATION, MAX_REPUTATION)
	var new_tier: int = Faction.get_tier_for_value(_reputation[rival_id])

	if old_tier != new_tier:
		GameEvents.reputation_changed.emit(rival_id, old_tier, new_tier)
		print("FactionManager: %s reputation tier %s -> %s (conflict transmission)" % [
			rival_id,
			Faction.get_tier_name(old_tier),
			Faction.get_tier_name(new_tier),
		])


# --- Initialization ---

func _define_factions() -> void:
	_add_faction("spain", "Spain", ["england", "pirates"])
	_add_faction("england", "England", ["spain", "netherlands"])
	_add_faction("netherlands", "Netherlands", ["england", "pirates"])
	_add_faction("pirates", "Pirates", ["spain", "netherlands"])


func _add_faction(id: String, display_name: String, rivals: Array) -> void:
	var faction := Faction.new()
	faction.id = id
	faction.display_name = display_name
	for r in rivals:
		faction.rivals.append(str(r))
	_factions[id] = faction


func _initialize_reputation() -> void:
	for faction_id in _factions:
		_reputation[faction_id] = STARTING_REPUTATION
	print("FactionManager: initialized %d factions at Neutral" % _factions.size())

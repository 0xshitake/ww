class_name CrewManager
extends RefCounted
## Manages crew headcount, morale, and named officers.
## Owned by ShipManager — not an autoload on its own.

# --- Morale tier thresholds ---
enum MoraleTier { MUTINOUS = 0, DISGRUNTLED = 1, CONTENT = 2, HIGH_SPIRITS = 3 }

const MORALE_TIER_NAMES: Dictionary = {
	MoraleTier.MUTINOUS: "Mutinous",
	MoraleTier.DISGRUNTLED: "Disgruntled",
	MoraleTier.CONTENT: "Content",
	MoraleTier.HIGH_SPIRITS: "High Spirits",
}

const MORALE_TIER_THRESHOLDS: Array = [0, 25, 50, 75]  # lower bounds

# --- Officer names pool ---
const FIRST_NAMES: Array = [
	"Alistair", "Barnaby", "Cedric", "Desmond", "Edmund",
	"Fletcher", "Geoffrey", "Horatio", "Ignatius", "Jasper",
	"Klaus", "Lachlan", "Malcolm", "Nigel", "Oswald",
	"Percival", "Quentin", "Reginald", "Sebastian", "Thaddeus",
]
const LAST_NAMES: Array = [
	"Blackwood", "Cromwell", "Drake", "Everett", "Fitzroy",
	"Grenville", "Hawkins", "Ironside", "Jarvis", "Kensington",
	"Lancaster", "Montague", "Northcott", "Pembroke", "Raleigh",
	"Stanton", "Trelawney", "Underwood", "Whitmore", "York",
]

# --- State ---
var current_crew: int = 0
var max_crew: int = 0
var morale: float = 60.0  # starts in Content tier
var current_tier: int = MoraleTier.CONTENT
var officers: Array = []  # Array of Dictionaries: { name, role, skill }

var _rng: RandomNumberGenerator


func _init() -> void:
	_rng = RandomNumberGenerator.new()
	_rng.randomize()


func setup(crew_capacity: int) -> void:
	max_crew = crew_capacity
	current_crew = int(max_crew * 0.8)  # start at 80%
	morale = 60.0
	current_tier = _calculate_tier(morale)
	_generate_starting_officers()


func _generate_starting_officers() -> void:
	officers.clear()
	officers.append(_create_officer("Navigator"))
	officers.append(_create_officer("Quartermaster"))


func _create_officer(role: String) -> Dictionary:
	var first: String = FIRST_NAMES[_rng.randi_range(0, FIRST_NAMES.size() - 1)]
	var last: String = LAST_NAMES[_rng.randi_range(0, LAST_NAMES.size() - 1)]
	return {
		"name": first + " " + last,
		"role": role,
		"skill": _rng.randi_range(3, 7),
	}


func get_navigator_skill() -> int:
	for officer in officers:
		if officer.role == "Navigator":
			return officer.skill
	return 0


func get_quartermaster_skill() -> int:
	for officer in officers:
		if officer.role == "Quartermaster":
			return officer.skill
	return 0


## Returns the speed multiplier from morale (1.0 = normal, <1.0 = penalty).
func get_morale_speed_factor() -> float:
	match current_tier:
		MoraleTier.MUTINOUS:
			return 0.75
		MoraleTier.DISGRUNTLED:
			return 0.90
		_:
			return 1.0


## Adjust morale by the given amount (positive or negative).
## Returns true if the tier changed.
func adjust_morale(amount: float) -> bool:
	var old_tier := current_tier
	morale = clampf(morale + amount, 0.0, 100.0)
	current_tier = _calculate_tier(morale)
	return current_tier != old_tier


## Lose one crew member. Returns true if any crew remain.
func lose_crew(count: int = 1) -> bool:
	current_crew = maxi(current_crew - count, 0)
	return current_crew > 0


func get_tier_name() -> String:
	return MORALE_TIER_NAMES.get(current_tier, "Unknown")


func _calculate_tier(value: float) -> int:
	if value >= 75.0:
		return MoraleTier.HIGH_SPIRITS
	elif value >= 50.0:
		return MoraleTier.CONTENT
	elif value >= 25.0:
		return MoraleTier.DISGRUNTLED
	else:
		return MoraleTier.MUTINOUS

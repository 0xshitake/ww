class_name Faction
extends Resource
## Data container for a single faction. Holds identity and relationship info.
## Runtime reputation state lives in FactionManager.

var id: String = ""
var display_name: String = ""
var rivals: Array[String] = []  # faction_ids of rival factions

# 8-tier reputation system
const TIER_NAMES: Array[String] = [
	"Hostile",      # Tier 0: -100 to -75
	"Unfriendly",   # Tier 1:  -75 to -50
	"Wary",         # Tier 2:  -50 to -25
	"Neutral",      # Tier 3:  -25 to  25
	"Acquainted",   # Tier 4:   25 to  50
	"Friendly",     # Tier 5:   50 to  75
	"Trusted",      # Tier 6:   75 to  90
	"Allied",       # Tier 7:   90 to 100
]

const TIER_THRESHOLDS: Array[float] = [
	-100.0,  # Tier 0 starts
	 -75.0,  # Tier 1 starts
	 -50.0,  # Tier 2 starts
	 -25.0,  # Tier 3 starts
	  25.0,  # Tier 4 starts
	  50.0,  # Tier 5 starts
	  75.0,  # Tier 6 starts
	  90.0,  # Tier 7 starts
]


static func get_tier_for_value(value: float) -> int:
	# Walk thresholds from highest to lowest, return first match
	for i in range(TIER_THRESHOLDS.size() - 1, -1, -1):
		if value >= TIER_THRESHOLDS[i]:
			return i
	return 0


static func get_tier_name(tier: int) -> String:
	if tier < 0 or tier >= TIER_NAMES.size():
		return "Unknown"
	return TIER_NAMES[tier]

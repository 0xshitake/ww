class_name QuestDefinition
extends Resource
## Data container for a single quest definition loaded from JSON.
## Immutable after loading — runtime state lives in QuestManager.

# --- Identity ---
var id: String = ""
var title: String = ""
var description: String = ""
var faction: String = ""
var available_at: String = ""  # port_id where quest can be accepted

# --- Objectives ---
var objectives: Array[Dictionary] = []
# Each objective dict: { id, type, description, quantity, good_id?, target_port? }

# --- Rewards ---
var gold_reward: int = 0
var reputation_rewards: Dictionary = {}  # { faction_id: amount }

# --- Prerequisites ---
var min_reputation: Dictionary = {}  # { faction_id: min_value }
var completed_quests: Array[String] = []


static func from_json(data: Dictionary) -> QuestDefinition:
	var quest := QuestDefinition.new()
	quest.id = data.get("id", "")
	quest.title = data.get("title", "")
	quest.description = data.get("description", "")
	quest.faction = data.get("faction", "")
	quest.available_at = data.get("available_at", "")

	# Parse objectives
	var raw_objectives: Array = data.get("objectives", [])
	for obj in raw_objectives:
		var objective: Dictionary = {}
		objective["id"] = obj.get("id", "")
		objective["type"] = obj.get("type", "")
		objective["description"] = obj.get("description", "")
		objective["quantity"] = int(obj.get("quantity", 0))
		if obj.has("good_id"):
			objective["good_id"] = obj.get("good_id", "")
		if obj.has("target_port"):
			objective["target_port"] = obj.get("target_port", "")
		quest.objectives.append(objective)

	# Parse rewards
	var rewards: Dictionary = data.get("rewards", {})
	quest.gold_reward = int(rewards.get("gold", 0))
	var rep_rewards: Dictionary = rewards.get("reputation", {})
	for faction_id in rep_rewards:
		quest.reputation_rewards[faction_id] = int(rep_rewards[faction_id])

	# Parse prerequisites
	var prereqs: Dictionary = data.get("prerequisites", {})
	var min_rep: Dictionary = prereqs.get("min_reputation", {})
	for faction_id in min_rep:
		quest.min_reputation[faction_id] = int(min_rep[faction_id])
	var completed: Array = prereqs.get("completed_quests", [])
	for q_id in completed:
		quest.completed_quests.append(str(q_id))

	return quest

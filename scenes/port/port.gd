extends Area2D

@export var port_id: String = ""
@export var port_name: String = "Unknown Port"

var _ship_inside: bool = false

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	$Label.text = port_name

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("ship") and not _ship_inside:
		_ship_inside = true
		GameEvents.player_docked.emit(port_id)

func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("ship") and _ship_inside:
		_ship_inside = false
		GameEvents.player_departed.emit(port_id)

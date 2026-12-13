extends Node3D

## Wrist-mounted health UI: five pink hearts that hide as health drops.

@onready var _hearts: Array[Sprite3D] = [
	$Heart1,
	$Heart2,
	$Heart3,
	$Heart4,
	$Heart5,
]


func _ready() -> void:
	# PlayerHealth may be later in the tree; bind after all nodes are ready.
	call_deferred("_bind")


func _bind() -> void:
	var player_health := get_tree().get_first_node_in_group("player_health")
	if player_health == null or not player_health.has_signal("health_changed"):
		return
	player_health.health_changed.connect(_on_health_changed)
	_on_health_changed(player_health.health, player_health.max_health)


func _on_health_changed(health: int, _max_health: int) -> void:
	for i in _hearts.size():
		_hearts[i].visible = i < health

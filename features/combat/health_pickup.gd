extends Node3D

## Floating heart pickup dropped rarely by enemies. Heals the player once
## when they walk close enough and are not at full health.

@export var heal_amount := 1
@export var pickup_radius := 1.15
@export var lifetime := 24.0
@export var bob_height := 0.12
@export var bob_speed := 2.8

@onready var _sprite: Sprite3D = $Sprite
@onready var _glow: MeshInstance3D = $Glow

var _age := 0.0
var _base_y := 0.0
var _base_y_initialized := false
var _collected := false


func _ready() -> void:
	add_to_group("health_pickups")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _process(delta: float) -> void:
	if _collected:
		return
	if not _base_y_initialized:
		_base_y = global_position.y
		_base_y_initialized = true
	_age += delta
	if _age >= lifetime:
		queue_free()
		return

	var time := Time.get_ticks_msec() * 0.001
	global_position.y = _base_y + sin(time * bob_speed + global_position.x * 0.7) * bob_height
	if _sprite:
		var pulse := 1.0 + sin(time * 4.2) * 0.08
		_sprite.scale = Vector3.ONE * pulse
	if _glow:
		var glow_pulse := 1.0 + sin(time * 3.1) * 0.06
		_glow.scale = Vector3.ONE * glow_pulse

	if _age > lifetime - 3.0 and _sprite:
		_sprite.modulate.a = 0.5 + 0.5 * sin(time * 14.0)

	var player := get_tree().get_first_node_in_group("player_body") as Node3D
	if player == null:
		return
	var offset := player.global_position - global_position
	offset.y = 0.0
	if offset.length() > pickup_radius:
		return
	var health := get_tree().get_first_node_in_group("player_health") as PlayerHealth
	if health == null or health.health >= health.max_health:
		return

	health.heal(heal_amount)
	_collected = true
	queue_free()

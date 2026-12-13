extends Node3D

## Finger-gun launcher: point with either hand and index-pinch to throw an
## explosive along the hand-aim direction.

const EXPLOSIVE_SCENE := preload("res://features/combat/explosive.tscn")

@export var launch_speed: float = 14.0
@export var upward_boost: float = 0.08
@export var cooldown: float = 0.75

var _aims := [null, null]
var _cooldowns := [0.0, 0.0]

@onready var _launch_sound: AudioStreamPlayer3D = $LaunchSound


func _ready() -> void:
	_aims[0] = get_tree().get_first_node_in_group("hand_aim_left")
	_aims[1] = get_tree().get_first_node_in_group("hand_aim_right")


func _process(delta: float) -> void:
	for hand in 2:
		_cooldowns[hand] = maxf(0.0, _cooldowns[hand] - delta)


func _on_gesture_started(hand: int, gesture: StringName) -> void:
	if gesture != &"index_pinch":
		return
	_fire(hand)


func _fire(hand: int) -> void:
	if hand < 0 or hand > 1 or _cooldowns[hand] > 0.0:
		return
	var aim := _aims[hand] as XRController3D
	if aim == null:
		return

	_cooldowns[hand] = cooldown
	var direction := -aim.global_transform.basis.z.normalized()
	direction = (direction + Vector3.UP * upward_boost).normalized()

	var projectile := EXPLOSIVE_SCENE.instantiate() as RigidBody3D
	get_parent().add_child(projectile)
	projectile.global_position = aim.global_position + direction * 0.15
	projectile.linear_velocity = direction * launch_speed
	if _launch_sound:
		_launch_sound.global_position = aim.global_position
		_launch_sound.play()

extends Node3D

## Launcher: point with either hand and index-pinch, or aim with a tracked
## controller and pull the trigger, to throw an explosive along the aim
## direction.

const EXPLOSIVE_SCENE := preload("res://features/combat/explosive.tscn")

@export var launch_speed: float = 14.0
@export var upward_boost: float = 0.08
@export var cooldown: float = 0.75
@export var locomotion_mode_path: NodePath

@onready var locomotion_mode: LocomotionModeController = get_node_or_null(
	locomotion_mode_path
) as LocomotionModeController

var _hand_aims := [null, null]
var _controller_aims := [null, null]
var _cooldowns := [0.0, 0.0]

@onready var _launch_sound: AudioStreamPlayer3D = $LaunchSound


func _ready() -> void:
	_hand_aims[0] = get_tree().get_first_node_in_group("hand_aim_left")
	_hand_aims[1] = get_tree().get_first_node_in_group("hand_aim_right")
	_controller_aims[0] = get_tree().get_first_node_in_group("controller_aim_left")
	_controller_aims[1] = get_tree().get_first_node_in_group("controller_aim_right")


func _process(delta: float) -> void:
	for hand in 2:
		_cooldowns[hand] = maxf(0.0, _cooldowns[hand] - delta)


func _on_gesture_started(hand: int, gesture: StringName) -> void:
	if gesture == &"index_pinch":
		_fire(hand, _hand_aims)
	elif gesture == &"trigger":
		if hand == 1 and locomotion_mode and locomotion_mode.is_teleport_mode():
			return
		_fire(hand, _controller_aims)


func _fire(hand: int, aims: Array) -> void:
	if hand < 0 or hand > 1 or _cooldowns[hand] > 0.0:
		return
	var aim := aims[hand] as XRController3D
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

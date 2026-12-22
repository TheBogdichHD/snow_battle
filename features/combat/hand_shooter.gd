extends Node3D

## Launcher: point with either hand and index-pinch, or aim with a tracked
## controller and pull the trigger, to throw an explosive along the aim
## direction.

const EXPLOSIVE_SCENE := preload("res://features/combat/explosive.tscn")

@export var launch_speed: float = 18.0
@export var upward_boost: float = 0.08
@export var cooldown: float = 0.4
## Spawn distance in front of the aim pose so the projectile clears the hand
## immediately, even while the player is moving fast.
@export var spawn_forward_offset: float = 0.28
## How much of the player's horizontal velocity the projectile inherits.
@export_range(0.0, 1.0, 0.05) var inherit_player_velocity: float = 0.8

const OVERLAY_REOPEN_SUPPRESS_MS := 300

var _active := true
var _suppress_until_ms := 0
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


func set_active(active: bool) -> void:
	if active and not _active:
		_suppress_until_ms = Time.get_ticks_msec() + OVERLAY_REOPEN_SUPPRESS_MS
	_active = active


func _on_gesture_started(hand: int, gesture: StringName) -> void:
	if not _active:
		return
	if gesture == &"index_pinch":
		_fire(hand, _hand_aims)
	elif gesture == &"trigger":
		_fire(hand, _controller_aims)


func _fire(hand: int, aims: Array) -> void:
	if not _active or Time.get_ticks_msec() < _suppress_until_ms:
		return
	if hand < 0 or hand > 1 or _cooldowns[hand] > 0.0:
		return
	var aim := aims[hand] as XRController3D
	if aim == null:
		return

	_cooldowns[hand] = cooldown
	var direction := -aim.global_transform.basis.z.normalized()
	direction = (direction + Vector3.UP * upward_boost).normalized()

	var launch_velocity := direction * launch_speed
	var player_body := get_tree().get_first_node_in_group("player_body") as XRToolsPlayerBody
	if player_body != null and inherit_player_velocity > 0.0:
		var player_horizontal := Vector3(player_body.velocity.x, 0.0, player_body.velocity.z)
		launch_velocity += player_horizontal * inherit_player_velocity

	var projectile := EXPLOSIVE_SCENE.instantiate() as RigidBody3D
	projectile.add_to_group("gameplay_projectiles")
	get_parent().add_child(projectile)
	projectile.global_position = aim.global_position + direction * spawn_forward_offset
	projectile.linear_velocity = launch_velocity
	if _launch_sound:
		_launch_sound.global_position = aim.global_position
		_launch_sound.play()

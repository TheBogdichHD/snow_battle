extends Node3D

## Forearm HUD controller: places the panel on the outer/top side of the
## left forearm while keeping it facing the player, and binds health, wave
## and remaining-enemy counters.

const Viewport2Din3D = preload("res://addons/common/viewport_2d_in_3d/viewport_2d_in_3d.gd")

@export var input_mode_path := NodePath("../InputModeDetector")
@export var hand_tracker_path := NodePath("../LeftHandTracker")
@export var controller_path := NodePath("../LeftController")
@export var camera_path := NodePath("../XRCamera3D")

@export_group("Forearm Mount")
## Distance from the wrist toward the elbow, in meters, along the arm.
@export var along_arm_offset: float = 0.105
## Shift across the arm; negative moves the panel to the outer left side.
@export var side_offset: float = -0.015
## Gap from the arm pose origin along the panel normal, in meters.
@export var surface_offset: float = 0.055
## 0 = panel lies on top of the forearm, 1 = panel lies on the outer side.
@export_range(0.0, 1.0, 0.01) var outer_side_tilt: float = 0.55

@export_group("Fine Tuning")
## Extra offset in world axes for both hands and controllers (X right, Y up, Z back).
@export var manual_world_offset: Vector3 = Vector3.ZERO
## Extra world-space offset while hand tracking is active.
@export var hand_world_offset: Vector3 = Vector3.ZERO
## Extra world-space offset while controllers are active.
@export var controller_world_offset: Vector3 = Vector3.ZERO

@onready var _viewport: Viewport2Din3D = $Viewport as Viewport2Din3D
@onready var _input_mode: InputModeDetector = get_node_or_null(
	input_mode_path
) as InputModeDetector
@onready var _hand_tracker: Node3D = get_node_or_null(hand_tracker_path) as Node3D
@onready var _controller: XRController3D = get_node_or_null(controller_path) as XRController3D
@onready var _camera: XRCamera3D = get_node_or_null(camera_path) as XRCamera3D

var _enabled := false
var _bound := false
var _panel: Control
var _health := 5
var _max_health := 5
var _wave := 0
var _total_waves := 5
var _enemies_remaining := 0
var _enemies_total := 0


func _ready() -> void:
	visible = false
	# HUD is updated from live tracking every render frame; physics
	# interpolation made it lag/jitter behind the hand.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	call_deferred("_bind")


func _bind() -> void:
	_panel = _viewport.get_scene_root()
	var player_health := get_tree().get_first_node_in_group("player_health") as PlayerHealth
	if player_health:
		_health = player_health.health
		_max_health = player_health.max_health
		player_health.health_changed.connect(_on_health_changed)
	_bound = true
	_apply_labels()
	_update_visibility()


func set_active(active: bool) -> void:
	_enabled = active
	_update_visibility()


func set_wave(wave: int, total_waves: int, enemies_total: int) -> void:
	_wave = wave
	_total_waves = total_waves
	_enemies_total = enemies_total
	_enemies_remaining = enemies_total
	_apply_labels()


func set_enemies_remaining(remaining: int) -> void:
	_enemies_remaining = remaining
	_apply_labels()


func _on_health_changed(health: int, max_health: int) -> void:
	_health = health
	_max_health = max_health
	_apply_labels()


func _apply_labels() -> void:
	if _panel == null or not _bound:
		return
	if _panel.has_method("set_health"):
		_panel.set_health(_health, _max_health)
	if _panel.has_method("set_wave"):
		_panel.set_wave(_wave, _total_waves)
	if _panel.has_method("set_enemies_remaining"):
		_panel.set_enemies_remaining(_enemies_remaining, _enemies_total)


func _process(_delta: float) -> void:
	_update_visibility()


func _update_visibility() -> void:
	if not _enabled:
		visible = false
		return
	var source: Node3D = null
	var tracked := false
	if _input_mode and _input_mode.mode == InputModeDetector.Mode.HANDS:
		source = _hand_tracker
		var tracker := XRServer.get_tracker(&"/user/hand_tracker/left") as XRHandTracker
		tracked = (
			source != null
			and source.visible
			and tracker != null
			and tracker.has_tracking_data
		)
	elif _controller != null:
		source = _controller
		tracked = _controller.get_is_active() and _controller.get_has_tracking_data()
	if source == null or not tracked:
		visible = false
		return
	visible = true
	var is_hands := _input_mode != null and _input_mode.mode == InputModeDetector.Mode.HANDS
	var position := forearm_mount_position(source) + manual_world_offset
	if is_hands:
		position += hand_world_offset
	else:
		position += controller_world_offset
	global_transform = Transform3D(_facing_basis(position), position)


## Computes the HUD position from the corrected source pose: along the
## forearm, shifted to the outer/top side and lifted off the arm surface.
func forearm_mount_position(source: Node3D) -> Vector3:
	var arm_basis := source.global_transform.basis.orthonormalized()
	var arm_up := arm_basis.y
	var arm_side := arm_basis.x
	var normal := (-arm_side * outer_side_tilt + arm_up).normalized()
	if normal.length_squared() < 0.0001:
		normal = arm_up
	var mount_offset := (
		arm_basis.z * along_arm_offset
		+ arm_side * side_offset
		+ normal * surface_offset
	)
	return source.global_position + mount_offset


## Keeps the panel upright and facing the player, independent of arm rotation.
func _facing_basis(panel_position: Vector3) -> Basis:
	if _camera == null:
		return Basis.IDENTITY
	var forward := panel_position - _camera.global_position
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		return Basis.IDENTITY
	return Basis.looking_at(forward.normalized(), Vector3.UP)

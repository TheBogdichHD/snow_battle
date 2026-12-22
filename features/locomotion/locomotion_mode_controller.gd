class_name LocomotionModeController
extends Node

## Selects the active locomotion provider from the current input source:
## hands use the walking-stick mode, controllers use the saved controller
## style. Providers are switched cleanly with their transient state reset.

const MODE_NONE := &"none"
const MODE_HANDS := &"hands"
const MODE_DIRECT := &"direct"
const MODE_TELEPORT := &"teleport"

@export var input_mode_path: NodePath
@export var walking_stick_path: NodePath
@export var direct_movement_path: NodePath
@export var turn_movement_path: NodePath
@export var teleport_path: NodePath
@export var left_teleport_path: NodePath
@export var player_body_path: NodePath
@export var controls_enabled := true

var movement_locked := false

@onready var input_mode: InputModeDetector = get_node_or_null(
	input_mode_path
) as InputModeDetector
@onready var walking_stick: XRToolsMovementWalkingStick = get_node_or_null(
	walking_stick_path
) as XRToolsMovementWalkingStick
@onready var direct_movement: XRToolsMovementDirect = get_node_or_null(
	direct_movement_path
) as XRToolsMovementDirect
@onready var turn_movement: XRToolsMovementTurn = get_node_or_null(
	turn_movement_path
) as XRToolsMovementTurn
@onready var teleport: XRToolsFunctionTeleport = get_node_or_null(
	teleport_path
) as XRToolsFunctionTeleport
@onready var left_teleport: XRToolsFunctionTeleport = get_node_or_null(
	left_teleport_path
) as XRToolsFunctionTeleport
@onready var player_body: XRToolsPlayerBody = get_node_or_null(
	player_body_path
) as XRToolsPlayerBody

var active_mode: StringName = MODE_NONE


func _ready() -> void:
	if input_mode:
		input_mode.mode_changed.connect(_on_input_mode_changed)
	GameSettings.controller_style_changed.connect(_on_controller_style_changed)
	GameSettings.turn_mode_changed.connect(_on_turn_settings_changed)
	GameSettings.snap_turn_angle_changed.connect(_on_turn_settings_changed)
	_apply_turn_settings()
	_apply_mode(true)


func _on_input_mode_changed(_new_mode: InputModeDetector.Mode) -> void:
	_apply_mode(false)


func _on_controller_style_changed(_style: StringName) -> void:
	_apply_mode(false)


func _on_turn_settings_changed(_value: Variant) -> void:
	_apply_turn_settings()


func _apply_turn_settings() -> void:
	if turn_movement == null:
		return
	turn_movement.turn_mode = (
		XRToolsMovementTurn.TurnMode.SNAP
		if GameSettings.turn_mode == GameSettings.TURN_SNAP
		else XRToolsMovementTurn.TurnMode.SMOOTH
	)
	turn_movement.step_turn_angle = GameSettings.snap_turn_angle


func set_controls_enabled(enabled: bool) -> void:
	controls_enabled = enabled
	_apply_mode(true)


func set_movement_locked(locked: bool) -> void:
	movement_locked = locked
	_apply_mode(true)


func is_teleport_mode() -> bool:
	return active_mode == MODE_TELEPORT


func _desired_mode() -> StringName:
	if not controls_enabled or input_mode == null:
		return MODE_NONE
	if movement_locked:
		if input_mode.mode == InputModeDetector.Mode.HANDS:
			return MODE_HANDS
		return MODE_NONE
	match input_mode.mode:
		InputModeDetector.Mode.HANDS:
			return MODE_HANDS
		InputModeDetector.Mode.CONTROLLERS:
			if GameSettings.controller_style == GameSettings.STYLE_TELEPORT:
				return MODE_TELEPORT
			return MODE_DIRECT
		_:
			return MODE_NONE


func _apply_mode(force: bool) -> void:
	var desired := _desired_mode()
	if not force and desired == active_mode:
		return

	_disable_all_providers()
	_stop_horizontal_motion()
	active_mode = desired

	match active_mode:
		MODE_HANDS:
			if walking_stick:
				walking_stick.set_movement_enabled(true)
				walking_stick.set_movement_locked(movement_locked)
		MODE_DIRECT:
			if direct_movement:
				direct_movement.enabled = true
			if turn_movement:
				turn_movement.enabled = true
		MODE_TELEPORT:
			for teleport_node in _teleport_nodes():
				teleport_node.enabled = true
			if turn_movement:
				turn_movement.enabled = true


func _disable_all_providers() -> void:
	if walking_stick:
		walking_stick.set_movement_locked(false)
		walking_stick.set_movement_enabled(false)
	if direct_movement:
		direct_movement.enabled = false
	if turn_movement:
		turn_movement.enabled = false
	for teleport_node in _teleport_nodes():
		teleport_node.enabled = false
	if not _teleport_nodes().is_empty():
		_cancel_teleport()


func _teleport_nodes() -> Array[XRToolsFunctionTeleport]:
	var nodes: Array[XRToolsFunctionTeleport] = []
	if teleport != null:
		nodes.append(teleport)
	if left_teleport != null and left_teleport != teleport:
		nodes.append(left_teleport)
	return nodes


func _cancel_teleport() -> void:
	# XRToolsFunctionTeleport disables its physics processing as soon as it
	# is turned off, so an in-progress arc must be hidden explicitly.
	for teleport_node in _teleport_nodes():
		teleport_node.is_teleporting = false
		teleport_node.can_teleport = false
		for node_name in [&"Teleport", &"Target"]:
			var visual := teleport_node.get_node_or_null(NodePath(node_name)) as Node3D
			if visual:
				visual.visible = false


func _stop_horizontal_motion() -> void:
	if player_body == null:
		return
	var velocity := player_body.velocity
	velocity.x = 0.0
	velocity.z = 0.0
	player_body.velocity = velocity
	player_body.ground_control_velocity = Vector2.ZERO

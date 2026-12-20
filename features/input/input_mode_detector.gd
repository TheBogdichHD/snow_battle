class_name InputModeDetector
extends Node

## Detects whether the player is currently using hand tracking or tracked
## controllers. Optical hand tracking takes precedence while available.
## Hand data inferred from controllers is treated as controller input.
## The reported mode changes only after the new source is stable for
## switch_delay seconds, so brief tracking loss does not switch locomotion.

signal mode_changed(mode: Mode)

enum Mode {
	NONE,
	HANDS,
	CONTROLLERS,
}

@export var left_controller_path: NodePath
@export var right_controller_path: NodePath
@export_range(0.05, 2.0, 0.05) var switch_delay: float = 0.25

@onready var left_controller: XRController3D = get_node_or_null(
	left_controller_path
) as XRController3D
@onready var right_controller: XRController3D = get_node_or_null(
	right_controller_path
) as XRController3D

var mode: Mode = Mode.NONE

var _candidate: Mode = Mode.NONE
var _candidate_time := 0.0


func _process(delta: float) -> void:
	var detected := _detect_mode()
	if detected == mode:
		_candidate = mode
		_candidate_time = 0.0
		return
	if detected != _candidate:
		_candidate = detected
		_candidate_time = 0.0
	_candidate_time += delta
	if _candidate_time < switch_delay:
		return
	mode = _candidate
	_candidate_time = 0.0
	mode_changed.emit(mode)


func _detect_mode() -> Mode:
	if _hand_data_from_controllers():
		return Mode.CONTROLLERS
	# Optical hand data always wins. The hand interaction profile mirrors
	# pinch/grip onto controller actions, so controller inputs must not be
	# inspected while optical hands are active.
	if _optical_hands_tracked():
		return Mode.HANDS
	if mode == Mode.HANDS:
		# Controller pose tracking can be emulated by the hand interaction
		# profile. Without optical hand data, require controller input before
		# switching from hand mode.
		if _controllers_actively_used():
			return Mode.CONTROLLERS
		return Mode.NONE
	if _controllers_actively_used() or _controllers_tracked():
		return Mode.CONTROLLERS
	return Mode.NONE


func _controllers_actively_used() -> bool:
	for controller in [left_controller, right_controller]:
		if controller == null or not controller.get_is_active():
			continue
		if controller.get_vector2("primary").length() > 0.35:
			return true
		for action in ["primary_click", "ax_button", "by_button"]:
			if controller.is_button_pressed(action):
				return true
		if controller.get_float("trigger") > 0.35 or controller.get_float("grip") > 0.35:
			return true
	return false


func _optical_hands_tracked() -> bool:
	for path in [&"/user/hand_tracker/left", &"/user/hand_tracker/right"]:
		var tracker := XRServer.get_tracker(path) as XRHandTracker
		if tracker == null or not tracker.has_tracking_data:
			continue
		if tracker.hand_tracking_source != XRHandTracker.HAND_TRACKING_SOURCE_CONTROLLER:
			return true
	return false


func _hand_data_from_controllers() -> bool:
	for path in [&"/user/hand_tracker/left", &"/user/hand_tracker/right"]:
		var tracker := XRServer.get_tracker(path) as XRHandTracker
		if (
			tracker != null
			and tracker.has_tracking_data
			and tracker.hand_tracking_source == XRHandTracker.HAND_TRACKING_SOURCE_CONTROLLER
		):
			return true
	return false


func _controllers_tracked() -> bool:
	for controller in [left_controller, right_controller]:
		if controller and controller.get_is_active() and controller.get_has_tracking_data():
			return true
	return false

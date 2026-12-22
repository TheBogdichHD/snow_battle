class_name XRInputVisuals
extends Node

## Shows the runtime hand meshes only while optical hand tracking is active,
## and controller render models only while tracked controllers are active.

@export var input_mode_path: NodePath
@export var left_hand_tracker_path: NodePath
@export var right_hand_tracker_path: NodePath
@export var left_controller_visual_path: NodePath
@export var right_controller_visual_path: NodePath

@onready var _input_mode: InputModeDetector = get_node_or_null(
	input_mode_path
) as InputModeDetector
@onready var _hand_trackers: Array[XRNode3D] = [
	get_node_or_null(left_hand_tracker_path) as XRNode3D,
	get_node_or_null(right_hand_tracker_path) as XRNode3D,
]
@onready var _controller_visuals: Array[Node3D] = [
	get_node_or_null(left_controller_visual_path) as Node3D,
	get_node_or_null(right_controller_visual_path) as Node3D,
]


func _ready() -> void:
	_update_visuals()


func _process(_delta: float) -> void:
	_update_visuals()


func is_using_hands() -> bool:
	if _input_mode == null:
		return false
	return _input_mode.mode == InputModeDetector.Mode.HANDS


func _update_visuals() -> void:
	var hands_active := is_using_hands()
	var controllers_active := (
		_input_mode != null
		and _input_mode.mode == InputModeDetector.Mode.CONTROLLERS
		and not _input_mode.has_optical_hands()
	)
	for tracker in _hand_trackers:
		if is_instance_valid(tracker):
			tracker.visible = hands_active
	for visual in _controller_visuals:
		if is_instance_valid(visual):
			var controller := visual.get_parent() as XRController3D
			visual.visible = (
				controllers_active
				and controller != null
				and controller.get_is_active()
				and controller.get_has_tracking_data()
			)

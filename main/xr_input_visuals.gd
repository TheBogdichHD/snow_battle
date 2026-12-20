class_name XRInputVisuals
extends Node

## Shows the runtime hand meshes only while optical hand tracking is active.

@export var input_mode_path: NodePath
@export var left_hand_tracker_path: NodePath
@export var right_hand_tracker_path: NodePath

@onready var _input_mode: InputModeDetector = get_node_or_null(
	input_mode_path
) as InputModeDetector
@onready var _hand_trackers: Array[XRNode3D] = [
	get_node_or_null(left_hand_tracker_path) as XRNode3D,
	get_node_or_null(right_hand_tracker_path) as XRNode3D,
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
	for tracker in _hand_trackers:
		if is_instance_valid(tracker):
			tracker.visible = hands_active

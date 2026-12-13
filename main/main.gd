extends StartXR

## Game shell: owns the XR rig and turns Meta hand-tracking aim input
## into gameplay signals. Visual demo indicators live in hands_test.tscn.

signal gesture_started(hand: int, gesture: StringName)
signal gesture_ended(hand: int, gesture: StringName)
signal pinch_strength_changed(hand: int, finger: StringName, value: float)

enum Hand { LEFT = 0, RIGHT = 1 }

const CAPSULE_MATERIAL = preload("res://main/capsule_material.tres")
const PINCH_FINGERS := {
	&"index_pinch_strength": &"index",
	&"middle_pinch_strength": &"middle",
	&"ring_pinch_strength": &"ring",
	&"little_pinch_strength": &"little",
}

@onready var left_hand_ray_cast: RayCast3D = $XROrigin3D/LeftHandAimController/RayCast3D
@onready var right_hand_ray_cast: RayCast3D = $XROrigin3D/RightHandAimController/RayCast3D
@onready var left_hand_skeleton: OpenXRFbHandTrackingMesh = $XROrigin3D/LeftHandTracker/OpenXRFbHandTrackingMesh
@onready var right_hand_skeleton: OpenXRFbHandTrackingMesh = $XROrigin3D/RightHandTracker/OpenXRFbHandTrackingMesh

var fb_capsule_ext
var left_capsules_loaded := false
var right_capsules_loaded := false


func _ready() -> void:
	super._ready()
	if xr_interface and xr_interface.is_initialized():
		fb_capsule_ext = Engine.get_singleton("OpenXRFbHandTrackingCapsulesExtension")

	# Without the capsules extension there is nothing to poll for.
	if fb_capsule_ext == null:
		left_capsules_loaded = true
		right_capsules_loaded = true

	left_hand_skeleton.openxr_fb_hand_tracking_mesh_ready.connect(_add_mesh_group.bind(left_hand_skeleton, "hand_mesh_left"))
	right_hand_skeleton.openxr_fb_hand_tracking_mesh_ready.connect(_add_mesh_group.bind(right_hand_skeleton, "hand_mesh_right"))


func _add_mesh_group(p_parent: Node3D, p_group: String) -> void:
	for child in p_parent.get_children():
		if child is MeshInstance3D:
			child.add_to_group(p_group)


func _process(_delta: float) -> void:
	if not left_capsules_loaded:
		var tracker: XRHandTracker = XRServer.get_tracker("/user/hand_tracker/left")
		if tracker and tracker.has_tracking_data:
			hand_capsule_setup(Hand.LEFT, tracker)
	if not right_capsules_loaded:
		var tracker: XRHandTracker = XRServer.get_tracker("/user/hand_tracker/right")
		if tracker and tracker.has_tracking_data:
			hand_capsule_setup(Hand.RIGHT, tracker)


func hand_capsule_setup(hand_idx: int, hand_tracker: XRHandTracker) -> void:
	var skeletons := [left_hand_skeleton, right_hand_skeleton]

	for capsule_idx in fb_capsule_ext.get_hand_capsule_count():
		var capsule_mesh := CapsuleMesh.new()
		capsule_mesh.height = fb_capsule_ext.get_hand_capsule_height(hand_idx, capsule_idx)
		capsule_mesh.radius = fb_capsule_ext.get_hand_capsule_radius(hand_idx, capsule_idx)

		var mesh_instance := MeshInstance3D.new()
		mesh_instance.mesh = capsule_mesh
		mesh_instance.set_surface_override_material(0, CAPSULE_MATERIAL)
		mesh_instance.add_to_group("hand_capsule_left" if hand_idx == Hand.LEFT else "hand_capsule_right")

		var bone_attachment := BoneAttachment3D.new()
		bone_attachment.bone_idx = fb_capsule_ext.get_hand_capsule_joint(hand_idx, capsule_idx)

		bone_attachment.add_child(mesh_instance)
		skeletons[hand_idx].add_child(bone_attachment)

		var capsule_transform: Transform3D = fb_capsule_ext.get_hand_capsule_transform(hand_idx, capsule_idx)
		var bone_transform: Transform3D = hand_tracker.get_hand_joint_transform(fb_capsule_ext.get_hand_capsule_joint(hand_idx, capsule_idx))
		mesh_instance.transform = bone_transform.inverse() * capsule_transform

	if hand_idx == Hand.LEFT:
		left_capsules_loaded = true
	else:
		right_capsules_loaded = true


func _on_left_hand_aim_controller_button_pressed(name: String) -> void:
	_on_gesture_pressed(Hand.LEFT, StringName(name))


func _on_left_hand_aim_controller_button_released(name: String) -> void:
	_on_gesture_released(Hand.LEFT, StringName(name))


func _on_right_hand_aim_controller_button_pressed(name: String) -> void:
	_on_gesture_pressed(Hand.RIGHT, StringName(name))


func _on_right_hand_aim_controller_button_released(name: String) -> void:
	_on_gesture_released(Hand.RIGHT, StringName(name))


func _on_left_controller_button_pressed(name: String) -> void:
	_on_gesture_pressed(Hand.LEFT, StringName(name))


func _on_left_controller_button_released(name: String) -> void:
	_on_gesture_released(Hand.LEFT, StringName(name))


func _on_right_controller_button_pressed(name: String) -> void:
	_on_gesture_pressed(Hand.RIGHT, StringName(name))


func _on_right_controller_button_released(name: String) -> void:
	_on_gesture_released(Hand.RIGHT, StringName(name))


func _on_left_hand_aim_controller_input_float_changed(name: String, value: float) -> void:
	_on_pinch_strength_changed(Hand.LEFT, StringName(name), value)


func _on_right_hand_aim_controller_input_float_changed(name: String, value: float) -> void:
	_on_pinch_strength_changed(Hand.RIGHT, StringName(name), value)


func _on_pinch_strength_changed(hand: int, input_name: StringName, value: float) -> void:
	var finger: StringName = PINCH_FINGERS.get(input_name, &"")
	if finger != &"":
		pinch_strength_changed.emit(hand, finger, value)


func _on_gesture_pressed(hand: int, gesture: StringName) -> void:
	if gesture == &"index_pinch" or gesture == &"tap_thumb":
		_get_ray_cast(hand).is_active = true
	gesture_started.emit(hand, gesture)


func _on_gesture_released(hand: int, gesture: StringName) -> void:
	if gesture == &"index_pinch" or gesture == &"tap_thumb":
		_get_ray_cast(hand).is_active = false
	gesture_ended.emit(hand, gesture)


func _get_ray_cast(hand: int) -> RayCast3D:
	return left_hand_ray_cast if hand == Hand.LEFT else right_hand_ray_cast

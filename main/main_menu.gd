extends StartXR

## Main menu scene: owns the XR rig, shows the world-space menu panel and
## starts the game or quits through smooth scene transitions.

const Viewport2Din3D = preload("res://addons/common/viewport_2d_in_3d/viewport_2d_in_3d.gd")

@onready var _menu_view: Viewport2Din3D = $MenuViewport
@onready var _input_mode: InputModeDetector = $XROrigin3D/InputModeDetector
@onready var _controller_pointers: Array[Node] = [
	$XROrigin3D/LeftControllerAim/LeftPointer,
	$XROrigin3D/RightControllerAim/RightPointer,
]
@onready var _hand_pointers: Array[Node] = [
	$XROrigin3D/LeftHandAimController/LeftHandPointer,
	$XROrigin3D/RightHandAimController/RightHandPointer,
]

var _busy := false


func _ready() -> void:
	super._ready()
	MusicManager.play_menu()
	var origin := get_node_or_null("XROrigin3D") as XROrigin3D
	if origin:
		origin.current = true
		origin.process_mode = Node.PROCESS_MODE_ALWAYS
		var camera := origin.get_node_or_null("XRCamera3D") as XRCamera3D
		if camera:
			camera.current = true
			camera.process_mode = Node.PROCESS_MODE_ALWAYS
			SceneTransition.sync_xr_camera(camera)
		origin.reset_physics_interpolation()
		if camera:
			camera.reset_physics_interpolation()
		for node_name in [
			"XRCamera3D",
			"LeftController",
			"RightController",
			"LeftControllerAim",
			"RightControllerAim",
			"LeftHandAimController",
			"RightHandAimController",
			"LeftHandTracker",
			"RightHandTracker",
		]:
			var node := origin.get_node_or_null(node_name) as Node3D
			if node:
				node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

	var menu_root: Control = _menu_view.get_scene_root()
	if menu_root:
		menu_root.start_game_requested.connect(_on_start_game_requested)
		menu_root.quit_requested.connect(_on_quit_requested)


func _process(_delta: float) -> void:
	var mode := _input_mode.mode
	for pointer in _controller_pointers:
		_set_pointer_active(pointer, mode == InputModeDetector.Mode.CONTROLLERS)
	for pointer in _hand_pointers:
		_set_pointer_active(pointer, mode == InputModeDetector.Mode.HANDS)


func _set_pointer_active(pointer: Node, method_active: bool) -> bool:
	if pointer == null:
		return false
	var controller := pointer.get_parent() as XRController3D
	var should_enable := (
		method_active
		and controller != null
		and controller.get_is_active()
		and controller.get_has_tracking_data()
	)
	if pointer.enabled != should_enable:
		pointer.enabled = should_enable
	return should_enable


func _on_start_game_requested() -> void:
	if _busy:
		return
	_busy = true
	SceneTransition.change_scene("res://main/main.tscn")


func _on_quit_requested() -> void:
	if _busy:
		return
	_busy = true
	SceneTransition.quit_game()

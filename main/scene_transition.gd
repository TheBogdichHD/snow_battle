extends Node3D

## Smooth fade transitions between scenes using XR Tools fade.
## The fade node lives in this persistent autoload, so the screen stays black
## while the old scene is removed and the new scene fades in.

signal transition_started
signal transition_finished

const FADE_SCENE := preload("res://addons/godot-xr-tools/effects/fade.tscn")
const FADE_WHOM := &"scene_transition"
const INITIAL_FADE_DURATION := 0.6
const FADE_COLOR := Color(0.0, 0.0, 0.0, 1.0)

const XR_SESSION_TIMEOUT := 3.0
const XR_INTERFACE_WAIT_FRAMES := 30

var _fade: XRToolsFade
var _alpha := 1.0
var _transitioning := false
var _tween: Tween
var _xr_hooked := false
var _xr_session_ready := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_fade = FADE_SCENE.instantiate() as XRToolsFade
	add_child(_fade)
	_set_alpha(1.0)
	call_deferred("_initial_fade_in")


func is_transitioning() -> bool:
	return _transitioning


## Change the current scene with a fade out / fade in transition.
func change_scene(
	scene_path: String,
	fade_out_duration: float = 0.35,
	fade_in_duration: float = 0.45,
) -> void:
	if _transitioning:
		return
	_transitioning = true
	transition_started.emit()

	await _fade_to(1.0, fade_out_duration)
	var error := _swap_scene(scene_path)
	if error != OK:
		push_error(
			"SceneTransition: could not load %s (%s)" % [scene_path, error_string(error)]
		)
		await _fade_to(0.0, fade_in_duration)
		_transitioning = false
		transition_finished.emit()
		return

	await get_tree().process_frame
	await get_tree().create_timer(0.1, true, false, true).timeout
	_ensure_active_camera()
	await _fade_to(0.0, fade_in_duration)
	_transitioning = false
	transition_finished.emit()


## Fade to black and quit the application.
func quit_game(fade_duration: float = 0.4) -> void:
	if _transitioning:
		return
	_transitioning = true
	await _fade_to(1.0, fade_duration)
	get_tree().quit()


func _initial_fade_in() -> void:
	# Hold the black overlay until the XR session is actually presenting, so
	# the fade-in is visible in the headset instead of finishing during startup.
	await _wait_for_xr_presentation()
	if _transitioning:
		return
	_ensure_active_camera()
	await get_tree().process_frame
	if _transitioning:
		return
	await _fade_to(0.0, INITIAL_FADE_DURATION)


func _wait_for_xr_presentation() -> void:
	var xr: OpenXRInterface = null
	for _i in XR_INTERFACE_WAIT_FRAMES:
		xr = XRServer.find_interface("OpenXR") as OpenXRInterface
		if xr != null and xr.is_initialized():
			_hook_xr_session(xr)
			break
		await get_tree().process_frame
	if xr == null or not xr.is_initialized():
		await get_tree().process_frame
		return

	var elapsed := 0.0
	while not _xr_session_ready and elapsed < XR_SESSION_TIMEOUT:
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	# Give the XR compositor a couple of frames to present the black overlay.
	await get_tree().process_frame
	await get_tree().process_frame


func _hook_xr_session(xr: OpenXRInterface) -> void:
	if _xr_hooked:
		return
	_xr_hooked = true
	if not xr.session_visible.is_connected(_on_xr_session_visible):
		xr.session_visible.connect(_on_xr_session_visible)
	if not xr.session_focussed.is_connected(_on_xr_session_visible):
		xr.session_focussed.connect(_on_xr_session_visible)


func _on_xr_session_visible() -> void:
	_xr_session_ready = true


func _swap_scene(scene_path: String) -> Error:
	var packed := load(scene_path) as PackedScene
	if packed == null:
		return ERR_CANT_OPEN
	var new_scene := packed.instantiate()
	if new_scene == null:
		return ERR_CANT_CREATE

	# Remove the old scene and add the new one synchronously, so there is
	# never a frame without an active XR camera.
	var old_scene := get_tree().current_scene
	if old_scene:
		get_tree().root.remove_child(old_scene)
		old_scene.queue_free()
	get_tree().root.add_child(new_scene)
	get_tree().current_scene = new_scene
	_ensure_active_camera()
	return OK


func _ensure_active_camera() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var origin := scene.get_node_or_null("XROrigin3D") as XROrigin3D
	if origin == null:
		return
	origin.current = true
	origin.process_mode = Node.PROCESS_MODE_ALWAYS
	origin.reset_physics_interpolation()
	var camera := origin.get_node_or_null("XRCamera3D") as XRCamera3D
	if camera:
		camera.current = true
		camera.process_mode = Node.PROCESS_MODE_ALWAYS
		camera.reset_physics_interpolation()
		sync_xr_camera(camera)


## Push the current stereo projections to the camera immediately. Without this
## the first rendered frame after a scene swap can still use the single-view
## projection while the XR render target already has two views.
func sync_xr_camera(camera: XRCamera3D) -> void:
	if camera == null:
		return
	var viewport := camera.get_viewport()
	if viewport == null or not viewport.use_xr:
		return
	var xr := XRServer.primary_interface
	if xr == null or not xr.is_initialized() or not _xr_session_ready:
		return
	if xr is OpenXRInterface and (xr as OpenXRInterface).get_view_count() <= 0:
		return
	var viewport_size := viewport.get_visible_rect().size
	var projections := XRServer.get_camera_projections(
		camera.tracker,
		viewport_size.aspect(),
		camera.near,
		camera.far,
	)
	if projections.is_empty():
		return
	var offsets := XRServer.get_camera_offsets(camera.tracker)
	if offsets.size() != projections.size():
		return
	RenderingServer.camera_set_xr_projections(
		camera.get_camera_rid(),
		projections,
		offsets,
	)


func _fade_to(target_alpha: float, duration: float) -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	if duration <= 0.0:
		_set_alpha(target_alpha)
		return
	var tween := create_tween()
	_tween = tween
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(_set_alpha, _alpha, target_alpha, duration)
	await tween.finished


func _set_alpha(value: float) -> void:
	_alpha = clampf(value, 0.0, 1.0)
	if _fade:
		_fade.set_fade_level(
			FADE_WHOM,
			Color(FADE_COLOR.r, FADE_COLOR.g, FADE_COLOR.b, _alpha),
		)

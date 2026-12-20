class_name GameFlow
extends Node

## Round controller: pause menu, victory when all enemies are defeated,
## defeat when the player dies, restart and return-to-menu flow.

const Viewport2Din3D = preload("res://addons/common/viewport_2d_in_3d/viewport_2d_in_3d.gd")

enum State {
	PLAYING,
	PAUSED,
	DEFEAT,
	VICTORY,
}

const GAME_SCENE := "res://main/main.tscn"
const MENU_SCENE := "res://main/main_menu.tscn"
const VICTORY_DELAY := 0.8
const OVERLAY_DISTANCE := 1.5
const OVERLAY_VERTICAL_OFFSET := -0.05
const PAUSE_GESTURES: Array[StringName] = [
	&"by_button",
	&"menu_button",
	&"menu_gesture",
	&"menu_pressed",
	&"system_gesture",
]

var _state: State = State.PLAYING
var _enemies_total := 0
var _enemies_defeated := 0
var _victory_pending := false
var _overlay_visible := false

@onready var _main: Node = get_parent()
@onready var _player_body: XRToolsPlayerBody = get_node("../XROrigin3D/PlayerBody")
@onready var _player_health: PlayerHealth = get_node("../XROrigin3D/PlayerHealth")
@onready var _locomotion: LocomotionModeController = get_node("../XROrigin3D/LocomotionModeController")
@onready var _hand_shooter: Node = get_node("../HandShooter")
@onready var _enemies_root: Node = get_node("../World/Enemies")
@onready var _camera: XRCamera3D = get_node("../XROrigin3D/XRCamera3D") as XRCamera3D
@onready var _overlay_viewport: Viewport2Din3D = get_node("../GameOverlay") as Viewport2Din3D
@onready var _pointers: Array[Node] = [
	get_node("../XROrigin3D/LeftHandAimController/UIPointer"),
	get_node("../XROrigin3D/RightHandAimController/UIPointer"),
	get_node("../XROrigin3D/LeftControllerAim/UIPointer"),
	get_node("../XROrigin3D/RightControllerAim/UIPointer"),
]
@onready var _input_visuals: XRInputVisuals = get_node("../XROrigin3D/InputVisuals")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	_player_health.died.connect(_on_player_died)
	var enemies := get_tree().get_nodes_in_group("enemies")
	_enemies_total = enemies.size()
	for enemy in enemies:
		if enemy.has_signal("died"):
			enemy.died.connect(_on_enemy_died)

	if _main and _main.has_signal("gesture_started"):
		_main.gesture_started.connect(_on_gesture_started)

	var overlay_panel: Control = _overlay_viewport.get_scene_root()
	if overlay_panel:
		overlay_panel.resume_requested.connect(_on_resume_requested)
		overlay_panel.restart_requested.connect(_on_restart_requested)
		overlay_panel.menu_requested.connect(_on_menu_requested)

	_apply_gameplay_active(true)
	_apply_overlay_visibility(false)


func get_state() -> State:
	return _state


func _process(_delta: float) -> void:
	_update_pointers()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if _state == State.PLAYING:
		_set_state(State.PAUSED)
		get_viewport().set_input_as_handled()
	elif _state == State.PAUSED:
		_set_state(State.PLAYING)
		get_viewport().set_input_as_handled()


func _on_gesture_started(_hand: int, gesture: StringName) -> void:
	if not PAUSE_GESTURES.has(gesture):
		return
	if _state == State.PLAYING:
		_set_state(State.PAUSED)
	elif _state == State.PAUSED:
		_set_state(State.PLAYING)


func _on_player_died() -> void:
	if _state == State.PLAYING:
		_set_state(State.DEFEAT)


func _on_enemy_died(_enemy: Enemy) -> void:
	if _state != State.PLAYING:
		return
	_enemies_defeated = mini(_enemies_defeated + 1, _enemies_total)
	if _enemies_total > 0 and _enemies_defeated >= _enemies_total and not _victory_pending:
		_victory_pending = true
		_show_victory_after_delay()


func _show_victory_after_delay() -> void:
	await get_tree().create_timer(VICTORY_DELAY).timeout
	if not is_inside_tree():
		return
	if _state == State.PLAYING:
		_set_state(State.VICTORY)


func _set_state(new_state: State) -> void:
	if _state == new_state:
		return
	_state = new_state
	var playing := _state == State.PLAYING
	_apply_gameplay_active(playing)
	_apply_overlay_visibility(not playing)


func _apply_gameplay_active(active: bool) -> void:
	if _player_body:
		_player_body.enabled = active
	if _locomotion:
		_locomotion.set_controls_enabled(active)
	if _hand_shooter and _hand_shooter.has_method("set_active"):
		_hand_shooter.set_active(active)
	if _enemies_root:
		_enemies_root.process_mode = (
			Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
		)
	for projectile in get_tree().get_nodes_in_group("gameplay_projectiles"):
		if is_instance_valid(projectile):
			projectile.process_mode = (
				Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
			)


func _apply_overlay_visibility(overlay_visible: bool) -> void:
	_overlay_visible = overlay_visible
	if _overlay_viewport:
		if overlay_visible:
			_position_overlay()
		_overlay_viewport.visible = overlay_visible
		_overlay_viewport.enable_interactions = overlay_visible
	_update_pointers()
	if overlay_visible:
		var overlay_panel: Control = _overlay_viewport.get_scene_root()
		if overlay_panel and overlay_panel.has_method("set_mode"):
			overlay_panel.set_mode(_overlay_mode())


func _position_overlay() -> void:
	if _overlay_viewport == null or _camera == null:
		return
	var camera_transform := _camera.global_transform
	var forward := -camera_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var position := _camera.global_position + forward * OVERLAY_DISTANCE
	position.y = _camera.global_position.y + OVERLAY_VERTICAL_OFFSET
	_overlay_viewport.global_transform = Transform3D(
		Basis.looking_at(forward, Vector3.UP),
		position,
	)


func _update_pointers() -> void:
	var hands_active := _input_visuals != null and _input_visuals.is_using_hands()
	for pointer in _pointers:
		if pointer == null:
			continue
		var controller := pointer.get_parent() as XRController3D
		if controller == null:
			continue
		var is_hand_pointer := (
			controller.is_in_group("hand_aim_left") or controller.is_in_group("hand_aim_right")
		)
		var method_active := hands_active if is_hand_pointer else not hands_active
		var should_enable := (
			_overlay_visible
			and method_active
			and controller.get_is_active()
			and controller.get_has_tracking_data()
		)
		if pointer.enabled != should_enable:
			pointer.enabled = should_enable


func _overlay_mode() -> StringName:
	match _state:
		State.DEFEAT:
			return &"defeat"
		State.VICTORY:
			return &"victory"
		_:
			return &"pause"


func _on_resume_requested() -> void:
	if _state == State.PAUSED:
		_set_state(State.PLAYING)


func _on_restart_requested() -> void:
	SceneTransition.change_scene(GAME_SCENE)


func _on_menu_requested() -> void:
	SceneTransition.change_scene(MENU_SCENE)

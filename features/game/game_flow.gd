class_name GameFlow
extends Node

## Round controller: intro, enemy waves, pause menu, victory/defeat,
## restart and return-to-menu flow.

const Viewport2Din3D = preload("res://addons/common/viewport_2d_in_3d/viewport_2d_in_3d.gd")

const SNOWMAN_SCENE := preload("res://features/enemies/snowman_enemy.tscn")
const NUTCRACKER_SCENE := preload("res://features/enemies/nutcracker_enemy.tscn")
const REINDEER_SCENE := preload("res://features/enemies/reindeer_enemy.tscn")
const GINGERBREAD_SCENE := preload("res://features/enemies/gingerbread_enemy.tscn")
const SPAWN_AURA_SCENE := preload("res://features/enemies/spawn_aura.tscn")
const HEALTH_PICKUP_SCENE := preload("res://features/combat/health_pickup.tscn")

enum State {
	INTRO,
	PLAYING,
	PAUSED,
	DEFEAT,
	VICTORY,
}

signal wave_changed(wave: int, total_waves: int, enemies_total: int)
signal enemies_remaining_changed(remaining: int)

const GAME_SCENE := "res://main/main.tscn"
const MENU_SCENE := "res://main/main_menu.tscn"
const TOTAL_WAVES := 5
const WAVE_COUNTS: Array[int] = [10, 15, 20, 25, 30]
const WAVE_TRANSITION_DELAY := 2.0
const SPAWN_TELEGRAPH_TIME := 1.8
const VICTORY_DELAY := 0.8
const BANNER_DURATION := 1.6
const OVERLAY_DISTANCE := 1.5
const OVERLAY_VERTICAL_OFFSET := -0.05
const PAUSE_GESTURES: Array[StringName] = [
	&"menu_button",
	&"menu_pressed",
]

@export_range(0.0, 1.0, 0.01) var health_drop_chance := 0.15

var _state: State = State.INTRO
var _wave_index := -1
var _enemies_total := 0
var _enemies_remaining := 0
var _wave_pending := false
var _victory_pending := false
var _overlay_visible := false
var _banner_serial := 0
var _telegraph_token := 0
var _aura_nodes: Array[Node3D] = []
var _elapsed_time := 0.0
var _rng := RandomNumberGenerator.new()

@onready var _main: Node = get_parent()
@onready var _player_body: XRToolsPlayerBody = get_node("../XROrigin3D/PlayerBody")
@onready var _player_health: PlayerHealth = get_node("../XROrigin3D/PlayerHealth")
@onready var _locomotion: LocomotionModeController = get_node("../XROrigin3D/LocomotionModeController")
@onready var _hand_shooter: Node = get_node("../HandShooter")
@onready var _enemies_root: Node = get_node("../World/Enemies")
@onready var _spawn_root: Node = get_node_or_null("../World/EnemySpawnPoints")
@onready var _aura_root: Node = get_node_or_null("../World/SpawnAuras")
@onready var _camera: XRCamera3D = get_node("../XROrigin3D/XRCamera3D") as XRCamera3D
@onready var _overlay_viewport: Viewport2Din3D = get_node("../GameOverlay") as Viewport2Din3D
@onready var _hud: Node = get_node_or_null("../XROrigin3D/GameHud")
@onready var _wave_banner: Label3D = get_node_or_null("../XROrigin3D/XRCamera3D/WaveBanner") as Label3D
@onready var _threat_markers: Node3D = get_node_or_null("../XROrigin3D/XRCamera3D/ThreatMarkers") as Node3D
@onready var _pointers: Array[Node] = [
	get_node("../XROrigin3D/LeftHandAimController/UIPointer"),
	get_node("../XROrigin3D/RightHandAimController/UIPointer"),
	get_node("../XROrigin3D/LeftControllerAim/UIPointer"),
	get_node("../XROrigin3D/RightControllerAim/UIPointer"),
]
@onready var _input_visuals: XRInputVisuals = get_node("../XROrigin3D/InputVisuals")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("game_flow")
	_rng.seed = 20261220

	_player_health.died.connect(_on_player_died)
	if _main and _main.has_signal("gesture_started"):
		_main.gesture_started.connect(_on_gesture_started)

	var overlay_panel: Control = _overlay_viewport.get_scene_root()
	if overlay_panel:
		overlay_panel.start_requested.connect(_on_start_requested)
		overlay_panel.resume_requested.connect(_on_resume_requested)
		overlay_panel.restart_requested.connect(_on_restart_requested)
		overlay_panel.menu_requested.connect(_on_menu_requested)

	_apply_gameplay_active(false)
	_apply_overlay_visibility(true)
	_set_hud_active(false)
	if _threat_markers:
		_threat_markers.visible = false


func get_state() -> State:
	return _state


func get_wave() -> int:
	return _wave_index + 1


func get_enemies_remaining() -> int:
	return _enemies_remaining


func get_elapsed_time() -> float:
	return _elapsed_time


func _process(delta: float) -> void:
	_update_pointers()
	if _state == State.PLAYING and not _victory_pending:
		_elapsed_time += delta


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if _state == State.PLAYING:
		_set_state(State.PAUSED)
		get_viewport().set_input_as_handled()
	elif _state == State.PAUSED:
		_set_state(State.PLAYING)
		get_viewport().set_input_as_handled()


func _on_gesture_started(hand: int, gesture: StringName) -> void:
	if not _is_pause_gesture(hand, gesture):
		return
	if _state == State.PLAYING:
		_set_state(State.PAUSED)
	elif _state == State.PAUSED:
		_set_state(State.PLAYING)


func _is_pause_gesture(hand: int, gesture: StringName) -> bool:
	# Only the left-hand menu action: controller menu button or the hand
	# menu pinch (open palm + pinch). An open palm alone must not pause.
	if hand != 0:
		return false
	return PAUSE_GESTURES.has(gesture)


func _on_start_requested() -> void:
	if _state != State.INTRO:
		return
	_elapsed_time = 0.0
	_set_state(State.PLAYING)
	_start_wave(0, SPAWN_TELEGRAPH_TIME)


func _on_player_died() -> void:
	if _state == State.PLAYING:
		_set_state(State.DEFEAT)


func _on_enemy_died(enemy: Enemy) -> void:
	if _state != State.PLAYING:
		return
	if enemy != null:
		_maybe_drop_health(enemy.global_position)
	_enemies_remaining = maxi(0, _enemies_remaining - 1)
	enemies_remaining_changed.emit(_enemies_remaining)
	if _hud and _hud.has_method("set_enemies_remaining"):
		_hud.set_enemies_remaining(_enemies_remaining)
	if _enemies_remaining > 0 or _wave_pending or _victory_pending:
		return
	if _wave_index + 1 < TOTAL_WAVES:
		_wave_pending = true
		_advance_wave_after_delay()
	else:
		_victory_pending = true
		_finish_after_delay()


func _maybe_drop_health(at: Vector3) -> void:
	if _rng.randf() >= health_drop_chance:
		return
	var pickup := HEALTH_PICKUP_SCENE.instantiate() as Node3D
	if pickup == null:
		return
	_enemies_root.add_child(pickup)
	pickup.global_position = Vector3(at.x, 0.85, at.z)


func _wait_while_paused() -> void:
	while is_inside_tree() and _state == State.PAUSED:
		await get_tree().process_frame


func _advance_wave_after_delay() -> void:
	await _wait_while_paused()
	if not is_inside_tree():
		return
	_wave_pending = false
	if _state != State.PLAYING:
		return
	_start_wave(_wave_index + 1, WAVE_TRANSITION_DELAY)


func _finish_after_delay() -> void:
	await _wait_while_paused()
	if not is_inside_tree():
		return
	await get_tree().create_timer(VICTORY_DELAY).timeout
	if not is_inside_tree():
		return
	await _wait_while_paused()
	if not is_inside_tree():
		return
	if _state == State.PLAYING:
		_set_state(State.VICTORY)


func _set_state(new_state: State) -> void:
	if _state == new_state:
		return
	_state = new_state
	if _state in [State.DEFEAT, State.VICTORY, State.INTRO]:
		_cancel_spawn_telegraph()
	var playing := _state == State.PLAYING
	_apply_gameplay_active(playing)
	_apply_overlay_visibility(not playing)
	_set_hud_active(playing)
	if _threat_markers:
		_threat_markers.visible = playing
	if not playing:
		_hide_banner()


func _start_wave(index: int, telegraph_time: float = SPAWN_TELEGRAPH_TIME) -> void:
	if index < 0 or index >= TOTAL_WAVES:
		return
	_wave_index = index
	var scenes := _build_wave(index)
	var spawn_points := _collect_spawn_points()
	_shuffle_spawn_points(spawn_points)
	var count := scenes.size()
	_enemies_total = count
	_enemies_remaining = count

	wave_changed.emit(index + 1, TOTAL_WAVES, count)
	enemies_remaining_changed.emit(count)
	if _hud:
		if _hud.has_method("set_wave"):
			_hud.set_wave(index + 1, TOTAL_WAVES, count)
		if _hud.has_method("set_enemies_remaining"):
			_hud.set_enemies_remaining(count)
	_show_banner("Волна %d / %d" % [index + 1, TOTAL_WAVES])

	_telegraph_token += 1
	var token := _telegraph_token
	_show_spawn_auras(spawn_points, count)
	_spawn_wave_after_telegraph(token, scenes, spawn_points, telegraph_time)


func _spawn_wave_after_telegraph(
	token: int,
	scenes: Array[PackedScene],
	spawn_points: Array[Vector3],
	telegraph_time: float,
) -> void:
	await _wait_while_paused()
	if not is_inside_tree() or token != _telegraph_token:
		return
	if telegraph_time > 0.0:
		await get_tree().create_timer(telegraph_time).timeout
		if not is_inside_tree() or token != _telegraph_token:
			return
		await _wait_while_paused()
		if not is_inside_tree() or token != _telegraph_token:
			return
	if _state != State.PLAYING:
		if token == _telegraph_token:
			_clear_spawn_auras()
		return
	_clear_spawn_auras()
	_spawn_wave_enemies(scenes, spawn_points)


func _spawn_wave_enemies(scenes: Array[PackedScene], spawn_points: Array[Vector3]) -> void:
	for i in scenes.size():
		var packed := scenes[i]
		if packed == null:
			continue
		var enemy := packed.instantiate() as Enemy
		if enemy == null:
			continue
		enemy.respawn_delay = 0.0
		var spawn_pos := _spawn_position_for(spawn_points, i)
		enemy.position = spawn_pos
		enemy.rotation.y = atan2(spawn_pos.x, spawn_pos.z)
		enemy.died.connect(_on_enemy_died)
		_enemies_root.add_child(enemy)


func _show_spawn_auras(spawn_points: Array[Vector3], count: int) -> void:
	_clear_spawn_auras()
	if spawn_points.is_empty():
		return
	var parent := _aura_root if _aura_root != null else _enemies_root
	for i in count:
		var aura := SPAWN_AURA_SCENE.instantiate() as Node3D
		if aura == null:
			continue
		parent.add_child(aura)
		var point := _spawn_position_for(spawn_points, i)
		aura.global_position = Vector3(point.x, 0.0, point.z)
		aura.rotation.y = float(i) * 0.73
		_aura_nodes.append(aura)


func _spawn_position_for(spawn_points: Array[Vector3], index: int) -> Vector3:
	if spawn_points.is_empty():
		return Vector3.ZERO
	var base := spawn_points[index % spawn_points.size()]
	var ring := index / spawn_points.size()
	if ring <= 0:
		return base
	var radial := Vector3(base.x, 0.0, base.z)
	if radial.length_squared() < 0.0001:
		radial = Vector3.FORWARD
	radial = radial.normalized()
	var tangent := Vector3(-radial.z, 0.0, radial.x)
	var side := 1.0 if index % 2 == 0 else -1.0
	return base + radial * (1.5 * float(ring)) + tangent * (0.85 * side)


func _clear_spawn_auras() -> void:
	for aura in _aura_nodes:
		if is_instance_valid(aura):
			aura.queue_free()
	_aura_nodes.clear()


func _cancel_spawn_telegraph() -> void:
	_telegraph_token += 1
	_clear_spawn_auras()


func _build_wave(wave_index: int) -> Array[PackedScene]:
	var scenes: Array[PackedScene] = []
	match wave_index:
		0:
			_append_scenes(scenes, SNOWMAN_SCENE, 6)
			_append_scenes(scenes, GINGERBREAD_SCENE, 4)
		1:
			_append_scenes(scenes, SNOWMAN_SCENE, 6)
			_append_scenes(scenes, GINGERBREAD_SCENE, 5)
			_append_scenes(scenes, NUTCRACKER_SCENE, 2)
			_append_scenes(scenes, REINDEER_SCENE, 2)
		2:
			_append_scenes(scenes, SNOWMAN_SCENE, 8)
			_append_scenes(scenes, GINGERBREAD_SCENE, 6)
			_append_scenes(scenes, NUTCRACKER_SCENE, 4)
			_append_scenes(scenes, REINDEER_SCENE, 2)
		3:
			_append_scenes(scenes, SNOWMAN_SCENE, 10)
			_append_scenes(scenes, GINGERBREAD_SCENE, 6)
			_append_scenes(scenes, NUTCRACKER_SCENE, 6)
			_append_scenes(scenes, REINDEER_SCENE, 3)
		4:
			_append_scenes(scenes, SNOWMAN_SCENE, 12)
			_append_scenes(scenes, GINGERBREAD_SCENE, 8)
			_append_scenes(scenes, NUTCRACKER_SCENE, 7)
			_append_scenes(scenes, REINDEER_SCENE, 3)
	return scenes


func _append_scenes(scenes: Array[PackedScene], scene: PackedScene, count: int) -> void:
	for _i in count:
		scenes.append(scene)


func _collect_spawn_points() -> Array[Vector3]:
	var points: Array[Vector3] = []
	if _spawn_root:
		for child in _spawn_root.get_children():
			var marker := child as Marker3D
			if marker:
				points.append(marker.position)
	if points.is_empty():
		for i in 20:
			var angle := TAU * float(i) / 20.0
			var radius := 16.0 + float(i % 3) * 2.0
			points.append(Vector3(sin(angle) * radius, 0.0, cos(angle) * radius))
	return points


func _shuffle_spawn_points(points: Array[Vector3]) -> void:
	for i in range(points.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var temp := points[i]
		points[i] = points[j]
		points[j] = temp


func _show_banner(text: String) -> void:
	if _wave_banner == null:
		return
	_banner_serial += 1
	var serial := _banner_serial
	_wave_banner.text = text
	_wave_banner.visible = true
	await get_tree().create_timer(BANNER_DURATION).timeout
	if not is_inside_tree():
		return
	if serial == _banner_serial and _state == State.PLAYING:
		_wave_banner.visible = false


func _hide_banner() -> void:
	_banner_serial += 1
	if _wave_banner:
		_wave_banner.visible = false


func _apply_gameplay_active(active: bool) -> void:
	var intro := _state == State.INTRO
	var can_shoot := active or intro
	if _player_body:
		# Can be called from physics callbacks (e.g. explosion damage); defer
		# the collision shape toggle to avoid flushing-query errors.
		_player_body.set_deferred("enabled", active)
	if _locomotion:
		if intro:
			# Allow inspecting/toggling the walking sticks in the intro while
			# keeping all player movement locked until the round starts.
			_locomotion.set_movement_locked(true)
			_locomotion.set_controls_enabled(true)
		else:
			_locomotion.set_movement_locked(false)
			_locomotion.set_controls_enabled(active)
	if _hand_shooter and _hand_shooter.has_method("set_active"):
		_hand_shooter.set_active(can_shoot)
	# Do not disable the Enemies subtree process_mode: CollisionObject3D
	# removes its physics body from the space when disabled, which breaks
	# move_and_slide() if an enemy triggered the state change mid-physics.
	for enemy_node in get_tree().get_nodes_in_group("enemies"):
		var enemy := enemy_node as Enemy
		if enemy:
			enemy.set_gameplay_active(active)
	for projectile in get_tree().get_nodes_in_group("enemy_projectiles"):
		if is_instance_valid(projectile):
			projectile.set_physics_process(active)
	for projectile in get_tree().get_nodes_in_group("gameplay_projectiles"):
		if is_instance_valid(projectile):
			projectile.process_mode = (
				Node.PROCESS_MODE_INHERIT if can_shoot else Node.PROCESS_MODE_DISABLED
			)
	for pickup in get_tree().get_nodes_in_group("health_pickups"):
		if is_instance_valid(pickup):
			pickup.set_process(active)


func _set_hud_active(active: bool) -> void:
	if _hud and _hud.has_method("set_active"):
		_hud.set_active(active)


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
			var mode := _overlay_mode()
			var is_victory := mode == &"victory"
			var is_end := is_victory or mode == &"defeat"
			overlay_panel.set_mode(
				mode,
				_elapsed_time if is_victory else -1.0,
				_player_health.health if is_victory else -1,
				_player_health.max_health if is_victory else -1,
				_player_health.total_damage_taken if is_end else -1,
			)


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
		State.INTRO:
			return &"intro"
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

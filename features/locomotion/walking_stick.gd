class_name XRToolsMovementWalkingStick
extends XRToolsMovementProvider

## Walking-stick movement provider
##
## Stick tip = hand + down * (head height * stick_length_factor).
## Only downward-moving touching sticks push; releasing slides with the
## accumulated velocity. Two parallel sticks pushed down fast = jump.
##
## Tap thumb toggles each hand's stick.

@export var order: int = 12

@export_group("Sticks")
@export var stick_length_factor: float = 0.68
@export var stick_skin: float = 0.08
@export var floor_height: float = 0.0
@export var shoulder: Node3D
@export var start_enabled: bool = true
@export var tap_thumb_toggle: bool = true
@export var reacquire_jump: float = 1.0
@export var tracking_loss_grace: float = 0.3
@export var show_stick: bool = true

@export_group("Moving")
@export var push_threshold: float = 0.02
@export var velocity_dampness: float = 100.0
@export var velocity_factor: float = 1.0
@export_range(0.0, 1.0, 0.01) var slipperiness: float = 0.92
@export_range(0.0, 1.0, 0.01) var horizontal_push_threshold: float = 0.08
@export_range(1.0, 20.0, 0.1) var max_speed: float = 12.0
@export_range(0.5, 20.0, 0.1) var push_acceleration: float = 8.0
@export var push_floor_factor: float = 1.1
@export var floor_gravity: float = 2.0

@export_group("Jump")
@export var jump_time_threshold: float = 0.5
@export var jump_same_height: float = 0.08
@export var jump_head_distance: float = 0.1
@export var jump_pushing_up_threshold: float = 0.01
@export var jump_velocity_threshold_min: float = 2.0
@export var jump_velocity_threshold_max: float = 3.0
@export var jump_threshold_velocity: float = 5.0
@export var jump_relax_velocity: float = 1.0

@onready var _left_controller: XRController3D = XRHelpers.get_left_controller(self)
@onready var _right_controller: XRController3D = XRHelpers.get_right_controller(self)
@onready var _stick_visuals: Array[MeshInstance3D] = [$WalkingStickVisual0, $WalkingStickVisual1]
@onready var _touch_players: Array[AudioStreamPlayer3D] = [$StickAudio0/Touch, $StickAudio1/Touch]
@onready var _loop_players: Array[AudioStreamPlayer3D] = [$StickAudio0/Loop, $StickAudio1/Loop]

var _controllers: Array[XRController3D] = []
var _sticks: Array[MeshInstance3D] = []
var _stick_materials: Array[StandardMaterial3D] = []

var _prev_point: Array[Vector3] = []
var _point: Array[Vector3] = []
var _frame_delta: Array[Vector3] = []
var _state_velocity: Array[Vector3] = []
var _confidence: Array[int] = []
var _touch: Array[bool] = []
var _was_touch: Array[bool] = []
var _enabled_hands: Array[bool] = []
var _movement_locked := false
var _was_active: Array[bool] = []
var _has_tracked: Array[bool] = []
var _rebase_pending: Array[bool] = []
var _hand_trackers := [null, null]
var _loss_time := [0.0, 0.0]

var _stick_length := 0.0
var _pushing_velocity := Vector3.ZERO
var _global_velocity := Vector3.ZERO
var _prev_push_count := 0
var _floor_spring_height := 0.0
var _floor_spring_velocity := 0.0
var _jump_threshold := 3.0
var _last_jump_time := -1000.0
var _computed_jump_strength := 0.0


func is_xr_class(xr_name: String) -> bool:
	return xr_name == "XRToolsMovementWalkingStick" or super(xr_name)


func _ready() -> void:
	super._ready()
	if Engine.is_editor_hint():
		return

	_floor_spring_height = floor_height
	_controllers = [_left_controller, _right_controller]
	for i in _controllers.size():
		_prev_point.append(Vector3.ZERO)
		_point.append(Vector3.ZERO)
		_frame_delta.append(Vector3.ZERO)
		_state_velocity.append(Vector3.ZERO)
		_confidence.append(0)
		_touch.append(false)
		_was_touch.append(false)
		_enabled_hands.append(start_enabled)
		_was_active.append(false)
		_has_tracked.append(false)
		_rebase_pending.append(false)
	for loop_player in _loop_players:
		var loop_stream := loop_player.stream.duplicate() as AudioStreamWAV
		if loop_stream:
			loop_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			loop_stream.loop_begin = 0
			loop_stream.loop_end = int(round(loop_stream.get_length() * loop_stream.mix_rate))
		loop_player.stream = loop_stream
	if show_stick:
		for i in mini(_controllers.size(), _stick_visuals.size()):
			var stick: MeshInstance3D = _stick_visuals[i]
			stick.visible = false
			_sticks.append(stick)
			_stick_materials.append(stick.material_override as StandardMaterial3D)


func set_movement_enabled(p_enabled: bool) -> void:
	if enabled == p_enabled:
		return
	enabled = p_enabled
	_reset_runtime_state()
	if not enabled:
		_hide_sticks()


## Keeps the stick visuals and thumb-tap toggles working while preventing
## any movement of the player body (used during the pre-round intro).
func set_movement_locked(locked: bool) -> void:
	if _movement_locked == locked:
		return
	_movement_locked = locked
	if locked:
		_pushing_velocity = Vector3.ZERO
		_global_velocity = Vector3.ZERO
		_prev_push_count = 0
		for i in _controllers.size():
			_touch[i] = false
			_was_touch[i] = false
			_confidence[i] = 0
			_state_velocity[i] = Vector3.ZERO
			_frame_delta[i] = Vector3.ZERO
			_was_active[i] = false
			_has_tracked[i] = false


func _reset_runtime_state() -> void:
	_stick_length = 0.0
	_pushing_velocity = Vector3.ZERO
	_global_velocity = Vector3.ZERO
	_prev_push_count = 0
	_floor_spring_height = floor_height
	_floor_spring_velocity = 0.0
	_jump_threshold = jump_velocity_threshold_max
	_last_jump_time = -1000.0
	_computed_jump_strength = 0.0
	for i in _controllers.size():
		_prev_point[i] = Vector3.ZERO
		_point[i] = Vector3.ZERO
		_frame_delta[i] = Vector3.ZERO
		_state_velocity[i] = Vector3.ZERO
		_confidence[i] = 0
		_touch[i] = false
		_was_touch[i] = false
		_was_active[i] = false
		_has_tracked[i] = false
		_rebase_pending[i] = false
		_loss_time[i] = 0.0


func _process(_delta: float) -> void:
	if Engine.is_editor_hint() or not enabled or not _movement_locked:
		return
	if _stick_length <= 0.01:
		var player_body := XRToolsPlayerBody.find_instance(self)
		if player_body != null:
			var head_height := player_body.camera_node.position.y
			if head_height > 0.05:
				_stick_length = maxf(0.05, head_height * stick_length_factor)
	for i in _controllers.size():
		_frame_delta[i] = Vector3.ZERO
		_touch[i] = false
		_was_touch[i] = false
		_confidence[i] = 0
		_state_velocity[i] = Vector3.ZERO
		_was_active[i] = false
		_has_tracked[i] = false
	_prev_push_count = 0
	_pushing_velocity = Vector3.ZERO
	_global_velocity = Vector3.ZERO
	_update_sticks()


func physics_movement(delta: float, player_body: XRToolsPlayerBody, disabled: bool) -> bool:
	if Engine.is_editor_hint() or disabled or not enabled:
		_hide_sticks()
		return false

	for i in _controllers.size():
		if _hand_tracking_available(i):
			_loss_time[i] = 0.0
		else:
			_loss_time[i] += delta
	if _stick_length <= 0.01:
		var head_height := player_body.camera_node.position.y
		if head_height > 0.05:
			_stick_length = maxf(0.05, head_height * stick_length_factor)

	if _movement_locked:
		for i in _controllers.size():
			_frame_delta[i] = Vector3.ZERO
			_touch[i] = false
			_was_touch[i] = false
			_confidence[i] = 0
			_state_velocity[i] = Vector3.ZERO
			_was_active[i] = false
			_has_tracked[i] = false
		_prev_push_count = 0
		_pushing_velocity = Vector3.ZERO
		_global_velocity = Vector3.ZERO
		_update_sticks()
		return false

	var push_count := 0
	var instant := Vector3.ZERO
	var global := Vector3.ZERO
	var now := Time.get_ticks_msec() / 1000.0
	var head_basis := player_body.camera_node.global_transform.basis
	var head_forward := -head_basis.z
	head_forward.y = 0.0
	if head_forward.length() > 0.1:
		head_forward = head_forward.normalized()
	else:
		head_forward = Vector3.FORWARD
	var head_right := head_basis.x
	head_right.y = 0.0
	if head_right.length() > 0.1:
		head_right = head_right.normalized()
	else:
		head_right = Vector3.RIGHT

	for i in _controllers.size():
		_frame_delta[i] = Vector3.ZERO
		var controller := _controllers[i]

		if not _hand_tracking_available(i) or not _is_hand_active(i) \
				or not _is_stick_high_confidence(i):
			_touch[i] = false
			_was_touch[i] = false
			_confidence[i] = 0
			_state_velocity[i] = Vector3.ZERO
			_rebase_pending[i] = _has_tracked[i] or _was_active[i]
			_was_active[i] = false
			continue

		var point := controller.position + Vector3.DOWN * _stick_length
		if not _was_active[i]:
			_was_active[i] = true
			_has_tracked[i] = true
			_prev_point[i] = point
			_confidence[i] = 0
			_state_velocity[i] = Vector3.ZERO

		if _rebase_pending[i]:
			_prev_point[i] = point
			_state_velocity[i] = Vector3.ZERO
			_confidence[i] = 0
			_rebase_pending[i] = false

		if point.distance_to(_prev_point[i]) > reacquire_jump:
			_prev_point[i] = point
			_confidence[i] = 0
			_state_velocity[i] = Vector3.ZERO

		var local_delta := -(point - _prev_point[i])
		_prev_point[i] = point
		_point[i] = point

		if _confidence[i] < 5:
			_confidence[i] += 1
			local_delta = Vector3.ZERO

		var origin_parent := controller.get_parent() as Node3D
		var origin_basis := Basis.IDENTITY
		if origin_parent != null:
			origin_basis = origin_parent.global_transform.basis.orthonormalized()
		var delta_vec := origin_basis * local_delta

		var raw_vertical := delta_vec.y
		var flat_delta := Vector3(delta_vec.x, 0.0, delta_vec.z)
		var flat_speed := flat_delta.length()
		if flat_speed > 0.000001:
			flat_delta = flat_delta / flat_speed * minf(flat_speed * 2.3, 0.23)
		delta_vec = Vector3(flat_delta.x, raw_vertical, flat_delta.z)

		var instant_h := Vector3(delta_vec.x, 0.0, delta_vec.z)
		if _state_velocity[i].dot(instant_h) < -0.5:
			delta_vec = Vector3.ZERO
			instant_h = Vector3.ZERO
		_state_velocity[i] = _state_velocity[i].lerp(instant_h, delta)

		var tip_world := controller.global_position + Vector3.DOWN * _stick_length
		_touch[i] = _confidence[i] >= 5 \
				and tip_world.y <= _floor_spring_height + stick_skin
		if _touch[i] and not _was_touch[i]:
			_play_touch_audio(i)
		_was_touch[i] = _touch[i]
		_frame_delta[i] = delta_vec

		if not _touch[i]:
			continue

		var vertical_velocity := delta_vec.y / maxf(delta, 0.0001)
		if vertical_velocity > push_threshold:
			push_count += 1
			instant += instant_h

	var min_height := floor_height
	var push_index := -1
	for i in _controllers.size():
		if _confidence[i] >= 5 and _point[i].y < min_height:
			min_height = _point[i].y
			push_index = i
	var floor_vertical_delta := _frame_delta[push_index].y if push_index >= 0 else 0.0
	_push_floor(floor_vertical_delta, min_height, delta)

	global = Vector3.ZERO
	for i in _controllers.size():
		global += _frame_delta[i] / maxf(float(_controllers.size()), 1.0)
	_global_velocity = _global_velocity.lerp(global, delta)

	var push_horizontal := Vector3.ZERO
	var has_push := false
	if push_count > 0:
		instant /= push_count

		_pushing_velocity = _pushing_velocity.lerp(instant, minf(1.0, delta * velocity_dampness))

		var instant_speed := instant.length() / maxf(delta, 0.0001)
		if instant_speed > horizontal_push_threshold:
			has_push = true
			push_horizontal = _retarget(instant, head_forward)

	var jumped := _process_jump(delta, player_body, now) and player_body.on_ground
	if jumped:
		var jump_horizontal := _global_velocity / maxf(delta, 0.0001)
		var lateral := absf(jump_horizontal.dot(head_right))

		jump_horizontal += head_forward * (5.0 * clampf(1.0 - lateral / 2.0, 0.0, 1.0))
		jump_horizontal *= _jump_velocity_factor(jump_horizontal.length())
		player_body.velocity.y = _jump_vertical_value(_computed_jump_strength)
		player_body.velocity.x = jump_horizontal.x
		player_body.velocity.z = jump_horizontal.z
		_pushing_velocity = Vector3.ZERO
		_global_velocity = Vector3.ZERO
		for i in _controllers.size():
			_confidence[i] = 0
			_state_velocity[i] = Vector3.ZERO
		_prev_push_count = 0
		player_body.velocity = player_body.move_player(player_body.velocity)
		_update_sticks()
		return true

	if player_body.on_ground:
		var horizontal_velocity := Vector3(player_body.velocity.x, 0.0, player_body.velocity.z)

		if has_push:
			var push_velocity := push_horizontal / maxf(delta, 0.0001)
			var speed_before := horizontal_velocity.length()
			var speed_limit := maxf(max_speed, 0.1)
			if speed_before < speed_limit:
				horizontal_velocity += push_velocity * (push_acceleration * delta)
				var speed_after := horizontal_velocity.length()
				if speed_after > speed_limit:
					horizontal_velocity *= speed_limit / speed_after
			_prev_push_count = push_count
		else:
			if _prev_push_count > 0 and not is_equal_approx(velocity_factor, 1.0):
				horizontal_velocity *= velocity_factor
			_prev_push_count = 0
			if push_count == 0:
				_pushing_velocity = Vector3.ZERO

		if horizontal_velocity.length_squared() > 0.0001:
			var normal_drag := XRToolsGroundPhysicsSettings.get_move_drag(
				player_body.ground_physics,
				player_body.default_physics,
			)
			var friction := lerpf(normal_drag, 0.05, slipperiness)
			var decay := maxf(0.0, 1.0 - friction * delta)
			horizontal_velocity *= decay
			player_body.velocity.x = horizontal_velocity.x
			player_body.velocity.z = horizontal_velocity.z
			player_body.velocity = player_body.move_player(player_body.velocity)
			_update_sticks()
			return true
	else:
		_prev_push_count = 0
		_pushing_velocity = Vector3.ZERO

	_update_sticks()
	return false


func _retarget(velocity: Vector3, head_forward: Vector3) -> Vector3:
	if velocity.length_squared() < 0.000001:
		return velocity
	var speed := velocity.length()
	var dot := clampf(velocity.normalized().dot(head_forward), -1.0, 1.0)

	var aiming := clampf(dot, 0.0, 1.0)
	if aiming > 0.0:
		velocity = velocity.slerp(head_forward * speed, aiming)
	var strength := lerpf(0.5, 1.0, dot) if dot >= 0.0 else lerpf(0.5, 0.7, -dot)
	return velocity * strength


func _push_floor(vertical_delta: float, height: float, delta: float) -> void:
	if vertical_delta >= 0.0 or height > _floor_spring_height:
		vertical_delta = 0.0
	_floor_spring_velocity += vertical_delta * push_floor_factor * delta
	_floor_spring_velocity += floor_gravity * delta
	_floor_spring_height += _floor_spring_velocity * delta
	if _floor_spring_height >= height:
		_floor_spring_height = height
		_floor_spring_velocity = 0.0


func _is_stick_high_confidence(index: int) -> bool:
	if shoulder == null:
		return true
	var hand_pos := _controllers[index].global_position
	return (hand_pos - shoulder.global_position).dot(Vector3.DOWN) <= 0.6


func _jump_velocity_factor(speed: float) -> float:
	if speed <= -1.0:
		return 1.0
	if speed >= 5.0:
		return 2.5
	return lerpf(1.0, 2.5, (speed + 1.0) / 6.0)


func _jump_vertical_value(strength: float) -> float:
	if strength <= 2.0:
		return 3.0
	if strength >= 3.0:
		return 5.0
	return lerpf(3.0, 5.0, strength - 2.0)


func _process_jump(delta: float, player_body: XRToolsPlayerBody, now: float) -> bool:
	_computed_jump_strength = 0.0
	if _controllers.size() != 2:
		return false
	if not (_enabled_hands[0] and _enabled_hands[1]):
		return false
	if now - _last_jump_time < jump_time_threshold:
		_jump_threshold = jump_velocity_threshold_max
		return false

	if not _are_parallel():
		_jump_threshold = move_toward(
			_jump_threshold,
			jump_velocity_threshold_max,
			delta * jump_threshold_velocity,
		)
		return false

	var vertical_velocity := _vertical_velocity(delta)
	var head_y := player_body.camera_node.global_position.y
	var highest_hand := maxf(_controllers[0].global_position.y, _controllers[1].global_position.y)

	if vertical_velocity < 0.1:
		_jump_threshold = move_toward(
			_jump_threshold,
			jump_velocity_threshold_min,
			delta * -vertical_velocity * jump_threshold_velocity,
		)
		return false

	if vertical_velocity > _jump_threshold and highest_hand < head_y - jump_head_distance:
		_computed_jump_strength = vertical_velocity
		_jump_threshold = jump_velocity_threshold_max
		_last_jump_time = now
		return true

	_jump_threshold = move_toward(
		_jump_threshold,
		jump_velocity_threshold_max,
		delta * jump_relax_velocity,
	)
	return false


func _are_parallel() -> bool:
	var height_a := _controllers[0].global_position.y + Vector3.DOWN.y * _stick_length
	var height_b := _controllers[1].global_position.y + Vector3.DOWN.y * _stick_length
	if absf(height_a - height_b) > jump_same_height:
		return false
	var v_a := _frame_delta[0].y
	var v_b := _frame_delta[1].y
	var same_velocity := (
		(absf(v_a) <= jump_pushing_up_threshold and absf(v_b) <= jump_pushing_up_threshold)
		or absf(v_a - v_b) <= jump_pushing_up_threshold
	)
	return same_velocity


func _vertical_velocity(delta: float) -> float:
	var value := maxf(_frame_delta[0].y, _frame_delta[1].y)
	return value / maxf(delta, 0.0001)


func _on_gesture_started(hand: int, gesture: StringName) -> void:
	if not tap_thumb_toggle or gesture != &"tap_thumb":
		return
	if hand < 0 or hand >= _enabled_hands.size():
		return
	_enabled_hands[hand] = not _enabled_hands[hand]
	_confidence[hand] = 0
	_was_touch[hand] = false
	_state_velocity[hand] = Vector3.ZERO
	_rebase_pending[hand] = true
	_was_active[hand] = false


func _is_hand_active(index: int) -> bool:
	if not _enabled_hands[index]:
		return false
	if not _has_tracked[index]:
		return _hand_tracking_available(index)
	return _loss_time[index] < tracking_loss_grace


func _hand_tracking_available(index: int) -> bool:
	if _movement_locked:
		_hand_has_tracking(index)
		var tracker: XRHandTracker = _hand_trackers[index]
		return tracker != null and tracker.has_tracking_data
	var controller := _controllers[index]
	if controller == null or not controller.get_is_active():
		return false
	return _hand_has_tracking(index)


func _hand_has_tracking(index: int) -> bool:
	var tracker: XRHandTracker = _hand_trackers[index]
	if tracker == null:
		var path := "/user/hand_tracker/left" if index == 0 else "/user/hand_tracker/right"
		tracker = XRServer.get_tracker(path) as XRHandTracker
		_hand_trackers[index] = tracker

	return tracker == null or tracker.has_tracking_data


func _play_touch_audio(index: int) -> void:
	if index < 0 or index >= _touch_players.size():
		return
	var player := _touch_players[index]
	if player == null or player.stream == null:
		return
	player.global_position = _stick_audio_position(index)
	player.play()


func _stick_audio_position(index: int) -> Vector3:
	return _controllers[index].global_position + Vector3.DOWN * (_stick_length * 0.5)


func _update_stick_audio(index: int, visible: bool) -> void:
	if index < 0 or index >= _loop_players.size():
		return
	var pos := _stick_audio_position(index)
	var touch_player := _touch_players[index] if index < _touch_players.size() else null
	if touch_player:
		touch_player.global_position = pos
	var loop_player := _loop_players[index]
	if loop_player == null:
		return
	loop_player.global_position = pos
	var should_loop := visible and _touch[index]
	if should_loop and not loop_player.playing:
		loop_player.play()
	elif not should_loop and loop_player.playing:
		loop_player.stop()


func _update_sticks() -> void:
	if not show_stick:
		return
	for i in _sticks.size():
		var stick := _sticks[i]
		if not _hand_tracking_available(i):
			stick.visible = _is_hand_active(i)
			_update_stick_audio(i, stick.visible)
			continue
		if not _is_hand_active(i):
			stick.visible = false
			_update_stick_audio(i, false)
			continue

		var from := _controllers[i].global_position
		var length := maxf(_stick_length, 0.05)

		var handle := 0.08
		var total := length + handle
		stick.global_transform = Transform3D(
			Basis(Vector3.RIGHT, Vector3.DOWN * total, Vector3.FORWARD),
			from + Vector3.DOWN * (length * 0.5 - handle * 0.5),
		)
		_stick_materials[i].albedo_color = (
			Color(1, 1, 1, 1) if (_touch[i] or _movement_locked) else Color(0.5, 0.5, 0.5, 1)
		)
		stick.visible = true
		_update_stick_audio(i, true)


func _hide_sticks() -> void:
	for stick in _sticks:
		stick.visible = false
	for player in _loop_players:
		player.stop()
	for player in _touch_players:
		player.stop()

class_name XRToolsMovementWalkingStick
extends XRToolsMovementProvider

## Walking-stick movement provider
##
## Stick tip = hand + down * stick_length. The tip
## touches the floor when near y=0. Only downward-moving touching sticks push.
## Push translates the player opposite the hand delta; releasing slides with
## the accumulated velocity. Two parallel sticks pushed down fast = jump.
##
## Tap thumb toggles each hand's stick.

@export var order: int = 12

@export_group("Sticks")
@export var stick_length: float = 0.6
@export var stick_skin: float = 0.08
@export var floor_height: float = 0.0
@export var start_enabled: bool = true
@export var tap_thumb_toggle: bool = true
@export var regain_grace: float = 0.25
@export var regain_lift: float = 0.06
@export var reacquire_jump: float = 1.0
@export var tracking_loss_grace: float = 0.3
@export var show_stick: bool = true

@export_group("Moving")
@export var push_threshold: float = 0.02
@export var velocity_dampness: float = 100.0
@export var velocity_factor: float = 1.0
@export var drag: float = 0.3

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
@onready var _stick_visuals: Array[MeshInstance3D] = [
	$WalkingStickVisual0,
	$WalkingStickVisual1,
]

var _controllers: Array[XRController3D] = []
var _sticks: Array[MeshInstance3D] = []
var _stick_materials: Array[StandardMaterial3D] = []

var _prev_point: Array[Vector3] = []
var _frame_delta: Array[Vector3] = []
var _state_velocity: Array[Vector3] = []
var _confidence: Array[int] = []
var _touch: Array[bool] = []
var _stuck: Array[bool] = []
var _enabled_hands: Array[bool] = []
var _button_was_down: Array[bool] = []
var _was_active: Array[bool] = []
var _must_lift: Array[bool] = []
var _regain_time: Array[float] = []
var _has_tracked: Array[bool] = []
var _replant_pending: Array[bool] = []
var _hand_trackers := [null, null]
var _loss_time := [0.0, 0.0]

var _stick_length := 0.0
var _pushing_velocity := Vector3.ZERO
var _global_velocity := Vector3.ZERO
var _slide_velocity := Vector3.ZERO
var _jump_threshold := 3.0
var _last_jump_time := -1000.0


func is_xr_class(xr_name: String) -> bool:
	return xr_name == "XRToolsMovementWalkingStick" or super(xr_name)


func _ready() -> void:
	super._ready()
	if Engine.is_editor_hint():
		return

	_controllers = [_left_controller, _right_controller]
	for i in _controllers.size():
		_prev_point.append(Vector3.ZERO)
		_frame_delta.append(Vector3.ZERO)
		_state_velocity.append(Vector3.ZERO)
		_confidence.append(0)
		_touch.append(false)
		_stuck.append(false)
		_enabled_hands.append(start_enabled)
		_button_was_down.append(false)
		_was_active.append(false)
		_must_lift.append(false)
		_regain_time.append(0.0)
		_has_tracked.append(false)
		_replant_pending.append(false)
	if show_stick:
		for i in mini(_controllers.size(), _stick_visuals.size()):
			var stick: MeshInstance3D = _stick_visuals[i]
			stick.visible = false
			_sticks.append(stick)
			_stick_materials.append(stick.material_override as StandardMaterial3D)


func physics_movement(delta: float, player_body: XRToolsPlayerBody, disabled: bool) -> bool:
	if Engine.is_editor_hint() or disabled or not enabled:
		_hide_sticks()
		return false

	_update_toggles()
	for i in _controllers.size():
		if _hand_tracking_available(i):
			_loss_time[i] = 0.0
		else:
			_loss_time[i] += delta
	if _stick_length <= 0.01:
		_stick_length = maxf(0.05, stick_length)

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

		# Stop driving movement the moment tracking drops, but keep the visual
		# for tracking_loss_grace before hiding it.
		if not _hand_tracking_available(i):
			_touch[i] = false
			_confidence[i] = 0
			_state_velocity[i] = Vector3.ZERO
			_replant_pending[i] = true
			# If it comes back already planted, make it lift first.
			_must_lift[i] = true
			continue

		if not _is_hand_active(i):
			_touch[i] = false
			_confidence[i] = 0
			_state_velocity[i] = Vector3.ZERO
			if _was_active[i]:
				# Tracking lost: require a deliberate re-plant before it can push.
				_was_active[i] = false
				_must_lift[i] = true
			continue

		# Everything in play space so body movement cannot leak into the delta.
		var point := controller.position + Vector3.DOWN * _stick_length
		if not _was_active[i]:
			_was_active[i] = true
			_prev_point[i] = point
			_confidence[i] = 0
			_state_velocity[i] = Vector3.ZERO
			if _has_tracked[i]:
				# Hand came back after tracking loss: wait, then require a lift
				# and a fresh re-plant before the stick can push again.
				_regain_time[i] = now
				_must_lift[i] = true
				_replant_pending[i] = true
			else:
				_has_tracked[i] = true
				_regain_time[i] = now - regain_grace
				_must_lift[i] = false
				_replant_pending[i] = false

		if point.distance_to(_prev_point[i]) > reacquire_jump:
			# Pose popped (tracking dropout or teleport): re-arm instead of pushing.
			_prev_point[i] = point
			_confidence[i] = 0
			_state_velocity[i] = Vector3.ZERO
			_regain_time[i] = now
			_must_lift[i] = true

		var delta_vec := -(point - _prev_point[i])
		_prev_point[i] = point

		if _confidence[i] < 5:
			_confidence[i] += 1
			delta_vec = Vector3.ZERO

		# Meta deltaFactor curve: 0->0, 0.1->0.23, clamped beyond.
		var raw_vertical := delta_vec.y
		var flat_delta := Vector3(delta_vec.x, 0.0, delta_vec.z)
		var flat_speed := flat_delta.length()
		if flat_speed > 0.000001:
			flat_delta = flat_delta / flat_speed * minf(flat_speed * 2.3, 0.23)
		delta_vec = Vector3(flat_delta.x, raw_vertical, flat_delta.z)

		var instant_h := Vector3(delta_vec.x, 0.0, delta_vec.z)
		if _state_velocity[i].dot(instant_h) < -0.5:
			# Direction reversal (reset stroke): drop it instead of pulling back.
			delta_vec = Vector3.ZERO
			instant_h = Vector3.ZERO
		_state_velocity[i] = _state_velocity[i].lerp(instant_h, delta)

		var tip_world := controller.global_position + Vector3.DOWN * _stick_length
		if _must_lift[i] and tip_world.y >= floor_height + stick_skin + regain_lift:
			_must_lift[i] = false
		var regained := now - _regain_time[i] >= regain_grace
		_touch[i] = regained and not _must_lift[i] and tip_world.y <= floor_height + stick_skin
		if _touch[i] and _replant_pending[i]:
			# First contact after the hands return is just the re-plant. It must
			# not push or replace slide momentum; following strokes work again.
			_replant_pending[i] = false
			_touch[i] = false
			_frame_delta[i] = Vector3.ZERO
			_stuck[i] = false
			continue
		_frame_delta[i] = delta_vec

		if not _touch[i]:
			_stuck[i] = false
			continue

		var vertical_velocity := delta_vec.y / maxf(delta, 0.0001)
		if vertical_velocity > push_threshold:
			push_count += 1
			instant += instant_h

		_stuck[i] = true

	global = Vector3.ZERO
	for i in _controllers.size():
		global += _frame_delta[i] / maxf(float(_controllers.size()), 1.0)
	_global_velocity = _global_velocity.lerp(global, delta)

	if push_count > 0:
		instant /= push_count
		# Prefab directionStrength curve: slower sideways/backward, full speed forward.
		instant = _retarget(instant, head_forward)
		_pushing_velocity = _pushing_velocity.lerp(instant, minf(1.0, delta * velocity_dampness))
		# Keep the slide velocity current every pushing frame. Lifting the hands
		# then continues from this momentum instead of cancelling it.
		_slide_velocity = _retarget(
			(_pushing_velocity / maxf(delta, 0.0001)) * velocity_factor,
			head_forward
		)
	else:
		_pushing_velocity *= maxf(0.0, 1.0 - 3.0 * delta)

	# Gravity / ground drag.
	if player_body.on_ground:
		_slide_velocity *= maxf(0.0, 1.0 - drag * delta)
	else:
		player_body.velocity.y += player_body.gravity.y * delta

	var jumped := _process_jump(delta, player_body, now) and player_body.on_ground
	var horizontal := Vector3.ZERO

	if jumped:
		horizontal = _global_velocity / maxf(delta, 0.0001)
		var lateral := absf(horizontal.dot(head_right))
		# jumpForwardFactor: 0 lateral -> 5, 2 lateral -> 0.
		horizontal += head_forward * (5.0 * clampf(1.0 - lateral / 2.0, 0.0, 1.0))
		horizontal *= _jump_velocity_factor(horizontal.length())
		player_body.velocity.y = _jump_vertical_value(_computed_jump_strength)
		# Carry the jump's horizontal velocity; otherwise the next frame
		# would overwrite it with zero and only hop in place.
		_slide_velocity = horizontal
		_pushing_velocity = Vector3.ZERO
		for i in _controllers.size():
			_confidence[i] = 0
			_stuck[i] = false
			_state_velocity[i] = Vector3.ZERO
		push_count = 0
	elif push_count > 0 and player_body.on_ground:
		horizontal = instant / maxf(delta, 0.0001)
	else:
		# Momentum slide: keeps gliding when the sticks are lifted to reset.
		horizontal = _slide_velocity

	player_body.velocity.x = horizontal.x
	player_body.velocity.z = horizontal.z

	player_body.velocity = player_body.move_player(player_body.velocity)
	_update_sticks()

	return true


var _computed_jump_strength := 0.0


func _retarget(velocity: Vector3, head_forward: Vector3) -> Vector3:
	if velocity.length_squared() < 0.000001:
		return velocity
	var dot := clampf(velocity.normalized().dot(head_forward), -1.0, 1.0)
	var strength := lerpf(0.5, 1.0, dot) if dot >= 0.0 else lerpf(0.5, 0.7, -dot)
	return velocity * strength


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
		_jump_threshold = move_toward(_jump_threshold, jump_velocity_threshold_max, delta * jump_threshold_velocity)
		return false

	var vertical_velocity := _vertical_velocity(delta)
	var head_y := player_body.camera_node.global_position.y
	var highest_hand := maxf(_controllers[0].global_position.y, _controllers[1].global_position.y)

	if vertical_velocity < 0.1:
		_jump_threshold = move_toward(
			_jump_threshold,
			jump_velocity_threshold_min,
			delta * -vertical_velocity * jump_threshold_velocity
		)
		return false

	if vertical_velocity > _jump_threshold and highest_hand < head_y - jump_head_distance:
		_computed_jump_strength = vertical_velocity
		_jump_threshold = jump_velocity_threshold_max
		_last_jump_time = now
		return true

	_jump_threshold = move_toward(_jump_threshold, jump_velocity_threshold_max, delta * jump_relax_velocity)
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


func _update_toggles() -> void:
	for i in _controllers.size():
		var controller := _controllers[i]
		if not controller or not controller.get_is_active():
			continue
		if not tap_thumb_toggle:
			continue
		var pressed := controller.is_button_pressed(&"tap_thumb")
		if pressed and not _button_was_down[i]:
			_enabled_hands[i] = not _enabled_hands[i]
			_confidence[i] = 0
			_prev_point[i] = controller.position + Vector3.DOWN * _stick_length
		_button_was_down[i] = pressed


func _is_hand_active(index: int) -> bool:
	if not _enabled_hands[index]:
		return false
	if not _has_tracked[index]:
		return _hand_tracking_available(index)
	return _loss_time[index] < tracking_loss_grace


func _hand_tracking_available(index: int) -> bool:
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
	# Without a hand tracker fall back to the controller's own active state.
	return tracker == null or tracker.has_tracking_data


func _update_sticks() -> void:
	if not show_stick:
		return
	for i in _sticks.size():
		var stick := _sticks[i]
		if not _hand_tracking_available(i):
			# Freeze in place during the loss grace instead of following a
			# stale/floor pose; hide once the grace expires.
			stick.visible = _is_hand_active(i)
			continue
		if not _is_hand_active(i):
			stick.visible = false
			continue

		var from := _controllers[i].global_position
		var length := maxf(_stick_length, 0.05)
		# Small handle above the hand, like the ISDK cane visual.
		var handle := 0.08
		var total := length + handle
		stick.global_transform = Transform3D(
			Basis(Vector3.RIGHT, Vector3.DOWN * total, Vector3.FORWARD),
			from + Vector3.DOWN * (length * 0.5 - handle * 0.5)
		)
		_stick_materials[i].albedo_color = (
			Color(1, 1, 1, 1) if _touch[i] else Color(1, 1, 1, 0.2)
		)
		stick.visible = true


func _hide_sticks() -> void:
	for stick in _sticks:
		stick.visible = false

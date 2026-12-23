class_name Enemy
extends CharacterBody3D

## Shared enemy: chases the player over a runtime-baked navmesh, keeps
## personal space from other enemies, winds up and lunges, reacts to hits,
## falls over on death, then optionally respawns.

signal died(enemy: Enemy)
signal damaged(enemy: Enemy, amount: int)
signal attacked(enemy: Enemy)

@export var max_health: int = 3
@export var move_speed: float = 1.1
@export var aggro_range: float = 100.0
@export var attack_range: float = 1.5
@export var attack_windup: float = 0.45
@export var attack_cooldown: float = 1.2
@export var attack_lunge: float = 2.0
@export var attack_damage: int = 1
@export var turn_speed: float = 6.0
@export var knockback_force: float = 2.5
@export var stagger_time: float = 0.25
@export var gravity: float = 9.8
@export var respawn_delay: float = 10.0
@export var separation_radius: float = 1.4
@export var separation_strength: float = 1.6
@export var model_yaw_offset: float = 180.0
@export var step_distance: float = 0.65
@export var footstep_volume_db: float = -5.0

@export_group("Ranged")
@export var ranged_attack_enabled := false
@export var projectile_scene: PackedScene
@export var preferred_range: float = 8.0
@export var ranged_range: float = 26.0
@export var shoot_interval: float = 2.6
@export var projectile_speed: float = 7.5
@export var projectile_damage: int = 1
@export var projectile_spawn_height: float = 0.78
@export var projectile_spawn_forward: float = 0.4
@export var shot_effect_scene: PackedScene
@export var shot_effect_scale: float = 1.25

@export_group("Death")
@export var death_explosion_scene: PackedScene
@export var death_explosion_height: float = 0.75

var health: int

var _player: Node3D
var _model: Node3D
var _agent: NavigationAgent3D
var _step_accum := 0.0
var _spawn_transform: Transform3D
var _base_model_transform: Transform3D
var _time := 0.0
var _attack_timer := 0.0
var _cooldown := 0.0
var _lunge_time := 0.0
var _lunge_dir := Vector3.ZERO
var _stagger := 0.0
var _knockback := Vector3.ZERO
var _desired_velocity := Vector3.ZERO
var _shoot_timer := 0.0
var _shoot_recoil := 0.0
var _gameplay_active := true
var _dead := false
var _tween: Tween

@onready var _footstep_player: AudioStreamPlayer3D = $Footsteps


func is_alive() -> bool:
	return not _dead


func set_gameplay_active(active: bool) -> void:
	_gameplay_active = active
	if not active:
		velocity = Vector3.ZERO
		_desired_velocity = Vector3.ZERO
	set_physics_process(active and not _dead)


func _ready() -> void:
	add_to_group("enemies")
	health = max_health
	_spawn_transform = global_transform
	_model = get_node_or_null("Model")
	_agent = get_node_or_null("NavigationAgent3D") as NavigationAgent3D
	if _model:
		_base_model_transform = _model.transform
		_apply_model_yaw()
	_footstep_player.volume_db = footstep_volume_db
	_shoot_timer = 0.8
	_find_player()


func _physics_process(delta: float) -> void:
	if _dead or not _gameplay_active or not is_inside_tree():
		return
	if not PhysicsServer3D.body_get_space(get_rid()).is_valid():
		return

	_time += delta
	_cooldown = maxf(0.0, _cooldown - delta)
	_stagger = maxf(0.0, _stagger - delta)
	_lunge_time = maxf(0.0, _lunge_time - delta)
	_shoot_timer = maxf(0.0, _shoot_timer - delta)
	_shoot_recoil = maxf(0.0, _shoot_recoil - delta * 7.0)
	if _player == null:
		_find_player()

	var to_player := Vector3.ZERO
	var distance := INF
	if _player:
		to_player = _player.global_position - global_position
		to_player.y = 0.0
		distance = to_player.length()

	_desired_velocity = Vector3.ZERO

	if _player and distance < aggro_range:
		_face(to_player, delta)
		if _attack_timer > 0.0:
			# Wind-up: hold still, then lunge.
			_attack_timer -= delta
			if _attack_timer <= 0.0:
				_begin_lunge(to_player)
		elif _lunge_time > 0.0:
			_desired_velocity = _lunge_dir * attack_lunge
		elif _stagger <= 0.0:
			if distance > attack_range:
				if not (
					ranged_attack_enabled
					and projectile_scene != null
					and distance <= preferred_range
				):
					_desired_velocity = _nav_direction(to_player) * move_speed
				if (
					ranged_attack_enabled
					and projectile_scene != null
					and distance <= ranged_range
					and _shoot_timer <= 0.0
				):
					_shoot_timer = shoot_interval
					_shoot_at_player()
			elif _cooldown <= 0.0:
				_attack_timer = attack_windup
				_cooldown = attack_windup + attack_cooldown

	# Personal space: push apart from other living enemies.
	_desired_velocity += _separation()
	var max_speed := maxf(move_speed, attack_lunge)
	if _desired_velocity.length() > max_speed:
		_desired_velocity = _desired_velocity.normalized() * max_speed

	_knockback = _knockback.move_toward(Vector3.ZERO, knockback_force * 4.0 * delta)
	velocity.x = _desired_velocity.x + _knockback.x
	velocity.z = _desired_velocity.z + _knockback.z
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= gravity * delta

	if not _gameplay_active or not is_inside_tree():
		return
	if not PhysicsServer3D.body_get_space(get_rid()).is_valid():
		return
	move_and_slide()
	_animate(delta)
	_update_footsteps(delta)


func _shoot_at_player() -> void:
	if _player == null or projectile_scene == null or not is_inside_tree():
		return
	var forward := -global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = Vector3(_player.global_position.x - global_position.x, 0.0, _player.global_position.z - global_position.z)
	if forward.length_squared() < 0.0001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var spawn_pos := (
		global_position
		+ Vector3.UP * projectile_spawn_height
		+ forward * projectile_spawn_forward
	)
	var target_pos := _player.global_position + Vector3.UP * 1.0
	var direction := target_pos - spawn_pos
	if direction.length_squared() < 0.0001:
		return
	direction = direction.normalized()
	var projectile := projectile_scene.instantiate() as Node3D
	if projectile == null:
		return
	projectile.add_to_group("enemy_projectiles")
	get_parent().add_child(projectile)
	projectile.global_position = spawn_pos
	if projectile.has_method("launch"):
		projectile.launch(direction, projectile_speed, projectile_damage)
	_shoot_recoil = 1.0
	_spawn_shot_effect(spawn_pos)


func _spawn_shot_effect(spawn_pos: Vector3) -> void:
	if shot_effect_scene == null or not is_inside_tree():
		return
	var parent := get_parent()
	if parent == null:
		return
	var effect := shot_effect_scene.instantiate() as Node3D
	if effect == null:
		return
	parent.add_child(effect)
	effect.global_position = spawn_pos
	effect.scale = Vector3.ONE * shot_effect_scale


func _update_footsteps(delta: float) -> void:
	if _footstep_player == null:
		return
	var speed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and speed > 0.15 and _stagger <= 0.0:
		_step_accum += speed * delta
		if _step_accum >= step_distance:
			_step_accum = 0.0
			_footstep_player.play()
	else:
		_step_accum = minf(_step_accum, step_distance * 0.5)


func _nav_direction(to_player: Vector3) -> Vector3:
	var direction := to_player.normalized()
	if _agent == null or _player == null:
		return direction
	_agent.target_position = _player.global_position
	# Always request the next point; this triggers the path query. Reading
	# get_current_navigation_path() first can stay empty and silently fall
	# back to direct steering.
	var next := _agent.get_next_path_position()
	var nav_dir := next - global_position
	nav_dir.y = 0.0
	# The path getter is only populated after get_next_path_position() runs.
	if _agent.get_current_navigation_path().size() > 1 \
			and not _agent.is_navigation_finished() \
			and nav_dir.length_squared() > 0.0025:
		direction = nav_dir.normalized()
	return direction


func _separation() -> Vector3:
	var push := Vector3.ZERO
	for node in get_tree().get_nodes_in_group("enemies"):
		if node == self:
			continue
		var other := node as Enemy
		if other == null or other._dead:
			continue
		var away := global_position - other.global_position
		away.y = 0.0
		var distance := away.length()
		if distance > 0.001 and distance < separation_radius:
			push += (away / distance) * (1.0 - distance / separation_radius)
	return push * separation_strength


func _face(to_player: Vector3, delta: float) -> void:
	if to_player.length_squared() < 0.0001:
		return
	var target_yaw := atan2(-to_player.x, -to_player.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(turn_speed * delta, 0.0, 1.0))


func _begin_lunge(to_player: Vector3) -> void:
	if to_player.length_squared() > 0.0001:
		_lunge_dir = to_player.normalized()
	_lunge_time = 0.18
	attacked.emit(self)
	_damage_player()


func _damage_player() -> void:
	if _player == null:
		return
	if global_position.distance_to(_player.global_position) > attack_range + 0.8:
		return
	var target := get_tree().get_first_node_in_group("player_health")
	if target and target.has_method("take_damage"):
		target.take_damage(attack_damage, self)


func _animate(delta: float) -> void:
	if _model == null:
		return
	var moving := _desired_velocity.length() > 0.05 and _stagger <= 0.0
	var bob := sin(_time * 9.0)
	if moving:
		_model.rotation.z = bob * 0.06
		_model.position.y = _base_model_transform.origin.y + absf(bob) * 0.03
	else:
		_model.rotation.z = lerpf(_model.rotation.z, 0.0, clampf(delta * 8.0, 0.0, 1.0))
		_model.position.y = lerpf(_model.position.y, _base_model_transform.origin.y, clampf(delta * 8.0, 0.0, 1.0))

	var lean := -0.22 * _shoot_recoil
	if _attack_timer > 0.0:
		lean = -0.35 * (1.0 - _attack_timer / maxf(attack_windup, 0.001))
	elif _lunge_time > 0.0:
		lean = 0.4
	_model.rotation.x = lerpf(_model.rotation.x, lean, clampf(delta * 12.0, 0.0, 1.0))


func take_hit(damage: int = 1, hit_position: Vector3 = Vector3.ZERO) -> void:
	if _dead:
		return
	health = maxi(health - damage, 0)
	damaged.emit(self, damage)

	var away := global_position - hit_position
	away.y = 0.0
	if away.length_squared() < 0.0001:
		away = global_transform.basis.z
	_knockback = away.normalized() * knockback_force
	_stagger = stagger_time
	_attack_timer = 0.0

	if health > 0:
		_punch()
		return
	_dead = true
	died.emit(self)
	_disable_collision()
	_death_sequence()


func _punch() -> void:
	if _model == null:
		return
	if _tween and _tween.is_valid():
		_tween.kill()
	var base := _base_model_transform.basis.get_scale()
	_tween = create_tween()
	_tween.tween_property(_model, "scale", base * 1.08, 0.05)
	_tween.tween_property(_model, "scale", base, 0.08)


func _disable_collision() -> void:
	collision_layer = 0
	collision_mask = 0
	for child in get_children():
		if child is CollisionShape3D:
			child.set_deferred("disabled", true)


func _spawn_death_explosion() -> void:
	if death_explosion_scene == null or not is_inside_tree():
		return
	var parent := get_parent()
	if parent == null:
		return
	var explosion := death_explosion_scene.instantiate() as Node3D
	if explosion == null:
		return
	var target_pos := global_position + Vector3.UP * death_explosion_height
	var parent_3d := parent as Node3D
	if parent_3d:
		explosion.position = parent_3d.to_local(target_pos)
	else:
		explosion.position = target_pos
	parent.add_child(explosion)


func _death_sequence() -> void:
	_spawn_death_explosion()
	if _model:
		if _tween and _tween.is_valid():
			_tween.kill()
		_tween = create_tween().set_parallel()
		_tween.tween_property(_model, "rotation:x", deg_to_rad(85.0), 0.5)
		_tween.tween_property(_model, "position:y", _base_model_transform.origin.y - 0.25, 0.5)

	await get_tree().create_timer(0.55).timeout
	if not is_inside_tree():
		return
	visible = false

	if respawn_delay <= 0.0:
		return
	await get_tree().create_timer(respawn_delay).timeout
	if not is_inside_tree():
		return
	_respawn()


func _respawn() -> void:
	global_transform = _spawn_transform
	reset_physics_interpolation()
	health = max_health
	_dead = false
	_attack_timer = 0.0
	_lunge_time = 0.0
	_shoot_recoil = 0.0
	_stagger = 0.0
	_knockback = Vector3.ZERO
	velocity = Vector3.ZERO
	visible = true
	collision_layer = 4
	collision_mask = 1
	for child in get_children():
		if child is CollisionShape3D:
			child.set_deferred("disabled", false)
	if _model:
		_model.transform = _base_model_transform
		_apply_model_yaw()
		_model.scale = Vector3.ZERO
		var tween := create_tween()
		tween.tween_property(_model, "scale", _base_model_transform.basis.get_scale(), 0.25) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_find_player()


func _apply_model_yaw() -> void:
	if _model:
		_model.rotation.y = _base_model_transform.basis.get_euler().y + deg_to_rad(model_yaw_offset)


func _find_player() -> void:
	_player = get_tree().get_first_node_in_group("player_body") as Node3D

extends Node3D

## Straight-flying Nutcracker shot. Hits the player or world with a ray cast
## between the previous and new position each physics frame.

@export var speed := 7.5
@export var damage := 1
@export var lifetime := 6.0
@export_flags_3d_physics var collision_mask := 524289
@export var impact_scene: PackedScene

var _direction := Vector3.FORWARD
var _age := 0.0
var _launched := false


func launch(direction: Vector3, launch_speed: float, launch_damage: int) -> void:
	if direction.length_squared() < 0.0001:
		return
	_direction = direction.normalized()
	speed = launch_speed
	damage = launch_damage
	_launched = true
	if is_inside_tree():
		look_at(global_position + _direction, Vector3.UP)


func _physics_process(delta: float) -> void:
	if not _launched or not is_inside_tree():
		return
	_age += delta
	if _age >= lifetime:
		queue_free()
		return
	var from := global_position
	var to := from + _direction * speed * delta
	var space := get_world_3d().direct_space_state
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(from, to, collision_mask)
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			var collider := hit.get("collider") as Node
			if collider and collider.is_in_group("player_body"):
				var health := get_tree().get_first_node_in_group("player_health")
				if health and health.has_method("take_damage"):
					health.take_damage(damage, self)
			_spawn_impact(hit.get("position", to))
			queue_free()
			return
	global_position = to
	rotate_object_local(Vector3.FORWARD, delta * 9.0)


func _spawn_impact(position: Vector3) -> void:
	if impact_scene == null or not is_inside_tree():
		return
	var parent := get_parent()
	if parent == null:
		return
	var effect := impact_scene.instantiate() as Node3D
	if effect == null:
		return
	parent.add_child(effect)
	effect.global_position = position

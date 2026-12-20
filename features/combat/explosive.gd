extends RigidBody3D

## Thrown explosive: detonates on impact or fuse, then damages enemies in
## a radius once (no double hits from multiple shapes).

const EXPLOSION_SCENE := preload("res://features/explosion/explosion.tscn")

@export var damage: int = 6
@export var explosion_radius: float = 3.5
@export var fuse_time: float = 2.5

var _done := false
var _spawn_ms := 0


func _ready() -> void:
	_spawn_ms = Time.get_ticks_msec()
	body_entered.connect(_on_body_entered)
	var player := get_tree().get_first_node_in_group("player_body") as CollisionObject3D
	if player:
		add_collision_exception_with(player)
	var fuse_timer := Timer.new()
	fuse_timer.one_shot = true
	fuse_timer.wait_time = fuse_time
	fuse_timer.timeout.connect(_detonate)
	add_child(fuse_timer)
	fuse_timer.start()


func _on_body_entered(_body: Node) -> void:
	if Time.get_ticks_msec() - _spawn_ms < 80:
		return
	_detonate()


func _detonate() -> void:
	if _done:
		return
	_done = true

	var shape := SphereShape3D.new()
	shape.radius = explosion_radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, global_position)
	query.collision_mask = 5
	query.exclude = [get_rid()]

	var results := get_world_3d().direct_space_state.intersect_shape(query, 32)
	var hit_nodes := {}
	for result in results:
		var node := result.collider as Node
		while node:
			if node.has_method("take_hit"):
				if not hit_nodes.has(node):
					hit_nodes[node] = true
					node.take_hit(damage, global_position)
				break
			node = node.get_parent()

	var effect := EXPLOSION_SCENE.instantiate() as Node3D
	get_parent().add_child(effect)
	effect.global_position = global_position
	queue_free()

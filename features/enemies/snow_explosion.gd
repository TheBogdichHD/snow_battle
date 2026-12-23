extends Node3D

## One-shot snow burst played when a snowman dies. Damages the player if
## they are close enough to the blast.

@export var blast_radius := 3.8
@export var damage := 1

@onready var _puff: GPUParticles3D = $Puff
@onready var _cloud: GPUParticles3D = $Cloud
@onready var _chunks: GPUParticles3D = $Chunks
@onready var _flash: MeshInstance3D = $Flash
@onready var _shockwave: MeshInstance3D = $Shockwave
@onready var _flash_light: OmniLight3D = $FlashLight


func _ready() -> void:
	_puff.emitting = true
	_cloud.emitting = true
	_chunks.emitting = true
	# Spawned from explosive body_entered callbacks; defer damage so game flow
	# can safely disable the player body/collision shape outside query flushing.
	call_deferred("_damage_player")
	_animate_flash()
	_animate_shockwave()
	_animate_light()
	await get_tree().create_timer(1.8).timeout
	if is_inside_tree():
		queue_free()


func _damage_player() -> void:
	var player := get_tree().get_first_node_in_group("player_body") as Node3D
	var health := get_tree().get_first_node_in_group("player_health") as PlayerHealth
	if player == null or health == null:
		return
	var offset := player.global_position - global_position
	offset.y = 0.0
	if offset.length() <= blast_radius and health.has_method("take_damage"):
		health.take_damage(damage, self)


func _animate_flash() -> void:
	if _flash == null:
		return
	_flash.scale = Vector3.ONE * 0.35
	var material := _flash.get_active_material(0) as StandardMaterial3D
	var tween := create_tween().set_parallel(true)
	tween.tween_property(_flash, "scale", Vector3.ONE * 2.6, 0.32) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if material:
		tween.tween_property(material, "albedo_color", Color(0.88, 0.96, 1.0, 0.0), 0.4) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


func _animate_shockwave() -> void:
	if _shockwave == null:
		return
	_shockwave.scale = Vector3(0.3, 0.3, 0.3)
	var material := _shockwave.get_active_material(0) as StandardMaterial3D
	var tween := create_tween().set_parallel(true)
	tween.tween_property(_shockwave, "scale", Vector3(4.4, 1.0, 4.4), 0.45) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if material:
		tween.tween_property(material, "albedo_color", Color(0.8, 0.92, 1.0, 0.0), 0.5) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


func _animate_light() -> void:
	if _flash_light == null:
		return
	_flash_light.light_energy = 8.0
	var tween := create_tween()
	tween.tween_property(_flash_light, "light_energy", 0.0, 0.38) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

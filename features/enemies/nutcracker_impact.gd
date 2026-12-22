extends Node3D

## Small orange flash + spark burst used for Nutcracker muzzle flashes and
## projectile impacts.

@onready var _burst: GPUParticles3D = $Burst
@onready var _flash: MeshInstance3D = $Flash


func _ready() -> void:
	_burst.emitting = true
	_flash.scale = Vector3.ONE * 0.4
	var material := _flash.get_active_material(0) as StandardMaterial3D
	var tween := create_tween().set_parallel(true)
	tween.tween_property(_flash, "scale", Vector3.ONE * 1.9, 0.22) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if material:
		tween.tween_property(material, "albedo_color", Color(1.0, 0.45, 0.12, 0.0), 0.26) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await get_tree().create_timer(0.55).timeout
	if is_inside_tree():
		queue_free()

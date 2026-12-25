class_name PlayerHealth
extends Node

## Player damage receiver: edge vignette on damage, black fade + respawn on
## death, impact sound. Enemies call take_damage().

signal health_changed(health: int, max_health: int)
signal damaged(amount: int)
signal died

@export var max_health: int = 5
@export var invulnerability: float = 0.6
@export var flash_color: Color = Color(0.9, 0.05, 0.05, 1.0)
@export var hit_volume_db: float = -3.0
@export var respawn_on_death: bool = false
@export var respawn_delay: float = 2.0
@export var fall_death_height: float = -8.0

var health: int
var total_damage_taken := 0

var _invulnerable := 0.0
var _flash_tween: Tween
var _black_tween: Tween
var _dead := false
var _spawn_origin := Vector3.ZERO
var _spawn_body := Vector3.ZERO
var _xr_origin: Node3D
var _player_body: Node3D

var _vignette_material: ShaderMaterial

@onready var _hit_audio: AudioStreamPlayer = $HitAudio


func _ready() -> void:
	add_to_group("player_health")
	health = max_health
	total_damage_taken = 0
	_hit_audio.volume_db = hit_volume_db
	_xr_origin = get_parent() as Node3D
	_player_body = get_tree().get_first_node_in_group("player_body") as Node3D
	if _xr_origin:
		_spawn_origin = _xr_origin.global_position
	if _player_body:
		_spawn_body = _player_body.global_position
	var vignette := get_tree().get_first_node_in_group("damage_vignette") as MeshInstance3D
	if vignette:
		_vignette_material = vignette.material_override as ShaderMaterial
	if _vignette_material:
		_vignette_material.set_shader_parameter("tint", flash_color)
		_vignette_material.set_shader_parameter("intensity", 0.0)
		_vignette_material.set_shader_parameter("blackout", 0.0)


func _process(delta: float) -> void:
	_invulnerable = maxf(0.0, _invulnerable - delta)
	if not _dead and _xr_origin and _xr_origin.global_position.y < fall_death_height:
		health = 0
		health_changed.emit(health, max_health)
		_die()


func take_damage(amount: int = 1, _source: Node = null) -> void:
	if _dead or health <= 0 or _invulnerable > 0.0:
		return
	var previous_health := health
	health = maxi(health - amount, 0)
	total_damage_taken += previous_health - health
	_invulnerable = invulnerability
	health_changed.emit(health, max_health)
	damaged.emit(amount)
	_flash()
	_play_hit()
	if health == 0:
		_die()


func _die() -> void:
	if _dead:
		return
	_dead = true
	died.emit()
	if respawn_on_death:
		_death_and_respawn()


func heal(amount: int = 1) -> void:
	health = mini(health + amount, max_health)
	health_changed.emit(health, max_health)


func _flash() -> void:
	if _vignette_material == null:
		return
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	_vignette_material.set_shader_parameter("intensity", 0.85)
	_flash_tween = create_tween()
	_flash_tween.tween_property(_vignette_material, "shader_parameter/intensity", 0.0, 0.35)


func _death_and_respawn() -> void:
	_invulnerable = respawn_delay + 1.0
	_fade_black(0.92, 0.45)
	await get_tree().create_timer(respawn_delay).timeout
	if not is_inside_tree():
		return
	if _xr_origin:
		_xr_origin.global_position = _spawn_origin
	if _player_body:
		_player_body.global_position = _spawn_body
		var body := _player_body as CharacterBody3D
		if body:
			body.velocity = Vector3.ZERO
		_player_body.reset_physics_interpolation()
	if _xr_origin:
		_xr_origin.reset_physics_interpolation()
	health = max_health
	_dead = false
	_invulnerable = 1.0
	health_changed.emit(health, max_health)
	_fade_black(0.0, 0.5)


func _fade_black(alpha: float, time: float) -> void:
	if _vignette_material == null:
		return
	if _black_tween and _black_tween.is_valid():
		_black_tween.kill()
	_black_tween = create_tween()
	_black_tween.tween_property(_vignette_material, "shader_parameter/blackout", alpha, time)


func _play_hit() -> void:
	if _hit_audio == null:
		return
	_hit_audio.play()

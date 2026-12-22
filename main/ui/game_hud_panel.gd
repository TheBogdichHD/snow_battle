extends Control

## Wrist HUD panel: only real round metrics (health, wave, enemies left).

@onready var _health_label: Label = $Margin/Layout/HealthBox/ValueRow/HealthLabel
@onready var _wave_label: Label = $Margin/Layout/WaveBox/WaveLabel
@onready var _enemies_label: Label = $Margin/Layout/EnemiesBox/EnemiesLabel


func set_health(health: int, max_health: int) -> void:
	_health_label.text = "%d/%d" % [health, max_health]


func set_wave(wave: int, total_waves: int) -> void:
	_wave_label.text = "%d/%d" % [wave, total_waves]


func set_enemies_remaining(remaining: int, total_in_wave: int) -> void:
	_enemies_label.text = "%d/%d" % [remaining, total_in_wave]

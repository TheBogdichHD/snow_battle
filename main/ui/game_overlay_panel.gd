extends Control

## In-game overlay UI logic. All nodes and styles live in game_overlay_panel.tscn.

signal start_requested
signal resume_requested
signal restart_requested
signal menu_requested

const MODE_INTRO := &"intro"
const MODE_PAUSE := &"pause"
const MODE_DEFEAT := &"defeat"
const MODE_VICTORY := &"victory"

const COL_TITLE := Color(0.96, 0.985, 1.0, 1.0)
const COL_GOLD := Color(1.0, 0.84, 0.5, 1.0)
const COL_DANGER := Color(1.0, 0.62, 0.54, 1.0)

const INTRO_PANEL_BOTTOM := 951.0
const PAUSE_PANEL_BOTTOM := 690.0
const END_PANEL_BOTTOM := 630.0
const VICTORY_PANEL_BOTTOM := 720.0
# The overlay viewport is 975 tall for the intro cards; shift the shorter
# pause/end panels down so they stay centered at eye level.
const NON_INTRO_SHIFT_Y := 112.5

var _mode: StringName = MODE_INTRO
var _victory_time := 0.0
var _victory_health := 0
var _victory_max_health := 0
var _victory_damage_taken := -1

@onready var _background: Panel = $Background
@onready var _title: Label = $Title
@onready var _subtitle: Label = $Subtitle
@onready var _instructions: Label = $Instructions
@onready var _intro_controls: Control = $IntroControls
@onready var _buttons: VBoxContainer = $Buttons
@onready var _start_button: Button = $Buttons/StartButton
@onready var _resume_button: Button = $Buttons/ResumeButton
@onready var _restart_button: Button = $Buttons/RestartButton
@onready var _retry_button: Button = $Buttons/RetryButton
@onready var _menu_button: Button = $Buttons/MenuButton
@onready var _hint: Label = $Hint
@onready var _victory_stats: Control = $VictoryStats
@onready var _rank_caption: Label = $VictoryStats/RankCard/Layout/RankCaption
@onready var _rank_label: Label = $VictoryStats/RankCard/Layout/RankLabel
@onready var _time_label: Label = $VictoryStats/TimeCard/Layout/TimeLabel
@onready var _lives_label: Label = $VictoryStats/LivesCard/Layout/ValueRow/LivesLabel
@onready var _intro_dividers: Array[Control] = [$DividerLeft, $DividerRight, $DividerDot]


func _ready() -> void:
	_start_button.pressed.connect(
		func():
			start_requested.emit(),
	)
	_resume_button.pressed.connect(
		func():
			resume_requested.emit(),
	)
	_restart_button.pressed.connect(
		func():
			restart_requested.emit(),
	)
	_retry_button.pressed.connect(
		func():
			restart_requested.emit(),
	)
	_menu_button.pressed.connect(
		func():
			menu_requested.emit(),
	)
	_apply_mode()


func set_mode(
	mode: StringName,
	elapsed_time: float = -1.0,
	health_left: int = -1,
	max_health: int = -1,
	damage_taken: int = -1,
) -> void:
	_mode = mode
	if elapsed_time >= 0.0:
		_victory_time = elapsed_time
	if health_left >= 0:
		_victory_health = health_left
	if max_health > 0:
		_victory_max_health = max_health
	if damage_taken >= 0:
		_victory_damage_taken = damage_taken
	if is_node_ready():
		_apply_mode()


func _format_time(seconds: float) -> String:
	var total := maxi(0, int(floor(seconds)))
	return "%02d:%02d" % [int(total / 60.0), total % 60]


func _update_victory_stats() -> void:
	var max_health := maxi(_victory_max_health, 1)
	var health := clampi(_victory_health, 0, max_health)
	_time_label.text = _format_time(_victory_time)
	var damage_taken := (
		maxi(0, _victory_damage_taken)
		if _victory_damage_taken >= 0
		else maxi(0, max_health - health)
	)
	_lives_label.text = str(damage_taken)
	_lives_label.add_theme_color_override(
		"font_color",
		Color(0.72, 1.0, 0.84, 1.0) if damage_taken == 0 else Color(1.0, 0.62, 0.5, 1.0),
	)

	# Cuphead-style grade: time and total damage taken both contribute points.
	# Healing pickups restore health but do not erase damage from the grade.
	var health_points := clampi(
		5 - roundi(5.0 * float(damage_taken) / float(max_health)),
		0,
		5,
	)
	var time_points := 0
	if _victory_time <= 150.0:
		time_points = 5
	elif _victory_time <= 195.0:
		time_points = 4
	elif _victory_time <= 240.0:
		time_points = 3
	elif _victory_time <= 300.0:
		time_points = 2
	elif _victory_time <= 360.0:
		time_points = 1
	var total := health_points + time_points

	var rank := "D"
	var rank_color := Color(1.0, 0.48, 0.45, 1.0)
	match total:
		10:
			rank = "S"
			rank_color = COL_GOLD
		9:
			rank = "A+"
			rank_color = Color(0.56, 1.0, 0.76, 1.0)
		8:
			rank = "A"
			rank_color = Color(0.45, 0.96, 0.68, 1.0)
		7:
			rank = "A-"
			rank_color = Color(0.45, 0.9, 0.72, 1.0)
		6:
			rank = "B+"
			rank_color = Color(0.5, 0.86, 1.0, 1.0)
		5:
			rank = "B"
			rank_color = Color(0.5, 0.82, 1.0, 1.0)
		4:
			rank = "B-"
			rank_color = Color(0.56, 0.78, 1.0, 1.0)
		3:
			rank = "C+"
			rank_color = Color(1.0, 0.75, 0.42, 1.0)
		2:
			rank = "C"
			rank_color = Color(1.0, 0.68, 0.38, 1.0)
		1:
			rank = "D+"
			rank_color = Color(1.0, 0.58, 0.45, 1.0)
		_:
			rank = "D"
			rank_color = Color(1.0, 0.48, 0.45, 1.0)
	_rank_label.text = rank
	_rank_label.add_theme_color_override("font_color", rank_color)
	_rank_caption.text = "РАНГ"


func _apply_mode() -> void:
	var is_intro := _mode == MODE_INTRO
	var is_pause := _mode == MODE_PAUSE
	var is_victory := _mode == MODE_VICTORY
	_instructions.visible = is_intro
	_intro_controls.visible = is_intro
	_subtitle.visible = not is_intro
	_victory_stats.visible = is_victory
	for divider in _intro_dividers:
		divider.visible = is_intro
	_start_button.visible = is_intro
	_resume_button.visible = is_pause
	_restart_button.visible = is_pause
	_retry_button.visible = _mode == MODE_DEFEAT or is_victory
	_menu_button.visible = true
	#_hint.visible = not is_intro
	var title_color := COL_TITLE
	match _mode:
		MODE_INTRO:
			_title.text = "Snow Battle"
			_subtitle.text = "Уничтожьте все волны врагов"
		MODE_DEFEAT:
			_title.text = "Поражение"
			if _victory_damage_taken >= 0:
				_subtitle.text = "Получено урона: %d" % _victory_damage_taken
			else:
				_subtitle.text = "Не удалось пережить все волны"
			_retry_button.text = "Попробовать снова"
			title_color = COL_DANGER
		MODE_VICTORY:
			_title.text = "Победа!"
			_subtitle.text = ""
			_retry_button.text = "Сыграть ещё"
			title_color = COL_GOLD
		_:
			_title.text = "Пауза"
			_subtitle.text = "Игра приостановлена"

	position = Vector2.ZERO if is_intro else Vector2(0.0, NON_INTRO_SHIFT_Y)
	if is_intro:
		_background.offset_bottom = INTRO_PANEL_BOTTOM
	elif is_pause:
		_background.offset_bottom = PAUSE_PANEL_BOTTOM
	elif is_victory:
		_background.offset_bottom = VICTORY_PANEL_BOTTOM
	else:
		_background.offset_bottom = END_PANEL_BOTTOM
	if is_intro:
		_buttons.position.y = 665.0
	elif is_pause:
		_buttons.position.y = 256.0
	elif is_victory:
		_buttons.position.y = 410.0
	else:
		_buttons.position.y = 300.0
	if is_victory:
		_update_victory_stats()
	_title.add_theme_color_override("font_color", title_color)
	var panel_style := _background.get_theme_stylebox("panel") as StyleBoxFlat
	if panel_style:
		panel_style.border_color = Color(title_color.r, title_color.g, title_color.b, 0.45)

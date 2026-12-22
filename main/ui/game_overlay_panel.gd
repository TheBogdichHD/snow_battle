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

var _mode: StringName = MODE_INTRO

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


func _ready() -> void:
	_start_button.pressed.connect(func(): start_requested.emit())
	_resume_button.pressed.connect(func(): resume_requested.emit())
	_restart_button.pressed.connect(func(): restart_requested.emit())
	_retry_button.pressed.connect(func(): restart_requested.emit())
	_menu_button.pressed.connect(func(): menu_requested.emit())
	_apply_mode()


func set_mode(mode: StringName) -> void:
	_mode = mode
	if is_node_ready():
		_apply_mode()


func _apply_mode() -> void:
	var is_intro := _mode == MODE_INTRO
	var is_pause := _mode == MODE_PAUSE
	_instructions.visible = is_intro
	_intro_controls.visible = is_intro
	_start_button.visible = is_intro
	_resume_button.visible = is_pause
	_restart_button.visible = is_pause
	_retry_button.visible = _mode == MODE_DEFEAT or _mode == MODE_VICTORY
	_menu_button.visible = true
	_hint.visible = not is_intro

	var title_color := COL_TITLE
	match _mode:
		MODE_INTRO:
			_title.text = "Снежная арена"
			_subtitle.text = "Уничтожьте все волны врагов"
		MODE_DEFEAT:
			_title.text = "Поражение"
			_subtitle.text = "Не удалось пережить все волны"
			_retry_button.text = "Попробовать снова"
			title_color = COL_DANGER
		MODE_VICTORY:
			_title.text = "Победа!"
			_subtitle.text = "Все волны отбиты — отличная работа!"
			_retry_button.text = "Сыграть ещё"
			title_color = COL_GOLD
		_:
			_title.text = "Пауза"
			_subtitle.text = "Игра приостановлена"

	_buttons.position.y = 505.0 if is_intro else (256.0 if is_pause else 300.0)
	_title.add_theme_color_override("font_color", title_color)
	var panel_style := _background.get_theme_stylebox("panel") as StyleBoxFlat
	if panel_style:
		panel_style.border_color = Color(title_color.r, title_color.g, title_color.b, 0.45)

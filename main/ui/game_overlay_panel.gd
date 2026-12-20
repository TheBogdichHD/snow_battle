extends Control

## In-game overlay UI logic. All nodes and styles live in game_overlay_panel.tscn.

signal resume_requested
signal restart_requested
signal menu_requested

const MODE_PAUSE := &"pause"
const MODE_DEFEAT := &"defeat"
const MODE_VICTORY := &"victory"

const COL_TITLE := Color(0.96, 0.985, 1.0, 1.0)
const COL_GOLD := Color(1.0, 0.84, 0.5, 1.0)
const COL_DANGER := Color(1.0, 0.62, 0.54, 1.0)

var _mode: StringName = MODE_PAUSE

@onready var _background: Panel = $Background
@onready var _title: Label = $Title
@onready var _subtitle: Label = $Subtitle
@onready var _buttons: VBoxContainer = $Buttons
@onready var _resume_button: Button = $Buttons/ResumeButton
@onready var _restart_button: Button = $Buttons/RestartButton
@onready var _retry_button: Button = $Buttons/RetryButton
@onready var _menu_button: Button = $Buttons/MenuButton


func _ready() -> void:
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
	match _mode:
		MODE_DEFEAT:
			_title.text = "Поражение"
			_subtitle.text = "Снеговики оказались сильнее"
			_retry_button.text = "Попробовать снова"
			_set_button_layout(false, COL_DANGER)
		MODE_VICTORY:
			_title.text = "Победа!"
			_subtitle.text = "Все враги повержены — отличная работа!"
			_retry_button.text = "Сыграть ещё"
			_set_button_layout(false, COL_GOLD)
		_:
			_title.text = "Пауза"
			_subtitle.text = "Игра приостановлена"
			_set_button_layout(true, COL_TITLE)


func _set_button_layout(is_pause: bool, title_color: Color) -> void:
	_resume_button.visible = is_pause
	_restart_button.visible = is_pause
	_retry_button.visible = not is_pause
	_buttons.position.y = 256.0 if is_pause else 300.0
	_title.add_theme_color_override("font_color", title_color)
	var panel_style := _background.get_theme_stylebox("panel") as StyleBoxFlat
	if panel_style:
		panel_style.border_color = Color(title_color.r, title_color.g, title_color.b, 0.45)

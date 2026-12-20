extends Control

## World-space main menu UI. All nodes and styles live in menu_panel.tscn.

signal start_game_requested
signal quit_requested
signal controller_style_selected(style: StringName)

const SNAP_ANGLES: Array[float] = [15.0, 30.0, 45.0, 60.0]

@onready var _main_page: Control = $Margin/Layout/MainPage
@onready var _settings_page: Control = $Margin/Layout/SettingsPage
@onready var _direct_button: Button = $Margin/Layout/SettingsPage/DirectButton
@onready var _teleport_button: Button = $Margin/Layout/SettingsPage/TeleportButton
@onready var _snap_button: Button = $Margin/Layout/SettingsPage/TurnRow/SnapButton
@onready var _smooth_button: Button = $Margin/Layout/SettingsPage/TurnRow/SmoothButton
@onready var _snap_angle_row: Control = $Margin/Layout/SettingsPage/SnapAngleRow
@onready var _angle_buttons: Array[Button] = [
	$Margin/Layout/SettingsPage/SnapAngleRow/Angle15Button,
	$Margin/Layout/SettingsPage/SnapAngleRow/Angle30Button,
	$Margin/Layout/SettingsPage/SnapAngleRow/Angle45Button,
	$Margin/Layout/SettingsPage/SnapAngleRow/Angle60Button,
]


func _ready() -> void:
	$Margin/Layout/MainPage/Buttons/StartButton.pressed.connect(_on_start_pressed)
	$Margin/Layout/MainPage/Buttons/SettingsButton.pressed.connect(_on_settings_pressed)
	$Margin/Layout/MainPage/Buttons/QuitButton.pressed.connect(_on_quit_pressed)
	_direct_button.pressed.connect(_on_direct_pressed)
	_teleport_button.pressed.connect(_on_teleport_pressed)
	_snap_button.pressed.connect(_on_snap_pressed)
	_smooth_button.pressed.connect(_on_smooth_pressed)
	for i in _angle_buttons.size():
		_angle_buttons[i].pressed.connect(_on_angle_pressed.bind(SNAP_ANGLES[i]))
	$Margin/Layout/SettingsPage/BackButton.pressed.connect(_on_back_pressed)
	GameSettings.controller_style_changed.connect(_on_controller_style_changed)
	GameSettings.turn_mode_changed.connect(_on_turn_mode_changed)
	GameSettings.snap_turn_angle_changed.connect(_on_snap_angle_changed)
	_refresh_style_buttons()
	_refresh_turn_buttons()
	_show_page(_main_page)


func _refresh_style_buttons() -> void:
	_direct_button.set_pressed_no_signal(
		GameSettings.controller_style == GameSettings.STYLE_DIRECT
	)
	_teleport_button.set_pressed_no_signal(
		GameSettings.controller_style == GameSettings.STYLE_TELEPORT
	)


func _refresh_turn_buttons() -> void:
	var is_snap := GameSettings.turn_mode == GameSettings.TURN_SNAP
	_snap_button.set_pressed_no_signal(is_snap)
	_smooth_button.set_pressed_no_signal(not is_snap)
	_snap_angle_row.visible = is_snap
	for i in _angle_buttons.size():
		_angle_buttons[i].set_pressed_no_signal(
			is_equal_approx(GameSettings.snap_turn_angle, SNAP_ANGLES[i])
		)


func _show_page(page: Control) -> void:
	_main_page.visible = page == _main_page
	_settings_page.visible = page == _settings_page
	if page == _settings_page:
		_refresh_style_buttons()
		_refresh_turn_buttons()


func _on_start_pressed() -> void:
	start_game_requested.emit()


func _on_settings_pressed() -> void:
	_show_page(_settings_page)


func _on_back_pressed() -> void:
	_show_page(_main_page)


func _on_quit_pressed() -> void:
	quit_requested.emit()


func _on_direct_pressed() -> void:
	_apply_style(GameSettings.STYLE_DIRECT)


func _on_teleport_pressed() -> void:
	_apply_style(GameSettings.STYLE_TELEPORT)


func _on_snap_pressed() -> void:
	GameSettings.turn_mode = GameSettings.TURN_SNAP


func _on_smooth_pressed() -> void:
	GameSettings.turn_mode = GameSettings.TURN_SMOOTH


func _on_angle_pressed(angle: float) -> void:
	GameSettings.snap_turn_angle = angle


func _apply_style(style: StringName) -> void:
	GameSettings.controller_style = style
	_refresh_style_buttons()
	controller_style_selected.emit(style)


func _on_controller_style_changed(_style: StringName) -> void:
	_refresh_style_buttons()


func _on_turn_mode_changed(_mode: StringName) -> void:
	_refresh_turn_buttons()


func _on_snap_angle_changed(_angle: float) -> void:
	_refresh_turn_buttons()

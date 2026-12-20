extends Node

## Persistent player settings. Movement with hand tracking always uses the
## walking-stick mode; controller_style selects movement while controllers
## are active, and turn_mode / snap_turn_angle configure right-stick turning.

signal controller_style_changed(style: StringName)
signal turn_mode_changed(mode: StringName)
signal snap_turn_angle_changed(angle: float)

const SETTINGS_PATH := "user://settings.cfg"
const LOCOMOTION_SECTION := "locomotion"
const CONTROLLER_STYLE_KEY := "controller_style"
const TURN_MODE_KEY := "turn_mode"
const SNAP_ANGLE_KEY := "snap_angle"

const STYLE_DIRECT := &"direct"
const STYLE_TELEPORT := &"teleport"
const VALID_CONTROLLER_STYLES: Array[StringName] = [STYLE_DIRECT, STYLE_TELEPORT]

const TURN_SNAP := &"snap"
const TURN_SMOOTH := &"smooth"
const VALID_TURN_MODES: Array[StringName] = [TURN_SNAP, TURN_SMOOTH]

const DEFAULT_SNAP_TURN_ANGLE := 30.0
const MIN_SNAP_TURN_ANGLE := 15.0
const MAX_SNAP_TURN_ANGLE := 90.0

var controller_style: StringName:
	get:
		return _controller_style
	set(value):
		set_controller_style(value)

var turn_mode: StringName:
	get:
		return _turn_mode
	set(value):
		set_turn_mode(value)

var snap_turn_angle: float:
	get:
		return _snap_turn_angle
	set(value):
		set_snap_turn_angle(value)

var _controller_style: StringName = STYLE_DIRECT
var _turn_mode: StringName = TURN_SNAP
var _snap_turn_angle: float = DEFAULT_SNAP_TURN_ANGLE


func _ready() -> void:
	_load_settings()


func set_controller_style(style: StringName) -> void:
	var validated := _validate_controller_style(style)
	if validated == _controller_style:
		return
	_controller_style = validated
	_save_settings()
	controller_style_changed.emit(validated)


func set_turn_mode(mode: StringName) -> void:
	var validated := _validate_turn_mode(mode)
	if validated == _turn_mode:
		return
	_turn_mode = validated
	_save_settings()
	turn_mode_changed.emit(validated)


func set_snap_turn_angle(angle: float) -> void:
	var validated := clampf(
		roundf(angle),
		MIN_SNAP_TURN_ANGLE,
		MAX_SNAP_TURN_ANGLE,
	)
	if is_equal_approx(validated, _snap_turn_angle):
		return
	_snap_turn_angle = validated
	_save_settings()
	snap_turn_angle_changed.emit(validated)


func _validate_controller_style(style: StringName) -> StringName:
	if style in VALID_CONTROLLER_STYLES:
		return style
	return STYLE_DIRECT


func _validate_turn_mode(mode: StringName) -> StringName:
	if mode in VALID_TURN_MODES:
		return mode
	return TURN_SNAP


func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	var stored_style: Variant = config.get_value(
		LOCOMOTION_SECTION,
		CONTROLLER_STYLE_KEY,
		STYLE_DIRECT,
	)
	_controller_style = _validate_controller_style(StringName(str(stored_style)))
	var stored_turn: Variant = config.get_value(
		LOCOMOTION_SECTION,
		TURN_MODE_KEY,
		TURN_SNAP,
	)
	_turn_mode = _validate_turn_mode(StringName(str(stored_turn)))
	var stored_angle: Variant = config.get_value(
		LOCOMOTION_SECTION,
		SNAP_ANGLE_KEY,
		DEFAULT_SNAP_TURN_ANGLE,
	)
	_snap_turn_angle = clampf(
		roundf(float(stored_angle)),
		MIN_SNAP_TURN_ANGLE,
		MAX_SNAP_TURN_ANGLE,
	)


func _save_settings() -> void:
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value(LOCOMOTION_SECTION, CONTROLLER_STYLE_KEY, String(_controller_style))
	config.set_value(LOCOMOTION_SECTION, TURN_MODE_KEY, String(_turn_mode))
	config.set_value(LOCOMOTION_SECTION, SNAP_ANGLE_KEY, _snap_turn_angle)
	var error := config.save(SETTINGS_PATH)
	if error != OK:
		push_warning("GameSettings: failed to save settings (%s)" % error_string(error))

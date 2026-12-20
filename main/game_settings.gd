extends Node

## Persistent player settings. Movement with hand tracking always uses the
## walking-stick mode; controller_style selects movement while controllers
## are active.

signal controller_style_changed(style: StringName)

const SETTINGS_PATH := "user://settings.cfg"
const LOCOMOTION_SECTION := "locomotion"
const CONTROLLER_STYLE_KEY := "controller_style"

const STYLE_DIRECT := &"direct"
const STYLE_TELEPORT := &"teleport"
const VALID_CONTROLLER_STYLES: Array[StringName] = [STYLE_DIRECT, STYLE_TELEPORT]

var controller_style: StringName:
	get:
		return _controller_style
	set(value):
		set_controller_style(value)

var _controller_style: StringName = STYLE_DIRECT


func _ready() -> void:
	_load_settings()


func set_controller_style(style: StringName) -> void:
	var validated := _validate_controller_style(style)
	if validated == _controller_style:
		return
	_controller_style = validated
	_save_settings()
	controller_style_changed.emit(validated)


func _validate_controller_style(style: StringName) -> StringName:
	if style in VALID_CONTROLLER_STYLES:
		return style
	return STYLE_DIRECT


func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	var stored: Variant = config.get_value(
		LOCOMOTION_SECTION,
		CONTROLLER_STYLE_KEY,
		STYLE_DIRECT,
	)
	_controller_style = _validate_controller_style(StringName(str(stored)))


func _save_settings() -> void:
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value(LOCOMOTION_SECTION, CONTROLLER_STYLE_KEY, String(_controller_style))
	var error := config.save(SETTINGS_PATH)
	if error != OK:
		push_warning("GameSettings: failed to save settings (%s)" % error_string(error))

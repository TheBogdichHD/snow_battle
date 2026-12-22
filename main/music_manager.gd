extends Node

## Persistent background music with crossfades:
## main menu plays Snow, battle plays Frost Moon.

const MENU_TRACK := preload("res://features/music/Snow.mp3")
const GAME_TRACK := preload("res://features/music/Frost_Moon.mp3")

const CROSSFADE_TIME := 0.8
const TARGET_VOLUME_DB := -8.0
const SILENT_VOLUME_DB := -40.0

var _menu_player: AudioStreamPlayer
var _game_player: AudioStreamPlayer
var _active_player: AudioStreamPlayer
var _current_track := &""
var _fade_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_menu_player = _create_player(_looped(MENU_TRACK))
	_game_player = _create_player(_looped(GAME_TRACK))


func play_menu() -> void:
	_play_track(&"menu", _menu_player)


func play_game() -> void:
	_play_track(&"game", _game_player)


func _create_player(stream: AudioStream) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = SILENT_VOLUME_DB
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(player)
	return player


func _looped(source: AudioStream) -> AudioStream:
	var stream := source.duplicate() as AudioStreamMP3
	if stream != null:
		stream.loop = true
		return stream
	return source


func _play_track(track: StringName, player: AudioStreamPlayer) -> void:
	if _current_track == track and _active_player == player and player.playing:
		return
	var previous := _active_player
	_current_track = track
	_active_player = player
	if not player.playing:
		player.volume_db = SILENT_VOLUME_DB
		player.play()
	if _fade_tween and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween().set_parallel(true)
	_fade_tween.set_trans(Tween.TRANS_SINE)
	_fade_tween.set_ease(Tween.EASE_IN_OUT)
	_fade_tween.tween_property(player, "volume_db", TARGET_VOLUME_DB, CROSSFADE_TIME)
	if previous and previous != player and previous.playing:
		_fade_tween.tween_property(previous, "volume_db", SILENT_VOLUME_DB, CROSSFADE_TIME)
		_fade_tween.chain().tween_callback(_stop_if_inactive.bind(previous))


func _stop_if_inactive(player: AudioStreamPlayer) -> void:
	if player != _active_player and player.playing:
		player.stop()

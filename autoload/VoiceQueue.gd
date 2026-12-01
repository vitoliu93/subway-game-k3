extends Node

const ASSET_ROOT := "res://assets"

var _player: AudioStreamPlayer
var _cache: Dictionary[String, AudioStream] = {}


func _ready() -> void:
	Volume.ensure_buses()
	_player = AudioStreamPlayer.new()
	_player.bus = Volume.VOICE_BUS
	add_child(_player)


func preload_paths(paths: PackedStringArray) -> void:
	for path: String in paths:
		_stream_for(path)


func play(path: String) -> void:
	var stream := _stream_for(path)
	if stream != null:
		play_stream(stream)


func play_stream(stream: AudioStream) -> void:
	_player.stop()
	_player.stream = stream
	_player.play()


func stop() -> void:
	_player.stop()


func is_playing() -> bool:
	return _player.playing


func current_stream() -> AudioStream:
	return _player.stream


func _stream_for(path: String) -> AudioStream:
	if _cache.has(path):
		return _cache[path]
	var full_path := ASSET_ROOT.path_join(path)
	if not ResourceLoader.exists(full_path):
		push_warning("VoiceQueue: missing %s" % full_path)
		return null
	var stream := load(full_path) as AudioStream
	if stream != null:
		_cache[path] = stream
	return stream

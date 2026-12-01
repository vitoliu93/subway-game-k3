extends Node

const ASSET_ROOT := "res://assets"
const MAX_OVERLAP := 3

var _players: Dictionary[String, AudioStreamPlayer] = {}


func _ready() -> void:
	Volume.ensure_buses()


func preload_paths(paths: PackedStringArray) -> void:
	for path: String in paths:
		_player_for(path)


func play(path: String) -> void:
	var player := _player_for(path)
	if player != null:
		player.play()


func _player_for(path: String) -> AudioStreamPlayer:
	if _players.has(path):
		return _players[path]
	var full_path := ASSET_ROOT.path_join(path)
	var stream := load(full_path) as AudioStream if ResourceLoader.exists(full_path) else null
	if stream == null:
		push_warning("SfxPool: cannot load %s" % path)
		return null
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.max_polyphony = MAX_OVERLAP
	player.bus = Volume.SFX_BUS
	add_child(player)
	_players[path] = player
	return player

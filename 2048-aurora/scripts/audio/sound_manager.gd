extends Node

const INIT_POOL_SIZE = 12

var available_players: Array[AudioStreamPlayer] = []
var pool_size: int = 0
var playing_count: int = 0

var sound_enabled: bool = true

func _ready() -> void:
	for _i in INIT_POOL_SIZE:
		available_players.push_back(_create_new_player())
	#toggle_sound()

func play(stream: AudioStream, pitch: float = 1) -> void:
	#if not sound_enabled:
		#return

	var player: AudioStreamPlayer
	if not available_players.is_empty():
		player = available_players.pop_back()
	else:
		player = _create_new_player()

	playing_count += 1
	player.stream = stream
	player.pitch_scale = pitch
	player.play()

func _create_new_player() -> AudioStreamPlayer:
	pool_size += 1
	var p: AudioStreamPlayer = AudioStreamPlayer.new()
	p.finished.connect(func(): _on_player_finished(p))
	add_child(p)
	return p

func _on_player_finished(player: AudioStreamPlayer) -> void:
	playing_count -= 1
	available_players.push_back(player)

func toggle_sound() -> bool:
	sound_enabled = not sound_enabled
	var bus_index = AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(bus_index, not sound_enabled)

	if not sound_enabled:
		for child in get_children():
			if child is AudioStreamPlayer:
				child.stop()
	
	return sound_enabled

func play_spawn_sound() -> void:
	play(SoundLibrary.SPAWN_SOUNDS.pick_random(), randf_range(0.7, 1.3))

func play_merge_sound() -> void:
	play(SoundLibrary.MERGE_SOUND, randf_range(0.5, 1.5))

func play_game_over() -> void:
	play(SoundLibrary.GAME_OVER_SOUND)

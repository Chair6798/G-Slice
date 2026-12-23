extends Node
## Menu music + one-shot sounds (like FlxG.sound) + shared AudioEffectSpectrumAnalyzer bus setup.

const MUSIC_BUS := "Music"

var music_player: AudioStreamPlayer
var music_id := ""
var music_bpm := 102.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ensure_music_bus()
	music_player = AudioStreamPlayer.new()
	music_player.bus = MUSIC_BUS
	add_child(music_player)

## Ensures the dedicated Music bus exists (routed to Master) with an AudioEffectSpectrumAnalyzer attached.
func ensure_music_bus() -> String:
	var idx := AudioServer.get_bus_index(MUSIC_BUS)
	if idx < 0:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, MUSIC_BUS)
		AudioServer.set_bus_send(idx, "Master")
	_ensure_spectrum_effect(idx)
	return MUSIC_BUS

## Returns a live AudioEffectSpectrumAnalyzerInstance on bus_name (attaching the effect once if needed).
func get_spectrum_analyzer(bus_name: String = MUSIC_BUS) -> AudioEffectSpectrumAnalyzerInstance:
	if bus_name == MUSIC_BUS:
		ensure_music_bus()
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		idx = AudioServer.get_bus_index("Master")
	if idx < 0:
		return null
	var eff_idx := _ensure_spectrum_effect(idx)
	if eff_idx < 0:
		return null
	return AudioServer.get_bus_effect_instance(idx, eff_idx) as AudioEffectSpectrumAnalyzerInstance

func _ensure_spectrum_effect(bus_idx: int) -> int:
	for i in AudioServer.get_bus_effect_count(bus_idx):
		if AudioServer.get_bus_effect(bus_idx, i) is AudioEffectSpectrumAnalyzer:
			return i
	var eff := AudioEffectSpectrumAnalyzer.new()
	eff.fft_size = AudioEffectSpectrumAnalyzer.FFT_SIZE_2048
	eff.buffer_length = 0.15
	var eff_idx := AudioServer.get_bus_effect_count(bus_idx)
	AudioServer.add_bus_effect(bus_idx, eff, eff_idx)
	return eff_idx

func play_music(res_path: String, volume := 1.0, loop := true, bpm := 102.0) -> void:
	if music_id == res_path and music_player.playing:
		return
	var s := Paths.audio(res_path)
	if s == null:
		return
	if s is AudioStreamOggVorbis:
		s = s.duplicate()
		s.loop = loop
	music_player.stream = s
	music_player.volume_db = linear_to_db(maxf(volume, 0.0001))
	music_player.play()
	music_id = res_path
	music_bpm = bpm

func play_menu_music(force := false) -> void:
	var info := Paths.load_menu_music_stream(Save.menu_music)
	var s: AudioStream = info.get("stream", null)
	var track_id: String = str(info.get("id", ""))
	if s == null:
		return
	if not force and music_id == track_id and music_player.playing:
		return
	var loop: bool = bool(info.get("loop", true))
	var bpm: float = float(info.get("bpm", 102.0))
	var loop_start: float = float(info.get("loop_start", 0.0))
	if s is AudioStreamOggVorbis:
		s = s.duplicate()
		s.loop = loop
		if loop_start > 0.0:
			s.loop_offset = loop_start
	elif s is AudioStreamMP3:
		s = s.duplicate()
		s.loop = loop
		if loop_start > 0.0:
			s.loop_offset = loop_start
	music_player.stream = s
	music_player.volume_db = linear_to_db(maxf(0.8, 0.0001))
	music_player.play()
	music_id = track_id
	music_bpm = bpm

func stop_music() -> void:
	music_player.stop()
	music_id = ""

## Position the player is *hearing* now (ms): mixed position minus output latency / user audio offset.
func music_time_ms() -> float:
	if not music_player.playing:
		return 0.0
	return raw_position_ms(music_player) - latency_ms()

## Mixed position of a player, interpolated between mix chunks (1024 frames = 23 ms on Android).
static func raw_position_ms(p: AudioStreamPlayer) -> float:
	return (p.get_playback_position() + AudioServer.get_time_since_last_mix()) * 1000.0

## Total compensation: what the driver reports (0 on Android OpenSL) + the user's audio offset.
static func latency_ms() -> float:
	return AudioServer.get_output_latency() * 1000.0 + Save.audio_offset_ms

func play_sound(res_path: String, volume := 1.0) -> AudioStreamPlayer:
	var s := Paths.audio(res_path)
	if s == null:
		return null
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = linear_to_db(maxf(volume, 0.0001))
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
	return p

func sfx(name: String, volume := 1.0) -> void:
	play_sound(Paths.sound(name), volume)

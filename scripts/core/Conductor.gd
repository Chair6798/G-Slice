class_name Conductor
extends RefCounted
## GDScript port of funkin.Conductor (V-Slice): converts song position (ms) into steps/beats/measures,
## honouring a list of time changes (BPM changes).

var time_changes: Array = []  # Array[SongTimeChange]
var song_position := 0.0      # ms
var instrumental_offset := 0.0
var current_time_change: SongTimeChange = null

var current_step := 0
var current_beat := 0
var current_measure := 0
var current_step_time := 0.0
var current_beat_time := 0.0

func _init() -> void:
	var tc := SongTimeChange.new()
	tc.bpm = 100.0
	time_changes = [tc]
	current_time_change = tc

var bpm: float:
	get: return current_time_change.bpm if current_time_change else 100.0

var time_sig_num: int:
	get: return current_time_change.time_signature_num if current_time_change else 4

var time_sig_den: int:
	get: return current_time_change.time_signature_den if current_time_change else 4

## ms per beat
var beat_length_ms: float:
	get: return 60000.0 / bpm * (4.0 / time_sig_den)

## ms per step (1/4 of a beat)
var step_length_ms: float:
	get: return beat_length_ms / 4.0

var measure_length_ms: float:
	get: return beat_length_ms * time_sig_num

var steps_per_measure: int:
	get: return time_sig_num * 4

func map_time_changes(changes: Array) -> void:
	time_changes = []
	for tc in changes:
		time_changes.append(tc)
	if time_changes.is_empty():
		var t := SongTimeChange.new()
		time_changes.append(t)
	time_changes.sort_custom(func(a, b): return a.time_stamp < b.time_stamp)
	# Compute beat times like V-Slice: if beatTime isn't given, derive it.
	var prev: SongTimeChange = null
	for tc in time_changes:
		if tc.time_stamp <= 0.0:
			tc.beat_time = 0.0
		elif prev != null and not tc.has_beat_time:
			tc.beat_time = prev.beat_time + (tc.time_stamp - prev.time_stamp) * prev.bpm / 60000.0
		prev = tc
	current_time_change = time_changes[0]
	update(song_position)

func set_bpm_single(new_bpm: float) -> void:
	var tc := SongTimeChange.new()
	tc.bpm = new_bpm
	map_time_changes([tc])

## Port of Conductor.update(): call every frame with the current song time in ms.
func update(song_pos: float) -> void:
	song_position = song_pos
	current_time_change = time_changes[0]
	for tc in time_changes:
		if song_position >= tc.time_stamp:
			current_time_change = tc
		else:
			break
	if current_time_change == null:
		current_step_time = song_position / step_length_ms
	else:
		current_step_time = current_time_change.beat_time * 4.0 + (song_position - current_time_change.time_stamp) / step_length_ms
	current_beat_time = current_step_time / 4.0
	current_step = int(floor(current_step_time))
	current_beat = int(floor(current_beat_time))
	current_measure = int(floor(current_step_time / steps_per_measure))

func get_beat_time_in_ms(beat_time: float) -> float:
	return get_time_in_ms(beat_time * 4.0)

func get_time_in_ms(step_time: float) -> float:
	# Inverse mapping (steps -> ms)
	var result_tc: SongTimeChange = time_changes[0]
	for tc in time_changes:
		if step_time >= tc.beat_time * 4.0:
			result_tc = tc
	var step_ms := 60000.0 / result_tc.bpm / 4.0 * (4.0 / result_tc.time_signature_den)
	return result_tc.time_stamp + (step_time - result_tc.beat_time * 4.0) * step_ms

func get_step_time_in_ms(ms: float) -> float:
	var result_tc: SongTimeChange = time_changes[0]
	for tc in time_changes:
		if ms >= tc.time_stamp:
			result_tc = tc
	var step_ms := 60000.0 / result_tc.bpm / 4.0 * (4.0 / result_tc.time_signature_den)
	return result_tc.beat_time * 4.0 + (ms - result_tc.time_stamp) / step_ms

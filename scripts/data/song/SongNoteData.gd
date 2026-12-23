class_name SongNoteData
extends RefCounted
## Port of SongNoteData: {"t": time ms, "d": data (0-3 player, 4-7 opponent), "l": sustain length ms, "k": kind, "p": params}

var time := 0.0
var data := 0
var length := 0.0
var kind := ""
var params: Array = []

# --- runtime state (NoteSprite / Strumline in V-Slice) ---
var has_been_hit := false
var has_missed := false
var tooEarly := false
var hold_active := false      # sustain currently being held
var hold_dropped := false
var hold_done := false
var hold_remaining := 0.0     # ms of sustain left
var judgement := ""

static func from_dict(d: Dictionary) -> SongNoteData:
	var n := SongNoteData.new()
	n.time = float(d.get("t", 0.0))
	n.data = int(d.get("d", 0))
	n.length = maxf(float(d.get("l", 0.0)), 0.0)
	var k = d.get("k", "")
	n.kind = "" if k == null else str(k)
	var p = d.get("p", [])
	n.params = p if p is Array else []
	return n

## NoteDirection (0=left,1=down,2=up,3=right)
func get_direction() -> int:
	return data % 4

## Strumline index: 0 = player, 1 = opponent (V-Slice: getStrumlineIndex)
func get_strumline_index() -> int:
	return int(floor(data / 4.0))

func get_must_hit_note() -> bool:
	return get_strumline_index() == 0

func is_hold_note() -> bool:
	return length > 0.0

func get_param(param_name: String):
	for p in params:
		if p is Dictionary:
			if str(p.get("n", p.get("name", ""))) == param_name:
				return p.get("v", p.get("value", null))
	return null

func get_end_time() -> float:
	return time + length

func reset_state() -> void:
	has_been_hit = false
	has_missed = false
	hold_active = false
	hold_dropped = false
	hold_done = false
	hold_remaining = length
	judgement = ""

func clone() -> SongNoteData:
	var n := SongNoteData.new()
	n.time = time; n.data = data; n.length = length; n.kind = kind; n.params = params.duplicate()
	n.hold_remaining = length
	return n

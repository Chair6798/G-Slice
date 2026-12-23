class_name SongTimeChange
extends RefCounted
## Port of SongTimeChange: {"t": ms, "b": beatTime, "bpm": float, "n": num, "d": den, "bt": beatTuplets}

var time_stamp := 0.0
var beat_time := 0.0
var has_beat_time := false
var bpm := 100.0
var time_signature_num := 4
var time_signature_den := 4
var beat_tuplets: Array = [4, 4, 4, 4]

static func from_dict(d: Dictionary) -> SongTimeChange:
	var tc := SongTimeChange.new()
	tc.time_stamp = float(d.get("t", 0.0))
	if d.has("b"):
		tc.beat_time = float(d["b"])
		tc.has_beat_time = true
	tc.bpm = float(d.get("bpm", 100.0))
	tc.time_signature_num = int(d.get("n", 4))
	tc.time_signature_den = int(d.get("d", 4))
	tc.beat_tuplets = d.get("bt", [4, 4, 4, 4])
	return tc

func to_dict() -> Dictionary:
	return {"t": time_stamp, "b": beat_time, "bpm": bpm, "n": time_signature_num, "d": time_signature_den, "bt": beat_tuplets}

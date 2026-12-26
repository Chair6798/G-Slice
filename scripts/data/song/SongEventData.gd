class_name SongEventData
extends RefCounted
## Port of SongEventData: {"t": ms, "e": eventKind, "v": value (Dynamic)}

var time := 0.0
var event_kind := ""
var value = null
var activated := false

static func from_dict(d: Dictionary) -> SongEventData:
	var e := SongEventData.new()
	e.time = float(d.get("t", 0.0))
	e.event_kind = str(d.get("e", ""))
	e.value = d.get("v", null)
	return e

## Fresh copy with runtime state reset. Charts are cached in SongRegistry, so every PlayState
## must work on its own copies (otherwise `activated` leaks into the next play of the song).
func clone() -> SongEventData:
	var e := SongEventData.new()
	e.time = time
	e.event_kind = event_kind
	e.value = value.duplicate(true) if (value is Dictionary or value is Array) else value
	return e

func _get_field(key: String):
	if value is Dictionary:
		return value.get(key, null)
	return null

func get_float(key: String, default_value = null):
	var v = _get_field(key)
	if v == null:
		return default_value
	return float(v)

func get_int(key: String, default_value = null):
	var v = _get_field(key)
	if v == null:
		return default_value
	return int(v)

func get_string(key: String, default_value = null):
	var v = _get_field(key)
	if v == null:
		return default_value
	return str(v)

func get_bool(key: String, default_value = null):
	var v = _get_field(key)
	if v == null:
		return default_value
	return bool(v)

# --- HScript view (SongEventScriptEvent.eventData)
func hx_get_eventKind() -> String: return event_kind
func hx_get_name() -> String: return event_kind
func hx_get_time() -> float: return time
func hx_get_value(): return value
func hx_type_name() -> String: return "SongEventData"
func getFloat(key = "", d = null): return get_float(str(key), d)
func getInt(key = "", d = null): return get_int(str(key), d)
func getString(key = "", d = null): return get_string(str(key), d)
func getBool(key = "", d = null): return get_bool(str(key), d)
func getDynamic(key = ""): return _get_field(str(key))

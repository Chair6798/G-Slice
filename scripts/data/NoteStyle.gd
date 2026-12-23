class_name NoteStyle
extends RefCounted
## Port of the parts of funkin.play.notes.notestyle.NoteStyle used here (data/notestyles/<id>.json, v1.1.x).

static var _cache := {}
var id := "funkin"
var data := {}

static func fetch(style_id: String) -> NoteStyle:
	var res_path := Paths.data("notestyles/" + style_id + ".json")
	var cache_key := Paths.real_path(res_path)
	if _cache.has(cache_key):
		return _cache[cache_key]
	var j = Paths.json(res_path)
	if not (j is Dictionary):
		if style_id != "funkin":
			return fetch("funkin")
		return null
	var ns := NoteStyle.new()
	ns.id = style_id
	ns.data = j
	_cache[cache_key] = ns
	return ns

## Asset entry; missing keys come from the style's "fallback" (pixel -> funkin), like NoteStyle.getFallback.
func asset(key: String) -> Dictionary:
	var a = data.get("assets", {}).get(key, null)
	if a is Dictionary:
		return a
	var fbv = data.get("fallback", null)
	var fb := "" if fbv == null else str(fbv)
	if fb != "" and fb != id:
		var f := NoteStyle.fetch(fb)
		if f and f != self:
			return f.asset(key)
	return {}

func is_pixel(key: String) -> bool:
	return bool(asset(key).get("isPixel", false))

func asset_path(key: String) -> String:
	var a := asset(key)
	var p = a.get("assetPath", null)
	return "" if p == null else str(p)

func asset_scale(key: String, def := 1.0) -> float:
	return float(asset(key).get("scale", def))

func asset_offsets(key: String) -> Vector2:
	var o = asset(key).get("offsets", null)
	if o is Array and o.size() >= 2:
		return Vector2(float(o[0]), float(o[1]))
	return Vector2.ZERO

func prefix(key: String, sub: String) -> String:
	return str(asset(key).get("data", {}).get(sub, {}).get("prefix", ""))

func audio_path(key: String) -> String:
	var p = asset(key).get("data", {}).get("audioPath", null)
	return "" if p == null else str(p)

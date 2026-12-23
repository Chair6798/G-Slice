class_name CharacterData
extends RefCounted
## Port of funkin.data.character.CharacterData + CharacterDataParser defaults (data/characters/<id>.json).

const DEFAULT_SINGTIME := 8.0
const DEFAULT_DANCEEVERY := 1.0
const DEFAULT_FRAMERATE := 24.0

static var _cache := {}

static func fetch(char_id: String) -> Dictionary:
	var res_path := Paths.data("characters/" + char_id + ".json")
	var cache_key := Paths.real_path(res_path)
	if _cache.has(cache_key):
		return _cache[cache_key]
	var j = Paths.json(res_path)
	if not (j is Dictionary):
		push_error("CharacterData: could not load " + char_id)
		return {}
	var d: Dictionary = j.duplicate(true)
	d["id"] = char_id
	d["name"] = d.get("name", "Untitled Character")
	d["renderType"] = str(d.get("renderType", "sparrow"))
	d["assetPath"] = str(d.get("assetPath", ""))
	d["offsets"] = _vec(d.get("offsets", [0, 0]))
	d["cameraOffsets"] = _vec(d.get("cameraOffsets", [0, 0]))
	d["scale"] = float(d.get("scale", 1.0))
	d["isPixel"] = bool(d.get("isPixel", false))
	d["danceEvery"] = float(d.get("danceEvery", DEFAULT_DANCEEVERY))
	d["singTime"] = float(d.get("singTime", DEFAULT_SINGTIME))
	d["flipX"] = bool(d.get("flipX", false))
	d["startingAnimation"] = str(d.get("startingAnimation", "idle"))
	var hi: Dictionary = d.get("healthIcon", {}) if d.get("healthIcon") is Dictionary else {}
	d["healthIcon"] = {
		"id": str(hi.get("id", char_id)), "scale": float(hi.get("scale", 1.0)), "flipX": bool(hi.get("flipX", false)),
		"isPixel": bool(hi.get("isPixel", d["isPixel"])), "offsets": _vec(hi.get("offsets", [0, 25]))}
	var death: Dictionary = d.get("death", {}) if d.get("death") is Dictionary else {}
	d["death"] = {"cameraOffsets": _vec(death.get("cameraOffsets", [0, 0])), "cameraZoom": float(death.get("cameraZoom", 1.0)),
		"preTransitionDelay": float(death.get("preTransitionDelay", 0.0))}
	var anims: Array = []
	for a in d.get("animations", []):
		anims.append({
			"name": str(a.get("name", "")), "prefix": str(a.get("prefix", "")), "assetPath": str(a.get("assetPath", a.get("asset", ""))),
			"offsets": _vec(a.get("offsets", [0, 0])), "looped": bool(a.get("looped", false)),
			"frameRate": float(a.get("frameRate", DEFAULT_FRAMERATE)), "frameIndices": a.get("frameIndices", []),
			"flipX": bool(a.get("flipX", false)), "flipY": bool(a.get("flipY", false)),
			"animType": str(a.get("animType", "framelabel"))})
	d["animations"] = anims
	_cache[cache_key] = d
	return d

static func _vec(a) -> Vector2:
	if a is Array and a.size() >= 2:
		return Vector2(float(a[0]), float(a[1]))
	return Vector2.ZERO

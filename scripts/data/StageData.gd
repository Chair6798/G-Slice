class_name StageData
extends RefCounted
## Port of funkin.data.stage.StageData / StageRegistry parsing (data/stages/<id>.json, version 1.0.x).

const VERSION_RULE := ">=1.0.0 <2.0.0"
static var _cache := {}

static func fetch(stage_id: String) -> Dictionary:
	var res_path := Paths.data("stages/" + stage_id + ".json")
	var cache_key := Paths.real_path(res_path)
	if _cache.has(cache_key):
		return _cache[cache_key]
	var j = Paths.json(res_path)
	if not (j is Dictionary):
		push_error("StageData: could not load " + stage_id)
		return {}
	var d: Dictionary = j.duplicate(true)
	if not SemVer.satisfies(str(d.get("version", "1.0.0")), VERSION_RULE):
		push_warning("StageData: unsupported version for " + stage_id)
	d["id"] = stage_id
	d["name"] = str(d.get("name", "Unknown"))
	d["cameraZoom"] = float(d.get("cameraZoom", 1.0))
	d["directory"] = str(d.get("directory", "shared"))
	var props: Array = []
	for p in d.get("props", []):
		var sc = p.get("scale", 1.0)
		var scale := Vector2.ONE
		if sc is Array:
			scale = Vector2(float(sc[0]), float(sc[1]))
		else:
			scale = Vector2(float(sc), float(sc))
		var anims: Array = []
		for a in p.get("animations", []):
			anims.append({"name": str(a.get("name", "")), "prefix": str(a.get("prefix", "")),
				"offsets": CharacterData._vec(a.get("offsets", [0, 0])), "looped": bool(a.get("looped", false)),
				"frameRate": float(a.get("frameRate", 24.0)), "frameIndices": a.get("frameIndices", []),
				"flipX": bool(a.get("flipX", false)), "flipY": bool(a.get("flipY", false)), "animType": str(a.get("animType", "framelabel"))})
		props.append({
			"name": str(p.get("name", "")), "assetPath": str(p.get("assetPath", "")),
			"position": CharacterData._vec(p.get("position", [0, 0])), "zIndex": int(p.get("zIndex", 0)),
			"isPixel": bool(p.get("isPixel", false)), "flipX": bool(p.get("flipX", false)), "flipY": bool(p.get("flipY", false)),
			"scale": scale, "alpha": float(p.get("alpha", 1.0)), "danceEvery": float(p.get("danceEvery", 0.0)),
			"scroll": CharacterData._vec(p.get("scroll", [1, 1])), "animations": anims,
			"startingAnimation": p.get("startingAnimation", null), "animType": str(p.get("animType", "sparrow")),
			"atlasSettings": p.get("atlasSettings", {}),
			"angle": float(p.get("angle", 0.0)), "blend": str(p.get("blend", "")), "color": str(p.get("color", "#FFFFFF"))})
	props.sort_custom(func(a, b): return a["zIndex"] < b["zIndex"])
	d["props"] = props
	var chars: Dictionary = d.get("characters", {})
	var out_chars := {}
	for key in ["bf", "dad", "gf"]:
		var c: Dictionary = chars.get(key, {})
		out_chars[key] = {
			"zIndex": int(c.get("zIndex", 0)), "position": CharacterData._vec(c.get("position", [0, 0])),
			"scale": float(c.get("scale", 1.0)), "cameraOffsets": CharacterData._vec(c.get("cameraOffsets", [0, 0])),
			"scroll": CharacterData._vec(c.get("scroll", [1, 1])), "alpha": float(c.get("alpha", 1.0)), "angle": float(c.get("angle", 0.0))}
	d["characters"] = out_chars
	_cache[cache_key] = d
	return d

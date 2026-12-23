class_name LevelData
extends RefCounted
## Port of funkin.data.story.level.LevelData (data/levels/<id>.json) used by the Story Menu.

const LEVEL_ORDER := ["tutorial", "week1", "week2", "week3", "week4", "week5", "week6", "week7", "weekend1"]
static var _cache := {}

static func fetch(level_id: String) -> Dictionary:
	var res_path := Paths.data("levels/" + level_id + ".json")
	var cache_key := Paths.real_path(res_path)
	if _cache.has(cache_key):
		return _cache[cache_key]
	var j = Paths.json(res_path)
	if not (j is Dictionary):
		return {}
	var d: Dictionary = j.duplicate(true)
	d["id"] = level_id
	d["name"] = str(d.get("name", "Unknown"))
	d["titleAsset"] = str(d.get("titleAsset", ""))
	d["background"] = str(d.get("background", "#F9CF51"))
	d["songs"] = d.get("songs", [])
	d["difficulties"] = d.get("difficulties", ["easy", "normal", "hard"])
	_cache[cache_key] = d
	return d

## Base levels in story order, then levels added by mods (data/levels/*.json), alphabetically.
## story_only: skip levels with "visible": false (Level.isVisible, the Story Menu list).
static func list_levels(story_only := false) -> Array:
	var out: Array = []
	for l in LEVEL_ORDER:
		if not fetch(l).is_empty():
			out.append(l)
	var extra: Array = []
	for f in Paths.mod_files_under(Paths.data("levels")):
		var fs := f as String
		if fs.ends_with(".json") and fs.get_base_dir() == Paths.data("levels").trim_suffix("/"):
			var id := fs.get_file().get_basename()
			if not out.has(id) and not extra.has(id):
				extra.append(id)
	extra.sort()
	for id in extra:
		var lv := fetch(id)
		if lv.is_empty():
			Paths.mod_warn("level %s: invalid JSON" % id)
			continue
		if story_only and not bool(lv.get("visible", true)):
			continue
		out.append(id)
	return out

class_name SongRegistry
extends RefCounted
## Port of funkin.data.song.SongRegistry: loads data/songs/<id>/<id>-metadata.json, its
## variations (playData.songVariations -> <id>-metadata-<var>.json) and the matching charts.
## Also accepts legacy (pre-V-Slice) charts at data/songs/<id>/<id>.json via FNFLegacyImporter.

static var _cache := {}

static func song_dir(id: String) -> String:
	return Paths.data("songs/" + id + "/")

static func fetch(id: String) -> Song:
	if _cache.has(id):
		return _cache[id]
	var s := _load(id)
	if s != null:
		_cache[id] = s
	return s

static func _load(id: String) -> Song:
	var dir := song_dir(id)
	var song := Song.new()
	song.id = id
	var meta_json = Paths.json(dir + id + "-metadata.json", false)
	if meta_json == null:
		# Legacy fallback
		var legacy = Paths.json(dir + id + ".json", false)
		if FNFLegacyImporter.is_legacy(legacy):
			song.metadata["default"] = FNFLegacyImporter.migrate_metadata(legacy)
			song.charts["default"] = FNFLegacyImporter.migrate_chart_data(legacy)
			song.variations = ["default"]
			return song
		push_error("SongRegistry: no metadata for song " + id)
		return null
	var base := SongMetadata.parse(meta_json, "default")
	song.metadata["default"] = base
	if not _register_chart(song, "default", dir + id + "-chart.json"):
		push_error("SongRegistry: no chart for song " + id)
	song.variations = ["default"]
	var candidate_vars: Array = []
	for v in base.song_variations:
		var vs := str(v).strip_edges()
		if vs != "" and vs != "default" and not candidate_vars.has(vs):
			candidate_vars.append(vs)
	# Also discover mod-supplied variation files (<id>-metadata-<var>.json) in data/songs/<id>/
	# so mods that omit _merge (or whose _merge was overwritten in a modpack) still register their variations.
	var meta_prefix := (id + "-metadata-").to_lower()
	var mod_vars: Array = []
	for k in Paths.mod_files_under(dir):
		var fn := (k as String).get_file()
		var fl := fn.to_lower()
		if fl.begins_with(meta_prefix) and fl.ends_with(".json"):
			var vs := fn.substr(meta_prefix.length(), fn.length() - meta_prefix.length() - 5).strip_edges()
			if vs != "" and vs != "default" and not candidate_vars.has(vs) and not mod_vars.has(vs):
				mod_vars.append(vs)
	mod_vars.sort()
	candidate_vars.append_array(mod_vars)
	for v in candidate_vars:
		var mj = Paths.json(dir + id + "-metadata-" + v + ".json", false)
		if mj == null:
			continue
		if not _register_chart(song, v, dir + id + "-chart-" + v + ".json"):
			continue
		song.metadata[v] = SongMetadata.parse(mj, v)
		song.variations.append(v)
	return song

## Records the chart path and which difficulties it has; notes are parsed only by Song.get_chart().
static func _register_chart(song: Song, v: String, path: String) -> bool:
	var cj = Paths.json(path, false)
	if not (cj is Dictionary):
		return false
	var notes = cj.get("notes", {})
	song.chart_paths[v] = path
	song.chart_diffs[v] = (notes as Dictionary).keys() if notes is Dictionary else []
	return true

## Lists song folders available in data/songs
static func list_song_ids() -> Array:
	var out: Array = []
	var d := DirAccess.open(Paths.data("songs"))
	if d:
		for f in d.get_directories():
			out.append(f)
	for f in Paths.mod_dirs_under(Paths.data("songs")):
		if not out.has(f):
			out.append(f)
	return out

## Songs that enabled mods add (a <id>-metadata.json from a mod).
static func list_mod_song_ids() -> Array:
	var out: Array = []
	for f in Paths.mod_dirs_under(Paths.data("songs")):
		if Paths.is_mod_file(Paths.data("songs/%s/%s-metadata.json" % [f, f])):
			out.append(f)
	return out

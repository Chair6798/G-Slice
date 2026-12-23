class_name Song
extends RefCounted
## Port of funkin.play.song.Song: a song id with all its variations (metadata + chart per variation).

var id := ""
var metadata := {}    # variation -> SongMetadata
var charts := {}      # variation -> SongChartData
var variations: Array = []  # ordered, "default" first

func get_metadata(variation := "default") -> SongMetadata:
	return metadata.get(variation, metadata.get("default"))

var chart_paths := {}   # variation -> chart json path (charts are parsed lazily)
var chart_diffs := {}   # variation -> difficulty ids present in that chart (for menus, without parsing notes)

## Only the charts of one song stay parsed at a time: a parsed chart is thousands of note objects, and
## the registry keeps every Song it ever fetched (the freeplay fetches all of them).
static var _chart_owner: Song = null

func get_chart(variation := "default") -> SongChartData:
	if not chart_paths.has(variation):
		variation = "default"
	if not charts.has(variation) and chart_paths.has(variation):
		if _chart_owner != null and _chart_owner != self:
			_chart_owner.unload_charts()
		_chart_owner = self
		charts[variation] = SongChartData.parse(Paths.json(chart_paths[variation], false), variation)
	return charts.get(variation, charts.get("default"))

func unload_charts() -> void:
	for v in chart_paths:
		charts.erase(v)

func _chart_has_difficulty(variation: String, d: String) -> bool:
	if chart_diffs.has(variation):
		return (chart_diffs[variation] as Array).has(d)
	var c := get_chart(variation)
	return c != null and c.notes.has(d)

func get_song_name() -> String:
	var m := get_metadata()
	return m.song_name if m else id

## Difficulties available for a variation (from metadata, filtered by what the chart really has).
func list_difficulties(variation := "default") -> Array:
	var m := get_metadata(variation)
	if m == null or not (chart_diffs.has(variation) or charts.has(variation)):
		return []
	var out: Array = []
	for d in m.difficulties:
		if _chart_has_difficulty(variation, d):
			out.append(d)
	return out

## Returns the variation that owns a difficulty (e.g. "erect" for "nightmare")
func variation_for_difficulty(diff: String, preferred := "default") -> String:
	if list_difficulties(preferred).has(diff):
		return preferred
	for v in variations:
		if list_difficulties(v).has(diff):
			return v
	return preferred

func instrumental_path(variation := "default") -> String:
	var m := get_metadata(variation)
	var suffix := ""
	if m and m.char_instrumental != "":
		suffix = "-" + m.char_instrumental
	elif variation != "default":
		suffix = "-" + variation
	return Paths.song_audio(id, "Inst" + suffix)

## V-Slice vocal file naming: Voices-<charId>[-<variation>].ogg, falling back to Voices.ogg
func vocal_path(char_id: String, variation := "default") -> String:
	var suffix := "" if variation == "default" else "-" + variation
	# V-Slice Song.buildVoiceList: strip "-part"s from the id until a file exists
	# (pico-playable -> pico, mom-car -> mom, senpai-angry -> senpai, bf-pixel -> bf).
	var cid := char_id
	while cid != "":
		var cp := Paths.song_audio(id, "Voices-" + cid + suffix)
		if Paths.exists(cp):
			return cp
		var parts := cid.split("-")
		parts.remove_at(parts.size() - 1)
		cid = "-".join(parts)
	var p := Paths.song_audio(id, "Voices-" + char_id + suffix)
	p = Paths.song_audio(id, "Voices-" + char_id)
	if Paths.exists(p) and variation == "default":
		return p
	p = Paths.song_audio(id, "Voices" + suffix)
	if Paths.exists(p):
		return p
	return ""

## Only offer variations whose instrumental audio is present in this build.
func playable_variations() -> Array:
	var out: Array = []
	for v in variations:
		if Paths.exists(instrumental_path(v)):
			out.append(v)
	return out

class_name SongChartData
extends RefCounted
## Port of SongChartData. File: <id>-chart[-<variation>].json, version rule "2.0.x".
## {"version", "scrollSpeed": {diff: float, "default": float}, "events": [SongEventData], "notes": {diff: [SongNoteData]}, "generatedBy"}

const VERSION := "2.0.0"
const VERSION_RULE := "2.0.x"
const DEFAULT_SCROLLSPEED := 1.0

var version := VERSION
var scroll_speed := {}
var events: Array = []   # Array[SongEventData]
var notes := {}          # diff -> Array[SongNoteData] (sorted by time)
var generated_by := ""
var variation := "default"

static func parse(json_data: Variant, variation_id := "default") -> SongChartData:
	if not (json_data is Dictionary):
		return null
	var d: Dictionary = json_data
	var c := SongChartData.new()
	c.variation = variation_id
	c.version = str(d.get("version", VERSION))
	if not SemVer.satisfies(c.version, VERSION_RULE):
		push_warning("[SongChartData] chart version %s does not match %s, trying anyway" % [c.version, VERSION_RULE])
	var ss = d.get("scrollSpeed", {})
	if ss is Dictionary:
		c.scroll_speed = ss
	elif ss is float or ss is int:
		c.scroll_speed = {"default": float(ss)}
	for e in d.get("events", []):
		c.events.append(SongEventData.from_dict(e))
	c.events.sort_custom(func(a, b): return a.time < b.time)
	var nd: Dictionary = d.get("notes", {})
	for diff in nd.keys():
		var arr: Array = []
		for n in nd[diff]:
			arr.append(SongNoteData.from_dict(n))
		arr.sort_custom(func(a, b): return a.time < b.time)
		c.notes[diff] = arr
	c.generated_by = str(d.get("generatedBy", ""))
	return c

func get_scroll_speed(diff: String) -> float:
	if scroll_speed.has(diff):
		return float(scroll_speed[diff])
	if scroll_speed.has("default"):
		return float(scroll_speed["default"])
	return DEFAULT_SCROLLSPEED

func get_notes(diff: String) -> Array:
	return notes.get(diff, [])

func get_difficulties() -> Array:
	return notes.keys()

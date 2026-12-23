class_name SongMetadata
extends RefCounted
## Port of funkin.data.song.SongData.SongMetadata (+ SongPlayData, SongCharacterData, SongOffsets).
## File: data/songs/<id>/<id>-metadata[-<variation>].json, version rule "2.2.x".
## Older 2.0.x / 2.1.x files are migrated like SongDataMigrator does.

const VERSION := "2.2.4"
const VERSION_RULE := "2.2.x"

var version := VERSION
var song_name := "Unknown"
var artist := "Unknown"
var charter := ""
var divisions := 96
var looped := false
var generated_by := ""
var time_format := "ms"
var time_changes: Array = []   # Array[SongTimeChange]
var variation := "default"

# offsets (SongOffsets)
var offset_instrumental := 0.0
var offset_alt_instrumentals := {}
var offset_vocals := {}
var offset_alt_vocals := {}

# playData (SongPlayData)
var song_variations: Array = []
var difficulties: Array = ["normal"]
var stage := "mainStage"
var note_style := "funkin"
var ratings := {}
var album := ""
var sticker_pack := ""
var preview_start := 0
var preview_end := 15000

# playData.characters (SongCharacterData)
var char_player := "bf"
var char_girlfriend := ""
var char_opponent := "dad"
var char_instrumental := ""
var char_alt_instrumentals: Array = []
var char_opponent_vocals = null  # null or Array
var char_player_vocals = null

static func parse(json_data: Variant, variation_id := "default") -> SongMetadata:
	if not (json_data is Dictionary):
		return null
	var d: Dictionary = json_data
	var m := SongMetadata.new()
	m.variation = variation_id
	m.version = str(d.get("version", "2.0.0"))
	m.song_name = str(d.get("songName", "Unknown"))
	m.artist = str(d.get("artist", "Unknown"))
	m.charter = str(d.get("charter", "")) if d.get("charter") != null else ""
	m.divisions = int(d.get("divisions", 96)) if d.get("divisions") != null else 96
	m.looped = bool(d.get("looped", false))
	m.generated_by = str(d.get("generatedBy", ""))
	m.time_format = str(d.get("timeFormat", "ms"))
	for tc in d.get("timeChanges", []):
		m.time_changes.append(SongTimeChange.from_dict(tc))
	if m.time_changes.is_empty():
		m.time_changes.append(SongTimeChange.new())

	var offs = d.get("offsets", {})
	if offs is Dictionary:
		m.offset_instrumental = float(offs.get("instrumental", 0.0))
		m.offset_alt_instrumentals = offs.get("altInstrumentals", {})
		m.offset_vocals = offs.get("vocals", {})
		m.offset_alt_vocals = offs.get("altVocals", {})

	var pd: Dictionary = d.get("playData", {})
	m.song_variations = pd.get("songVariations", [])
	m.difficulties = pd.get("difficulties", ["normal"])
	m.stage = str(pd.get("stage", "mainStage"))
	# 2.0.x / 2.1.x used "noteSkin", renamed to "noteStyle" in 2.2.0
	m.note_style = str(pd.get("noteStyle", pd.get("noteSkin", "funkin")))
	m.ratings = pd.get("ratings", {"default": 1})
	m.album = str(pd.get("album", "")) if pd.get("album") != null else ""
	m.sticker_pack = str(pd.get("stickerPack", "")) if pd.get("stickerPack") != null else ""
	m.preview_start = int(pd.get("previewStart", 0))
	m.preview_end = int(pd.get("previewEnd", 15000))

	if pd.has("characters"):
		var c: Dictionary = pd["characters"]
		m.char_player = str(c.get("player", ""))
		m.char_girlfriend = str(c.get("girlfriend", ""))
		m.char_opponent = str(c.get("opponent", ""))
		m.char_instrumental = str(c.get("instrumental", ""))
		m.char_alt_instrumentals = c.get("altInstrumentals", [])
		m.char_opponent_vocals = c.get("opponentVocals", null)
		m.char_player_vocals = c.get("playerVocals", null)
	elif pd.has("playableChars"):
		# Migration from metadata v2.0.0 (SongDataMigrator.migrate_SongPlayData_v2_0_0)
		var pcs: Dictionary = pd["playableChars"]
		if pcs.is_empty():
			m.char_player = "bf"; m.char_girlfriend = "gf"; m.char_opponent = "dad"
		else:
			var key: String = pcs.keys()[0]
			var pc: Dictionary = pcs[key]
			m.char_player = key
			m.char_girlfriend = str(pc.get("g", pc.get("girlfriend", "")))
			m.char_opponent = str(pc.get("o", pc.get("opponent", "")))
			m.char_instrumental = str(pc.get("i", pc.get("inst", "")))
	if not SemVer.satisfies(m.version, VERSION_RULE):
		print("[SongMetadata] migrated %s metadata v%s -> %s" % [m.song_name, m.version, VERSION])
		m.version = VERSION
	return m

## V-Slice: playerVocals defaults to [player], opponentVocals to [opponent]
func get_player_vocal_ids() -> Array:
	if char_player_vocals is Array and not char_player_vocals.is_empty():
		return char_player_vocals
	return [char_player]

func get_opponent_vocal_ids() -> Array:
	if char_opponent_vocals is Array and not char_opponent_vocals.is_empty():
		return char_opponent_vocals
	return [char_opponent]

func get_difficulty_rating(diff: String) -> int:
	return int(ratings.get(diff, ratings.get("default", 0)))

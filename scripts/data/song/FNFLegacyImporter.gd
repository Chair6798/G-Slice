class_name FNFLegacyImporter
extends RefCounted
## Port of funkin.data.song.importer.FNFLegacyImporter: converts pre-V-Slice charts
## ({"song": {"song", "bpm", "speed", "player1", "player2", "notes": [sections]}}) into V-Slice data.

const STRUMLINE_SIZE := 4

static func is_legacy(json_data: Variant) -> bool:
	return json_data is Dictionary and json_data.has("song") and json_data["song"] is Dictionary

static func _sections(song: Dictionary) -> Array:
	var n = song.get("notes", [])
	if n is Array:
		return n
	if n is Dictionary:
		for k in ["easy", "hard", "normal"]:
			if n.has(k):
				return n[k]
	return []

static func migrate_metadata(json_data: Dictionary, difficulty := "normal") -> SongMetadata:
	var song: Dictionary = json_data["song"]
	var m := SongMetadata.new()
	m.generated_by = "Chart Editor Import (FNF Legacy)"
	m.stage = str(song.get("stageDefault", "mainStage")) if song.get("stageDefault") != null else "mainStage"
	m.song_name = str(song.get("song", "Import"))
	m.difficulties = []
	var notes = song.get("notes", [])
	if notes is Array:
		m.difficulties.append(difficulty)
	elif notes is Dictionary:
		for k in ["easy", "normal", "hard"]:
			if notes.has(k): m.difficulties.append(k)
	m.song_variations = []
	m.time_changes = rebuild_time_changes(song)
	m.char_player = str(song.get("player1", "bf"))
	m.char_girlfriend = str(song.get("gfVersion", song.get("player3", "gf")))
	m.char_opponent = str(song.get("player2", "dad"))
	return m

static func migrate_chart_data(json_data: Dictionary, difficulty := "normal") -> SongChartData:
	var song: Dictionary = json_data["song"]
	var c := SongChartData.new()
	var notes = song.get("notes", [])
	if notes is Array:
		c.notes[difficulty] = migrate_note_sections(notes)
	elif notes is Dictionary:
		for k in ["easy", "normal", "hard"]:
			if notes.has(k): c.notes[k] = migrate_note_sections(notes[k])
	c.events = rebuild_event_data(song)
	var speed = song.get("speed", 1.0)
	if speed is Dictionary:
		c.scroll_speed = speed
	else:
		c.scroll_speed = {difficulty: float(speed)}
	return c

static func rebuild_event_data(song: Dictionary) -> Array:
	var result: Array = []
	var last_must_hit = null
	for section in _sections(song):
		var sn: Array = section.get("sectionNotes", [])
		if sn.is_empty():
			continue
		var must_hit := bool(section.get("mustHitSection", false))
		if last_must_hit == null or must_hit != last_must_hit:
			last_must_hit = must_hit
			var e := SongEventData.new()
			e.time = float(sn[0][0])
			e.event_kind = "FocusCamera"
			e.value = {"char": 0 if must_hit else 1}
			result.append(e)
	return result

static func rebuild_time_changes(song: Dictionary) -> Array:
	var result: Array = []
	var tc := SongTimeChange.new()
	tc.bpm = float(song.get("bpm", 100.0))
	result.append(tc)
	for section in _sections(song):
		if section.get("changeBPM", false):
			var sn: Array = section.get("sectionNotes", [])
			if sn.size() > 0:
				var t := SongTimeChange.new()
				t.time_stamp = float(sn[0][0])
				t.bpm = float(section.get("bpm", 100.0))
				result.append(t)
	return result

static func migrate_note_sections(sections: Array) -> Array:
	var result: Array = []
	for section in sections:
		var must_hit := bool(section.get("mustHitSection", false))
		for note in section.get("sectionNotes", []):
			var nd := int(note[1])
			if nd < 0:
				continue # Psych event notes
			if nd > STRUMLINE_SIZE * 2:
				nd = nd % (2 * STRUMLINE_SIZE)
			if not must_hit:
				nd = nd - STRUMLINE_SIZE if nd >= STRUMLINE_SIZE else nd + STRUMLINE_SIZE
			var n := SongNoteData.new()
			n.time = float(note[0])
			n.data = nd
			n.length = float(note[2]) if note.size() > 2 and (note[2] is float or note[2] is int) else 0.0
			n.kind = str(note[3]) if note.size() > 3 and note[3] is String else ""
			n.hold_remaining = n.length
			result.append(n)
	result.sort_custom(func(a, b): return a.time < b.time)
	return result

class_name SongSubtitles
extends Node2D
## Native V-Slice SRT subtitle renderer (data/songs/<song>/subtitles/song-lyrics[-<variation>].srt).
## Mounted on PlayState.subtitles_layer (CanvasLayer 4, above camHUD/camCutscene). Respects Save.subtitles.

var cues: Array[Dictionary] = []
var source_path := ""
var _script_visible := true
var _active_key := ""

var backdrop: PanelContainer
var label: RichTextLabel

var _anchor_center_x := 640.0
var _anchor_y := 560.0
var _anchor_bottom := true
var _max_width := 960.0
var _font_size := 28
var _last_backdrop_size := Vector2.ZERO

## Script-assigned cues (PlayState.subtitles.assignSubtitles(path, sound)): override the song lyrics while
## active and are timed by the assigned sound (cutscene voice lines), not by the song clock.
var song_cues: Array[Dictionary] = []
var song_source_path := ""
var override_active := false
var assigned_sound = null
var _manual_text := false

static var _ts_re: RegEx = null
static var _font_open_re: RegEx = null
static var _font_close_re: RegEx = null
static var _tag_strip_re: RegEx = null

func _init() -> void:
	_ensure_regexes()
	backdrop = PanelContainer.new()
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.0, 0.0, 0.62)
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_left = 6
	sb.corner_radius_bottom_right = 6
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 7.0
	sb.content_margin_bottom = 7.0
	backdrop.add_theme_stylebox_override("panel", sb)
	backdrop.visible = false
	add_child(backdrop)

	label = RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f: Font = Paths.font()
	label.add_theme_font_override("normal_font", f)
	label.add_theme_font_override("bold_font", f)
	label.add_theme_font_override("italics_font", f)
	label.add_theme_font_override("bold_italics_font", f)
	label.add_theme_font_size_override("normal_font_size", _font_size)
	label.add_theme_font_size_override("bold_font_size", _font_size)
	label.add_theme_font_size_override("italics_font_size", _font_size)
	label.add_theme_font_size_override("bold_italics_font_size", _font_size)
	label.add_theme_color_override("default_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 5)
	backdrop.add_child(label)

static func _ensure_regexes() -> void:
	if _ts_re != null:
		return
	_ts_re = RegEx.new()
	# Tolerates whitespace inside --> (e.g. Spooky Mix Stress cue 3: "00:01:04,040 -  -> 00:01:04,400").
	_ts_re.compile("(\\d{1,2}):(\\d{2}):(\\d{2})[,.](\\d{1,3})\\s*-\\s*-\\s*>\\s*(\\d{1,2}):(\\d{2}):(\\d{2})[,.](\\d{1,3})")
	_font_open_re = RegEx.new()
	_font_open_re.compile("(?i)<font\\s+[^>]*color\\s*=\\s*[\"']?([^\"'\\s>]+)[\"']?[^>]*>")
	_font_close_re = RegEx.new()
	_font_close_re.compile("(?i)</font\\s*>")
	_tag_strip_re = RegEx.new()
	_tag_strip_re.compile("(?i)</?(?:font(?:\\s+[^>]*)?|i|b|u)\\s*>")

## Resolves and loads V-Slice subtitles for a song + variation.
func load_for_song(song_id: String, variation: String = "default") -> bool:
	clear_all()
	song_cues.clear()
	song_source_path = ""
	override_active = false
	assigned_sound = null
	if song_id == "":
		return false
	var candidates: Array[String] = []
	if variation != "" and variation != "default":
		candidates.append("res://assets/preload/data/songs/%s/subtitles/song-lyrics-%s.srt" % [song_id, variation])
	candidates.append("res://assets/preload/data/songs/%s/subtitles/song-lyrics.srt" % song_id)
	for cand in candidates:
		if _load_from_res(cand):
			song_cues = cues.duplicate()
			song_source_path = source_path
			return true
	return false

## Loads subtitles from an explicit path (PlayState.subtitles.assignSubtitles(path, ?sound) in HScript).
## With a sound the cues follow that sound's playback time (works during cutscenes while the song clock is
## frozen); without one they follow the song clock. Song lyrics come back via release_override().
func assign_subtitles(path_str: String, sound = null) -> bool:
	clear()
	_manual_text = false
	if path_str == "":
		return false
	var p := path_str.strip_edges()
	var candidates: Array[String] = []
	if p.begins_with("res://") or p.begins_with("user://") or p.begins_with("/"):
		candidates.append(p)
	else:
		var clean := p.trim_prefix("/")
		if not clean.ends_with(".srt"):
			clean += ".srt"
		candidates.append("res://assets/preload/" + clean)
		candidates.append("res://assets/preload/data/" + clean)
		candidates.append("res://assets/preload/data/songs/" + clean)
		candidates.append("res://assets/" + clean)
	for cand in candidates:
		if _load_from_res(cand):
			override_active = true
			assigned_sound = sound
			return true
	# Not found: keep showing nothing for this line instead of the song lyrics.
	cues.clear()
	override_active = true
	assigned_sound = sound
	return false

## Drops script-assigned cues and returns to the song lyrics.
func release_override() -> void:
	override_active = false
	assigned_sound = null
	_manual_text = false
	cues = song_cues.duplicate()
	source_path = song_source_path
	clear()

func set_assigned_sound(snd) -> void:
	if snd == null:
		release_override()
	else:
		assigned_sound = snd

## Subtitles.setText(lines, clear): shows script text directly (empty array / clear hides it).
func set_text(lines, _clear_old = true) -> void:
	var parts: Array[String] = []
	if lines is Array:
		for l in lines:
			if l != null and str(l).strip_edges() != "":
				parts.append(str(l))
	elif lines != null and str(lines).strip_edges() != "":
		parts.append(str(lines))
	if parts.is_empty():
		_manual_text = false
		clear()
		return
	_manual_text = true
	_active_key = "manual"
	var raw := "\n".join(parts)
	if Save.subtitles and _script_visible:
		_apply_text(_srt_to_bbcode(raw), _strip_tags(raw))

func _sound_valid(snd) -> bool:
	return snd != null and is_instance_valid(snd) and snd.has_method("hx_get_time")

## Called every frame by PlayState (also while a pre-countdown cutscene holds the song clock).
## song_pos_ms is the conductor position, or NAN while the song clock is not running.
func tick(song_pos_ms: float, song_running: bool) -> void:
	if _manual_text:
		return
	if override_active and assigned_sound != null:
		if not _sound_valid(assigned_sound):
			release_override()
		else:
			var playing: bool = assigned_sound.hx_get_playing()
			var t: float = assigned_sound.hx_get_time()
			if not playing and song_running and song_pos_ms >= 0.0:
				# intro line finished / stopped and the song is playing: back to the song lyrics
				release_override()
				update_time(song_pos_ms)
				return
			if playing or t > 0.0:
				update_time(t if playing else -1.0)
			else:
				update_time(-1.0)
			return
	if override_active and assigned_sound == null:
		update_time(song_pos_ms if song_running else -1.0)
		return
	update_time(song_pos_ms if song_running else -1.0)

func _load_from_res(res_path: String) -> bool:
	var real := Paths.real_path(res_path)
	if not FileAccess.file_exists(real):
		return false
	var raw := FileAccess.get_file_as_string(real)
	if raw == "":
		return false
	cues = parse_srt(raw)
	source_path = real
	return not cues.is_empty()

static func parse_srt(raw: String) -> Array[Dictionary]:
	_ensure_regexes()
	var out: Array[Dictionary] = []
	if raw == "":
		return out
	var txt := raw
	# Strip UTF-8 BOM by code point (avoid "\ufeff" literal in exported scripts).
	if txt.length() > 0 and txt.unicode_at(0) == 0xFEFF:
		txt = txt.substr(1)
	txt = txt.replace("\r\n", "\n").replace("\r", "\n")
	var lines := txt.split("\n")
	var n := lines.size()
	var i := 0
	while i < n:
		# Skip blank lines
		while i < n and lines[i].strip_edges() == "":
			i += 1
		if i >= n:
			break
		# Collect lines until next blank line
		var block: Array[String] = []
		while i < n and lines[i].strip_edges() != "":
			block.append(lines[i])
			i += 1
		# Locate timestamp line inside the block
		var ts_idx := -1
		var ts_match: RegExMatch = null
		for bi in block.size():
			var m := _ts_re.search(block[bi])
			if m != null:
				ts_idx = bi
				ts_match = m
				break
		if ts_idx < 0 or ts_match == null:
			continue
		var start_ms := _hms_ms(ts_match.get_string(1), ts_match.get_string(2), ts_match.get_string(3), ts_match.get_string(4))
		var end_ms := _hms_ms(ts_match.get_string(5), ts_match.get_string(6), ts_match.get_string(7), ts_match.get_string(8))
		if end_ms < start_ms:
			continue
		var text_lines: Array[String] = []
		for ti in range(ts_idx + 1, block.size()):
			text_lines.append(block[ti])
		var cue_raw := "\n".join(text_lines).strip_edges(false, true)
		if cue_raw.strip_edges() == "":
			continue
		out.append({
			"start": start_ms,
			"end": end_ms,
			"bbcode": _srt_to_bbcode(cue_raw),
			"plain": _strip_tags(cue_raw),
		})
	out.sort_custom(func(a, b): return float(a["start"]) < float(b["start"]))
	return out

static func _hms_ms(h_s: String, m_s: String, s_s: String, ms_s: String) -> float:
	var ms := int(ms_s)
	if ms_s.length() == 1:
		ms *= 100
	elif ms_s.length() == 2:
		ms *= 10
	return float(int(h_s) * 3600000 + int(m_s) * 60000 + int(s_s) * 1000 + ms)

static func _srt_to_bbcode(s: String) -> String:
	_ensure_regexes()
	# Escape literal '[' so stray brackets in subtitles are never parsed as BBCode.
	var out := s.replace("[", "[lb]")
	out = _font_open_re.sub(out, "[color=$1]", true)
	out = _font_close_re.sub(out, "[/color]", true)
	for tag in ["i", "b", "u"]:
		var open_re := RegEx.new()
		open_re.compile("(?i)<%s\\s*>" % tag)
		out = open_re.sub(out, "[%s]" % tag, true)
		var close_re := RegEx.new()
		close_re.compile("(?i)</%s\\s*>" % tag)
		out = close_re.sub(out, "[/%s]" % tag, true)
	return out

static func _strip_tags(s: String) -> String:
	_ensure_regexes()
	return _tag_strip_re.sub(s, "", true)

## Positions the subtitle box from viewport size and HUD state so it never overlaps
## healthbar, CoolHUD, or strumlines at 1280x720 or 1600x720.
func layout(vs: Vector2, health_down: bool, coolhud_active: bool, health_bar_y: float = -1.0) -> void:
	_anchor_center_x = vs.x * 0.5
	_max_width = clampf(vs.x - 160.0, 320.0, 960.0)
	_font_size = 28 if vs.y >= 700.0 else 22
	if label:
		label.add_theme_font_size_override("normal_font_size", _font_size)
		label.add_theme_font_size_override("bold_font_size", _font_size)
		label.add_theme_font_size_override("italics_font_size", _font_size)
		label.add_theme_font_size_override("bold_italics_font_size", _font_size)
	var hb_y := health_bar_y if health_bar_y >= 0.0 else vs.y * (0.1 if health_down else 0.9)
	if health_down:
		# Downscroll / Arrows: healthbar & CoolHUD at top, strumline at bottom.
		# Place subtitles in upper clear band below healthbar / CoolHUD, growing downward.
		_anchor_bottom = false
		_anchor_y = (hb_y + 124.0) if coolhud_active else (hb_y + 74.0)
	else:
		# Upscroll: strumlines at top, healthbar & CoolHUD at bottom.
		# Place subtitles above CoolHUD / healthbar icons, growing upward.
		_anchor_bottom = true
		_anchor_y = (hb_y - 92.0) if coolhud_active else (hb_y - 54.0)
	_reposition_backdrop()

func set_script_visible(v: bool) -> void:
	_script_visible = v
	if not _script_visible and backdrop:
		backdrop.visible = false

func get_script_visible() -> bool:
	return _script_visible

func clear() -> void:
	_active_key = ""
	if label:
		label.text = ""
	if backdrop:
		backdrop.visible = false

func clear_all() -> void:
	cues.clear()
	source_path = ""
	clear()

func update_time(time_ms: float) -> void:
	if time_ms < 0.0:
		if backdrop and backdrop.visible:
			backdrop.visible = false
		_active_key = ""
		return
	if not Save.subtitles or not _script_visible or cues.is_empty():
		if backdrop and backdrop.visible:
			backdrop.visible = false
			_active_key = ""
		return
	var active_indices: Array[int] = []
	for i in cues.size():
		var c: Dictionary = cues[i]
		if time_ms < float(c["start"]):
			break
		if time_ms <= float(c["end"]):
			active_indices.append(i)
	if active_indices.is_empty():
		if backdrop.visible or _active_key != "":
			backdrop.visible = false
			_active_key = ""
		return
	var key := ""
	if active_indices.size() == 1:
		key = str(active_indices[0])
	else:
		for idx in active_indices:
			key += str(idx) + ","
	if key == _active_key and backdrop.visible:
		return
	_active_key = key
	var bb_parts: Array[String] = []
	var plain_parts: Array[String] = []
	for idx in active_indices:
		bb_parts.append(str(cues[idx]["bbcode"]))
		plain_parts.append(str(cues[idx]["plain"]))
	var bb := "\n".join(bb_parts)
	var plain := "\n".join(plain_parts)
	_apply_text(bb, plain)

func _apply_text(bb: String, plain: String) -> void:
	var f: Font = label.get_theme_font("normal_font")
	var measured_w := _max_width
	if f != null:
		measured_w = f.get_multiline_string_size(plain, HORIZONTAL_ALIGNMENT_CENTER, -1.0, _font_size).x
	label.custom_minimum_size.x = clampf(ceilf(measured_w) + 14.0, 64.0, _max_width)
	label.text = "[center]" + bb + "[/center]"
	backdrop.visible = true
	# Shrink back after a taller (multi-line) cue: Containers only ever grow on their own.
	label.size = Vector2.ZERO
	label.reset_size()
	backdrop.size = Vector2.ZERO
	backdrop.reset_size()
	_reposition_backdrop()
	call_deferred("_reposition_backdrop")

func _process(_delta: float) -> void:
	if backdrop and backdrop.visible and backdrop.get_combined_minimum_size() != _last_backdrop_size:
		_reposition_backdrop()

func _reposition_backdrop() -> void:
	if backdrop == null:
		return
	# Always exactly the content size (never keep a previous, larger size).
	var sz := backdrop.get_combined_minimum_size()
	backdrop.size = sz
	_last_backdrop_size = sz
	var x := _anchor_center_x - sz.x * 0.5
	var y := (_anchor_y - sz.y) if _anchor_bottom else _anchor_y
	backdrop.position = Vector2(roundf(x), roundf(y))


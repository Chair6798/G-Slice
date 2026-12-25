class_name Strumline
extends Node2D
## Port of funkin.play.notes.Strumline (+ StrumlineNote, NoteSprite, SustainTrail, NoteSplash, NoteHoldCover).
## Notes and sustain trails are drawn in a single _draw() for speed.

const KEY_COUNT := 4
const STRUMLINE_SIZE := 104.0
const NOTE_SPACING := STRUMLINE_SIZE + 8.0
const PIXELS_PER_MS := 0.45
const DIR_NAMES := ["left", "down", "up", "right"]
const DIR_CAPS := ["Left", "Down", "Up", "Right"]
const COVER_COLORS := ["Purple", "Blue", "Green", "Red"]

var is_player := false
var notes: Array = []          # Array[SongNoteData], sorted
var scroll_speed := 1.0
var downscroll := false
var strum_scale := 1.0         # strumlineScale
var spacing_scale := 1.0       # noteSpacingScale
var song_position := 0.0
var note_style: NoteStyle
var mini_mode := false
## Split strumline (Options): extra screen-px gap between the left pair (left/down) and the right pair (up/right).
var split_gap := 0.0
## CoolHUD "Classic Holds": hold trails drawn at alpha 0.6 like older versions.
var classic_holds := false

var strums: Array = []         # FunkinSprite x4
var covers: Array = []         # FunkinSprite x4 (hold covers)
var confirm_hold := [false, false, false, false]
var _note_frames: Array = []   # per direction frame dict
var _note_scale := 0.7
var _hold_tex: Texture2D
var _hold_scale := 0.7
var _splash_atlas: SparrowAtlas
var _next_index := 0           # first note that might still be relevant
var _packs := {}               # note style id -> {"frames": [dir -> Array of frames], "fps", "loop", "scale", "offsets", "hold_tex", "hold_scale"}
var _main_pack: Dictionary = {}
var kind_styles := {}          # note kind -> NoteStyle (NoteKind.noteStyleId), e.g. Tricky's hellNote fire notes
var _strum_shift: Array = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
## Extra per-lane x offsets (strumline-local px) applied by scripts that move strums, e.g. Vs. Vamp's
## MiddleNote spreading left/down and up/right apart for its middle arrow. Notes/holds/splashes follow.
var script_lane_dx: Array = [0.0, 0.0, 0.0, 0.0]

# V-Slice geometry (Strumline/StrumlineNote): a strum's hitbox top-left is getXPos + INITIAL_OFFSET + style offsets and
# its size is the scaled first static frame; the funkin style puts that centre at (52.6, 82.6) = our lane centre.
const INITIAL_OFFSET := -0.275 * STRUMLINE_SIZE
const FUNKIN_STRUM_CENTER := Vector2(INITIAL_OFFSET + 232.0 * 0.7 / 2.0, 236.0 * 0.7 / 2.0)

## Frames/scale of the note heads (+ hold trail texture) of one note style.
func _pack_for(style: NoteStyle) -> Dictionary:
	if style == null:
		return _main_pack
	if _packs.has(style.id):
		return _packs[style.id]
	var pk := {"frames": [], "fps": [], "loop": [], "scale": style.asset_scale("note", 0.7), "offsets": style.asset_offsets("note")}
	var atlas := SparrowAtlas.get_atlas(Paths.image(style.asset_path("note"), ".png"), Paths.image(style.asset_path("note"), ".xml"))
	for d in DIR_NAMES:
		var ad: Dictionary = style.asset("note").get("data", {}).get(d, {})
		var fr: Array = atlas.get_prefix_frames(style.prefix("note", d)) if atlas else []
		pk["frames"].append(fr)
		pk["fps"].append(float(ad.get("frameRate", 24.0)))
		pk["loop"].append(bool(ad.get("looped", false)))
	pk["hold_tex"] = Paths.texture(Paths.image(style.asset_path("holdNote")))
	pk["hold_scale"] = style.asset_scale("holdNote", 0.7)
	pk["pixel"] = style.is_pixel("note")
	_packs[style.id] = pk
	return pk

func _pack_of(n: SongNoteData) -> Dictionary:
	if kind_styles.is_empty() or not kind_styles.has(n.kind):
		return _main_pack
	return _pack_for(kind_styles[n.kind])

func setup(player: bool, style: NoteStyle) -> void:
	is_player = player
	note_style = style
	if style.is_pixel("note") or style.is_pixel("noteStrumline"):
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_main_pack = {}
	_main_pack = _pack_for(style)
	_note_scale = _main_pack["scale"]
	for d in 4:
		var fr: Array = _main_pack["frames"][d]
		_note_frames.append(fr[0] if fr.size() > 0 else {})
	_hold_tex = _main_pack["hold_tex"]
	_hold_scale = _main_pack["hold_scale"]
	_splash_atlas = SparrowAtlas.get_atlas(Paths.image(style.asset_path("noteSplash"), ".png"), Paths.image(style.asset_path("noteSplash"), ".xml"))
	var strum_asset := style.asset_path("noteStrumline")
	for i in KEY_COUNT:
		var s := FunkinSprite.new()
		s.load_sparrow(strum_asset)
		var d: String = DIR_NAMES[i]
		s.add_by_prefix("static", style.prefix("noteStrumline", d + "Static"), 24, false)
		s.add_by_prefix("press", style.prefix("noteStrumline", d + "Press"), 24, false)
		s.add_by_prefix("confirm", style.prefix("noteStrumline", d + "Confirm"), 24, false)
		var chp := style.prefix("noteStrumline", d + "ConfirmHold")
		if s._sparrow and not s._sparrow.get_prefix_frames(chp).is_empty():
			s.add_by_prefix("confirm-hold", chp, 24, true)
		elif s.anims.has("confirm"):
			# styles without a confirm-hold animation hold the last confirm frame
			var cf: Array = s.anims["confirm"]["frames"]
			s.add_frames_anim("confirm-hold", [cf[cf.size() - 1]], 24, true, s.anims["confirm"]["offsets"])
		s.centered = true
		s.play("static")
		add_child(s)
		strums.append(s)
		# StrumlineNote: hitbox = first static frame * scale at getXPos + INITIAL_OFFSET + noteStyle offsets
		var st_sc := style.asset_scale("noteStrumline", 0.7)
		var fsz := s.frame_size()
		if fsz != Vector2.ZERO:
			var ctr := Vector2(INITIAL_OFFSET, 0.0) + style.asset_offsets("noteStrumline") + fsz * st_sc / 2.0
			_strum_shift[i] = ctr - FUNKIN_STRUM_CENTER
			if style.id == "funkin" or _strum_shift[i].length() > 40.0:
				_strum_shift[i] = Vector2.ZERO
		# Hold note cover (NoteHoldCover)
		var cv_data: Dictionary = style.asset("holdNoteCover").get("data", {}).get(d, {})
		var cv := FunkinSprite.new()
		if cv_data.size() > 0:
			cv.load_sparrow(str(cv_data.get("assetPath", style.asset_path("holdNoteCover"))))
			cv.add_by_prefix("start", str(cv_data.get("start", {}).get("prefix", "")), 24, false)
			cv.add_by_prefix("hold", str(cv_data.get("hold", {}).get("prefix", "")), 24, true)
			cv.add_by_prefix("end", str(cv_data.get("end", {}).get("prefix", "")), 24, false)
		cv.centered = true
		cv.visible = false
		cv.z_index = 2
		cv.animation_finished.connect(_on_cover_finished.bind(i))
		add_child(cv)
		covers.append(cv)
	_layout()

func set_strum_scale(s: float, spacing := 1.0) -> void:
	strum_scale = s
	spacing_scale = spacing
	_layout()

func _layout() -> void:
	for i in strums.size():
		var s: FunkinSprite = strums[i]
		s.position = lane_center(i) + _strum_shift[i] * strum_scale
		var sc := note_style.asset_scale("noteStrumline", 0.7) * strum_scale
		s.scale = Vector2(sc, sc)
		covers[i].position = lane_center(i)
		covers[i].scale = Vector2(strum_scale, strum_scale)

func lane_center(i: int) -> Vector2:
	return Vector2((i * NOTE_SPACING * spacing_scale + STRUMLINE_SIZE / 2.0) * strum_scale + (split_gap if i >= KEY_COUNT / 2 else 0.0) + float(script_lane_dx[i]),
		STRUMLINE_SIZE / 2.0 * strum_scale)

## Visual span from the left edge of lane 0 to the right edge of lane 3 (the old
## KEY_COUNT * NOTE_SPACING * spacing formula counted one extra gap, so anything
## centered with it sat (NOTE_SPACING * spacing - STRUMLINE_SIZE) * scale / 2 too far left).
func get_width() -> float:
	return ((KEY_COUNT - 1) * NOTE_SPACING * spacing_scale + STRUMLINE_SIZE) * strum_scale + split_gap

func set_split_gap(g: float) -> void:
	split_gap = maxf(g, 0.0)
	_layout()

func get_height() -> float:
	return STRUMLINE_SIZE * strum_scale

func set_notes(n: Array) -> void:
	notes = n
	_next_index = 0
	for note in notes:
		note.reset_state()

## y of a note (relative to strumline) for a given time
func note_y(time_ms: float) -> float:
	var dy := (time_ms - song_position) * PIXELS_PER_MS * scroll_speed
	return lane_center(0).y + (-dy if downscroll else dy)

## Visible window in ms (Strumline.renderDistanceMs equivalent)
func render_distance_ms() -> float:
	var h := get_viewport_rect().size.y
	return h / PIXELS_PER_MS / minf(scroll_speed, 1.0) + 300.0

# ------------------------------------------------------------ strum animations
func play_static(dir: int) -> void:
	strums[dir].play("static", true)
	confirm_hold[dir] = false

func play_press(dir: int) -> void:
	strums[dir].play("press", true)

func play_confirm(dir: int) -> void:
	strums[dir].play("confirm", true)

func play_confirm_hold(dir: int) -> void:
	if strums[dir].cur_anim_name != "confirm-hold" and strums[dir].cur_anim_name != "confirm":
		strums[dir].play("confirm-hold", true)
	elif strums[dir].cur_anim_name == "confirm" and strums[dir].finished:
		strums[dir].play("confirm-hold", true)
	confirm_hold[dir] = true

func is_confirm(dir: int) -> bool:
	return strums[dir].cur_anim_name.begins_with("confirm")

# ------------------------------------------------------------ splashes / covers
func play_splash(dir: int) -> void:
	if _splash_atlas == null or mini_mode:
		return
	var key: String = DIR_NAMES[dir] + "Splashes"
	var list: Array = note_style.asset("noteSplash").get("data", {}).get(key, [])
	if list.is_empty():
		return
	var pick: Dictionary = list[randi() % list.size()]
	var sp := FunkinSprite.new()
	sp._sparrow = _splash_atlas
	sp.add_by_prefix("splash", str(pick.get("prefix", "")), 24.0 + randf_range(-2, 2), false)
	sp.centered = true
	sp.modulate.a = float(note_style.asset("noteSplash").get("alpha", 0.8))
	sp.position = lane_center(dir) + Vector2(0, 0)
	sp.scale = Vector2(strum_scale, strum_scale)
	sp.z_index = 3
	sp.play("splash")
	sp.animation_finished.connect(func(_n): sp.queue_free())
	add_child(sp)

func play_cover(dir: int) -> void:
	var cv: FunkinSprite = covers[dir]
	if mini_mode or not cv.anims.has("start"):
		return
	cv.visible = true
	cv.play("start", true)

func stop_cover(dir: int, show_end: bool) -> void:
	var cv: FunkinSprite = covers[dir]
	if not cv.visible:
		return
	if show_end and cv.anims.has("end"):
		cv.play("end", true)
	else:
		cv.visible = false

func _on_cover_finished(name: String, dir: int) -> void:
	var cv: FunkinSprite = covers[dir]
	if name == "start":
		cv.play("hold", true)
	elif name == "end":
		cv.visible = false

# ------------------------------------------------------------ drawing
var _note_layer: Node2D

class NoteLayer extends Node2D:
	var strumline
	func _draw() -> void:
		strumline._draw_notes(self)

func _ensure_layer() -> void:
	if _note_layer == null:
		_note_layer = NoteLayer.new()
		_note_layer.strumline = self
		_note_layer.z_index = 1
		add_child(_note_layer)

func _process(_delta: float) -> void:
	_ensure_layer()
	_note_layer.queue_redraw()

func _draw_notes(ci: CanvasItem) -> void:
	# Strumline.enterMiniMode hides every child except the strum arrows (notes, holds, splashes, covers)
	if notes.is_empty() or mini_mode:
		return
	var render_ms := render_distance_ms()
	var min_time := song_position - 400.0
	# Advance first-relevant index
	while _next_index < notes.size():
		var n: SongNoteData = notes[_next_index]
		if n.get_end_time() < min_time and (n.has_been_hit or n.has_missed):
			_next_index += 1
		else:
			break
	# Sustains first (behind note heads)
	for i in range(_next_index, notes.size()):
		var n: SongNoteData = notes[i]
		if n.time > song_position + render_ms:
			break
		if n.length > 0 and not n.hold_done:
			_draw_sustain(ci, n)
	for i in range(_next_index, notes.size()):
		var n: SongNoteData = notes[i]
		if n.time > song_position + render_ms:
			break
		if n.has_been_hit:
			continue
		var dir := n.get_direction()
		var pk := _pack_of(n)
		var fr: Array = pk["frames"][dir]
		if fr.is_empty():
			continue
		var f: Dictionary = fr[0]
		if fr.size() > 1:
			# animated note heads (NoteStyle note.data.<dir>.frameRate / looped); started when the note scrolls in
			var t := (song_position - (n.time - render_ms)) / 1000.0 * float(pk["fps"][dir])
			var fi := int(maxf(t, 0.0))
			f = fr[fi % fr.size()] if pk["loop"][dir] else fr[mini(fi, fr.size() - 1)]
		var c := lane_center(dir)
		var y := note_y(n.time)
		var sc: float = pk["scale"] * strum_scale
		var size: Vector2 = f["size"]
		var base := Transform2D(0.0, Vector2(sc, sc), 0.0, Vector2(c.x, y)) * Transform2D(0.0, -size / 2.0)
		FunkinSprite.draw_frame(ci, f, base, Color(1, 1, 1, 0.5 if n.has_missed else 1.0))
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)

func _draw_sustain(ci: CanvasItem, n: SongNoteData) -> void:
	var pk := _pack_of(n)
	var _hold_tex: Texture2D = pk.get("hold_tex", null)
	var _hold_scale: float = pk.get("hold_scale", 0.7)
	if _hold_tex == null:
		return
	var dir := n.get_direction()
	var c := lane_center(dir)
	var start_time := n.time
	if n.has_been_hit and not n.hold_dropped:
		start_time = maxf(n.time, song_position)  # clipped at the strum while held
	var end_time := n.get_end_time()
	if end_time <= start_time:
		return
	var y0 := note_y(start_time)
	var y1 := note_y(end_time)
	var total := absf(y1 - y0)
	var col_w := _hold_tex.get_width() / 8.0
	var tex_h := float(_hold_tex.get_height())
	var sc := _hold_scale * strum_scale
	var w := col_w * sc
	var piece_region_x := dir * col_w * 2.0
	var end_region_x := piece_region_x + col_w
	var cap_h := tex_h * sc
	var alpha := 0.6 if (n.has_missed or n.hold_dropped or classic_holds) else 1.0
	var mod := Color(1, 1, 1, alpha)
	# Draw in a local space where +y goes along the trail (flip for downscroll)
	var sign_y := -1.0 if downscroll else 1.0
	ci.draw_set_transform_matrix(Transform2D(Vector2(1, 0), Vector2(0, sign_y), Vector2(c.x - w / 2.0, y0)))
	var cap_draw := minf(cap_h, total)
	var piece_len := total - cap_draw
	var tile := tex_h * sc
	var y := 0.0
	while y < piece_len - 0.01:
		var seg := minf(tile, piece_len - y)
		ci.draw_texture_rect_region(_hold_tex, Rect2(0, y, w, seg + 0.5), Rect2(piece_region_x, 0, col_w, seg / sc), mod)
		y += seg
	# End cap (bottom part of the cap texture if the trail is shorter than the cap)
	var src_h := cap_draw / sc
	ci.draw_texture_rect_region(_hold_tex, Rect2(0, piece_len, w, cap_draw), Rect2(end_region_x, tex_h - src_h, col_w, src_h), mod)

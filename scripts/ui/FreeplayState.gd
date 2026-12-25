extends MenuBase
## Port of V-Slice's modern Freeplay (funkin.ui.freeplay.FreeplayState + SongMenuItem, BackingCard /
## BoyfriendCard / PicoCard scripts, AnimateAtlasFreeplayDJ, LetterSort, AlbumRoll, DifficultyStars,
## FreeplayScore). Layout numbers come from the original source; data from data/players,
## data/ui/freeplay (styles + albums), level and song metadata. Mobile: tap / drag-scroll with flick,
## swipe left/right on the selected capsule = difficulty, long press = favourite, tap the DJ = switch
## character (V-Slice opens Character Select there; BF <-> Pico here).

const DJ_POS_MULTI := 0.44
const SONGS_POS_MULTI := 0.75
const DIFF_ORDER := ["easy", "normal", "hard", "erect", "nightmare"]
const LETTERS := ["#", "fav", "ALL", "A-B", "C-D", "E-H", "I-L", "M-N", "O-R", "S", "T", "U-Z"]
const FADE_IN_DELAY := 0.25
const IDLE_EGG_PERIOD := 60.0
const SWIPE_X := 60.0
const LONG_PRESS := 0.5

static var remembered_song := "tutorial"
static var remembered_diff := "normal"
static var remembered_char := "bf"
static var remembered_letter := 2

var W := 1280.0
var CUT := 0.0
var char_id := "bf"
var player := {}
var style := {}
var owned: Array = []
var all_songs: Array = []
var filtered: Array = []          # entries; index 0 = null (Random)
var capsules: Array = []
var cur := 0
var cur_f := 0.0
var cur_diff := "normal"
var diff_list: Array = []
var letter_sel := 2
var state := "intro"              # intro | idle | busy | exit

# layers
var card_layer: Node2D
var dj: FunkinSprite
var backing_image: FunkinSprite
var black_overlay: ColorRect
var diff_layer: Node2D
var capsule_layer: Node2D
var ui_layer: Node2D
var top_layer: Node2D

# card parts
var pink_back: FunkinSprite
var orange_back: Sprite2D
var also_orange: ColorRect
var card_glow: FunkinSprite
var confirm_glow: FunkinSprite
var confirm_glow2: FunkinSprite
var confirm_text_glow: FunkinSprite
var backing_text_yeah: FunkinSprite
var glow: FunkinSprite
var glow_dark: FunkinSprite
var card_extras: Array = []       # scrolling texts / backdrops shown after the intro
var pink_after_intro := Color("#FFD863")

# ui parts
var diff_sprites := {}
var diff_cur_spr: FunkinSprite
var sel_left: FunkinSprite
var sel_right: FunkinSprite
var score_digits: Array = []
var highscore_spr: FunkinSprite
var clear_box: FunkinSprite
var clear_digits: Array = []
var letters_group: Node2D
var letter_sprites: Array = []
var letter_seps: Array = []
var arrow_l: FunkinSprite
var arrow_r: FunkinSprite
var album_art: FunkinSprite
var album_title: FunkinSprite
var album_stars: FunkinSprite
var album_id := ""
var ext_album_wrap: Node2D
var ext_album_frame: ColorRect
var ext_album_spr: Sprite2D
var ext_panel: Control
var ext_opp_holder: Node2D
var ext_opp: Character = null
var ext_opp_id := ""
var ext_name_lbl: Label
var ext_len_lbl: Label
var ext_notes_lbl: Label
var _ext_token := 0
var _ext_beat_t := 0.0
var _ext_beat_idx := 0
var _ext_bpm := 100.0
var _ext_len_cache := {}
var _ext_notes_cache := {}
var _ext_chart_end_cache := {}
var overhang: ColorRect
var title_text: Label
var ost_text: Label
var hint_text: Label

var lerp_score := 0.0
var intended_score := 0
var lerp_completion := 0.0
var intended_completion := 0.0

# audio / beat
var preview: AudioStreamPlayer
var _preview_bpm := 102.0
var _preview_token := 0
var _preview_len := 0.0
var _last_beat := -1
var _preview_fading := false

# dj state
var dj_state := "intro"
var time_idling := 0.0
var seen_egg := false

# touch
var _t_down := false
var _t_start := Vector2.ZERO
var _t_last := Vector2.ZERO
var _t_time := 0.0
var _t_moved := 0.0
var _t_on_selected := false
var _t_on_capsules := false
var _t_dragging := false
var _t_handled := false
var _fling_v := 0.0
var _drag_samples: Array = []
var _highscore_t := 20.0

static var _font_5by7: Font

func setup(p: Dictionary) -> void:
	if p.has("difficulty"):
		remembered_diff = str(p["difficulty"])
	if p.has("song"):
		remembered_song = str(p["song"])
	if p.has("character"):
		remembered_char = str(p["character"])

# ================================================================== build
func _ready() -> void:
	DebugConsole.mark_menu_entered()
	W = vs().x
	CUT = maxf(0.0, W - 1280.0) / 1.5
	_font_5by7 = load("res://assets/fonts/5by7.ttf")
	char_id = remembered_char
	var pj = Paths.json(Paths.data("players/" + char_id + ".json"))
	if not (pj is Dictionary):
		char_id = "bf"
		pj = Paths.json(Paths.data("players/bf.json"))
	player = pj
	owned = player.get("ownedChars", [])
	_build_owner_map()
	var sj = Paths.json(Paths.data("ui/freeplay/styles/" + str(player.get("freeplayStyle", "bf")) + ".json"))
	style = sj if sj is Dictionary else {}
	cur_diff = remembered_diff
	letter_sel = remembered_letter
	_load_songs()

	card_layer = _layer()
	_build_card()
	_build_dj()
	_build_backing_image()
	diff_layer = _layer()
	capsule_layer = _layer()
	ui_layer = _layer()
	top_layer = _layer()
	_build_difficulty()
	_build_score()
	_build_letters()
	_build_album()
	_build_top()
	preview = AudioStreamPlayer.new()
	add_child(preview)
	add_back_button(top_layer)

	_generate_list(true)
	if dj == null:
		_on_dj_intro_done()

func _layer() -> Node2D:
	var n := Node2D.new()
	add_child(n)
	return n

static func _img(path: String, pos: Vector2) -> FunkinSprite:
	var s := FunkinSprite.image(Paths.image(path))
	s.position = pos
	return s

## flixel-animate draws a (non stage-matrix) atlas with its whole-timeline bounds starting at the sprite position.
static func _atlas_align(spr: FunkinSprite) -> void:
	var r := Rect2()
	var first := true
	for a in spr.anims.values():
		for f in a["frames"]:
			if not f.has("bounds") or (f["size"] as Vector2) == Vector2.ZERO:
				continue
			r = f["bounds"] if first else r.merge(f["bounds"])
			first = false
	spr.offset = r.position

## applyStageMatrix: the main symbol instance matrix (AN.STI) places the timeline on the stage.
static func _vec2(v) -> Vector2:
	if v is Array and v.size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	return Vector2.ZERO

static func _stage_offset(asset: String) -> Vector2:
	var j = Paths.json(Paths.image(asset, "") + "/Animation.json")
	if j is Dictionary:
		var an: Dictionary = j.get("AN", j.get("ANIMATION", {}))
		var sti: Dictionary = an.get("STI", an.get("StageInstance", {}))
		var si: Dictionary = sti.get("SI", sti.get("SYMBOL_Instance", {}))
		var mx: Array = si.get("MX", [])
		if mx.size() >= 6:
			return Vector2(float(mx[4]), float(mx[5]))
		var m3: Array = si.get("M3D", [])
		if m3.size() >= 14:
			return Vector2(float(m3[12]), float(m3[13]))
	return Vector2.ZERO

static func _blend(mode: int) -> Material:
	if mode == CanvasItemMaterial.BLEND_MODE_MUL:
		return HxShims.blend_material("multiply")
	var m := CanvasItemMaterial.new()
	m.blend_mode = mode
	return m

## PlayerRegistry.ownedCharacterIds: stage character id -> playable character id (every players/*.json, base + mods).
var _owner_of := {}

func _build_owner_map() -> void:
	_owner_of.clear()
	var ids := {}
	var da := DirAccess.open("res://assets/preload/data/players")
	if da:
		for f in da.get_files():
			if f.ends_with(".json"):
				ids[f.get_basename()] = true
	for k in Paths.mod_files_under("res://assets/preload/data/players"):
		var f: String = (k as String).get_file()
		if f.ends_with(".json"):
			ids[f.get_basename()] = true
	for pid in ids.keys():
		var pj = Paths.json(Paths.data("players/" + pid + ".json"))
		if pj is Dictionary:
			for c in pj.get("ownedChars", []):
				_owner_of[str(c)] = pid

## PlayableCharacter.shouldShowCharacter: owned by this player, or (showUnownedChars and owned by nobody).
func _should_show_character(id: String) -> bool:
	if owned.has(id):
		return true
	if bool(player.get("showUnownedChars", false)):
		return not _owner_of.has(id)
	return false

func _load_songs() -> void:
	all_songs.clear()
	var level_list: Array = []
	var listed := {}
	for l in LevelData.list_levels():
		var lv := LevelData.fetch(l)
		level_list.append([l, lv])
		for sid in lv["songs"]:
			listed[str(sid)] = true
	# Polymod prototype: mod songs that no level lists still get a capsule (V-Slice would hide them).
	var orphans: Array = []
	for sid in SongRegistry.list_mod_song_ids():
		if not listed.has(sid):
			orphans.append(sid)
	if not orphans.is_empty():
		level_list.append(["mods", {"songs": orphans, "capsuleTitle": "mods"}])
	for pair in level_list:
		var l: String = pair[0]
		var level: Dictionary = pair[1]
		for sid in level["songs"]:
			var song := SongRegistry.fetch(sid)
			if song == null:
				continue
			# Variations playable by this character (V-Slice getVariationsByCharacter) with audio in the build
			var vars: Array = []
			for v in song.playable_variations():
				var m := song.get_metadata(v)
				if m and _should_show_character(m.char_player):
					vars.append(v)
			if vars.is_empty():
				continue
			var diffs: Array = []
			var var_of := {}
			for v in vars:
				for d in song.list_difficulties(v):
					if not diffs.has(d):
						diffs.append(d)
						var_of[d] = v
			var meta := song.get_metadata(vars[0])
			var bpm := 100.0
			if meta.time_changes.size() > 0:
				bpm = meta.time_changes[0].bpm
			all_songs.append({
				"id": sid, "song": song, "level": l, "name": meta.song_name, "icon": meta.char_opponent,
				"bpm": bpm, "ratings": meta.ratings, "album": meta.album, "diffs": diffs, "var_of": var_of,
				"preview_start": meta.preview_start, "preview_end": meta.preview_end,
				"week_title": _week_title(l, level),
			})
	diff_list.clear()
	for d in DIFF_ORDER:
		for e in all_songs:
			if e["diffs"].has(d):
				diff_list.append(d)
				break
	for e in all_songs:
		for d in e["diffs"]:
			if not diff_list.has(d):
				diff_list.append(d)
	if diff_list.is_empty():
		diff_list = ["normal"]
	if not diff_list.has(cur_diff):
		cur_diff = "normal" if diff_list.has("normal") else diff_list[0]

## SongMenuItem.checkWeek: capsule title from the level id ("week1" -> "week 1", "weekend1" -> "weekend 1")
static func _week_title(level_id: String, level: Dictionary) -> String:
	if level.has("capsuleTitle"):
		return str(level["capsuleTitle"])
	var out := ""
	for i in level_id.length():
		var c := level_id[i]
		if i > 0:
			var p := level_id[i - 1]
			var p_digit := p.is_valid_int()
			var c_digit := c.is_valid_int()
			if p.to_lower() == p and c.to_lower() != c: out += " "
			elif not p_digit and c_digit: out += " "
			elif p_digit and not c_digit: out += " "
		out += c
	return out

# ------------------------------------------------------------------ backing card
func _build_card() -> void:
	var dj_x := CUT * DJ_POS_MULTI
	# BitmapUtil.scalePartByWidth(pinkBack, CUTOUT_WIDTH): the card gets CUTOUT_WIDTH wider on wide screens
	var card_w := 524.0 + CUT
	pink_back = _img("freeplay/pinkBack", Vector2(-card_w, 0))
	pink_back.scale.x = card_w / 524.0
	pink_back.tint = Color("#FFD4E9")
	card_layer.add_child(pink_back)
	create_tween().tween_property(pink_back, "position:x", 0.0, 0.6).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	# orangeBackShit, alpha-masked by the pink back (FlxSpriteUtil.alphaMaskFlxSprite)
	orange_back = Sprite2D.new()
	orange_back.texture = Paths.texture(Paths.image("freeplay/pinkBack"))
	orange_back.centered = false
	orange_back.region_enabled = true
	orange_back.region_rect = Rect2(84, 440, 524 - 84, 75)
	orange_back.position = Vector2(84, 440)
	orange_back.scale.x = card_w / 524.0
	var sm := ShaderMaterial.new()
	sm.shader = Shader.new()
	sm.shader.code = "shader_type canvas_item;\nuniform vec4 col : source_color;\nvoid fragment(){ COLOR = vec4(col.rgb, texture(TEXTURE, UV).a * col.a); }"
	sm.set_shader_parameter("col", Color("#FEDA00"))
	orange_back.material = sm
	orange_back.visible = false
	card_layer.add_child(orange_back)
	also_orange = ColorRect.new()
	also_orange.color = Color("#FFD400")
	also_orange.position = Vector2(0, 440)
	also_orange.size = Vector2(100, 75)
	also_orange.mouse_filter = Control.MOUSE_FILTER_IGNORE
	also_orange.visible = false
	card_layer.add_child(also_orange)

	confirm_glow2 = _img("freeplay/confirmGlow2", Vector2(dj_x - 30, 240))
	confirm_glow = _img("freeplay/confirmGlow", Vector2(dj_x - 30, 240))
	confirm_glow.material = _blend(CanvasItemMaterial.BLEND_MODE_ADD)
	confirm_text_glow = _img("freeplay/glowingText", Vector2(dj_x - 8, 115))
	confirm_text_glow.material = _blend(CanvasItemMaterial.BLEND_MODE_ADD)
	for s in [confirm_glow2, confirm_glow, confirm_text_glow]:
		s.visible = false
		card_layer.add_child(s)
	backing_text_yeah = FunkinSprite.new()
	backing_text_yeah.load_animate("freeplay/backing-text-yeah")
	backing_text_yeah.add_frames_anim("play", backing_text_yeah._animate.build_frames("", [], false), 24, false)
	backing_text_yeah.position = Vector2(dj_x - 320, 120)
	_atlas_align(backing_text_yeah)
	backing_text_yeah.visible = false
	card_layer.add_child(backing_text_yeah)

	var t1 := str(player.get("freeplayDJ", {}).get("text1", "BOYFRIEND"))
	var t2 := str(player.get("freeplayDJ", {}).get("text2", ""))
	var t3 := str(player.get("freeplayDJ", {}).get("text3", ""))
	if char_id == "pico":
		pink_after_intro = Color("#98A2F3")
		var lower := Paths.texture(Paths.image("freeplay/backingCards/pico/lowerLoop"))
		var b1 := _backdrop(lower, Vector2(0, 200), 20, 110, true)
		b1.modulate.a = 0.39
		_backdrop(lower, Vector2(0, 406), 20, -110, false)
		var blue := _img("freeplay/backingCards/pico/blueBar", Vector2(0, 239))
		blue.material = _blend(CanvasItemMaterial.BLEND_MODE_MUL)
		blue.modulate.a = 0.4
		card_layer.add_child(blue)
		card_extras.append(blue)
		var top_atlas := SparrowAtlas.get_atlas(Paths.image("freeplay/backingCards/pico/topLoop", ".png"), Paths.image("freeplay/backingCards/pico/topLoop", ".xml"))
		var fr: Array = top_atlas.get_prefix_frames("base", [])
		if not fr.is_empty():
			var c: Array = fr[0]["cmds"][0]
			var at := AtlasTexture.new()
			at.atlas = c[0]
			at.region = c[1]
			_backdrop(at, Vector2(0, 80), 20, -220, false)
		_backdrop(Paths.texture(Paths.image("freeplay/backingCards/pico/middleLoop")), Vector2(0, 346), 15, 220, false)
		glow_dark = _img("freeplay/backingCards/pico/glow", Vector2(dj_x - 300, 330))
		glow = _img("freeplay/backingCards/pico/glow", Vector2(dj_x - 300, 330))
	else:
		_scroll(t2, Vector2(0, 160), W, true, 43, Color("#FFF383"), 6.8)
		_scroll(t1, Vector2(0, 220), W / 2.0, false, 60, Color("#FF9963"), -3.8)
		_scroll(t3, Vector2(0, 285), W / 2.0, true, 43, Color.WHITE, 3.5)
		_scroll(t1, Vector2(0, 335), W / 2.0, false, 60, Color("#FF9963"), -3.8)
		_scroll(t2, Vector2(0, 397), W, true, 43, Color("#FFF383"), 6.8)
		_scroll(t1, Vector2(0, 450), W / 2.0, false, 60, Color("#FEA400"), -3.8)
		glow_dark = _img("freeplay/beatglow", Vector2(dj_x - 300, 330))
		glow = _img("freeplay/beatglow", Vector2(dj_x - 300, 330))
	glow_dark.material = _blend(CanvasItemMaterial.BLEND_MODE_MUL)
	glow.material = _blend(CanvasItemMaterial.BLEND_MODE_ADD)
	for s in [glow_dark, glow]:
		s.visible = false
		card_layer.add_child(s)
	card_glow = _img("freeplay/cardGlow", Vector2(-30, -30))
	card_glow.set_meta("sx", (538.0 + CUT) / 538.0)
	card_glow.material = _blend(CanvasItemMaterial.BLEND_MODE_ADD)
	card_glow.visible = false
	card_layer.add_child(card_glow)

func _scroll(t: String, pos: Vector2, w: float, bold: bool, size: int, col: Color, speed: float) -> void:
	var s := FPScrollText.new().setup(t, w, bold, size)
	s.position = pos
	s.color = col
	s.speed = speed
	s.visible = false
	card_layer.add_child(s)
	card_extras.append(s)

func _backdrop(tex: Texture2D, pos: Vector2, spacing: float, vel: float, flip: bool) -> FPBackdrop:
	var b := FPBackdrop.new()
	b.tex = tex
	b.position = pos
	b.spacing = spacing
	b.velocity_x = vel
	b.flip = flip
	b.view_w = W
	b.visible = false
	card_layer.add_child(b)
	card_extras.append(b)
	return b

func _card_intro_done() -> void:
	pink_back.tint = pink_after_intro
	orange_back.visible = char_id != "pico"
	also_orange.visible = char_id != "pico"
	for e in card_extras:
		e.visible = true
	glow.visible = true
	glow_dark.visible = true
	_card_glow_pulse(0.45)

func _card_glow_pulse(dur: float) -> void:
	card_glow.visible = true
	card_glow.modulate.a = 1.0
	var tw := create_tween().set_parallel()
	tw.tween_property(card_glow, "modulate:a", 0.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var sx: float = card_glow.get_meta("sx", 1.0)
	var apply := func(v: float):
		card_glow.scale = Vector2(sx * v, v)
		card_glow.position = Vector2(-30, -30) + Vector2(538.0 * sx, 768.0) * (1.0 - v) / 2.0
	apply.call(1.0)
	tw.tween_method(apply, 1.0, 1.2, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _card_confirm() -> void:
	var tw := create_tween()
	tw.tween_method(func(c: Color): pink_back.tint = c, Color("#FFD0D5"), Color("#171831"), 0.33).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	orange_back.visible = false
	also_orange.visible = false
	for e in card_extras:
		e.visible = false
	glow.visible = false
	glow_dark.visible = false
	confirm_glow.visible = true
	confirm_glow2.visible = true
	confirm_glow.modulate.a = 0.0
	confirm_glow2.modulate.a = 0.0
	backing_text_yeah.visible = true
	backing_text_yeah.play("play", true)
	_tween_color(backing_image, Color("#A8A8A8"), Color("#646464"), 0.5)
	var t2 := create_tween()
	t2.tween_property(confirm_glow2, "modulate:a", 0.5, 0.33).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t2.tween_callback(func():
		confirm_glow2.modulate.a = 0.6
		confirm_glow.modulate.a = 1.0
		confirm_text_glow.visible = true
		confirm_text_glow.modulate.a = 1.0
		create_tween().tween_property(confirm_text_glow, "modulate:a", 0.4, 0.5)
		create_tween().tween_property(confirm_glow, "modulate:a", 0.0, 0.5)
		_tween_color(backing_image, Color("#CDCDCD"), Color("#555555"), 2.0, Tween.TRANS_EXPO))

func _tween_color(s: FunkinSprite, a: Color, b: Color, dur: float, trans := Tween.TRANS_LINEAR) -> void:
	create_tween().tween_method(func(c: Color): s.tint = c, a, b, dur).set_trans(trans).set_ease(Tween.EASE_OUT)

func _beat_hit(beat: int) -> void:
	if ext_opp != null and is_instance_valid(ext_opp):
		var de := maxi(1, int(round(ext_opp.dance_every)))
		if beat % de == 0:
			ext_opp.dance(false)
	var freq: int = [1, 2, 4, 8][clampi(int(floor(_preview_bpm / 140.0)), 0, 3)]
	if beat % freq != 0 or not glow.visible:
		return
	glow.modulate.a = 0.8
	create_tween().tween_property(glow, "modulate:a", 0.0, 16.0 / 24.0).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	glow_dark.modulate.a = 0.0
	create_tween().tween_property(glow_dark, "modulate:a", 1.0 if char_id == "pico" else 0.6, 18.0 / 24.0).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)

# ------------------------------------------------------------------ DJ
func _build_dj() -> void:
	var d: Dictionary = player.get("freeplayDJ", {})
	if d.is_empty():
		return
	var asset := str(d.get("assetPath", "freeplay/freeplay-boyfriend"))
	dj = FunkinSprite.new()
	dj.load_animate(asset)
	var is_sparrow := false
	if dj._animate == null:
		if Paths.exists(Paths.image(asset, ".xml")):
			dj.load_sparrow(asset)
			is_sparrow = dj._sparrow != null
		if not is_sparrow:
			dj = null
			return
	# V-Slice BaseFreeplayDJ.resetPosition / applyAnimationOffset:
	#  useAnimatePosition / applyStageMatrix: x = CUT*DJ_POS_MULTI, y = 0, stage matrix applied, offset = anim offsets.
	#  otherwise: x = CUT*DJ_POS_MULTI + 640, y = 366 with offset = (x,y) - globalOffsets - animOffsets - (CUT*DJ_POS_MULTI, 0),
	#  i.e. the bounds-aligned sprite is drawn at (CUT*DJ_POS_MULTI, 0) + globalOffsets + animOffsets.
	var stage_mode := (not is_sparrow) and (bool(d.get("useAnimatePosition", false)) or bool(d.get("applyStageMatrix", false)))
	var go := _vec2(d.get("offsets", null))
	if not is_sparrow:
		dj.flx_label_shift = not stage_mode
	for a in d.get("animations", []):
		var nm := str(a["name"])
		if nm in ["intro", "idle", "confirm", "idleEasterEgg"]:
			var ao := _vec2(a.get("offsets", null))
			if is_sparrow:
				dj.add_by_prefix(nm, str(a["prefix"]), float(a.get("frameRate", 24.0)), nm == "idle", a.get("frameIndices", []), -ao)
			else:
				var prefer_sym := str(a.get("animType", "")).to_lower() == "symbol"
				var fr: Array = dj._animate.build_frames(str(a["prefix"]), a.get("frameIndices", []), prefer_sym, stage_mode)
				if not fr.is_empty():
					dj.add_frames_anim(nm, fr, dj._animate.framerate, nm == "idle", ao if stage_mode else -ao)
	if stage_mode:
		dj.position = Vector2(CUT * DJ_POS_MULTI, 0)
		dj.offset = -_stage_offset(asset)
	else:
		dj.position = Vector2(CUT * DJ_POS_MULTI, 0) + go
	add_child(dj)
	dj.animation_finished.connect(_on_dj_anim_finished)
	if dj.has_anim("intro"):
		dj.play("intro", true)
	else:
		dj_state = "idle"
		dj.play("idle", true)
		call_deferred("_on_dj_intro_done")

func _on_dj_anim_finished(n: String) -> void:
	match n:
		"intro":
			dj_state = "idle"
			dj.play("idle", true)
			_on_dj_intro_done()
		"idleEasterEgg":
			dj_state = "idle"
			dj.play("idle", true)

func _dj_process(delta: float) -> void:
	if dj == null:
		return
	if dj_state == "idle":
		time_idling += delta
		if time_idling >= IDLE_EGG_PERIOD and not seen_egg and dj.has_anim("idleEasterEgg") and dj.cur_anim_name == "idle":
			seen_egg = true
			dj_state = "egg"
			dj.play("idleEasterEgg", true)

func _dj_action() -> void:
	time_idling = 0.0
	seen_egg = false

func _dj_rect() -> Rect2:
	return Rect2(CUT * DJ_POS_MULTI, 320, 400, 400)

# ------------------------------------------------------------------ backing image (angle masked)
func _build_backing_image() -> void:
	var bg := str(style.get("bgAsset", "freeplay/freeplayBGweek1-bf"))
	backing_image = _img(bg, Vector2((524.0 + CUT) * 0.74, 0))
	var fs := backing_image.frame_size()
	# setGraphicSize(0, height + 1); also cover the full width on wide screens
	var sc := maxf(721.0 / maxf(1.0, fs.y), (W - backing_image.position.x + 2.0) / maxf(1.0, fs.x))
	backing_image.scale = Vector2(sc, sc)
	var sm := ShaderMaterial.new()
	sm.shader = Shader.new()
	# AngleMask (endPosition 90 px of the texture width): cuts the left edge diagonally
	sm.shader.code = "shader_type canvas_item;\nuniform float end_frac = 0.11;\nvoid fragment(){ if (UV.x < UV.y * end_frac) COLOR.a = 0.0; }"
	sm.set_shader_parameter("end_frac", 90.0 / maxf(1.0, fs.x))
	backing_image.material = sm
	backing_image.tint = Color.BLACK
	backing_image.visible = false
	add_child(backing_image)
	black_overlay = ColorRect.new()
	black_overlay.color = Color.BLACK
	black_overlay.size = fs * sc
	black_overlay.position = Vector2(W, 0)
	black_overlay.material = sm
	black_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black_overlay)
	create_tween().tween_property(black_overlay, "position:x", backing_image.position.x, 0.7).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)

# ------------------------------------------------------------------ difficulty
func _diff_sprite(d: String) -> FunkinSprite:
	if diff_sprites.has(d):
		return diff_sprites[d]
	var asset := d
	while not Paths.exists(Paths.image("freeplay/freeplay" + asset)):
		var parts := asset.split("-")
		parts.remove_at(parts.size() - 1)
		if parts.is_empty():
			break
		asset = "-".join(parts)
	var s := FunkinSprite.new()
	if Paths.exists(Paths.image("freeplay/freeplay" + asset, ".xml")):
		s.load_sparrow("freeplay/freeplay" + asset)
		s.add_by_prefix("idle", "idle0", 24, true)
		s.play("idle")
	elif Paths.exists(Paths.image("freeplay/freeplay" + asset)):
		s.load_image(Paths.image("freeplay/freeplay" + asset))
	else:
		var l := MenuBase.make_label(d.to_upper(), 44, Color("#FFF033"))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size = Vector2(220, 64)
		l.position = Vector2(0, 12)
		s.add_child(l)
	s.visible = false
	s.position = Vector2(-300, 80)
	diff_layer.add_child(s)
	diff_sprites[d] = s
	return s

func _build_difficulty() -> void:
	var sel_asset := str(style.get("selectorAsset", "freeplay/freeplaySelector"))
	sel_left = FunkinSprite.sparrow(sel_asset, [["shine", "arrow pointer loop", true]])
	sel_left.position = Vector2(CUT * DJ_POS_MULTI + 20, 70)
	sel_right = FunkinSprite.sparrow(sel_asset, [["shine", "arrow pointer loop", true]])
	sel_right.position = Vector2(CUT * DJ_POS_MULTI + 325, 70)
	sel_right.flip_x = true
	for s in [sel_left, sel_right]:
		s.visible = false
		diff_layer.add_child(s)
	diff_cur_spr = _diff_sprite(cur_diff)

func _selector_press(s: FunkinSprite) -> void:
	# DifficultySelector.moveShitDown: squash to 0.5, white, for 2 frames (save base BEFORE scaling!)
	if not s.has_meta("base"):
		s.set_meta("base", s.position)
	FreeplayCapsule.center_scale(s, Vector2(49, 90), s.get_meta("base"), Vector2(0.5, 0.5))
	s.modulate = Color(3, 3, 3)
	get_tree().create_timer(2.0 / 24.0).timeout.connect(func():
		if is_instance_valid(s):
			s.scale = Vector2.ONE
			s.position = s.get_meta("base")
			s.modulate = Color.WHITE)

func _change_diff(change: int, swipe_anim := false) -> void:
	if change == 0:
		return
	_dj_action()
	var old := diff_cur_spr
	var idx := diff_list.find(cur_diff)
	if idx < 0:
		idx = maxi(0, diff_list.find("normal"))
	idx = wrapi(idx + change, 0, diff_list.size())
	cur_diff = diff_list[idx]
	remembered_diff = cur_diff
	GlobalAudio.sfx("scrollMenu", 0.4)
	Haptics.vibrate(0.01, 0.5)
	_selector_press(sel_right if change > 0 else sel_left)
	var base_x := CUT * DJ_POS_MULTI
	if old:
		var ox := (-320.0 if change > 0 else 500.0) + base_x
		var tw := create_tween()
		tw.tween_property(old, "position:x", ox, 0.2).set_trans(Tween.TRANS_CIRC).set_ease(Tween.EASE_IN_OUT)
		tw.tween_callback(func(): old.visible = false)
	diff_cur_spr = _diff_sprite(cur_diff)
	diff_cur_spr.visible = true
	diff_cur_spr.position = Vector2((500.0 if change > 0 else -320.0) + base_x, 80)
	diff_cur_spr.modulate.a = 0.5
	get_tree().create_timer(1.0 / 24.0).timeout.connect(func(): diff_cur_spr.modulate.a = 1.0)
	create_tween().tween_property(diff_cur_spr, "position:x", 90.0 + base_x, 0.2).set_trans(Tween.TRANS_CIRC).set_ease(Tween.EASE_IN_OUT)
	if swipe_anim and cur < capsules.size():
		var c: FreeplayCapsule = capsules[cur]
		var mv := 15.0 if change > 0 else -15.0
		c.position.x -= mv
	var keep_id := ""
	if cur < filtered.size() and filtered[cur] != null:
		keep_id = filtered[cur]["id"]
	remembered_song = keep_id if keep_id != "" else remembered_song
	_generate_list(true, true)

# ------------------------------------------------------------------ score / clear %
func _build_score() -> void:
	var nums := str(style.get("numbersAsset", "digital_numbers"))
	highscore_spr = FunkinSprite.sparrow("freeplay/highscore", [["highscore", "highscore small instance 1", false]])
	highscore_spr.position = Vector2(W - 630, 74)
	highscore_spr.scale = Vector2(0.88, 0.88)
	highscore_spr.play("highscore", true, 999)
	ui_layer.add_child(highscore_spr)
	for i in 7:
		var n := FunkinSprite.new()
		n.load_sparrow(nums)
		for j in 10:
			n.add_by_prefix(FreeplayCapsule.NUM_NAMES[j], FreeplayCapsule.NUM_NAMES[j] + " DIGITAL", 24, false)
		n.scale = Vector2(0.38, 0.38)
		n.set_meta("base", Vector2(W - 425 + 41 * i, 62))
		n.position = n.get_meta("base")
		n.play("ZERO")
		ui_layer.add_child(n)
		score_digits.append(n)
	clear_box = _img("freeplay/clearBox", Vector2(W - 122, 65))
	ui_layer.add_child(clear_box)
	for i in 3:
		var d := FunkinSprite.new()
		d.load_sparrow("fonts/freeplay-clear")
		for j in 10:
			d.add_by_prefix(str(j), str(j), 24, false)
		ui_layer.add_child(d)
		clear_digits.append(d)
	for s in [highscore_spr, clear_box] + score_digits + clear_digits:
		s.visible = false

func _update_score_display() -> void:
	var v := clampi(int(lerp_score), 0, 9999999)
	for i in range(6, -1, -1):
		var d := v % 10
		v = v / 10
		var n: FunkinSprite = score_digits[i]
		var nm: String = FreeplayCapsule.NUM_NAMES[d]
		if n.cur_anim_name != nm:
			n.play(nm, true)
			n.position = (n.get_meta("base") as Vector2) + Vector2(15 * 0.4 if d == 1 else 0.0, 0)
	var txt := str(clampi(int(floor(lerp_completion * 100.0)), 0, 100))
	var off: float = {3: 10.0, 2: 0.0, 1: -24.0}.get(txt.length(), 0.0)
	var x := W - 102 - off
	for i in 3:
		var c: FunkinSprite = clear_digits[i]
		if i < txt.length():
			c.visible = clear_box.visible
			c.play(txt[i], true)
			c.position = Vector2(x, 87)
			x += c.frame_size().x
		else:
			c.visible = false

# ------------------------------------------------------------------ letters
func _build_letters() -> void:
	letters_group = Node2D.new()
	# Filter bar sits on the left directly under the difficulty selector (< NORM >), clear of the capsules
	letters_group.position = Vector2(CUT * DJ_POS_MULTI + 34, 178)
	letters_group.scale = Vector2(0.8, 0.8)
	letters_group.visible = false
	ui_layer.add_child(letters_group)
	for i in 5:
		if i == 4:
			break
		var sep := _img("freeplay/seperator", Vector2(i * 80 + 60, 20))
		sep.tint = Color.WHITE.darkened(maxf(absf(i - 2) / 6.0, 0.01))
		letters_group.add_child(sep)
		letter_seps.append(sep)
	arrow_l = _img("freeplay/miniArrow", Vector2(-20, 15))
	arrow_l.flip_x = true
	arrow_r = _img("freeplay/miniArrow", Vector2(380, 15))
	letters_group.add_child(arrow_l)
	letters_group.add_child(arrow_r)
	for i in 5:
		var l := FunkinSprite.new()
		l.load_animate("freeplay/sortedLetters")
		letters_group.add_child(l)
		letter_sprites.append(l)
	_refresh_letters()

func _letter_anim(i: int) -> String:
	var n: String = LETTERS[i].replace("-", "")
	return {"IL": "IL move", "S": "S move", "T": "T move"}.get(n, n + " move")

func _refresh_letters() -> void:
	for i in 5:
		var li := wrapi(letter_sel - 2 + i, 0, LETTERS.size())
		var l: FunkinSprite = letter_sprites[i]
		var an := _letter_anim(li)
		if not l.has_anim(an) and l._animate:
			var fr: Array = l._animate.build_frames(an, [], true)
			if fr.is_empty():
				fr = l._animate.build_frames(LETTERS[li].replace("-", ""), [], true)
			if not fr.is_empty():
				l.add_frames_anim(an, fr, 24, true)
		l.play(an, true)
		l.anim_paused = i != 2
		var sc := 1.0 if i == 2 else 0.8
		l.scale = Vector2(sc, sc)
		# FreeplayLetter: x = i*80 + 50, y = 50, drawn at -50/-60 (getScreenPosition)
		# symbols are drawn around their (0,0) (bounds about -58..0): centre each letter at (i*80+27, 28)
		l.position = Vector2(i * 80 + 55, 59)
		l.tint = Color.WHITE.darkened(maxf(absf(i - 2) / 6.0, 0.01))

func _change_letter(d: int) -> void:
	letter_sel = wrapi(letter_sel + d, 0, LETTERS.size())
	remembered_letter = letter_sel
	GlobalAudio.sfx("scrollMenu", 0.4)
	var arr := arrow_r if d > 0 else arrow_l
	arr.offset.x = 3.0 * (1 if d > 0 else -1)
	get_tree().create_timer(2.0 / 24.0).timeout.connect(func(): arr.offset.x = 0.0)
	_refresh_letters()
	var keep_id := ""
	if cur < filtered.size() and filtered[cur] != null:
		keep_id = filtered[cur]["id"]
	remembered_song = keep_id
	_generate_list(true, false, true)

# ------------------------------------------------------------------ album roll
func _build_album() -> void:
	album_art = FunkinSprite.new()
	album_art.load_animate("freeplay/albumRoll/freeplayAlbum")
	if album_art._animate:
		for lab in ["intro", "switch", "idle"]:
			var fr: Array = album_art._animate.build_frames(lab, [], false)
			if not fr.is_empty():
				album_art.add_frames_anim(lab, fr, 24, lab == "idle")
	_atlas_align(album_art)
	album_art.animation_finished.connect(func(n: String):
		if n != "idle": album_art.play("idle", true))
	album_art.position = Vector2(W - 360, 220)
	album_art.visible = false
	ui_layer.add_child(album_art)
	album_stars = FunkinSprite.new()
	album_stars.load_animate("freeplay/freeplayStars")
	album_stars.position = Vector2(W - 330, 209)
	album_stars.visible = false
	ui_layer.add_child(album_stars)
	album_title = FunkinSprite.new()
	album_title.visible = false
	ui_layer.add_child(album_title)
	if Save.extended_freeplay:
		_build_extended_freeplay()

func _build_extended_freeplay() -> void:
	ext_album_wrap = Node2D.new()
	ext_album_wrap.position = Vector2(W - 205.0, 250.0)
	ext_album_wrap.rotation = 0.0
	ext_album_wrap.visible = false
	ui_layer.add_child(ext_album_wrap)
	ui_layer.move_child(ext_album_wrap, album_stars.get_index())
	ext_album_frame = ColorRect.new()
	ext_album_frame.color = Color(0.0, 0.0, 0.0, 0.72)
	ext_album_frame.size = Vector2(218.0, 218.0)
	ext_album_frame.position = Vector2(-109.0, -109.0)
	ext_album_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ext_album_wrap.add_child(ext_album_frame)
	ext_album_spr = Sprite2D.new()
	ext_album_spr.centered = true
	ext_album_spr.rotation = 0.0
	ext_album_wrap.add_child(ext_album_spr)
	album_stars.position = Vector2(W - 318.0, 152.0)
	album_stars.scale = Vector2(0.82, 0.82)
	album_stars.rotation_degrees = -10.3

	ext_panel = Control.new()
	ext_panel.position = Vector2(W - 370.0, 370.0)
	ext_panel.size = Vector2(330.0, 330.0)
	ext_panel.clip_contents = true
	ext_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ext_panel.visible = false
	ui_layer.add_child(ext_panel)

	var bg := ColorRect.new()
	bg.color = Color(0.0, 0.0, 0.0, 0.30)
	bg.size = ext_panel.size
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ext_panel.add_child(bg)

	ext_opp_holder = Node2D.new()
	ext_panel.add_child(ext_opp_holder)

	ext_name_lbl = MenuBase.make_label("", 28)
	ext_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ext_name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ext_name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ext_name_lbl.clip_text = true
	ext_name_lbl.position = Vector2(12.0, 18.0)
	ext_name_lbl.size = Vector2(306.0, 76.0)
	ext_name_lbl.add_theme_constant_override("outline_size", 6)
	ext_name_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	ext_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ext_panel.add_child(ext_name_lbl)

	ext_len_lbl = MenuBase.make_label("", 22)
	ext_len_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ext_len_lbl.position = Vector2(12.0, 108.0)
	ext_len_lbl.size = Vector2(306.0, 34.0)
	ext_len_lbl.add_theme_constant_override("outline_size", 5)
	ext_len_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	ext_len_lbl.add_theme_color_override("font_color", Color("#F2F6FF"))
	ext_len_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ext_panel.add_child(ext_len_lbl)

	ext_notes_lbl = MenuBase.make_label("", 22)
	ext_notes_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ext_notes_lbl.position = Vector2(12.0, 148.0)
	ext_notes_lbl.size = Vector2(306.0, 34.0)
	ext_notes_lbl.add_theme_constant_override("outline_size", 5)
	ext_notes_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	ext_notes_lbl.add_theme_color_override("font_color", Color("#FFE98A"))
	ext_notes_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ext_panel.add_child(ext_notes_lbl)

func _set_album(id: String, intro := false) -> void:
	if id == album_id and not intro:
		return
	album_id = id
	if Save.extended_freeplay and ext_album_wrap != null:
		album_art.visible = false
		album_title.visible = false
		if id == "":
			ext_album_wrap.visible = false
			album_stars.visible = false
			return
		var ej = Paths.json(Paths.data("ui/freeplay/albums/" + id + ".json"))
		if not (ej is Dictionary):
			ext_album_wrap.visible = false
			album_stars.visible = false
			return
		var tex := Paths.texture(Paths.image(str(ej.get("albumArtAsset", ""))))
		if tex == null:
			ext_album_wrap.visible = false
			album_stars.visible = false
			return
		ext_album_spr.texture = tex
		Paths.evict_unreferenced_textures()
		var tsz := tex.get_size()
		var sc := 210.0 / maxf(1.0, maxf(tsz.x, tsz.y))
		ext_album_spr.scale = Vector2(sc, sc)
		ext_album_frame.size = tsz * sc + Vector2(8.0, 8.0)
		ext_album_frame.position = -ext_album_frame.size * 0.5
		ext_album_wrap.rotation = 0.0
		ext_album_wrap.visible = true
		album_stars.visible = true
		ext_album_wrap.scale = Vector2(0.92, 0.92)
		create_tween().tween_property(ext_album_wrap, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		return
	if id == "":
		album_art.visible = false
		album_title.visible = false
		album_stars.visible = false
		return
	var j = Paths.json(Paths.data("ui/freeplay/albums/" + id + ".json"))
	if not (j is Dictionary):
		album_art.visible = false
		album_title.visible = false
		return
	album_art.tex_override = Paths.texture(Paths.image(str(j.get("albumArtAsset", ""))))
	album_art.visible = true
	album_art.play("intro" if intro else "switch", true)
	album_title.anims.clear()
	album_title.cur_anim = {}
	album_title.load_sparrow(str(j.get("albumTitleAsset", "")))
	Paths.evict_unreferenced_textures()
	album_title.add_by_prefix("idle", "idle0", 24, true)
	album_title.add_by_prefix("switch", "switch0", 24, false)
	if not album_title.animation_finished.is_connected(_on_title_finished):
		album_title.animation_finished.connect(_on_title_finished)
	var o: Array = j.get("albumTitleOffsets", [0, 0])
	album_title.position = Vector2(W - 355 + float(o[0]), 500 + float(o[1]))
	if intro:
		album_title.visible = false
		album_stars.visible = false
		get_tree().create_timer(0.75).timeout.connect(func():
			if album_id != "":
				album_title.visible = true
				album_stars.visible = true
				album_title.play("switch", true))
	else:
		album_title.visible = true
		album_stars.visible = true
		album_title.play("switch", true)

func _on_title_finished(n: String) -> void:
	if n == "switch":
		album_title.play("idle", true)

## DifficultyStars: the main timeline holds 100 frames per star count (0 = 1 star ... 15 = no star)
func _set_stars(rating: int) -> void:
	if album_stars._animate == null:
		return
	var cd := 15 if rating <= 0 else clampi(rating, 1, 15) - 1
	var nm := "stars%d" % cd
	if not album_stars.has_anim(nm):
		var idx: Array = []
		if cd == 15:
			idx = [1500]
		else:
			for i in 100:
				idx.append(cd * 100 + i)
		var fr: Array = album_stars._animate.build_frames("", idx, false)
		if fr.is_empty():
			return
		album_stars.add_frames_anim(nm, fr, 24, cd != 15)
		if not album_stars.has_meta("aligned"):
			# whole-timeline bounds: use the full-stars segment once
			var all: Array = album_stars._animate.build_frames("", [0, 50, 1400], false)
			var r := Rect2()
			for i in all.size():
				r = all[i]["bounds"] if i == 0 else r.merge(all[i]["bounds"])
			album_stars.offset = r.position
			album_stars.set_meta("aligned", true)
	album_stars.play(nm, album_stars.cur_anim_name != nm)

# ------------------------------------------------------------------ top bar
func _build_top() -> void:
	overhang = ColorRect.new()
	overhang.color = Color.BLACK
	overhang.size = Vector2(W, 164)
	overhang.position = Vector2(0, -164)
	overhang.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_layer.add_child(overhang)
	create_tween().tween_property(overhang, "position:y", -100.0, 0.3).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	title_text = MenuBase.make_label("FREEPLAY", 48)
	title_text.position = Vector2(maxf(safe_rect().position.x, 8.0), 8)
	title_text.add_theme_color_override("font_outline_color", Color.WHITE)
	title_text.add_theme_constant_override("outline_size", 2)
	title_text.visible = false
	top_layer.add_child(title_text)
	ost_text = MenuBase.make_label("OFFICIAL OST", 48)
	ost_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ost_text.size = Vector2(W - 16 - maxf(0.0, W - safe_rect().end.x), 56)
	ost_text.position = Vector2(8, 8)
	ost_text.add_theme_color_override("font_outline_color", Color.WHITE)
	ost_text.add_theme_constant_override("outline_size", 2)
	ost_text.visible = false
	top_layer.add_child(ost_text)
	hint_text = Label.new()
	hint_text.add_theme_font_override("font", _font_5by7)
	hint_text.add_theme_font_size_override("font_size", 24)
	hint_text.add_theme_color_override("font_color", Color("#5F5F5F"))
	hint_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_text.size = Vector2(W, 30)
	hint_text.position = Vector2(0, 22)
	hint_text.text = ("Tap the DJ to switch character" if Save.use_touch() else "[Tab] Switch character")
	hint_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_layer.add_child(hint_text)

# ================================================================== intro done
func _on_dj_intro_done() -> void:
	if state != "intro":
		return
	state = "idle"
	backing_image.visible = true
	var tw := create_tween()
	tw.tween_method(func(c: Color): backing_image.tint = c, Color.BLACK, Color.WHITE, 0.6).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): black_overlay.visible = false)
	_card_intro_done()
	var base_x := CUT * DJ_POS_MULTI
	diff_cur_spr.visible = true
	diff_cur_spr.position = Vector2(-300, 80)
	create_tween().tween_property(diff_cur_spr, "position:x", base_x + 90, 0.6).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	sel_left.visible = true
	sel_right.visible = true
	letters_group.visible = true
	_hx_open_freeplay()
	get_tree().create_timer(1.0 / 24.0).timeout.connect(func():
		for s in [highscore_spr, clear_box, title_text, ost_text] + score_digits:
			s.visible = true
		_update_score_display())
	var e = filtered[cur] if cur < filtered.size() else null
	if e != null and str(e["album"]) != "":
		_set_album(str(e["album"]), true)
	_select(0, false)

# ================================================================== song list
func _generate_list(force_jump: bool, no_jump := false, letter_change := false) -> void:
	var list: Array = []
	var letter: String = LETTERS[letter_sel]
	for e in all_songs:
		if not e["diffs"].has(cur_diff):
			continue
		match letter:
			"ALL":
				pass
			"fav":
				if not Save.is_favorite(e["id"]):
					continue
			_:
				var rx := RegEx.new()
				rx.compile("(?i)^[" + ("0-9" if letter == "#" else letter) + "]")
				if rx.search(str(e["name"])) == null:
					continue
		list.append(e)
	if letter != "ALL" and letter != "fav":
		list.sort_custom(func(a, b): return str(a["name"]).naturalnocasecmp_to(str(b["name"])) < 0)
	filtered = [null] + list
	for c in capsules:
		c.queue_free()
	capsules.clear()
	cur = 0
	for i in filtered.size():
		if filtered[i] != null and filtered[i]["id"] == remembered_song:
			cur = i
	if letter_change and cur == 0 and filtered.size() > 1:
		cur = 1
	cur_f = cur
	var cap_asset := str(style.get("capsuleAsset", "freeplay/freeplayCapsule/capsule/freeplayCapsule"))
	var colors: Array = style.get("capsuleTextColors", ["#00ccff"])
	for i in filtered.size():
		var c := FreeplayCapsule.new()
		c.view_w = W
		c.cutout = CUT
		capsule_layer.add_child(c)
		c.build(cap_asset, colors)
		c.init_data(filtered[i], i, cur_diff)
		c.cur_selected = cur
		c.position = Vector2(W, c.intended_y(i - cur) + 10)
		c.target = c.position
		c.visible = false
		capsules.append(c)
	_layout_capsules()
	for c in capsules:
		if state == "intro" and not force_jump:
			c.init_jump_in(false)
		elif no_jump:
			c.force_position()
		else:
			c.init_jump_in(true)
	if state != "intro":
		_select(0, false)

func _layout_capsules() -> void:
	for i in capsules.size():
		var c: FreeplayCapsule = capsules[i]
		var ci := i - cur
		var y_off := 0.0
		if ci < 0: y_off += 50.0
		elif ci > 4: y_off -= 10.0
		c.cur_selected = cur
		c.target = Vector2(c.intended_x(ci) + CUT * SONGS_POS_MULTI, c.intended_y(ci) - y_off)
		if i < cur:
			c.target.y -= 100.0
		c.set_selected(i == cur)

func _layout_capsules_float() -> void:
	for i in capsules.size():
		var c: FreeplayCapsule = capsules[i]
		var ci := i - cur_f
		c.target = Vector2(c.intended_x(ci) + CUT * SONGS_POS_MULTI, c.intended_y(ci))
		if i + 0.5 < cur_f:
			c.target.y -= 100.0
		c.set_selected(i == int(round(cur_f)))

func _select(change: int, sound := true) -> void:
	var prev := cur
	cur = wrapi(cur + change, 0, maxi(1, capsules.size()))
	cur_f = cur
	if sound and cur != prev:
		GlobalAudio.sfx("scrollMenu", 0.4)
		Haptics.vibrate(0.01, 0.5)
	var e = filtered[cur] if cur < filtered.size() else null
	if e != null:
		remembered_song = e["id"]
		intended_score = Save.get_song_score(e["id"], cur_diff, e.get("var_of", {}).get(cur_diff, "default"))
		intended_completion = Save.tally_completion(Save.get_song_tallies(e["id"], cur_diff, e.get("var_of", {}).get(cur_diff, "default")))
		if state != "intro":
			_set_album(str(e["album"]))
		_set_stars(int(e["ratings"].get(cur_diff, 0)))
	else:
		intended_score = 0
		intended_completion = 0.0
		_set_album("")
	_layout_capsules()
	_update_extended_freeplay()
	if state == "idle":
		preview.stop()
		_preview_token += 1
		var tok := _preview_token
		get_tree().create_timer(FADE_IN_DELAY).timeout.connect(func():
			if tok == _preview_token and is_instance_valid(self):
				_play_preview())

# ------------------------------------------------------------------ preview music
func _play_preview() -> void:
	if state == "exit":
		return
	GlobalAudio.stop_music()
	var e = filtered[cur] if cur < filtered.size() else null
	var stream: AudioStream = null
	var start := 0.0
	var end := 0.0
	if e == null:
		stream = Paths.audio(Paths.music("freeplayRandom/freeplayRandom"))
		var mj = Paths.json("res://assets/preload/music/freeplayRandom/freeplayRandom-metadata.json")
		_preview_bpm = 145.0
		if mj is Dictionary and mj.get("timeChanges", []).size() > 0:
			_preview_bpm = float(mj["timeChanges"][0].get("bpm", 145))
	else:
		var song: Song = e["song"]
		var v: String = e["var_of"].get(cur_diff, "default")
		stream = Paths.audio(song.instrumental_path(v))
		start = float(e["preview_start"]) / 1000.0
		end = float(e["preview_end"]) / 1000.0
		_preview_bpm = float(e["bpm"])
	if stream == null:
		return
	if stream is AudioStreamOggVorbis:
		stream.loop = false
	preview.stream = stream
	var total := stream.get_length()
	if Save.extended_freeplay and e != null and total > 0.0:
		var psong: Song = e["song"]
		var pv: String = e["var_of"].get(cur_diff, "default")
		var pkey := "%s:%s" % [psong.id, pv]
		if not _ext_len_cache.has(pkey):
			_ext_len_cache[pkey] = total
			if ext_len_lbl != null:
				ext_len_lbl.text = "Length: " + _fmt_time(total)
	if end <= start or end > total:
		end = total if e == null else minf(start + 15.0, total)
	_preview_len = end - start
	preview.volume_db = linear_to_db(0.001)
	preview.play(start)
	preview.set_meta("start", start)
	_preview_fading = false
	_last_beat = -1
	var tw := create_tween()
	tw.tween_method(func(v: float): preview.volume_db = linear_to_db(maxf(v, 0.001)), 0.0, 0.7, 2.0)
	var tok := _preview_token
	get_tree().create_timer(maxf(0.1, _preview_len - 2.0)).timeout.connect(func():
		if tok == _preview_token and is_instance_valid(self) and preview.playing:
			_preview_fading = true
			create_tween().tween_method(func(v: float): preview.volume_db = linear_to_db(maxf(v, 0.001)), 0.7, 0.0, 2.0))
	get_tree().create_timer(maxf(0.2, _preview_len)).timeout.connect(func():
		if tok == _preview_token and is_instance_valid(self) and state == "idle":
			_preview_token += 1
			_play_preview())

# ================================================================== update
func _process(delta: float) -> void:
	_dj_process(delta)
	if hint_text:
		hint_text.modulate.a = lerpf(0.3, 0.9, (sin(Time.get_ticks_msec() / 500.0) + 1.0) / 2.0)
	# MathUtil.smoothLerpPrecision
	lerp_score = lerpf(intended_score, lerp_score, pow(0.01, delta / 0.2))
	if absf(lerp_score - intended_score) < 1.0: lerp_score = intended_score
	lerp_completion = lerpf(intended_completion, lerp_completion, pow(0.01, delta / 0.5))
	if absf(lerp_completion - intended_completion) < 0.01: lerp_completion = intended_completion
	if highscore_spr.visible:
		_update_score_display()
		_highscore_t -= delta
		if _highscore_t <= 0.0:
			highscore_spr.play("highscore", true)
			_highscore_t = randf_range(20, 60)
	if preview.playing:
		var t := preview.get_playback_position() - float(preview.get_meta("start", 0.0))
		var beat := int(floor(t / (60.0 / maxf(1.0, _preview_bpm))))
		if beat != _last_beat:
			_last_beat = beat
			_beat_hit(beat)
	if ext_opp != null and is_instance_valid(ext_opp) and not preview.playing:
		_ext_beat_t += delta
		var bdur := 60.0 / maxf(60.0, _ext_bpm)
		if _ext_beat_t >= bdur:
			_ext_beat_t -= bdur
			_ext_beat_idx += 1
			var de := maxi(1, int(round(ext_opp.dance_every)))
			if _ext_beat_idx % de == 0:
				ext_opp.dance(false)
	# flick inertia
	if not _t_down and absf(_fling_v) > 0.01 and state == "idle":
		cur_f = clampf(cur_f + _fling_v * delta, 0.0, capsules.size() - 1.0)
		_fling_v *= pow(0.02, delta)
		_on_scroll_float()
		if absf(_fling_v) < 0.6 or cur_f <= 0.0 or cur_f >= capsules.size() - 1.0:
			_fling_v = 0.0
			_snap_scroll()
	# long press = favourite
	if _t_down and _t_on_selected and not _t_handled and _t_moved < 20.0 and state == "idle":
		if Time.get_ticks_msec() / 1000.0 - _t_time >= LONG_PRESS:
			_t_handled = true
			_toggle_favorite()

func _on_scroll_float() -> void:
	var prev := cur
	cur = int(round(cur_f))
	_layout_capsules_float()
	if cur != prev:
		GlobalAudio.sfx("scrollMenu", 0.4)
		Haptics.vibrate(0.01, 0.5)
		_dj_action()

func _snap_scroll() -> void:
	cur = clampi(int(round(cur_f)), 0, capsules.size() - 1)
	_select(0, false)

# ================================================================== input
func _unhandled_input(event: InputEvent) -> void:
	if state == "exit":
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB and state == "idle":
		_switch_character()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F and state == "idle":
		_toggle_favorite()
		return
	if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_Q or event.keycode == KEY_E) and state == "idle":
		_change_letter(-1 if event.keycode == KEY_Q else 1)
		return
	if event.is_action_pressed("back"):
		_do_back()
		return
	if state != "idle":
		return
	if event.is_action_pressed("menu_up", true):
		_dj_action(); _select(-1)
	elif event.is_action_pressed("menu_down", true):
		_dj_action(); _select(1)
	elif event.is_action_pressed("menu_left"):
		_change_diff(-1)
	elif event.is_action_pressed("menu_right"):
		_change_diff(1)
	elif event.is_action_pressed("accept"):
		_confirm()
	elif event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		_dj_action(); _select(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
	elif event is InputEventScreenTouch and event.index == 0:
		if event.pressed:
			_touch_begin(event.position)
		else:
			_touch_end(event.position)
	elif event is InputEventScreenDrag and event.index == 0 and _t_down:
		_touch_drag(event.position, event.relative)

func _capsule_area() -> Rect2:
	return Rect2(CUT * SONGS_POS_MULTI + 300, 150, CUT + 650, 576)

func _touch_begin(p: Vector2) -> void:
	_t_down = true
	_t_start = p
	_t_last = p
	_t_moved = 0.0
	_t_handled = false
	_t_dragging = false
	_fling_v = 0.0
	_drag_samples.clear()
	_t_time = Time.get_ticks_msec() / 1000.0
	_t_on_selected = cur < capsules.size() and (capsules[cur] as FreeplayCapsule).hitbox().has_point(p)
	_t_on_capsules = _capsule_area().has_point(p)

func _touch_drag(p: Vector2, rel: Vector2) -> void:
	_t_moved += rel.length()
	_t_last = p
	var dx := p.x - _t_start.x
	var dy := p.y - _t_start.y
	# swipe left/right on the selected capsule = change difficulty (V-Slice handleTouchFavoritesAndDifficulties)
	if _t_on_selected and not _t_dragging and not _t_handled and absf(dx) > SWIPE_X and absf(dx) > absf(dy) * 1.5:
		_t_handled = true
		_change_diff(-1 if dx < 0 else 1, true)
		return
	# swipe on the letter row
	if not _t_on_capsules and not _t_handled and absf(dx) > SWIPE_X and absf(dx) > absf(dy) * 1.5 and Rect2(letters_group.position + Vector2(-24, -18), Vector2(360, 72)).has_point(_t_start):
		_t_handled = true
		_change_letter(-1 if dx > 0 else 1)
		return
	if _t_on_capsules and not _t_handled and (absf(dy) > 12.0 or _t_dragging):
		_t_dragging = true
		cur_f = clampf(cur_f - rel.y / 90.0, 0.0, capsules.size() - 1.0)
		_drag_samples.append([Time.get_ticks_msec() / 1000.0, cur_f])
		while _drag_samples.size() > 6:
			_drag_samples.pop_front()
		_on_scroll_float()

func _touch_end(p: Vector2) -> void:
	_t_down = false
	if _t_dragging:
		_t_dragging = false
		if _drag_samples.size() >= 2:
			var a: Array = _drag_samples[0]
			var b: Array = _drag_samples[_drag_samples.size() - 1]
			var dt := float(b[0]) - float(a[0])
			if dt > 0.0 and Time.get_ticks_msec() / 1000.0 - float(b[0]) < 0.1:
				_fling_v = clampf((float(b[1]) - float(a[1])) / dt, -40.0, 40.0)
		if absf(_fling_v) < 1.5:
			_fling_v = 0.0
			_snap_scroll()
		return
	if _t_handled or _t_moved > 24.0:
		return
	_tap(p)

func _tap(p: Vector2) -> void:
	if _back_button_hit(p):
		_do_back()
		return
	var lr := letters_group.position
	var ls := letters_group.scale.x
	for i in 5:
		if i == 2:
			continue
		if Rect2(lr + Vector2((i * 80 - 10) * ls, -15 * ls), Vector2(70 * ls, 70 * ls)).has_point(p):
			var ch: int = [-1, -1, 0, 1, 1][i]
			_change_letter(ch)
			if i == 0 or i == 4:
				_change_letter(ch)
			return
	if Rect2(sel_left.position - Vector2(20, 10), Vector2(90, 110)).has_point(p):
		_change_diff(-1)
		return
	if Rect2(sel_right.position - Vector2(20, 10), Vector2(90, 110)).has_point(p):
		_change_diff(1)
		return
	for i in capsules.size():
		var c: FreeplayCapsule = capsules[i]
		if not c.visible:
			continue
		if c.hitbox().has_point(p):
			if i == cur:
				_confirm()
			else:
				_dj_action()
				cur = i
				_select(0, false)
				GlobalAudio.sfx("scrollMenu", 0.4)
				Haptics.vibrate(0.01, 0.5)
			return
	if _dj_rect().has_point(p):
		_switch_character()

func _do_back() -> void:
	if state == "exit":
		return
	if back_button:
		back_button.play("confirm", true)
	on_back()

func on_back() -> void:
	state = "exit"
	input_locked = true
	_preview_token += 1
	preview.stop()
	GlobalAudio.sfx("cancelMenu", 0.6)
	_card_glow_pulse(0.25)
	pink_back.tint = Color("#FFD0D5")
	for e in card_extras:
		e.visible = false
	GlobalAudio.play_menu_music()
	Transition.switch_state("res://scripts/ui/MainMenuState.gd")

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and state != "exit":
		_do_back()

# ------------------------------------------------------------------ actions
func _toggle_favorite() -> void:
	var e = filtered[cur] if cur < filtered.size() else null
	if e == null:
		return
	var on := not Save.is_favorite(e["id"])
	Save.set_favorite(e["id"], on)
	GlobalAudio.sfx("fav" if on else "unfav", 1.0)
	Haptics.vibrate(0.02, 0.6)
	(capsules[cur] as FreeplayCapsule).play_fav(on)
	if not on and LETTERS[letter_sel] == "fav":
		remembered_song = ""
		_generate_list(true, true)

## V-Slice: FREEPLAY_CHAR_SELECT opens the Character Select screen (players of the game and of mods).
func _switch_character() -> void:
	state = "exit"
	_preview_token += 1
	preview.stop()
	GlobalAudio.sfx("confirmMenu", 0.5)
	Transition.switch_state("res://scripts/ui/charselect/CharSelectState.gd", {"character": char_id})

func _confirm() -> void:
	var e = filtered[cur] if cur < filtered.size() else null
	if e == null:
		# Random capsule: pick a random song from the current list
		if filtered.size() <= 1:
			return
		cur = randi_range(1, filtered.size() - 1)
		_select(0, false)
		e = filtered[cur]
	state = "exit"
	input_locked = true
	_preview_token += 1
	GlobalAudio.sfx("confirmMenu", 1.0)
	if dj and dj.has_anim("confirm"):
		dj_state = "confirm"
		dj.play("confirm", true)
	var c: FreeplayCapsule = capsules[cur]
	c.force_position()
	c.confirm()
	_card_confirm()
	get_tree().create_timer(0.5).timeout.connect(func(): Haptics.vibrate(0.1, 0.8))
	var delay := float(style.get("startDelay", 1.0))
	var v: String = e["var_of"].get(cur_diff, "default")
	remembered_song = e["id"]
	remembered_diff = cur_diff
	get_tree().create_timer(delay).timeout.connect(func():
		preview.stop()
		GlobalAudio.stop_music()
		Transition.switch_state("res://scripts/play/PlayState.gd", {"song": e["id"], "difficulty": cur_diff, "variation": v, "story": false, "level_id": e["level"], "player": char_id}))

var _hx_fp_shim = null
var _hx_letter_cb = null

func _hx_open_freeplay() -> void:
	if _hx_fp_shim != null:
		return
	_hx_fp_shim = HxShims.FreeplayStateShim.make(self)
	var st = HxBridge.globals["FlxG"].hx_get_state()
	if st and st.has_method("set_substate"):
		st.set_substate(_hx_fp_shim)
	HxBridge.dispatch(HxBridge.get_all_modules(), "onSubStateOpenEnd", {"targetState": _hx_fp_shim})

# ================================================================== extended freeplay
func _update_extended_freeplay() -> void:
	if not Save.extended_freeplay or ext_panel == null:
		return
	if state == "intro":
		ext_panel.visible = false
		return
	var e = filtered[cur] if cur < filtered.size() else null
	if e == null:
		_ext_token += 1
		ext_panel.visible = false
		_clear_ext_opponent()
		return
	ext_panel.visible = true
	var song: Song = e["song"]
	var v: String = e["var_of"].get(cur_diff, "default")
	var meta := song.get_metadata(v)
	var sname := meta.song_name if (meta != null and meta.song_name != "") else str(e["name"])
	var opp_id := meta.char_opponent if (meta != null and meta.char_opponent != "") else str(e.get("icon", ""))
	_ext_bpm = float(e.get("bpm", 100.0))
	if meta != null and meta.time_changes.size() > 0:
		_ext_bpm = meta.time_changes[0].bpm
	ext_name_lbl.text = sname
	var len_key := "%s:%s" % [song.id, v]
	var note_key := "%s:%s:%s" % [song.id, v, cur_diff]
	var have_len := _ext_len_cache.has(len_key)
	var have_notes := _ext_notes_cache.has(note_key)
	ext_len_lbl.text = ("Length: " + _fmt_time(float(_ext_len_cache[len_key]))) if have_len else "Length: ..."
	ext_notes_lbl.text = ("Notes: %d" % int(_ext_notes_cache[note_key])) if have_notes else "Notes: ..."
	var opp_prio := Paths.song_mod_priority(song.id, v, char_id)
	var opp_key := "%s|%s" % [opp_id, ",".join(opp_prio)]
	var need_opp := (opp_key != ext_opp_id) or (ext_opp == null and opp_id != "" and opp_id != "none")
	_ext_token += 1
	if have_len and have_notes and not need_opp:
		return
	var tok := _ext_token
	get_tree().create_timer(0.14).timeout.connect(func():
		if tok == _ext_token and is_instance_valid(self) and state != "exit":
			_load_ext_details(song, v, cur_diff, opp_id))

func _load_ext_details(song: Song, v: String, diff: String, opp_id: String) -> void:
	var note_key := "%s:%s:%s" % [song.id, v, diff]
	if not _ext_notes_cache.has(note_key):
		var c := song.get_chart(v)
		if c != null:
			for d in c.notes.keys():
				var p_count := 0
				var max_end := 0.0
				for n in c.notes[d]:
					if n.get_must_hit_note():
						p_count += 1
					var et: float = n.get_end_time() / 1000.0
					if et > max_end:
						max_end = et
				var dk := "%s:%s:%s" % [song.id, v, str(d)]
				_ext_notes_cache[dk] = p_count
				_ext_chart_end_cache[dk] = max_end
	if ext_notes_lbl != null:
		ext_notes_lbl.text = ("Notes: %d" % int(_ext_notes_cache[note_key])) if _ext_notes_cache.has(note_key) else "Notes: —"
	var len_key := "%s:%s" % [song.id, v]
	if not _ext_len_cache.has(len_key):
		var sec := _get_song_duration(song, v, diff)
		if sec > 0.0:
			_ext_len_cache[len_key] = sec
	if ext_len_lbl != null:
		ext_len_lbl.text = "Length: " + (_fmt_time(float(_ext_len_cache[len_key])) if _ext_len_cache.has(len_key) else "--:--")
	var opp_prio := Paths.song_mod_priority(song.id, v, char_id)
	var opp_key := "%s|%s" % [opp_id, ",".join(opp_prio)]
	if opp_key != ext_opp_id or (ext_opp == null and opp_id != "" and opp_id != "none"):
		_set_ext_opponent(opp_id, opp_prio, opp_key)

func _get_song_duration(song: Song, v: String, diff: String) -> float:
	var inst_path := song.instrumental_path(v)
	var real := Paths.real_path(inst_path)
	if FileAccess.file_exists(real):
		var low := real.to_lower()
		if low.ends_with(".ogg"):
			var d := _ogg_duration(real)
			if d > 0.0:
				return d
		elif low.ends_with(".wav"):
			var d := _wav_duration(real)
			if d > 0.0:
				return d
	if ResourceLoader.exists(inst_path):
		var s := Paths.audio(inst_path)
		if s != null:
			var d := s.get_length()
			if d > 0.0:
				return d
	return float(_ext_chart_end_cache.get("%s:%s:%s" % [song.id, v, diff], 0.0))

static func _ogg_duration(file_path: String) -> float:
	var f := FileAccess.open(file_path, FileAccess.READ)
	if f == null:
		return 0.0
	var total_len := f.get_length()
	if total_len < 64:
		return 0.0
	var head := f.get_buffer(mini(4096, total_len))
	var sample_rate := 0
	# Find Vorbis identification header: 0x01 "vorbis"
	for i in range(0, head.size() - 16):
		if head[i] == 0x01 and head[i + 1] == 0x76 and head[i + 2] == 0x6F and head[i + 3] == 0x72 and head[i + 4] == 0x62 and head[i + 5] == 0x69 and head[i + 6] == 0x73:
			sample_rate = int(head[i + 12]) | (int(head[i + 13]) << 8) | (int(head[i + 14]) << 16) | (int(head[i + 15]) << 24)
			break
	if sample_rate <= 0:
		return 0.0
	var tail_size := mini(65536, total_len)
	f.seek(total_len - tail_size)
	var tail := f.get_buffer(tail_size)
	for i in range(tail.size() - 14, -1, -1):
		if tail[i] == 0x4F and tail[i + 1] == 0x67 and tail[i + 2] == 0x67 and tail[i + 3] == 0x53:
			var gran := 0
			for b in 8:
				gran |= int(tail[i + 6 + b]) << (b * 8)
			if gran > 0:
				return float(gran) / float(sample_rate)
	return 0.0

static func _wav_duration(file_path: String) -> float:
	var f := FileAccess.open(file_path, FileAccess.READ)
	if f == null or f.get_length() < 44:
		return 0.0
	var head := f.get_buffer(mini(256, f.get_length()))
	if head.size() < 44 or head[0] != 0x52 or head[1] != 0x49 or head[2] != 0x46 or head[3] != 0x46:
		return 0.0
	var byte_rate := int(head[28]) | (int(head[29]) << 8) | (int(head[30]) << 16) | (int(head[31]) << 24)
	if byte_rate <= 0:
		return 0.0
	for i in range(12, head.size() - 8):
		if head[i] == 0x64 and head[i + 1] == 0x61 and head[i + 2] == 0x74 and head[i + 3] == 0x61:
			var dsz := int(head[i + 4]) | (int(head[i + 5]) << 8) | (int(head[i + 6]) << 16) | (int(head[i + 7]) << 24)
			if dsz > 0:
				return float(dsz) / float(byte_rate)
			break
	return 0.0

static func _fmt_time(sec: float) -> String:
	var s := maxi(0, int(round(sec)))
	return "%d:%02d" % [s / 60, s % 60]

func _clear_ext_opponent() -> void:
	if ext_opp != null and is_instance_valid(ext_opp):
		if ext_opp.get_parent() != null:
			ext_opp.get_parent().remove_child(ext_opp)
		ext_opp.free()
	ext_opp = null
	ext_opp_id = ""
	Paths.evict_unreferenced_textures()

func _set_ext_opponent(opp_id: String, prio: Array = [], opp_key := "") -> void:
	_clear_ext_opponent()
	ext_opp_id = opp_key if opp_key != "" else opp_id
	if opp_id == "" or opp_id == "none" or ext_opp_holder == null:
		return
	var prev_prio := Paths.active_mod_priority.duplicate()
	Paths.set_active_mod_priority(prio)
	var ch := Character.new()
	var ok := ch.setup_character(opp_id, "dad", false)
	Paths.set_active_mod_priority(prev_prio)
	if not ok:
		ch.queue_free()
		return
	# Right-side panel: flip opponent to face LEFT (toward center of screen).
	ch.flip_x = not bool(ch.data.get("flipX", false))
	ch.offset = Vector2.ZERO
	var raw_size := ch.base_size
	if raw_size.x <= 1.0 or raw_size.y <= 1.0:
		raw_size = ch.get_size()
	if raw_size.x <= 1.0 or raw_size.y <= 1.0:
		raw_size = Vector2(300.0, 400.0)
	var fit := clampf(minf(306.0 / raw_size.x, 310.0 / raw_size.y), 0.12, 1.35)
	ch.scale *= fit
	var scaled_size := raw_size * fit
	ch.position = Vector2((ext_panel.size.x - scaled_size.x) * 0.5, ext_panel.size.y - 10.0 - scaled_size.y)
	ch.modulate.a = 0.42
	ext_opp_holder.add_child(ch)
	ext_opp = ch
	_ext_beat_t = 0.0
	_ext_beat_idx = 0
	ch.dance(true)

func _exit_tree() -> void:
	_clear_ext_opponent()
	if _hx_fp_shim != null:
		_hx_fp_shim.fp = null
		_hx_fp_shim = null
	if HxBridge.globals.has("FlxG"):
		var st = HxBridge.globals["FlxG"].hx_get_state()
		if st and st.has_method("set_substate"):
			st.set_substate(null)

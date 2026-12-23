class_name FreeplayCapsule
extends Node2D
## Port of funkin.ui.freeplay.SongMenuItem (the Freeplay song capsule).
## Child coordinates are the original ones; Flixel sprites scaled without updateHitbox are scaled
## around their centre, which is reproduced with `_center_scale`.

const REAL_SCALED := 0.8
const X_FRAMES := [1.7, 1.8, 0.85, 0.85, 0.97, 0.97, 1.0]
const X_POS_LERP := [0.0, 0.0, 0.16, 0.16, 0.22, 0.22, 0.245]
const NUM_NAMES := ["ZERO", "ONE", "TWO", "THREE", "FOUR", "FIVE", "SIX", "SEVEN", "EIGHT", "NINE"]
const FRAME := Vector2(612, 132)   # capsule frameWidth/frameHeight

var entry = null          # Dictionary (song entry) or null for "Random"
var index := 0
var cur_selected := 0
var target := Vector2.ZERO
var do_lerp := false
var do_jump_in := false
var selected := false
var view_w := 1280.0
var cutout := 0.0
var glow_color := Color("#00ccff")

var capsule: FunkinSprite
var bpm_text: FunkinSprite
var diff_text: FunkinSprite
var week_text: Label
var week_type_spr: FunkinSprite = null
var song_text: Label
var song_glow: Label
var icon: FunkinSprite
var rank: FunkinSprite
var fav: FunkinSprite
var sparkle: FunkinSprite
var diff_nums: Array = []
var bpm_nums: Array = []
var _hide: Array = []      # grpHide (shown after the jump-in)
var _cap_scale := Vector2(REAL_SCALED, REAL_SCALED)
var _unsel_shift := 0.0
var _jump_tick := 0.0
var _jump_frame := 0
var _flicker := -1
var _flicker_t := 0.0
var _sparkle_t := 0.0
var _icon_char := ""

static var _font5by7: Font
static var _font_week: Font

static func center_scale(spr: Node2D, frame: Vector2, base: Vector2, sc: Vector2) -> void:
	spr.scale = sc
	spr.position = base + frame * (Vector2.ONE - sc) / 2.0

func build(capsule_asset: String, text_colors: Array) -> void:
	if _font5by7 == null:
		_font5by7 = load("res://assets/fonts/5by7.ttf")
		_font_week = load("res://assets/fonts/YoureGone-Regular.otf")
	if text_colors.size() > 0:
		glow_color = Color.html(str(text_colors[0]))
	capsule = FunkinSprite.new()
	capsule.load_sparrow(capsule_asset)
	capsule.add_by_prefix("selected", "mp3 capsule w backing0", 24, true)
	capsule.add_by_prefix("unselected", "mp3 capsule w backing NOT SELECTED", 24, true)
	capsule.play("unselected")
	add_child(capsule)

	bpm_text = FunkinSprite.image(Paths.image("freeplay/freeplayCapsule/bpmtext"))
	center_scale(bpm_text, Vector2(49, 28), Vector2(144, 87), Vector2(0.9, 0.9))
	add_child(bpm_text)
	diff_text = FunkinSprite.image(Paths.image("freeplay/freeplayCapsule/difficultytext"))
	center_scale(diff_text, Vector2(114, 28), Vector2(414, 87), Vector2(0.9, 0.9))
	add_child(diff_text)

	week_text = Label.new()
	week_text.add_theme_font_override("font", _font_week)
	week_text.add_theme_font_size_override("font_size", 20)
	week_text.add_theme_color_override("font_color", Color("#21242E"))
	week_text.position = Vector2(291 + 2, 88)
	week_text.scale = Vector2(0.9, 0.9)
	week_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(week_text)
	week_type_spr = FunkinSprite.new()
	week_type_spr.position = Vector2(291, 88)
	week_type_spr.world_pos = week_type_spr.position
	week_type_spr.visible = false
	add_child(week_type_spr)

	for i in 2:
		var n := _make_number(true)
		n.set_meta("base", Vector2(466 + i * 30, 32))
		add_child(n)
		diff_nums.append(n)
	for i in 3:
		var n := _make_number(false)
		n.set_meta("base", Vector2(185 + i * 11, 88.5))
		add_child(n)
		bpm_nums.append(n)

	rank = FunkinSprite.new()
	rank.load_sparrow("freeplay/rankbadges")
	for a in [["PERFECT", "PERFECT rank0"], ["EXCELLENT", "EXCELLENT rank0"], ["GOOD", "GOOD rank0"], ["PERFECTSICK", "PERFECT rank GOLD"], ["GREAT", "GREAT rank0"], ["LOSS", "LOSS rank0"]]:
		rank.add_by_prefix(a[0], a[1], 24, false)
	rank.position = Vector2(420, 41)
	rank.scale = Vector2(0.9, 0.9)
	rank.material = _add_mat()
	rank.visible = false
	add_child(rank)

	sparkle = FunkinSprite.new()
	sparkle.load_sparrow("freeplay/sparkle")
	sparkle.add_by_prefix("sparkle", "sparkle Export0", 24, false)
	sparkle.material = _add_mat()
	sparkle.modulate.a = 0.7
	sparkle.scale = Vector2(0.8, 0.8)
	sparkle.visible = false
	add_child(sparkle)

	song_glow = _make_text()
	song_glow.add_theme_color_override("font_color", glow_color)
	song_glow.add_theme_color_override("font_outline_color", Color(glow_color, 0.45))
	song_glow.add_theme_constant_override("outline_size", 9)
	add_child(song_glow)
	song_text = _make_text()
	song_text.add_theme_constant_override("outline_size", 0)
	add_child(song_text)

	icon = FunkinSprite.new()
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(icon)

	fav = FunkinSprite.new()
	fav.load_sparrow("freeplay/favHeart")
	fav.add_by_prefix("fav", "favorite heart", 24, false)
	fav.material = _add_mat()
	fav.visible = false
	add_child(fav)

	_hide = [song_text, song_glow, icon]
	_set_visible_grp(false)

static func _add_mat() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return m

func _make_text() -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", _font5by7)
	l.add_theme_font_size_override("font_size", int(40 * REAL_SCALED))
	l.position = Vector2(FRAME.x * 0.26, 45)
	l.size = Vector2(290, 44)
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _make_number(big: bool) -> FunkinSprite:
	var n := FunkinSprite.new()
	n.load_sparrow("freeplay/freeplayCapsule/" + ("bignumbers" if big else "smallnumbers"))
	for nm in NUM_NAMES:
		n.add_by_prefix(nm, nm, 24, false)
	n.scale = Vector2(0.9, 0.9)
	n.play("ZERO")
	return n

static func _set_digit(n: FunkinSprite, d: int, extra_x := 0.0) -> void:
	n.play(NUM_NAMES[clampi(d, 0, 9)], true)
	var shift := 4.0 if d == 1 else (1.0 if d == 3 else 0.0)
	n.position = (n.get_meta("base") as Vector2) + Vector2(shift + extra_x, 0)

# ------------------------------------------------------------------ data
func init_data(e, idx: int, diff: String) -> void:
	entry = e
	index = idx
	refresh_display(diff)

func refresh_display(diff: String) -> void:
	if entry == null:
		song_text.text = "Random"
		song_glow.text = "Random"
		icon.visible = false
		rank.visible = false
		fav.visible = false
		week_text.text = ""
		_update_bpm(0)
		_update_rating(0)
	else:
		song_text.text = entry["name"]
		song_glow.text = entry["name"]
		_set_icon(str(entry["icon"]))
		_update_bpm(int(entry["bpm"]))
		_update_rating(int(entry["ratings"].get(diff, 0)))
		_update_rank(Save.get_song_rank(entry["id"], diff, entry.get("var_of", {}).get(diff, "default")))
		fav.visible = Save.is_favorite(entry["id"])
		if fav.visible:
			fav.play("fav", true, 999)
		week_text.text = entry.get("week_title", "")
		_check_clip()
	update_selected()

func _set_icon(ch: String) -> void:
	if ch == _icon_char:
		return
	_icon_char = ch
	var parts := ch.split("-")
	var name := ""
	var valid := ""
	for i in parts.size():
		name += parts[i]
		if Paths.exists(Paths.image("freeplay/icons/" + name + "pixel")):
			valid = name
		if i < parts.size() - 1:
			name += "-"
	if valid == "":
		icon.visible = false
		return
	icon.visible = true
	icon.anims.clear()
	icon.cur_anim = {}
	icon.load_sparrow("freeplay/icons/" + valid + "pixel")
	icon.add_by_prefix("idle", "idle0", 10, true)
	icon.add_by_prefix("confirm", "confirm0", 10, false)
	icon.add_by_prefix("confirm-hold", "confirm-hold0", 10, true)
	if not icon.animation_finished.is_connected(_on_icon_finished):
		icon.animation_finished.connect(_on_icon_finished)
	icon.play("idle")
	# scale 2 around origin (100 | 140 | 195, frameHeight/2), no updateHitbox
	var ox := 140.0 if ch == "parents-christmas" else 100.0
	var fs := icon.frame_size()
	icon.scale = Vector2(2, 2)
	icon.position = Vector2(160, 35) - Vector2(ox, fs.y / 2.0)

func _on_icon_finished(n: String) -> void:
	if n == "confirm":
		icon.play("confirm-hold")

func _update_bpm(bpm: int) -> void:
	var shift_x := 186.0 if int(floor(bpm / 100.0)) == 1 else 191.0
	var temp := 0.0
	var digits := [int(floor(bpm / 100.0)) % 10 if bpm >= 100 else 0, int(floor(bpm / 10.0)) % 10 if bpm >= 10 else 0, bpm % 10]
	for i in 3:
		if i == 1 and bpm >= 10 and digits[1] == 1: temp = -4.0
		if i == 2 and digits[2] == 1: temp -= 4.0
		bpm_nums[i].set_meta("base", Vector2(shift_x + i * 11, 88.5))
		_set_digit(bpm_nums[i], digits[i], temp)

func _update_rating(r: int) -> void:
	_set_digit(diff_nums[0], 0 if r < 10 else int(floor(r / 10.0)))
	_set_digit(diff_nums[1], r % 10)

func _update_rank(r: String) -> void:
	sparkle.visible = false
	if r == "":
		rank.visible = false
		return
	rank.visible = true
	var a: String = {"PERFECT_GOLD": "PERFECTSICK", "PERFECT": "PERFECT", "EXCELLENT": "EXCELLENT", "GREAT": "GREAT", "GOOD": "GOOD"}.get(r, "LOSS")
	rank.play(a, true, 999)
	if r == "PERFECT_GOLD":
		sparkle.visible = true
		_sparkle_t = 1.0

func _check_clip() -> void:
	var clip_type := 0
	if rank.visible:
		clip_type += 1
		fav.position = Vector2(370, 40)
	else:
		fav.position = Vector2(405, 40)
	# setGraphicSize(50, 50) around the centre of the 48x39 frame
	center_scale(fav, Vector2(48, 39), fav.position, Vector2(50.0 / 48.0, 50.0 / 39.0))
	if fav.visible:
		clip_type += 1
	song_text.size.x = [290, 245, 210][clip_type]
	song_glow.size.x = song_text.size.x

func play_fav(on: bool) -> void:
	fav.visible = true
	if on:
		fav.play("fav", true)
	else:
		fav.visible = false
	_check_clip()

# ------------------------------------------------------------------ visuals
func _set_visible_grp(v: bool) -> void:
	for s in _hide:
		s.visible = v
	if v and entry != null:
		icon.visible = _icon_char != "" and icon.has_anim("idle")
	if entry == null:
		icon.visible = false
	update_selected()

func set_selected(v: bool) -> void:
	if v != selected:
		selected = v
		update_selected()

func update_selected() -> void:
	song_text.modulate.a = 1.0 if selected else 0.6
	song_glow.visible = selected and song_text.visible
	_unsel_shift = 0.0 if selected else 5.0
	capsule.play("selected" if selected else "unselected")
	rank.modulate = Color(1, 1, 1, 1) if selected else Color(0.667, 0.667, 0.667, 0.7)
	fav.modulate.a = 1.0 if selected else 0.6
	_apply_capsule_scale()

func _apply_capsule_scale() -> void:
	center_scale(capsule, FRAME, Vector2(_unsel_shift, 0), _cap_scale)

func intended_x(i: float) -> float:
	return 270.0 + 60.0 * sin(i)

func intended_y(i: float) -> float:
	return i * (FRAME.y * REAL_SCALED + 10.0) + 120.0

func init_jump_in(force: bool) -> void:
	_jump_frame = 0
	_jump_tick = 0.0
	do_jump_in = true
	do_lerp = true
	if force:
		visible = true
		capsule.modulate.a = 1.0
		_set_visible_grp(true)
	else:
		get_tree().create_timer(X_FRAMES.size() / 24.0 * 2.5).timeout.connect(func():
			if is_instance_valid(self):
				visible = true
				capsule.modulate.a = 1.0
				_set_visible_grp(true))

func force_position() -> void:
	visible = true
	capsule.modulate.a = 1.0
	do_lerp = true
	do_jump_in = false
	_cap_scale = Vector2(REAL_SCALED, REAL_SCALED)
	position = target
	_set_visible_grp(true)

func confirm() -> void:
	_flicker = 19
	_flicker_t = 0.0
	if icon.visible and icon.has_anim("confirm"):
		icon.play("confirm", true)

func hitbox() -> Rect2:
	return Rect2(position + Vector2(100, 20), FRAME / 1.4)

func _process(delta: float) -> void:
	if do_jump_in:
		_jump_tick += delta
		if _jump_tick >= 1.0 / 24.0 and _jump_frame < X_FRAMES.size():
			_jump_tick = 0.0
			var xf: float = X_FRAMES[_jump_frame]
			_cap_scale = Vector2(xf, 1.0 / xf) * REAL_SCALED
			_apply_capsule_scale()
			target.x = view_w * X_POS_LERP[mini(_jump_frame, X_POS_LERP.size() - 1)]
			_jump_frame += 1
			if target.x <= 320.0:
				target.x = intended_x(index - cur_selected) + cutout * 0.75
		elif _jump_frame >= X_FRAMES.size():
			do_jump_in = false
	if do_lerp:
		position.x = lerpf(target.x, position.x, pow(0.01, delta / 0.256))
		position.y = lerpf(target.y, position.y, pow(0.01, delta / 0.192))
	if _flicker >= 0:
		_flicker_t += delta
		while _flicker_t >= 1.0 / 24.0 and _flicker >= 0:
			_flicker_t -= 1.0 / 24.0
			_flicker -= 1
			var on := _flicker % 2 == 0
			song_text.add_theme_color_override("font_color", Color.WHITE if on else Color("#DDDDDD"))
			song_glow.add_theme_color_override("font_color", Color.WHITE if on else glow_color)
	if sparkle.visible:
		_sparkle_t -= delta
		if _sparkle_t <= 0.0:
			sparkle.position = Vector2(randf_range(rank.position.x - 20, rank.position.x + 3), randf_range(rank.position.y - 29, rank.position.y + 4))
			sparkle.play("sparkle", true)
			_sparkle_t = randf_range(1.2, 4.5)

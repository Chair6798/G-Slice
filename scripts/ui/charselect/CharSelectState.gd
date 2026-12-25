extends MenuBase
## V-Slice Character Select (funkin.ui.charSelect.CharSelectSubState + CharSelectPlayer/GF/Cursors/Lock/Nametag),
## reached from Freeplay. Players come from data/players/*.json of the game and of every enabled mod
## (PlayerRegistry): charSelect.position places them on the 3x3 grid, charSelect.gf the partner next to them.
## Layout is the vanilla 1280x720 composition, centered on wide screens (frame_x()).

const DEFAULT_CHAR := "bf"
const DEFAULT_CURSOR_INDEX := 4
const CURSOR_FACTOR := 110.0
const CURSOR_OFFSET := Vector2(-16, -48)
const GRP_SPREAD := Vector2(107, 127)
const GRP_POS := Vector2(450, 120)
const LOCK_COLORS := [0xFF31F2A5, 0xFF20ECCD, 0xFF24D9E8, 0xFF20ECCD, 0xFF20C8D4, 0xFF209BDD, 0xFF209BDD, 0xFF2362C9, 0xFF243FB9]
const MUSIC_BPM := 90.0

static var remembered_char := ""

var remembered := ""
var world: Node2D
var _tracked: Array = []   # [node, base_pos, scroll_factor]
var cam_follow := Vector2(640, 360)
var cam_scroll := Vector2.ZERO
var auto_follow := false

var available := {}        # grid index -> player id
var player_data := {}      # player id -> parsed json
var cur_char := DEFAULT_CHAR
var cursor := Vector2i.ZERO
var allow_input := false
var pressed_select := false
var went_back := false
var non_locks: Array = []
var icons: Array = []      # grid index -> {"node": FunkinSprite, "lock": bool}
var _select_timer: SceneTreeTimer = null
var _timer_token := 0

var player_chill: FunkinSprite
var player_chill_out: FunkinSprite
var gf_chill: FunkinSprite
var _chill_path := {}      # sprite -> current atlas path
var _gf_path := ""
var nametag: FunkinSprite
var nametag_mid := Vector2(1008, 100)
var _mosaic: ShaderMaterial
var cursor_main: FunkinSprite
var cursor_light: FunkinSprite
var cursor_dark: FunkinSprite
var cursor_confirm: FunkinSprite
var cursor_deny: FunkinSprite
var barthing: FunkinSprite
var dipshit_blur: FunkinSprite
var dipshit_backing: FunkinSprite
var choose_dipshit: FunkinSprite
var transition_gradient: FunkinSprite
var black_screen: ColorRect
var fade_rect: ColorRect
var fade_mat: ShaderMaterial
var icon_fx: Node2D
var static_snd: AudioStreamPlayer = null
var _hold := {"menu_up": 0.0, "menu_down": 0.0, "menu_left": 0.0, "menu_right": 0.0}
var _spam := {}
var _last_step := -1
var _last_beat := -1
var _music_t0 := 0
var _bop_frames: Array = []
var _bop_fr := 0
var _bop_t := 0.0
var _bop_play := false
var _exiting := false
# Expanded grid (> 9 players): 3 columns, one extra row per 3 players, 3 rows visible, vertical scroll.
var grid_rows := 3
var grid_scroll := 0.0          # top visible row (float, smoothed)
var grid_scroll_target := 0.0
var _last_cursor := Vector2i(99, 99)
var _grid_touch_start := Vector2.ZERO
var _grid_touch_down := false
var _grid_touch_dragged := false

static var _fill_shader: Shader = null

func setup(p: Dictionary) -> void:
	remembered = str(p.get("character", remembered_char))

func _ready() -> void:
	if OS.get_cmdline_user_args().has("--cs-reset") and Save.cfg.has_section("charselect"):
		Save.cfg.erase_section("charselect")
	world = Node2D.new()
	world.position.x = frame_x()
	add_child(world)
	_load_available()
	_bop_frames = _parse_bop("res://assets/preload/images/charSelect/iconBopInfo/iconBopInfo.txt")

	_add_image("charSelect/charSelectBG", Vector2(-153, -140), Vector2(0.1, 0.1))
	_add_stage_atlas("charSelect/crowd", Vector2(0, 0), Vector2(0.3, 0.3))
	_add_stage_atlas("charSelect/charSelectStage", Vector2(-2, 1), Vector2.ONE)
	_add_image("charSelect/curtains", Vector2(-212, -99), Vector2(1.4, 1.4))
	barthing = _add_stage_atlas("charSelect/barThing", Vector2(0, 80), Vector2.ZERO, Vector2(2.5, 1))
	barthing.material = _blend(CanvasItemMaterial.BLEND_MODE_MUL)
	_tween_base(barthing, Vector2(0, 0), 1.3, Tween.TRANS_EXPO, Tween.EASE_OUT)
	_add_image("charSelect/charLight", Vector2(800, 250), Vector2.ONE)
	_add_image("charSelect/charLight", Vector2(180, 240), Vector2.ONE)

	gf_chill = _new_tracked(Vector2.ZERO, Vector2.ONE)
	gf_chill.animation_finished.connect(_on_gf_finished)
	player_chill_out = _new_tracked(Vector2.ZERO, Vector2.ONE)
	player_chill_out.visible = false
	player_chill_out.animation_finished.connect(_on_player_finished.bind(player_chill_out))
	player_chill = _new_tracked(Vector2.ZERO, Vector2.ONE)
	player_chill.animation_finished.connect(_on_player_finished.bind(player_chill))
	var start_char := DEFAULT_CHAR
	if remembered != "" and remembered != DEFAULT_CHAR and available.values().has(remembered):
		start_char = remembered
	_switch_gf(start_char)
	_switch_char(player_chill_out, start_char, false)
	_switch_char(player_chill, start_char, false)
	cur_char = start_char
	if start_char != DEFAULT_CHAR:
		for pos in available.keys():
			if available[pos] == start_char:
				_set_cursor_index(pos)
	else:
		_set_cursor_index(DEFAULT_CURSOR_INDEX)

	var speakers := _add_stage_atlas("charSelect/charSelectSpeakers", Vector2(-10, 0), Vector2(1.8, 1.8), Vector2(1.05, 1.05))
	speakers.name = "speakers"
	var fg := _add_image("charSelect/foregroundBlur", Vector2(-125, 170), Vector2.ONE)
	fg.material = _blend(CanvasItemMaterial.BLEND_MODE_MUL)

	dipshit_blur = _add_sparrow("charSelect/dipshitBlur", "CHOOSE vertical offset instance 1", Vector2(419, -65 + 220))
	dipshit_blur.material = _blend(CanvasItemMaterial.BLEND_MODE_ADD)
	dipshit_backing = _add_sparrow("charSelect/dipshitBacking", "CHOOSE horizontal offset instance 1", Vector2(423, -17 + 210))
	dipshit_backing.material = _blend(CanvasItemMaterial.BLEND_MODE_ADD)
	_tween_base(dipshit_backing, Vector2(423, -17), 1.1, Tween.TRANS_EXPO, Tween.EASE_OUT)
	choose_dipshit = _add_image("charSelect/chooseDipshit", Vector2(426, -13 + 200), Vector2.ZERO)
	_tween_base(choose_dipshit, Vector2(426, -13), 1.0, Tween.TRANS_EXPO, Tween.EASE_OUT)
	_tween_base(dipshit_blur, Vector2(419, -65), 1.2, Tween.TRANS_EXPO, Tween.EASE_OUT)

	nametag = FunkinSprite.new()
	nametag.centered = true
	nametag.scale = Vector2(0.77, 0.77)
	_mosaic = ShaderMaterial.new()
	_mosaic.shader = _mosaic_shader()
	nametag.material = _mosaic
	world.add_child(nametag)
	_nametag_switch(cur_char, false)
	nametag_mid.y += 200
	create_tween().tween_property(self, "nametag_mid:y", 100.0, 1.0).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

	_build_cursors()
	_init_locks()

	transition_gradient = FunkinSprite.new()
	transition_gradient.load_image(Paths.image("freeplay/transitionGradient"))
	transition_gradient.scale = Vector2(1280, 1)
	transition_gradient.flip_y = true
	world.add_child(transition_gradient)
	create_tween().tween_property(transition_gradient, "position:y", -720.0, 1.0).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

	# camera intro: camFollow starts 150px higher and eases down, then follows the cursor loosely
	cam_follow = Vector2(640, 360 - 150)
	var tw := create_tween()
	tw.tween_property(self, "cam_follow:y", 360.0, 1.5).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): auto_follow = true)

	# BlueFade camera shader (fade from blue-black in)
	var bb := BackBufferCopy.new()
	bb.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	bb.z_index = 90
	add_child(bb)
	fade_rect = ColorRect.new()
	fade_rect.size = vs()
	fade_rect.z_index = 91
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_mat = ShaderMaterial.new()
	fade_mat.shader = _blue_fade_shader()
	fade_mat.set_shader_parameter("fade", 0.0)
	fade_rect.material = fade_mat
	add_child(fade_rect)
	create_tween().tween_method(func(v): fade_mat.set_shader_parameter("fade", v), 0.0, 1.0, 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	black_screen = ColorRect.new()
	black_screen.color = Color.BLACK
	black_screen.size = vs()
	black_screen.z_index = 80
	black_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black_screen)

	add_back_button()
	GlobalAudio.music_player.pitch_scale = 1.0
	GlobalAudio.play_music(Paths.music("stayFunky/stayFunky"), 0.0001, true, MUSIC_BPM)
	_update_positions(0.0)
	_snap_cursor()

	var seen_intro := bool(Save.cfg.get_value("charselect", "old_char", false))
	var VPL = preload("res://scripts/play/VideoPlayerLayer.gd")
	if not seen_intro and VPL.available() and VPL.resolve("introSelect") != "":
		var v = VPL.new()
		v.path = "introSelect"
		v.finished.connect(func(_s): _after_intro(true))
		add_child(v)
	else:
		_after_intro(not seen_intro)

func _after_intro(first_time: bool) -> void:
	if black_screen:
		black_screen.queue_free()
		black_screen = null
	if first_time:
		Transition.flash(Color.WHITE, 1.0)
		GlobalAudio.play_sound(Paths.sound("CS_Lights"), 1.0)
	Save.cfg.set_value("charselect", "old_char", true)
	Save.cfg.save(Save.PATH)
	_check_new_char()

func _check_new_char() -> void:
	if non_locks.size() > 0:
		_start_timer(2.0, _unlock_next)
	else:
		_start_music()

func _start_music() -> void:
	GlobalAudio.stop_music()
	GlobalAudio.music_player.pitch_scale = 1.0
	GlobalAudio.play_music(Paths.music("stayFunky/stayFunky"), 1.0, true, MUSIC_BPM)
	allow_input = true

# ---------------------------------------------------------------- data
static func list_players() -> Dictionary:
	var ids := {}
	var da := DirAccess.open("res://assets/preload/data/players")
	if da:
		for f in da.get_files():
			f = f.trim_suffix(".remap")
			if f.ends_with(".json"):
				ids[f.get_basename()] = true
	for k in Paths.mod_files_under("res://assets/preload/data/players"):
		var f: String = (k as String).get_file()
		if f.ends_with(".json"):
			ids[f.get_basename()] = true
	var out := {}
	var keys := ids.keys()
	keys.sort()
	for pid in keys:
		var pj = Paths.json(Paths.data("players/" + pid + ".json"))
		if pj is Dictionary:
			out[pid] = pj
	return out

func _load_available() -> void:
	player_data = list_players()
	var entries: Array = []
	for pid in player_data.keys():
		var cs = player_data[pid].get("charSelect", null)
		if cs is Dictionary:
			entries.append([pid, int(cs.get("position", 0))])
	grid_rows = maxi(3, ceili(entries.size() / 3.0))
	var slots := grid_rows * 3
	# explicit positions first (vanilla bf 4 / pico 5 keep theirs), then collisions / out-of-range into free slots
	var pending: Array = []
	for e in entries:
		var pos: int = e[1]
		if pos >= 0 and pos < slots and not available.has(pos):
			available[pos] = e[0]
		else:
			pending.append(e)
	for e in pending:
		var pos := clampi(int(e[1]), 0, slots - 1)
		var n := 0
		while available.has(pos) and n < slots:
			pos = (pos + 1) % slots
			n += 1
		available[pos] = e[0]
	for pos in available.keys():
		print("[CharSelect] player %s at %d" % [available[pos], pos])
	if grid_rows > 3:
		print("[CharSelect] expanded grid: %d players, %d rows" % [entries.size(), grid_rows])

static func seen_chars() -> Array:
	var s = Save.cfg.get_value("charselect", "seen", ["bf"])
	return Array(s) if s is Array or s is PackedStringArray else ["bf"]

func _is_seen(pid: String) -> bool:
	return seen_chars().has(pid)

func _add_seen(pid: String) -> void:
	var s := seen_chars()
	if not s.has(pid):
		s.append(pid)
		Save.cfg.set_value("charselect", "seen", s)
		Save.cfg.save(Save.PATH)

func _is_unlocked(pid: String) -> bool:
	var pd = player_data.get(pid, null)
	return pd is Dictionary and bool(pd.get("unlocked", true))

# ---------------------------------------------------------------- sprite helpers
func _new_tracked(pos: Vector2, sf: Vector2) -> FunkinSprite:
	var s := FunkinSprite.new()
	world.add_child(s)
	_tracked.append([s, pos, sf])
	return s

func _track_of(s: Node) -> Array:
	for t in _tracked:
		if t[0] == s:
			return t
	return []

func _tween_base(s: Node, to: Vector2, dur: float, trans: int, ease: int) -> Tween:
	var t := _track_of(s)
	if t.is_empty():
		return null
	var tw := create_tween()
	tw.tween_method(func(v: Vector2): t[1] = v, t[1], to, dur).set_trans(trans).set_ease(ease)
	return tw

func _add_image(key: String, pos: Vector2, sf: Vector2) -> FunkinSprite:
	var s := _new_tracked(pos, sf)
	s.load_image(Paths.image(key))
	return s

func _add_sparrow(key: String, prefix: String, pos: Vector2) -> FunkinSprite:
	var s := _new_tracked(pos, Vector2.ZERO)
	s.load_sparrow(key)
	s.add_by_prefix("idle", prefix, 24, true)
	s.play("idle")
	return s

## FunkinSprite.createTextureAtlas(..., {applyStageMatrix: true}); anim.play('') looped.
## Content is drawn with the atlas' stage matrix; scale acts around the frame centre (Flixel origin).
func _add_stage_atlas(key: String, pos: Vector2, sf: Vector2, scl := Vector2.ONE) -> FunkinSprite:
	var s := _new_tracked(pos, sf)
	var a := AnimateAtlas.get_atlas(Paths.image(key, ""))
	if a == null:
		return s
	s._animate = a
	s.add_frames_anim("loop", a.build_frames(""), a.framerate, true)
	s.play("loop")
	s.stage_matrix = a.stage_matrix
	if scl != Vector2.ONE:
		var o := a.main_bounds().size / 2.0
		s.scale = scl
		s.content_shift = -o + o / scl
	return s

static var _mul_shader: Shader = null

## BlendMode.MULTIPLY needs transparent pixels to stay neutral (white), which Godot's blend_mul does not do.
static func _blend(mode: int) -> Material:
	if mode == CanvasItemMaterial.BLEND_MODE_MUL:
		if _mul_shader == null:
			_mul_shader = Shader.new()
			_mul_shader.code = "shader_type canvas_item;\nrender_mode blend_mul;\nvoid fragment(){ vec4 t = COLOR; COLOR = vec4(mix(vec3(1.0), t.rgb, t.a), 1.0); }"
		var sm := ShaderMaterial.new()
		sm.shader = _mul_shader
		return sm
	var m := CanvasItemMaterial.new()
	m.blend_mode = mode
	return m

# ---------------------------------------------------------------- players / gf
func _chill_atlas(pid: String) -> AnimateAtlas:
	var p := Paths.image("charSelect/" + pid + "Chill", "")
	if not Paths.exists(p + "/Animation.json"):
		return null
	return AnimateAtlas.get_atlas(p)

func _load_label_atlas(s: FunkinSprite, a: AnimateAtlas) -> void:
	s._animate = a
	s.anims.clear()
	s.cur_anim = {}
	s.cur_anim_name = ""
	for l in a.labels.keys():
		s.add_frames_anim(l, a.build_frames(l), 24.0, false)
	s.stage_matrix = a.stage_matrix

## CharSelectPlayer.switchChar
func _switch_char(s: FunkinSprite, pid: String, slide := true) -> void:
	var a := _chill_atlas(pid)
	if a == null:
		print("[CharSelect] no charSelect/%sChill atlas" % pid)
		return
	_chill_path[s] = pid
	_load_label_atlas(s, a)
	Paths.evict_unreferenced_textures()
	_play(s, "slidein" if slide else "idle", true)

func _play(s: FunkinSprite, anim: String, force := true) -> void:
	if s.has_anim(anim):
		s.play(anim, force)
		if anim == "idle" and str(_chill_path.get(s, "")).ends_with("locked"):
			s.cur_anim["loop"] = true

func _on_player_finished(anim: String, s: FunkinSprite) -> void:
	match anim:
		"slidein":
			if s.has_anim("slidein idle point"):
				_play(s, "slidein idle point")
			else:
				_play(s, "idle")
		"deselect":
			_play(s, "deselect loop start")
		"slidein idle point", "cannot select Label", "unlock":
			_play(s, "idle")

## CharSelectGF.switchGF
func _switch_gf(pid: String) -> void:
	var pd = player_data.get(pid, {})
	var gfd = pd.get("charSelect", {}).get("gf", {}) if pd is Dictionary and pd.get("charSelect") is Dictionary else {}
	var path := str(gfd.get("assetPath", "")) if gfd is Dictionary else ""
	var prev := _gf_path
	_gf_path = path
	if path == "":
		gf_chill.visible = false
		return
	if prev != path:
		gf_chill.visible = true
		var full := Paths.image(path, "")
		if not Paths.exists(full + "/Animation.json"):
			gf_chill.visible = false
			_gf_path = ""
			return
		_load_label_atlas(gf_chill, AnimateAtlas.get_atlas(full))
		Paths.evict_unreferenced_textures()
	_play(gf_chill, "idle")

func _on_gf_finished(_anim: String) -> void:
	pass

# ---------------------------------------------------------------- nametag
func _nametag_switch(pid: String, mosaic := true) -> void:
	var key := "boyfriend" if pid == "bf" else pid
	var p := Paths.image("charSelect/" + key + "Nametag")
	if not Paths.exists(p):
		nametag.visible = false
		return
	nametag.visible = true
	nametag.load_image(p)
	_mosaic.set_shader_parameter("block", Vector2.ONE)
	if not mosaic:
		return
	var sz := nametag.frame_size()
	var seq := [[0.0, sz / 10.0], [1.0 / 30, Vector2(sz.x / 73.0, sz.y / 6.0)], [2.0 / 30, sz / 10.0],
		[2.0 / 30, Vector2.ONE], [3.0 / 30, Vector2(sz.x / 27.0, sz.y / 26.0)], [4.0 / 30, sz / 10.0], [5.0 / 30, Vector2.ONE]]
	var tw := create_tween()
	var t := 0.0
	for step in seq:
		var dt: float = step[0] - t
		t = step[0]
		if dt > 0:
			tw.tween_interval(dt)
		var b: Vector2 = step[1]
		tw.tween_callback(func(): _mosaic.set_shader_parameter("block", b.max(Vector2.ONE)))

# ---------------------------------------------------------------- cursors
func _build_cursors() -> void:
	cursor_dark = _cursor_sprite(Color("3C74F7"), true)
	cursor_light = _cursor_sprite(Color("3EBBFF"), true)
	cursor_main = _cursor_sprite(Color("FFFF00"), false)
	var tw := create_tween().set_loops()
	tw.tween_property(cursor_main, "tint", Color("FFCC00"), 0.2)
	tw.tween_property(cursor_main, "tint", Color("FFFF00"), 0.2)
	cursor_confirm = FunkinSprite.new()
	cursor_confirm.load_sparrow("charSelect/charSelectorConfirm")
	cursor_confirm.add_by_prefix("idle", "cursor ACCEPTED instance 1", 24, true)
	cursor_confirm.visible = false
	cursor_confirm.z_index = 10
	world.add_child(cursor_confirm)
	cursor_deny = FunkinSprite.new()
	cursor_deny.load_sparrow("charSelect/charSelectorDenied")
	cursor_deny.add_by_prefix("idle", "cursor DENIED instance 1", 24, false)
	cursor_deny.visible = false
	cursor_deny.z_index = 10
	cursor_deny.animation_finished.connect(func(_a): cursor_deny.visible = false)
	world.add_child(cursor_deny)

func _cursor_sprite(c: Color, screen: bool) -> FunkinSprite:
	var s := FunkinSprite.new()
	s.load_image(Paths.image("charSelect/charSelector"))
	s.tint = c
	s.z_index = 10
	if screen:
		s.material = _blend(CanvasItemMaterial.BLEND_MODE_ADD)
	world.add_child(s)
	return s

func _cursor_target() -> Vector2:
	var sz := cursor_main.frame_size()
	return Vector2(CURSOR_FACTOR * cursor.x + 640 - sz.x / 2, CURSOR_FACTOR * (cursor.y - grid_scroll) + 360 - sz.y / 2) + CURSOR_OFFSET

func _snap_cursor() -> void:
	_ensure_cursor_visible()
	grid_scroll = grid_scroll_target
	_last_cursor = cursor
	var t := _cursor_target()
	for c in [cursor_main, cursor_light, cursor_dark]:
		c.position = t
	cursor_confirm.position = t - Vector2(2, 4)
	cursor_deny.position = t - Vector2(2, 4)

static func _smooth(base: float, target: float, dt: float, dur: float) -> float:
	return lerpf(base, target, 1.0 - pow(0.01, dt / dur))

func _lerp_cursor(dt: float) -> void:
	var t := _cursor_target()
	var m := cursor_main.position
	m.x = _smooth(m.x, t.x, dt, 0.1)
	m.y = _smooth(m.y, t.y, dt, 0.1)
	if absf(m.x - t.x) < 1: m.x = t.x
	if absf(m.y - t.y) < 1: m.y = t.y
	cursor_main.position = m
	cursor_light.position = Vector2(_smooth(cursor_light.position.x, m.x, dt, 0.202), _smooth(cursor_light.position.y, m.y, dt, 0.202))
	cursor_dark.position = Vector2(_smooth(cursor_dark.position.x, t.x, dt, 0.404), _smooth(cursor_dark.position.y, t.y, dt, 0.404))
	cursor_confirm.position = m - Vector2(2, 4)
	cursor_deny.position = m - Vector2(2, 4)
	if grid_rows > 3:
		# swiped away from the selected row: hide the cursor instead of drawing it over the title/footer
		var a := _row_alpha(cursor.y + 1)
		for c in [cursor_main, cursor_light, cursor_dark]:
			c.modulate.a = a

func _cursors_confirm(on: bool) -> void:
	cursor_confirm.visible = on
	if on:
		cursor_confirm.play("idle", true)
	cursor_main.visible = not on
	cursor_light.visible = not on
	cursor_dark.visible = not on

func _cursors_deny() -> void:
	cursor_deny.visible = true
	cursor_deny.play("idle", true)

# ---------------------------------------------------------------- icons / locks
func _init_locks() -> void:
	icon_fx = Node2D.new()
	icon_fx.z_index = 11
	world.add_child(icon_fx)
	for i in grid_rows * 3:
		var pid = available.get(i, null)
		if pid != null and _is_seen(pid):
			icons.append({"node": _make_icon(pid), "lock": false, "id": pid})
		else:
			if pid != null and _is_unlocked(pid):
				non_locks.append(i)
			icons.append({"node": _make_lock(i), "lock": true, "id": pid})
	_update_icon_positions(300.0)
	for i in icons.size():
		var d: Dictionary = icons[i]
		var tw := create_tween()
		tw.tween_method(func(v: float): d["yoff"] = v, 300.0, 0.0, 1.0).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

## PixelatedIcon: freeplay/icons/<id>pixel (longest existing "a-b" prefix), 10 fps idle/confirm/confirm-hold.
func _make_icon(pid: String) -> FunkinSprite:
	var s := FunkinSprite.new()
	var parts := pid.split("-")
	var name := ""
	var valid := ""
	for i in parts.size():
		name += parts[i]
		if Paths.exists(Paths.image("freeplay/icons/" + name + "pixel")):
			valid = name
		if i < parts.size() - 1:
			name += "-"
	var key := "freeplay/icons/" + valid + "pixel"
	if valid == "" or not Paths.exists(Paths.image(key)):
		s.visible = false
	elif Paths.exists(Paths.image(key, ".xml")):
		s.load_sparrow(key)
		s.add_by_prefix("idle", "idle0", 10, true)
		s.add_by_prefix("confirm", "confirm0", 10, false)
		s.add_by_prefix("confirm-hold", "confirm-hold0", 10, true)
		s.animation_finished.connect(func(a): if a == "confirm": s.play("confirm-hold"))
		s.play("idle")
	else:
		s.load_image(Paths.image(key))
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.z_index = 12
	world.add_child(s)
	return s

## Lock: charSelect/lock with every "color" layer of the symbols tinted with the grid colour (onSymbolCreate).
func _make_lock(index: int) -> FunkinSprite:
	var s := FunkinSprite.new()
	var a := AnimateAtlas.new()
	if not a._load(Paths.image("charSelect/lock", "")):
		return s
	_tint_color_layers(a, Color.hex(((int(LOCK_COLORS[index % LOCK_COLORS.size()]) & 0xFFFFFF) << 8) | 0xFF))
	s._animate = a
	for l in a.labels.keys():
		s.add_frames_anim(l, a.build_frames(l), 24.0, false)
	s.content_shift = -a.main_bounds().position
	s.offset = Vector2(230, 110)
	s.play("idle")
	s.z_index = 12
	world.add_child(s)
	return s

func _tint_color_layers(a: AnimateAtlas, c: Color) -> void:
	for sn in a.symbols.keys():
		for layer in a.symbols[sn]:
			if str(layer.get("LN", "")) != "color":
				continue
			var frs: Array = layer.get("FR", [])
			if frs.is_empty():
				continue
			for el in frs[0].get("E", []):
				if el.has("ASI"):
					var n := str(el["ASI"]["N"])
					var tn := n + "#tint"
					if not a.sprites.has(tn) and a.sprites.has(n):
						var sp: Array = a.sprites[n]
						var img: Image = (sp[0] as Texture2D).get_image()
						if img.is_compressed():
							img.decompress()
						var sub := img.get_region(Rect2i(sp[1]))
						sub.convert(Image.FORMAT_RGBA8)
						for y in sub.get_height():
							for x in sub.get_width():
								var px := sub.get_pixel(x, y)
								sub.set_pixel(x, y, Color(c.r, c.g, c.b, px.a))
						a.sprites[tn] = [ImageTexture.create_from_image(sub), Rect2(Vector2.ZERO, (sp[1] as Rect2).size), sp[2]]
					el["ASI"]["N"] = tn

func _update_icon_positions(_unused := 0.0) -> void:
	for i in icons.size():
		var d: Dictionary = icons[i]
		var n: FunkinSprite = d["node"]
		var base := GRP_POS + Vector2(i % 3, i / 3 - grid_scroll) * GRP_SPREAD + Vector2(0, float(d.get("yoff", 300.0)))
		if grid_rows > 3:
			var a := _row_alpha(i / 3)
			n.modulate.a = a
			n.visible = a > 0.01
		if d["lock"]:
			n.position = base
		else:
			# setGraphicSize(128,128) + updateHitbox(): offset -(128 - frame)/2, origin frame/2; scale 2 / 2.6 around origin
			var fs := n.frame_size()
			if fs == Vector2.ZERO:
				fs = Vector2(50, 50)
			var off := -(Vector2(128, 128) - fs) / 2.0
			n.position = base - off + fs / 2.0
			n.offset = fs / 2.0

func _grid_hitbox(i: int) -> Rect2:
	if grid_rows > 3 and _row_alpha(i / 3) < 0.5:
		return Rect2()
	return Rect2(GRP_POS + Vector2(i % 3, i / 3 - grid_scroll) * GRP_SPREAD + Vector2(20, 20), Vector2(86, 86))

## Visibility of a grid row in the 3-row window (fades out just outside it).
func _row_alpha(row: int) -> float:
	var v := float(row) - grid_scroll
	var dist := maxf(0.0, maxf(-v, v - 2.0))
	return clampf(1.0 - dist * 1.6, 0.0, 1.0)

## Keep the cursor row inside the visible 3-row window.
func _ensure_cursor_visible() -> void:
	var row := cursor.y + 1
	if row < grid_scroll_target:
		grid_scroll_target = row
	elif row > grid_scroll_target + 2:
		grid_scroll_target = row - 2
	grid_scroll_target = clampf(grid_scroll_target, 0.0, float(grid_rows - 3))

func _current_index() -> int:
	return (cursor.x + 1) + (cursor.y + 1) * 3

func _set_cursor_index(i: int) -> void:
	cursor = Vector2i(i % 3 - 1, i / 3 - 1)

func _update_lock_anims(accept_now: bool) -> void:
	var sel := _current_index()
	for i in icons.size():
		var d: Dictionary = icons[i]
		var n: FunkinSprite = d["node"]
		if d["lock"]:
			if i == sel:
				match n.cur_anim_name:
					"idle": n.play("selected")
					"selected", "clicked":
						if accept_now:
							n.play("clicked", true)
			else:
				n.play("idle")
		else:
			if i == sel:
				if _bop_play:
					_do_bop(n)
				else:
					n.scale = Vector2(2.6, 2.6)
				if pressed_select and n.cur_anim_name == "idle" and n.has_anim("confirm"):
					n.play("confirm")
				if auto_follow and not pressed_select and n.cur_anim_name != "idle" and n.has_anim("idle") and n.cur_anim_name != "":
					n.play("idle")
			else:
				n.scale = Vector2(2, 2)
	_update_icon_fx(sel)

## selectedBizz: white 2px glow + black drop shadow (5px at 45 degrees) behind the selected icon.
func _update_icon_fx(sel: int) -> void:
	for c in icon_fx.get_children():
		c.queue_free()
	if sel < 0 or sel >= icons.size() or icons[sel]["lock"]:
		return
	var n: FunkinSprite = icons[sel]["node"]
	if not n.visible:
		return
	var f := n.current_frame()
	if f.is_empty():
		return
	var pieces := [[Vector2(3.54, 3.54) / n.scale, Color.BLACK]]
	for k in 8:
		pieces.append([Vector2.RIGHT.rotated(k * PI / 4.0) * 2.0 / n.scale.x, Color.WHITE])
	for p in pieces:
		var d := _FillDraw.new()
		d.frame = f
		d.shift = p[0] - n.offset
		d.color = p[1]
		d.position = n.position
		d.scale = n.scale
		d.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		d.material = _fill_material()
		icon_fx.add_child(d)

class _FillDraw extends Node2D:
	var frame: Dictionary
	var shift := Vector2.ZERO
	var color := Color.WHITE
	func _draw() -> void:
		FunkinSprite.draw_frame(self, frame, Transform2D(0.0, shift), color)

func _fill_material() -> ShaderMaterial:
	if _fill_shader == null:
		_fill_shader = Shader.new()
		_fill_shader.code = "shader_type canvas_item;\nvarying vec4 mod_c;\nvoid vertex(){ mod_c = COLOR; }\nvoid fragment(){ vec4 t = texture(TEXTURE, UV); COLOR = vec4(mod_c.rgb, t.a * mod_c.a); }"
	var m := ShaderMaterial.new()
	m.shader = _fill_shader
	return m

func _parse_bop(path: String) -> Array:
	var out: Array = []
	var txt := Paths.read_text(path)
	for l in txt.split("\n"):
		var p := l.strip_edges().split(" ")
		if p.size() >= 5:
			out.append(Vector2(float(p[4]), float(p[4])))
	return out

func _do_bop(n: FunkinSprite) -> void:
	if _bop_frames.is_empty():
		_bop_play = false
		return
	if _bop_fr >= _bop_frames.size():
		_bop_play = false
		_bop_fr = 0
		return
	_bop_t += get_process_delta_time()
	if _bop_t >= 1.0 / 24.0:
		_bop_t = 0.0
		var ref: Vector2 = _bop_frames[_bop_frames.size() - 1]
		var cur: Vector2 = _bop_frames[_bop_fr]
		n.scale = Vector2(2.6, 2.6) + (cur - ref)
		_bop_fr += 1

# ---------------------------------------------------------------- unlock sequence (CharSelectSubState.unLock)
func _unlock_next() -> void:
	if non_locks.is_empty():
		return
	var index: int = non_locks[0]
	pressed_select = true
	_set_cursor_index(index)
	GlobalAudio.play_sound(Paths.sound("CS_select"), 0.7)
	non_locks.pop_front()
	_unlock_index = index
	_start_timer(0.5, _unlock_play)

var _unlock_index := -1
var _unlock_death_done := false

func _unlock_play() -> void:
	var index := _unlock_index
	var lock: FunkinSprite = icons[index]["node"]
	_unlock_death_done = false
	lock.play("unlock", true)
	lock.frame_changed.connect(_on_unlock_frame)
	lock.animation_finished.connect(_on_unlock_done)
	GlobalAudio.play_sound(Paths.sound("CS_unlock"), 0.7)
	player_chill.visible = false
	_switch_char(player_chill, available.get(index, DEFAULT_CHAR), false)
	player_chill_out.visible = true

func _on_unlock_frame(anim: String, fr: int) -> void:
	if anim == "unlock" and fr >= 40 and not _unlock_death_done:
		_unlock_death_done = true
		_play(player_chill_out, "death")

func _on_unlock_done(anim: String) -> void:
	if anim != "unlock":
		return
	var index := _unlock_index
	var lock: FunkinSprite = icons[index]["node"]
	var pid: String = available.get(index, DEFAULT_CHAR)
	Transition.flash(Color.WHITE, 0.1)
	_play(player_chill, "unlock")
	player_chill.visible = true
	_nametag_switch(pid)
	_switch_gf(pid)
	gf_chill.visible = _gf_path != ""
	var icon := _make_icon(pid)
	icons[index] = {"node": icon, "lock": false, "id": pid, "yoff": 0.0}
	lock.queue_free()
	_bop_play = true
	_bop_fr = 0
	_update_icon_positions()
	player_chill_out.visible = false
	_switch_char(player_chill_out, pid, false)
	_add_seen(pid)
	if non_locks.is_empty():
		pressed_select = false
		cur_char = pid
		_static_stop()
		_start_music()
	else:
		_start_timer(1.5, _unlock_next)

func _start_timer(sec: float, cb: Callable) -> void:
	_timer_token += 1
	var tok := _timer_token
	get_tree().create_timer(sec).timeout.connect(_timer_fire.bind(tok, cb))

func _timer_fire(tok: int, cb: Callable) -> void:
	if tok == _timer_token and is_inside_tree():
		cb.call()

func _cancel_timer() -> void:
	_timer_token += 1

# ---------------------------------------------------------------- selection
func _set_cur_char(v: String) -> void:
	if cur_char == v:
		return
	cur_char = v
	if v == "locked":
		_static_play()
	else:
		_static_stop()
	_nametag_switch(v)
	gf_chill.visible = false
	player_chill.visible = false
	player_chill_out.visible = true
	_slide_target = v
	_slide_swapped = false
	_play(player_chill_out, "slideout")
	if not player_chill_out.frame_changed.is_connected(_on_slideout_frame):
		player_chill_out.frame_changed.connect(_on_slideout_frame)
		player_chill_out.animation_finished.connect(_on_slideout_done)

var _slide_target := ""
var _slide_swapped := false

func _on_slideout_frame(anim: String, f: int) -> void:
	if anim == "slideout" and f >= 1:
		_slide_swap()

func _slide_swap() -> void:
	if _slide_swapped:
		return
	_slide_swapped = true
	var v := _slide_target
	player_chill.visible = true
	_switch_char(player_chill, v)
	_switch_gf(v)
	gf_chill.visible = _gf_path != "" and v != "locked"

func _on_slideout_done(anim: String) -> void:
	if anim != "slideout":
		return
	_slide_swap()
	_switch_char(player_chill_out, _slide_target, false)
	player_chill_out.visible = false

func _static_play() -> void:
	if static_snd == null or not is_instance_valid(static_snd):
		var st = Paths.audio(Paths.sound("static loop"))
		if st == null:
			return
		if st is AudioStreamOggVorbis:
			st = st.duplicate()
			st.loop = true
		static_snd = AudioStreamPlayer.new()
		static_snd.stream = st
		static_snd.volume_db = linear_to_db(0.6)
		add_child(static_snd)
	if not static_snd.playing:
		static_snd.play()

func _static_stop() -> void:
	if static_snd and is_instance_valid(static_snd):
		static_snd.stop()

func _move(d: Vector2i) -> void:
	cursor += d
	cursor_deny.visible = false
	GlobalAudio.play_sound(Paths.sound("CS_select"), 0.7)

func _accept() -> void:
	var sel := _current_index()
	var pid = available.get(sel, null)
	if pid != null and _is_seen(pid):
		if pressed_select:
			return
		_spam.clear()
		_cursors_confirm(true)
		GlobalAudio.play_sound(Paths.sound("CS_confirm"), 1.0)
		var mp := GlobalAudio.music_player
		var tw := create_tween().set_parallel()
		tw.tween_property(mp, "pitch_scale", 0.1, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(mp, "volume_db", -60.0, 1.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		_play(player_chill, "select")
		_play(gf_chill, "confirm")
		if gf_chill.cur_anim.has("loop"):
			gf_chill.cur_anim["loop"] = true
		pressed_select = true
		_start_timer(1.5, _go_to_freeplay)
	else:
		_play(player_chill, "cannot select Label")
		GlobalAudio.play_sound(Paths.sound("CS_locked"), 1.0)
		Haptics.vibrate(0.2, 0.6)
		_cursors_deny()

func _deselect() -> void:
	_cursors_confirm(false)
	var mp := GlobalAudio.music_player
	var tw := create_tween().set_parallel()
	tw.tween_property(mp, "pitch_scale", 1.0, 1.0).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(mp, "volume_db", 0.0, 1.0).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN_OUT)
	_play(player_chill, "deselect")
	_play(gf_chill, "deselect")
	pressed_select = false
	_cancel_timer()
	get_tree().create_timer(1.0).timeout.connect(_after_deselect)

func _after_deselect() -> void:
	if not is_inside_tree() or pressed_select:
		return
	if player_chill.cur_anim_name in ["deselect loop start", "deselect"]:
		_play(player_chill, "idle")
		_play(gf_chill, "idle")

func on_back() -> void:
	if _exiting or not allow_input:
		return
	if pressed_select:
		_deselect()
		return
	went_back = true
	GlobalAudio.sfx("cancelMenu", 1.0)
	create_tween().tween_property(GlobalAudio.music_player, "volume_db", -60.0, 0.7)
	_go_to_freeplay()

func _go_to_freeplay() -> void:
	if _exiting:
		return
	_exiting = true
	allow_input = false
	auto_follow = false
	input_locked = true
	var tw := create_tween().set_parallel()
	for c in [cursor_main, cursor_light, cursor_dark, cursor_confirm]:
		tw.tween_property(c, "modulate:a", 0.0, 0.8).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	var t := _track_of(barthing)
	tw.tween_method(func(v): t[1] = v, t[1], t[1] + Vector2(0, 80), 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "nametag_mid:y", nametag_mid.y + 80, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	for pair in [[dipshit_backing, 210], [choose_dipshit, 200], [dipshit_blur, 220]]:
		var tt := _track_of(pair[0])
		tw.tween_method(func(v): tt[1] = v, tt[1], tt[1] + Vector2(0, pair[1]), 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	for d in icons:
		var dd: Dictionary = d
		tw.tween_method(func(v: float): dd["yoff"] = v, float(dd.get("yoff", 0.0)), 300.0, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(transition_gradient, "position:y", -150.0, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_method(func(v): fade_mat.set_shader_parameter("fade", v), 1.0, 0.0, 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "cam_follow:y", cam_follow.y - 150, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(_leave)

func _leave() -> void:
	var target := remembered if went_back and remembered != "" else cur_char
	if target == "locked" or target == "":
		target = DEFAULT_CHAR
	remembered_char = target
	GlobalAudio.stop_music()
	GlobalAudio.music_player.pitch_scale = 1.0
	GlobalAudio.music_player.volume_db = 0.0
	Transition.switch_state("res://scripts/ui/FreeplayState.gd", {"character": target, "fromCharSelect": true}, false)

func _exit_tree() -> void:
	GlobalAudio.music_player.pitch_scale = 1.0

# ---------------------------------------------------------------- input
func _unhandled_input(event: InputEvent) -> void:
	if _exiting:
		return
	if event.is_action_pressed("back") or (event is InputEventScreenTouch and not event.pressed and _back_button_hit(event.position)):
		_do_back()
		return
	if not allow_input:
		return
	var accept_now := false
	if not pressed_select:
		if event.is_action_pressed("menu_up"): _move(Vector2i(0, -1)); _hold["menu_up"] = 0.0
		elif event.is_action_pressed("menu_down"): _move(Vector2i(0, 1)); _hold["menu_down"] = 0.0
		elif event.is_action_pressed("menu_left"): _move(Vector2i(-1, 0)); _hold["menu_left"] = 0.0
		elif event.is_action_pressed("menu_right"): _move(Vector2i(1, 0)); _hold["menu_right"] = 0.0
		elif event.is_action_pressed("accept"):
			accept_now = true
		elif grid_rows > 3 and event is InputEventScreenDrag and event.index == 0 and _grid_touch_down:
			if (event.position - _grid_touch_start).length() > 14.0:
				_grid_touch_dragged = true
			if _grid_touch_dragged:
				grid_scroll_target = clampf(grid_scroll_target - event.relative.y / GRP_SPREAD.y, 0.0, float(grid_rows - 3))
				grid_scroll = grid_scroll_target
		elif grid_rows > 3 and event is InputEventScreenTouch and event.index == 0 and event.pressed and _in_grid_area(event.position - world.position):
			# expanded grid: select on release so a vertical swipe scrolls instead of picking an icon
			_grid_touch_down = true
			_grid_touch_dragged = false
			_grid_touch_start = event.position
		elif grid_rows > 3 and event is InputEventScreenTouch and event.index == 0 and not event.pressed and _grid_touch_down:
			_grid_touch_down = false
			if _grid_touch_dragged:
				grid_scroll_target = clampf(roundf(grid_scroll_target), 0.0, float(grid_rows - 3))
			else:
				accept_now = _grid_tap(event.position - world.position)
		elif event is InputEventScreenTouch and event.pressed and event.index == 0:
			var p: Vector2 = event.position - world.position
			for i in 9:
				if _grid_hitbox(i).has_point(p):
					var c := Vector2i(i % 3 - 1, i / 3 - 1)
					if c != cursor:
						cursor = c
						cursor_deny.visible = false
						GlobalAudio.play_sound(Paths.sound("CS_select"), 0.7)
					else:
						accept_now = true
					break
			if Rect2(1280 * 0.65, 720 * 0.2, 300, 500).has_point(p):
				accept_now = true
	elif event is InputEventScreenTouch and event.pressed and event.index == 0:
		_deselect()
		return
	_wrap_cursor()
	if accept_now:
		_update_lock_anims(true)
		_accept()

func _in_grid_area(p: Vector2) -> bool:
	return Rect2(GRP_POS + Vector2(0, 0), GRP_SPREAD * Vector2(3, 3) + Vector2(40, 40)).has_point(p)

func _grid_tap(p: Vector2) -> bool:
	for i in icons.size():
		if _grid_hitbox(i).has_point(p):
			var c := Vector2i(i % 3 - 1, i / 3 - 1)
			if c != cursor:
				cursor = c
				cursor_deny.visible = false
				GlobalAudio.play_sound(Paths.sound("CS_select"), 0.7)
				return false
			return true
	return false

func _wrap_cursor() -> void:
	cursor.x = wrapi(cursor.x, -1, 2)
	cursor.y = wrapi(cursor.y, -1, grid_rows - 1)

# ---------------------------------------------------------------- per frame
func _process(delta: float) -> void:
	# hold-to-repeat (spamOnStep at the music's step rate)
	if allow_input and not pressed_select and not DebugConsole.is_open:
		for a in _hold.keys():
			if Input.is_action_pressed(a):
				_hold[a] += delta
				if _hold[a] >= 0.5:
					_spam[a] = true
			else:
				_hold[a] = 0.0
				_spam.erase(a)
	var t := GlobalAudio.music_time_ms()
	var step := int(t / (60000.0 / MUSIC_BPM / 4.0))
	if step != _last_step:
		_last_step = step
		if not _spam.is_empty():
			GlobalAudio.play_sound(Paths.sound("CS_select"), 0.7)
			cursor_deny.visible = false
			for a in _spam.keys():
				_hold[a] = 0.0
				match a:
					"menu_up": cursor.y -= 1
					"menu_down": cursor.y += 1
					"menu_left": cursor.x -= 1
					"menu_right": cursor.x += 1
			_wrap_cursor()
	var beat := int(t / (60000.0 / MUSIC_BPM))
	if beat != _last_beat:
		_last_beat = beat
		if player_chill.cur_anim_name == "idle" and player_chill.finished:
			_play(player_chill, "idle")
		if gf_chill.cur_anim_name == "idle" and beat % 2 == 0:
			_play(gf_chill, "idle")

	var sel := _current_index()
	var pid = available.get(sel, null)
	if pid != null and _is_seen(pid):
		if not pressed_select:
			_set_cur_char(pid)
	else:
		_set_cur_char("locked")
		gf_chill.visible = false
	_update_lock_anims(false)
	if cursor != _last_cursor:
		_last_cursor = cursor
		_ensure_cursor_visible()
	_update_positions(delta)

func _update_positions(delta: float) -> void:
	if auto_follow:
		var target := Vector2(640, 360) + Vector2(cursor) * 10.0
		cam_follow = target
		var goal := cam_follow - Vector2(640, 360)
		cam_scroll = cam_scroll.lerp(goal, 1.0 - pow(1.0 - 0.01, delta * 60.0))
	else:
		cam_scroll = cam_follow - Vector2(640, 360)
	for t in _tracked:
		var n: Node2D = t[0]
		if is_instance_valid(n):
			n.position = t[1] - cam_scroll * (t[2] as Vector2)
	nametag.position = nametag_mid
	if grid_rows > 3:
		grid_scroll = _smooth(grid_scroll, grid_scroll_target, delta, 0.1)
		if absf(grid_scroll - grid_scroll_target) < 0.005:
			grid_scroll = grid_scroll_target
	_update_icon_positions()
	_lerp_cursor(delta)
	fade_rect.size = vs()

# ---------------------------------------------------------------- shaders
static func _mosaic_shader() -> Shader:
	var s := Shader.new()
	s.code = """shader_type canvas_item;
uniform vec2 block = vec2(1.0);
varying vec4 mod_c;
void vertex() { mod_c = COLOR; }
void fragment() {
	vec2 tsz = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 b = max(block, vec2(1.0));
	vec2 uv = (floor(UV * tsz / b) * b + b * 0.5) / tsz;
	if (b.x <= 1.0 && b.y <= 1.0) uv = UV;
	COLOR = texture(TEXTURE, uv) * mod_c;
}"""
	return s

static func _blue_fade_shader() -> Shader:
	var s := Shader.new()
	s.code = """shader_type canvas_item;
uniform sampler2D SCREEN_TEX : hint_screen_texture, filter_linear;
uniform float fade = 1.0;
void fragment() {
	vec4 tex = texture(SCREEN_TEX, SCREEN_UV);
	vec4 c = mix(vec4(0.0, 0.0, tex.b, tex.a) * fade, tex * fade, fade);
	COLOR = vec4(c.rgb, 1.0);
}"""
	return s

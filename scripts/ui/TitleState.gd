extends MenuBase
## Port (simplified) of funkin.ui.title.TitleState: logo bump, GF dance, "Press Enter/Tap to begin".

var logo: FunkinSprite
var gf_dance: FunkinSprite
var title_text: FunkinSprite
var conductor := Conductor.new()
var last_beat := -1
var danced := false
var transitioning := false
var _logo_base_scale := Vector2.ONE
var _gf_base_scale := Vector2.ONE

static func _first_atlas_prefix(atlas: SparrowAtlas) -> String:
	if atlas == null or atlas.frames.is_empty():
		return ""
	var n := str(atlas.frames[0].get("name", ""))
	var i := n.length() - 1
	while i >= 0 and n[i] >= "0" and n[i] <= "9":
		i -= 1
	return n.substr(0, i + 1)

func _build_logo(off: Vector2) -> void:
	var data := Paths.load_title_logo(Save.title_logo)
	logo = FunkinSprite.new()
	if str(data.get("kind", "")) == "sparrow":
		var atlas := SparrowAtlas.from_texture_and_xml(data.get("tex"), str(data.get("xml", "")), str(data.get("key", "")))
		if atlas != null and not atlas.frames.is_empty():
			logo.load_sparrow_atlas(atlas)
			logo.add_by_prefix("bump", "logo bumpin", 24, false)
			if not logo.anims.has("bump"):
				var pref := _first_atlas_prefix(atlas)
				if pref != "":
					logo.add_by_prefix("bump", pref, 24, false)
				if not logo.anims.has("bump"):
					logo.add_frames_anim("bump", atlas.frames.duplicate(), 24.0, false)
			logo.play("bump")
		elif data.get("tex") != null:
			logo.load_texture(data.get("tex"))
	elif data.get("tex") != null:
		logo.load_texture(data.get("tex"))
	else:
		logo.load_sparrow("logoBumpin")
		logo.add_by_prefix("bump", "logo bumpin", 24, false)
		logo.play("bump")

	var fsz := logo.frame_size()
	if str(data.get("kind", "")) == "image" and fsz.x > 0.0 and fsz.y > 0.0:
		var fit := minf(1.0, minf(560.0 / fsz.x, 380.0 / fsz.y))
		logo.scale = Vector2(fit, fit)
		logo.position = Vector2(40.0, 36.0) + off
	else:
		logo.position = Vector2(-150, -100) + off
	_logo_base_scale = logo.scale
	add_child(logo)

func _build_title_character(off: Vector2) -> void:
	var data := Paths.load_title_character(Save.title_character)
	gf_dance = FunkinSprite.new()
	if str(data.get("kind", "")) == "sparrow":
		var atlas := SparrowAtlas.from_texture_and_xml(data.get("tex"), str(data.get("xml", "")), str(data.get("key", "")))
		if atlas != null and not atlas.frames.is_empty():
			gf_dance.load_sparrow_atlas(atlas)
			var left := [30]
			for i in 15: left.append(i)
			var right := []
			for i in range(15, 30): right.append(i)
			gf_dance.add_by_prefix("danceLeft", "gfDance", 24, false, left)
			gf_dance.add_by_prefix("danceRight", "gfDance", 24, false, right)
			if not gf_dance.anims.has("danceLeft") or not gf_dance.anims.has("danceRight"):
				gf_dance.add_by_prefix("danceLeft", "danceLeft", 24, false)
				gf_dance.add_by_prefix("danceRight", "danceRight", 24, false)
			if not gf_dance.anims.has("danceLeft") or not gf_dance.anims.has("danceRight"):
				var pref := _first_atlas_prefix(atlas)
				if pref != "":
					gf_dance.add_by_prefix("danceLeft", pref, 24, false)
					gf_dance.add_by_prefix("danceRight", pref, 24, false)
				if not gf_dance.anims.has("danceLeft"):
					gf_dance.add_frames_anim("danceLeft", atlas.frames.duplicate(), 24.0, false)
					gf_dance.add_frames_anim("danceRight", atlas.frames.duplicate(), 24.0, false)
			gf_dance.play("danceRight")
		elif data.get("tex") != null:
			gf_dance.load_texture(data.get("tex"))
	elif data.get("tex") != null:
		gf_dance.load_texture(data.get("tex"))
	else:
		gf_dance.load_sparrow("gfDanceTitle")
		var left := [30]
		for i in 15: left.append(i)
		var right := []
		for i in range(15, 30): right.append(i)
		gf_dance.add_by_prefix("danceLeft", "gfDance", 24, false, left)
		gf_dance.add_by_prefix("danceRight", "gfDance", 24, false, right)
		gf_dance.play("danceRight")

	var fsz := gf_dance.frame_size()
	if str(data.get("kind", "")) == "image" and fsz.x > 0.0 and fsz.y > 0.0:
		var fit := minf(1.0, minf(620.0 / fsz.x, 580.0 / fsz.y))
		gf_dance.scale = Vector2(fit, fit)
	gf_dance.position = Vector2(1280 * 0.4, 720 * 0.07) + off
	_gf_base_scale = gf_dance.scale
	add_child(gf_dance)

func _ready() -> void:
	GlobalAudio.play_menu_music()
	conductor.set_bpm_single(102.0)
	var off := Vector2((vs().x - 1280.0) / 2.0, 0)
	var bg := ColorRect.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.color = Color.BLACK
	bg.size = vs()
	add_child(bg)
	_build_logo(off)
	_build_title_character(off)
	title_text = FunkinSprite.new()
	title_text.load_animate("title-screen-text-mobile" if Save.use_touch() else "title-screen-text")
	title_text.add_by_prefix("idle", "Idle", 24, true)
	title_text.add_by_prefix("press", "Confirm", 24, false)
	title_text.play("idle")
	title_text.position = Vector2(100, 720 * 0.8) + off
	if title_text.anims.has("idle"):
		var f: Dictionary = title_text.anims["idle"]["frames"][0]
		title_text.offset = (f["bounds"] as Rect2).position
	add_child(title_text)
	var ver := MenuBase.make_label("FNF Godot v25 (V-Slice port) - Godot " + Engine.get_version_info()["string"], 16)
	ver.position = Vector2(8, vs().y - 24)
	add_child(ver)
	var modline := MenuBase.make_label("Mods: %d  -  %s" % [Paths.mods.size(), Paths.mods_root()], 14)
	modline.position = Vector2(8, vs().y - 44)
	add_child(modline)
	Transition.flash(Color.WHITE, 1.5)

func _process(_delta: float) -> void:
	conductor.update(GlobalAudio.music_time_ms())
	if conductor.current_beat != last_beat:
		last_beat = conductor.current_beat
		if logo.anims.has("bump"):
			logo.play("bump", true)
		else:
			logo.scale = _logo_base_scale * 1.05
			create_tween().tween_property(logo, "scale", _logo_base_scale, 0.18)
		danced = not danced
		var d_anim := "danceLeft" if danced else "danceRight"
		if gf_dance.anims.has(d_anim):
			gf_dance.play(d_anim, true)
		else:
			gf_dance.scale = _gf_base_scale * 1.03
			create_tween().tween_property(gf_dance, "scale", _gf_base_scale, 0.18)

func on_accept() -> void:
	if transitioning:
		return
	transitioning = true
	input_locked = true
	title_text.play("press", true)
	Transition.flash(Color.WHITE, 1.0)
	GlobalAudio.sfx("confirmMenu", 0.7)
	get_tree().create_timer(1.5).timeout.connect(func(): Transition.switch_state("res://scripts/ui/MainMenuState.gd"))

func on_tap(_pos: Vector2) -> void:
	on_accept()

func on_back() -> void:
	get_tree().quit()

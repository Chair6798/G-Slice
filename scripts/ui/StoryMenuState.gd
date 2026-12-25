extends MenuBase
## Port (simplified) of funkin.ui.story.StoryMenuState using data/levels/*.json.

var levels: Array = []
var cur_level := 0
var difficulties := ["easy", "normal", "hard"]
var cur_diff := 1
var title_sprites: Array = []
var prop_sprites: Array = []
var yellow: ColorRect
var props_root: Node2D
var diff_sprite: FunkinSprite
var arrow_left: FunkinSprite
var arrow_right: FunkinSprite
var tracks_label: Label
var score_label: Label
var name_label: Label
var conductor := Conductor.new()
var last_beat := -1
var shown_score := 0.0
static var last_level := 0
static var last_diff := 1

func _ready() -> void:
	DebugConsole.mark_menu_entered()
	GlobalAudio.play_menu_music()
	conductor.set_bpm_single(102.0)
	levels = LevelData.list_levels(true)
	cur_level = clampi(last_level, 0, levels.size() - 1)
	cur_diff = last_diff
	var w := vs().x
	var fx := frame_x()
	var black := ColorRect.new(); black.mouse_filter = Control.MOUSE_FILTER_IGNORE; black.color = Color.BLACK; black.size = vs(); add_child(black)
	# Level titles (behind the yellow strip)
	for i in levels.size():
		var lv := LevelData.fetch(levels[i])
		var t := FunkinSprite.image(Paths.image(lv["titleAsset"]))
		t.centered = true
		t.position = Vector2(w / 2.0, 480 + i * 120)
		add_child(t)
		title_sprites.append(t)
	var top := ColorRect.new(); top.mouse_filter = Control.MOUSE_FILTER_IGNORE; top.color = Color.BLACK; top.size = Vector2(w, 56); add_child(top)
	yellow = ColorRect.new(); yellow.mouse_filter = Control.MOUSE_FILTER_IGNORE; yellow.position = Vector2(0, 56); yellow.size = Vector2(w, 400); add_child(yellow)
	props_root = Node2D.new(); add_child(props_root)
	score_label = MenuBase.make_label("LEVEL SCORE: 0", 32)
	score_label.position = Vector2(10, 10)
	add_child(score_label)
	name_label = MenuBase.make_label("", 32, Color(1, 1, 1, 0.7))
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	name_label.size = Vector2(600, 40)
	name_label.position = Vector2(w - 610, 10)
	add_child(name_label)
	tracks_label = MenuBase.make_label("", 32, Color("#E55777"))
	tracks_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tracks_label.size = Vector2(360, 300)
	tracks_label.position = Vector2(maxf(fx, safe_rect().position.x) + 1280.0 * 0.05 - 60, 500)
	add_child(tracks_label)
	# Difficulty selector (kept fully inside the centered frame / screen)
	var dx := _diff_x()
	arrow_left = FunkinSprite.new(); arrow_left.load_sparrow("storymenu/ui/arrows")
	arrow_left.add_by_prefix("idle", "leftIdle0"); arrow_left.add_by_prefix("press", "leftConfirm0"); arrow_left.play("idle")
	arrow_left.position = Vector2(dx, 480); add_child(arrow_left)
	arrow_right = FunkinSprite.new(); arrow_right.load_sparrow("storymenu/ui/arrows")
	arrow_right.add_by_prefix("idle", "rightIdle0"); arrow_right.add_by_prefix("press", "rightConfirm0"); arrow_right.play("idle")
	arrow_right.position = Vector2(_diff_right_x(), 480); add_child(arrow_right)
	diff_sprite = FunkinSprite.new(); diff_sprite.centered = true; add_child(diff_sprite)
	add_back_button()
	_change_level(0, false)
	_change_diff(0, false)

func _process(delta: float) -> void:
	conductor.update(GlobalAudio.music_time_ms())
	for i in title_sprites.size():
		var t: FunkinSprite = title_sprites[i]
		var ty := 480.0 + (i - cur_level) * 120.0 + 40.0
		t.position.y = lerpf(t.position.y, ty, 1.0 - exp(-delta * 10.0))
		t.modulate.a = 1.0 if i == cur_level else 0.6
	if conductor.current_beat != last_beat:
		last_beat = conductor.current_beat
		for p in prop_sprites:
			if p.anims.has("danceLeft"):
				var d: bool = not p.get_meta("d", false); p.set_meta("d", d)
				p.play("danceLeft" if d else "danceRight", true)
			elif p.cur_anim_name == "idle":
				p.play("idle", true)
	var target := float(Save.get_level_score(levels[cur_level], difficulties[cur_diff]))
	shown_score = lerpf(shown_score, target, 0.3)
	score_label.text = "LEVEL SCORE: " + str(int(round(shown_score)))
	var dx := _diff_x()
	diff_sprite.position.x = (dx + 48.0 + _diff_right_x()) / 2.0
	diff_sprite.position.y = lerpf(diff_sprite.position.y, 513, 0.5)

## Difficulty arrows anchored to the right edge like V-Slice (FlxG.width - 410 / FlxG.width - 35),
## measured from the safe area so a notch / rounded corner never cuts them.
func _diff_x() -> float:
	return safe_rect().end.x - 410.0

func _diff_right_x() -> float:
	return safe_rect().end.x - 35.0 - 23.0

func _change_level(d: int, sound := true) -> void:
	cur_level = wrapi(cur_level + d, 0, levels.size())
	last_level = cur_level
	if sound:
		GlobalAudio.sfx("scrollMenu", 0.4)
	var lv := LevelData.fetch(levels[cur_level])
	yellow.color = Color.html(lv["background"])
	name_label.text = lv["name"]
	var tracks := "TRACKS\n\n"
	for s in lv["songs"]:
		var song := SongRegistry.fetch(s)
		tracks += (song.get_song_name() if song else s).to_upper() + "\n"
	tracks_label.text = tracks
	for p in prop_sprites:
		if is_instance_valid(p):
			if p.get_parent() != null:
				p.get_parent().remove_child(p)
			p.free()
	prop_sprites.clear()
	Paths.evict_unreferenced_textures()
	var props: Array = lv.get("props", [])
	for i in props.size():
		var pd: Dictionary = props[i]
		var s := FunkinSprite.new()
		var ap := str(pd.get("assetPath", ""))
		if ap == "":
			continue
		if Paths.exists(Paths.image(ap, ".xml")):
			s.load_sparrow(ap)
		else:
			s.load_image(Paths.image(ap))  # LevelProp without a Sparrow sheet: a static graphic (Tricky's CLOWN week)
		for a in pd.get("animations", []):
			var ao: Array = a.get("offsets", [0, 0])
			s.add_by_prefix(str(a.get("name")), str(a.get("prefix")), float(a.get("frameRate", 24)), bool(a.get("looped", false)), a.get("frameIndices", []), Vector2(float(ao[0]), float(ao[1])))
		var start_anim := str(pd.get("startingAnimation", ""))
		if start_anim != "" and s.anims.has(start_anim): s.play(start_anim)
		elif s.anims.has("danceLeft"): s.play("danceLeft")
		elif s.anims.has("idle"): s.play("idle")
		var sc := float(pd.get("scale", 1.0)) * (6.0 if bool(pd.get("isPixel", false)) else 1.0)
		s.scale = Vector2(sc, sc)
		s.flip_x = bool(pd.get("flipX", false))
		s.modulate.a = float(pd.get("alpha", 1.0))
		var off: Array = pd.get("offsets", [0, 0])
		# Level.buildProps: x = offsets[0] + FlxG.width * 0.25 * index (1280-wide frame, centered on wide screens)
		# LevelProp: y = offsets[1] in screen space (the band starts at y=56; no extra shift)
		# FlxSprite scales around its center (origin = width/2,height/2), our node scales around the top-left: compensate.
		var fs := s.frame_size()
		s.position = Vector2(frame_x() + float(off[0]) + 1280.0 * 0.25 * i, float(off[1])) + fs * (1.0 - sc) / 2.0
		props_root.add_child(s)
		prop_sprites.append(s)

func _change_diff(d: int, sound := true) -> void:
	cur_diff = wrapi(cur_diff + d, 0, difficulties.size())
	last_diff = cur_diff
	diff_sprite.load_image(Paths.image("storymenu/difficulties/" + difficulties[cur_diff]))
	diff_sprite.position.y = 480
	diff_sprite.modulate.a = 0.0
	create_tween().tween_property(diff_sprite, "modulate:a", 1.0, 0.07)
	if sound:
		GlobalAudio.sfx("scrollMenu", 0.4)
	if d < 0: _flash_arrow(arrow_left)
	elif d > 0: _flash_arrow(arrow_right)

func _flash_arrow(a: FunkinSprite) -> void:
	a.play("press", true)
	get_tree().create_timer(0.15).timeout.connect(func(): if is_instance_valid(a): a.play("idle"))

func on_up() -> void: _change_level(-1)
func on_down() -> void: _change_level(1)
func on_left() -> void: _change_diff(-1)
func on_right() -> void: _change_diff(1)

func on_tap(pos: Vector2) -> void:
	if Rect2(arrow_left.position - Vector2(20, 20), arrow_left.get_size() + Vector2(40, 40)).has_point(pos):
		on_left(); return
	if Rect2(arrow_right.position - Vector2(20, 20), arrow_right.get_size() + Vector2(40, 40)).has_point(pos):
		on_right(); return
	for i in title_sprites.size():
		var t: FunkinSprite = title_sprites[i]
		var size := t.frame_size() + Vector2(40, 30)
		if Rect2(t.position - size / 2.0, size).has_point(pos):
			if i == cur_level: on_accept()
			else: _change_level(i - cur_level)
			return

func on_accept() -> void:
	input_locked = true
	last_level = cur_level
	last_diff = cur_diff
	GlobalAudio.sfx("confirmMenu", 0.7)
	for p in prop_sprites:
		if p.anims.has("confirm"):
			p.play("confirm", true)
	var t: FunkinSprite = title_sprites[cur_level]
	var tw := create_tween().set_loops(10)
	tw.tween_callback(func(): t.tint = Color("#33ffff") if t.tint == Color.WHITE else Color.WHITE)
	tw.tween_interval(0.05)
	var lv := LevelData.fetch(levels[cur_level])
	var playlist: Array = lv["songs"]
	get_tree().create_timer(1.0).timeout.connect(func():
		Transition.switch_state("res://scripts/play/PlayState.gd", {
			"song": playlist[0], "difficulty": difficulties[cur_diff], "story": true,
			"playlist": playlist, "level_id": levels[cur_level], "campaign_score": 0}))

func on_back() -> void:
	input_locked = true
	GlobalAudio.sfx("cancelMenu", 0.6)
	Transition.switch_state("res://scripts/ui/MainMenuState.gd")

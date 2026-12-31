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

# Mod script support (modules hooked to StoryMenuState, ScriptedLevel overrides).
var hx_added: Array = []
var _hx_state_shim = null
var hx_modules: Array = []
var hx_level_props = HxShims.LevelPropsGroupShim.new()
var hx_exiting := false
var hx_high_score := 0
var _hx_pending_accept := false
# V-Slice puts the selected LevelTitle's top at y=480 and spaces titles by their height + 20.
# Use a slightly larger gap so every week title reads as separate.
const TITLE_TOP := 480.0
const TITLE_GAP := 32.0
const TITLE_MIN_ABOVE_STEP := 125.0

func _hx_start_modules() -> void:
	if not is_inside_tree(): return
	hx_modules = HxBridge.get_all_modules("StoryMenuState")
	if hx_modules.is_empty(): return
	HxBridge.dispatch(hx_modules, "onStateChangeEnd", {"targetState": get_hx_state_shim()})
	_hx_sync_positions()
	if _hx_has_level_script():
		hx_update_props_scripted()
		hx_update_text()

func get_hx_state_shim():
	if _hx_state_shim == null:
		_hx_state_shim = HxShims.StoryMenuStateShim.new()
	_hx_state_shim.node = self
	return _hx_state_shim

func _hx_level():
	if levels.is_empty(): return null
	return HxShims.level_for(str(levels[cur_level]))

func _hx_has_level_script() -> bool:
	if levels.is_empty(): return false
	HxBridge.load_all()
	return HxBridge.scripts.get("level", {}).has(str(levels[cur_level]))

## Flixel draws a sprite around origin = frame centre and subtracts offset after scaling:
## drawn = x - offset + origin * (1 - scale) + pixel * scale.
## FunkinSprite's node scale multiplies (pixel - offset), so compensate the node position.
## Screen anchors (right edge for the switcher) stay in full FlxG.width coordinates.
func _hx_menu_position(s: FunkinSprite) -> Vector2:
	var one := Vector2.ONE - s.scale
	var result := s.world_pos + s.frame_size() * 0.5 * one - s.offset * one
	if s.has_meta("hx_prop_index"):
		# Keep G-Slice's centred 1280-wide prop layout on wide screens, as for native props.
		var i := int(s.get_meta("hx_prop_index", 0))
		result.x += frame_x() + 1280.0 * 0.25 * i - vs().x * 0.25 * i
	var prev_offset: Vector2 = s.get_meta("hx_drawn_offset", Vector2.ZERO)
	if prev_offset != s.offset:
		s.set_meta("hx_drawn_offset", s.offset)
		s.queue_redraw()
	return result

## Script sprites use FlxSprite.x/y (world_pos); menus draw Node2D.position.
func _hx_sync_positions() -> void:
	for n in hx_added:
		if n != null and is_instance_valid(n) and n is FunkinSprite:
			(n as FunkinSprite).position = _hx_menu_position(n as FunkinSprite)
	for p in prop_sprites:
		if p != null and is_instance_valid(p) and p.get_parent() == props_root and p.has_meta("hx_prop_index"):
			p.position = _hx_menu_position(p as FunkinSprite)

func _title_heights() -> Array:
	var hs: Array = []
	for t in title_sprites:
		hs.append((t as FunkinSprite).frame_size().y * absf((t as FunkinSprite).scale.y))
	return hs

## StoryMenuState.repositionTitles(): absolute top edges, based on the height of each title.
func _title_targets() -> Array:
	var hs := _title_heights()
	var ys: Array = []
	ys.resize(hs.size())
	if hs.is_empty(): return ys
	var c := clampi(cur_level, 0, hs.size() - 1)
	ys[c] = TITLE_TOP
	for i in range(c - 1, -1, -1):
		ys[i] = float(ys[i + 1]) - maxf(float(hs[i]) + TITLE_GAP, TITLE_MIN_ABOVE_STEP)
	for i in range(c + 1, hs.size()):
		ys[i] = float(ys[i - 1]) + float(hs[i - 1]) + TITLE_GAP
	return ys

func _place_title(t: FunkinSprite, top: float) -> void:
	t.set_meta("title_top", top)
	# Titles are centred nodes. Flixel scales around the same centre; offset is subtracted as-is.
	t.position = Vector2(vs().x / 2.0, top + t.frame_size().y / 2.0) - t.offset * (Vector2.ONE - t.scale)
	var prev_offset: Vector2 = t.get_meta("hx_drawn_offset", Vector2.ZERO)
	if prev_offset != t.offset:
		t.set_meta("hx_drawn_offset", t.offset)
		t.queue_redraw()

func _init_title_positions() -> void:
	var ys := _title_targets()
	for i in title_sprites.size():
		_place_title(title_sprites[i] as FunkinSprite, float(ys[i]))

func hx_rebuild_titles() -> void:
	var keep := str(levels[cur_level]) if not levels.is_empty() else ""
	for t in title_sprites:
		if is_instance_valid(t):
			if t.get_parent(): t.get_parent().remove_child(t)
			t.queue_free()
	title_sprites.clear()
	for i in levels.size():
		var lv := LevelData.fetch(levels[i])
		var t := FunkinSprite.image(Paths.image(lv["titleAsset"]))
		t.centered = true
		add_child(t)
		move_child(t, 1 + i)
		title_sprites.append(t)
	var idx := levels.find(keep)
	if idx >= 0: cur_level = idx
	_init_title_positions()

## changeLevel(change): keeps the current level id when it is still in levelList.
func hx_change_level_keep(change: int) -> void:
	if levels.is_empty(): return
	cur_level = wrapi(cur_level + change, 0, levels.size())
	last_level = cur_level
	_change_level(0, false)

func hx_update_text() -> void:
	if levels.is_empty(): return
	var lv := LevelData.fetch(levels[cur_level])
	var names = HxShims.level_call(_hx_level(), "getSongDisplayNames", [difficulties[cur_diff]])
	var tracks := "TRACKS\n\n"
	if names is Array:
		for n in names:
			tracks += str(n).to_upper() + "\n"
	else:
		for sng in lv["songs"]:
			var song := SongRegistry.fetch(sng)
			tracks += (song.get_song_name() if song else sng).to_upper() + "\n"
	tracks_label.text = tracks
	var t = HxShims.level_call(_hx_level(), "getTitle", [])
	name_label.text = str(t) if t != null else str(lv["name"])

## StoryMenuState.updateProps(): props from currentLevel.buildProps(levelProps.members).
func hx_update_props_scripted() -> void:
	if not _hx_has_level_script():
		_change_level(0, false)
		return
	var res = HxShims.level_call(_hx_level(), "buildProps", [hx_level_props.members])
	if not (res is Array):
		return
	var keep: Array = []
	for p in res:
		var n := HxShims.node_of(p)
		if n is FunkinSprite: keep.append(n)
	for p in prop_sprites:
		if is_instance_valid(p) and not keep.has(p):
			if p.get_parent(): p.get_parent().remove_child(p)
			p.queue_free()
	prop_sprites.clear()
	hx_level_props.members = (res as Array).duplicate()
	for i in keep.size():
		var s: FunkinSprite = keep[i]
		s.set_meta("hx_prop_index", i)
		if s.get_parent() != props_root:
			if s.get_parent(): s.get_parent().remove_child(s)
			props_root.add_child(s)
		prop_sprites.append(s)
	_hx_sync_positions()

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
		add_child(t)
		title_sprites.append(t)
	_init_title_positions()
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
	# Deferred: Transition.current is set only after this state is added, and FlxG.state must be this StoryMenuState.
	_hx_start_modules.call_deferred()

func _process(delta: float) -> void:
	conductor.update(GlobalAudio.music_time_ms())
	if not hx_modules.is_empty():
		HxBridge.dispatch(hx_modules, "onUpdate", {"elapsed": delta})
		HxApi.flxg.signals.postUpdate.dispatch()
		_hx_sync_positions()
		if _hx_pending_accept:
			_hx_pending_accept = false
			# X-PANSION starts a non-BF bonus week variant itself (its own selectedLevel flag is private to the module).
			var mod_starts := false
			var bm = HxBridge.get_module("BonusWeekStoryMode")
			var cs = bm.call_hx("get_curSelected") if bm != null else null
			if bm != null:
				mod_starts = cs != null and int(cs) != 0
			if not input_locked and not mod_starts:
				_start_selected_level()
		HxShims.TouchUtilShim.end_frame()
		HxShims.StoryControlsShim.edge.clear()
	var title_ys := _title_targets()
	# V-Slice: MathUtil.smoothLerpPrecision(y, targetY, elapsed, 0.451), precision 0.01.
	var title_k := 1.0 - pow(0.01, delta / 0.451)
	for i in title_sprites.size():
		var t: FunkinSprite = title_sprites[i]
		var top := float(t.get_meta("title_top", title_ys[i]))
		top = lerpf(top, float(title_ys[i]), title_k)
		_place_title(t, top)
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
	if not hx_modules.is_empty() and _hx_has_level_script():
		hx_update_text()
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
	if not hx_modules.is_empty() and _hx_has_level_script():
		hx_update_props_scripted()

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
	# Mod switcher arrows (X-PANSION bonus week) get the tap first; their module handles it on release.
	for n in hx_added:
		if n != null and is_instance_valid(n) and n is FunkinSprite and (n as CanvasItem).visible and (n as CanvasItem).modulate.a > 0.05:
			var r := HxShims.TouchUtilShim._node_screen_rect(n)
			if r.has_point(pos):
				return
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
	# Let StoryMenuState modules see ACCEPT / the tap first (X-PANSION starts the chosen player variant itself).
	if not hx_modules.is_empty() and not levels.is_empty() and str(levels[cur_level]) == "bonusweek":
		_hx_pending_accept = true
		return
	_start_selected_level()

func _start_selected_level() -> void:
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
	hx_exiting = true
	GlobalAudio.sfx("cancelMenu", 0.6)
	Transition.switch_state("res://scripts/ui/MainMenuState.gd")

func _hx_on_switch_arrow(pos: Vector2) -> bool:
	if levels.is_empty() or str(levels[cur_level]) != "bonusweek" or input_locked:
		return false
	for n in hx_added:
		if n != null and is_instance_valid(n) and n is FunkinSprite and (n as FunkinSprite).anims.has("select") and (n as CanvasItem).visible and (n as CanvasItem).modulate.a > 0.05:
			if HxShims.TouchUtilShim._node_screen_rect(n).has_point(pos):
				return true
	return false

## Feed touches / mouse clicks to TouchUtil so StoryMenuState modules can use TouchUtil.pressAction (Android taps).
func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var kc: int = event.keycode if event.keycode != 0 else event.physical_keycode
		HxShims.StoryControlsShim.notify_key(kc, event.pressed, event.echo)
	if hx_modules.is_empty():
		return
	if event is InputEventScreenTouch:
		HxShims.TouchUtilShim.notify_touch(event.pressed, event.position, event.index)
		# Switcher arrows drawn over the back button area get the tap (the module switches on release).
		if not event.pressed and _hx_on_switch_arrow(event.position):
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		HxShims.TouchUtilShim.notify_drag(event.position, event.index)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		HxShims.TouchUtilShim.notify_touch(event.pressed, event.position, -1)

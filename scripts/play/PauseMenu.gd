class_name PauseMenu
extends Node2D
## Port (simplified) of funkin.play.PauseSubState: Resume / Restart Song / Exit to Menu, touch + keys.

signal resume_requested
signal restart_requested
signal exit_requested

var items := ["Resume", "Restart Song", "Song Options", "Exit to Menu"]
const MAIN_ITEMS := ["Resume", "Restart Song", "Song Options", "Exit to Menu"]
var play: Node
var in_song_options := false
var actions: Array = ["resume", "restart", "options", "exit"]
var difficulty_choices: Array = []
var difficulty_index := 0
var _options_hint: Label
var _changing := false
var item_nodes: Array = []
var cur := 0
var bg: ColorRect
var music: AudioStreamPlayer
var info_labels: Array = []
var _touch_start := Vector2.ZERO
var _touch_moved := false
var _scroll_y := 0.0

func setup(song_name: String, difficulty: String, deaths: int) -> void:
	var vs := get_viewport_rect().size
	bg = ColorRect.new()
	bg.color = Color(0, 0, 0, 0)
	bg.size = vs
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	create_tween().tween_property(bg, "color:a", 0.6, 0.4)
	var font := Paths.font()
	var lines := [song_name, difficulty.to_upper(), "%d Blue Balls" % deaths]
	for i in lines.size():
		var l := Label.new()
		l.text = lines[i]
		l.add_theme_font_override("font", font)
		l.add_theme_font_size_override("font_size", 32)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.size = Vector2(600, 40)
		l.position = Vector2(vs.x - 620, 15 + i * 32)
		l.modulate.a = 0
		add_child(l)
		create_tween().tween_property(l, "modulate:a", 1.0, 0.4).set_delay(0.3 + i * 0.2)
	for i in items.size():
		var t := AtlasText.new(items[i], "bold")
		add_child(t)
		item_nodes.append(t)
	music = AudioStreamPlayer.new()
	var s := Paths.audio(Paths.music("breakfast"))
	if s:
		s = s.duplicate()
		s.loop = true
		music.stream = s
		music.volume_db = linear_to_db(0.01)
		add_child(music)
		music.play(randf() * maxf(1.0, s.get_length() / 2.0))
		create_tween().tween_property(music, "volume_db", linear_to_db(0.5), 10.0)
	if Save.use_touch():
		var hint := Label.new()
		hint.text = "Tap an option to select, tap again to confirm"
		hint.add_theme_font_override("font", font)
		hint.add_theme_font_size_override("font_size", 18)
		hint.position = Vector2(20, vs.y - 34)
		add_child(hint)
	_layout(true)

func _layout(instant := false) -> void:
	var vs := get_viewport_rect().size
	var n := item_nodes.size()
	if n == 0:
		return
	var spacing := 120.0
	var height: float = (item_nodes[0] as AtlasText).get_height()
	var top := 135.0
	var bottom := vs.y - 85.0
	if n > 1:
		spacing = minf(spacing, maxf(60.0, (bottom - top - height) / float(n - 1)))
	var first := -cur * spacing + vs.y * 0.48 - 35.0
	var last := (n - 1 - cur) * spacing + vs.y * 0.48 - 35.0
	var shift := 0.0
	if in_song_options:
		shift = (vs.y - (float(n - 1) * spacing + height)) * 0.5 - first
		shift += (top + bottom - vs.y) * 0.5
	else:
		if first < top:
			shift = top - first
		elif last + height > bottom:
			shift = bottom - (last + height)
	var common_scale := 1.0
	if in_song_options:
		for i in n:
			var entry: AtlasText = item_nodes[i]
			var x := (i - cur) * 20.0 + 90.0
			if entry.width > 0.0:
				common_scale = minf(common_scale, (vs.x - maxf(x, 90.0) - 40.0) / entry.width)
	for i in n:
		var t: AtlasText = item_nodes[i]
		var target_y := (i - cur) * spacing + vs.y * 0.48 - 35.0 + shift
		var target_x := (i - cur) * 20.0 + 90.0
		t.scale = Vector2.ONE * maxf(0.3, common_scale)
		if instant:
			t.position = Vector2(target_x, target_y)
		else:
			t.position = t.position.lerp(Vector2(target_x, target_y), 0.25)
		t.modulate.a = 1.0 if i == cur else 0.6

func _process(_delta: float) -> void:
	_layout()
	if in_song_options:
		_refresh_options_labels()

func change(d: int) -> void:
	if _changing or items.is_empty():
		return
	cur = wrapi(cur + d, 0, items.size())
	GlobalAudio.sfx("scrollMenu", 0.4)

func _difficulty_name(d: String) -> String:
	return d.replace("-", " ").replace("_", " ").capitalize()

func _difficulty_changed() -> bool:
	if play == null or difficulty_choices.is_empty():
		return false
	var c: Dictionary = difficulty_choices[difficulty_index]
	return str(c["difficulty"]) != str(play.difficulty) or str(c["variation"]) != str(play.variation)

func _option_labels() -> Dictionary:
	var labels := {
		"vocals": "Mute Vocals on Miss - " + Save.normalize_mute_vocals(Save.mute_vocals_on_miss).capitalize(),
		"botplay": "Botplay - " + ("On" if play != null and play.botplay else "Off"),
		"back": "Back",
	}
	if not difficulty_choices.is_empty():
		var d := _difficulty_name(str(difficulty_choices[difficulty_index]["difficulty"]))
		labels["difficulty"] = "< Difficulty - " + d + " >"
		labels["apply"] = "Restart on " + d
	else:
		labels["difficulty"] = "Difficulty - None"
	return labels

func _hint_text() -> String:
	var action := str(actions[cur]) if cur >= 0 and cur < actions.size() else ""
	match action:
		"vocals":
			return "Saved for all songs. Changes apply immediately."
		"botplay":
			return "Plays notes automatically for this session. Not saved to disk."
		"difficulty":
			if Save.use_touch():
				return "Tap again to choose a difficulty, then select Restart to apply it."
			return "Left / Right or Confirm: choose a difficulty. Then select Restart to apply it."
		"apply":
			return "Restart this song on the selected difficulty."
	return "Return to the pause menu."

func _rebuild_items() -> void:
	for t in item_nodes:
		remove_child(t)
		t.queue_free()
	item_nodes.clear()
	for i in items.size():
		var t := AtlasText.new(items[i], "bold")
		add_child(t)
		item_nodes.append(t)
	cur = clampi(cur, 0, maxi(0, items.size() - 1))
	_layout(true)

func open_song_options() -> void:
	if play == null or not is_instance_valid(play):
		return
	in_song_options = true
	difficulty_choices = play.song_difficulty_choices()
	difficulty_index = 0
	for i in difficulty_choices.size():
		if str(difficulty_choices[i]["difficulty"]) == str(play.difficulty):
			difficulty_index = i
			break
	if _options_hint == null:
		_options_hint = Label.new()
		_options_hint.add_theme_font_override("font", Paths.font())
		_options_hint.add_theme_font_size_override("font_size", 20)
		_options_hint.position = Vector2(20, get_viewport_rect().size.y - 64)
		add_child(_options_hint)
	_options_hint.visible = true
	cur = 0
	_build_song_options()
	GlobalAudio.sfx("confirmMenu", 0.4)

func close_song_options() -> void:
	if not in_song_options or _changing:
		return
	in_song_options = false
	items = MAIN_ITEMS.duplicate()
	actions = ["resume", "restart", "options", "exit"]
	cur = items.find("Song Options")
	if _options_hint:
		_options_hint.visible = false
	_rebuild_items()
	GlobalAudio.sfx("scrollMenu", 0.4)

func _build_song_options() -> void:
	var selected := str(actions[cur]) if cur >= 0 and cur < actions.size() and in_song_options else ""
	actions = ["vocals", "botplay", "difficulty"]
	if _difficulty_changed():
		actions.append("apply")
	actions.append("back")
	var labels := _option_labels()
	items = []
	for a in actions:
		items.append(str(labels[a]))
	var idx := actions.find(selected)
	if idx >= 0:
		cur = idx
	_rebuild_items()
	_refresh_options_labels()

func _refresh_options_labels() -> void:
	if not in_song_options or play == null or not is_instance_valid(play):
		return
	var labels := _option_labels()
	for i in actions.size():
		var value := str(labels.get(actions[i], ""))
		if i < item_nodes.size() and item_nodes[i].text != value:
			item_nodes[i].text = value
			items[i] = value
	if _options_hint:
		_options_hint.text = _hint_text()

func cycle_option(d: int) -> void:
	if not in_song_options or _changing or play == null or not is_instance_valid(play):
		return
	match str(actions[cur]):
		"vocals":
			var modes: Array = Save.MUTE_VOCALS_MODES
			var i := modes.find(Save.normalize_mute_vocals(Save.mute_vocals_on_miss))
			play.change_pause_vocal_mode(str(modes[wrapi(i + d, 0, modes.size())]))
		"botplay":
			play.set_botplay(not play.botplay)
		"difficulty":
			if difficulty_choices.size() <= 1:
				return
			difficulty_index = wrapi(difficulty_index + d, 0, difficulty_choices.size())
			_build_song_options()
		_:
			return
	_refresh_options_labels()
	GlobalAudio.sfx("scrollMenu", 0.4)

func confirm() -> void:
	if _changing or cur < 0 or cur >= actions.size():
		return
	match str(actions[cur]):
		"resume": resume_requested.emit()
		"restart": restart_requested.emit()
		"exit": exit_requested.emit()
		"options": open_song_options()
		"vocals", "botplay", "difficulty": cycle_option(1)
		"apply":
			if play != null and is_instance_valid(play) and _difficulty_changed() and not Transition.busy:
				_changing = true
				GlobalAudio.sfx("confirmMenu", 0.4)
				play.change_difficulty(difficulty_choices[difficulty_index])
		"back": close_song_options()

func _unhandled_input(event: InputEvent) -> void:
	# Enter/Esc are also bound to "pause" in PlayState. _unhandled_input reaches this menu
	# before PlayState, and confirming Resume clears PlayState.paused synchronously, so the
	# same key press must be marked handled or PlayState would instantly re-open the pause.
	if _changing:
		return
	if event.is_action_pressed("menu_up"):
		change(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("menu_down"):
		change(1)
		get_viewport().set_input_as_handled()
	elif in_song_options and event.is_action_pressed("menu_left"):
		cycle_option(-1)
		get_viewport().set_input_as_handled()
	elif in_song_options and event.is_action_pressed("menu_right"):
		cycle_option(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("accept"):
		var vp := get_viewport()
		confirm()
		vp.set_input_as_handled()
	elif event.is_action_pressed("back"):
		var vp := get_viewport()
		if in_song_options:
			close_song_options()
		else:
			resume_requested.emit()
		vp.set_input_as_handled()
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touch_start = event.position
			_touch_moved = false
		else:
			if _touch_moved:
				return
			for i in item_nodes.size():
				var t: AtlasText = item_nodes[i]
				var r := Rect2(t.position - Vector2(20, 20), Vector2(maxf(t.width * t.scale.x, 200) + 40, t.get_height() * t.scale.y + 40))
				if r.has_point(event.position):
					if i == cur:
						confirm()
					else:
						cur = i
						GlobalAudio.sfx("scrollMenu", 0.4)
					return
	elif event is InputEventScreenDrag:
		var dy: float = event.position.y - _touch_start.y
		if absf(dy) > 80:
			change(-1 if dy > 0 else 1)
			_touch_start = event.position
			_touch_moved = true

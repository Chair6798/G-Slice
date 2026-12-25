class_name PauseMenu
extends Node2D
## Port (simplified) of funkin.play.PauseSubState: Resume / Restart Song / Exit to Menu, touch + keys.

signal resume_requested
signal restart_requested
signal exit_requested

var items := ["Resume", "Restart Song", "Exit to Menu"]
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
	for i in item_nodes.size():
		var t: AtlasText = item_nodes[i]
		var target_y := (i - cur) * 120.0 + vs.y * 0.48 - 35
		var target_x := (i - cur) * 20.0 + 90.0
		if instant:
			t.position = Vector2(target_x, target_y)
		else:
			t.position = t.position.lerp(Vector2(target_x, target_y), 0.25)
		t.modulate.a = 1.0 if i == cur else 0.6

func _process(_delta: float) -> void:
	_layout()

func change(d: int) -> void:
	cur = wrapi(cur + d, 0, items.size())
	GlobalAudio.sfx("scrollMenu", 0.4)

func confirm() -> void:
	match cur:
		0: resume_requested.emit()
		1: restart_requested.emit()
		2: exit_requested.emit()

func _unhandled_input(event: InputEvent) -> void:
	# Enter/Esc are also bound to "pause" in PlayState. _unhandled_input reaches this menu
	# before PlayState, and confirming Resume clears PlayState.paused synchronously, so the
	# same key press must be marked handled or PlayState would instantly re-open the pause.
	if event.is_action_pressed("menu_up"):
		change(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("menu_down"):
		change(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("accept"):
		var vp := get_viewport()
		confirm()
		vp.set_input_as_handled()
	elif event.is_action_pressed("back"):
		var vp := get_viewport()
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
				var r := Rect2(t.position - Vector2(20, 20), Vector2(maxf(t.width, 200) + 40, t.get_height() + 40))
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

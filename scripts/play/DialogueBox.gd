class_name DialogueBox
extends Node2D
## Port of funkin.play.cutscene.dialogue.Conversation (Week 6): data/dialogue/conversations/<id>.json with
## speakers (data/dialogue/speakers) and boxes (data/dialogue/boxes): backdrop fade, music, portraits,
## pixel text box animations, typed text (pixelText sound), tap / accept to advance, back to skip.
## Layout = V-Slice formulas (1280x720 screen space): the box group is screen-centred while still empty, so the
## box sits at (640,360)+offsets and the text at box+text.offsets; a speaker is centred by its first (unscaled)
## atlas frame, then offsets + animation offsets; scaling keeps the top-left (updateHitbox).

signal finished

const TYPE_DELAY := 0.04
var conv := {}
var lines: Array = []
var index := -1
var backdrop: ColorRect
var box: FunkinSprite
var speaker: FunkinSprite
var text_label: Label
var music: AudioStreamPlayer
var full_text := ""
var shown := 0
var type_time := 0.0
var typing := false
var ending := false
var _box_id := ""
var _speaker_id := ""
var _box_data := {}
var _speaker_data := {}
var _speaker_anim_off := Vector2.ZERO

static func create(id: String) -> DialogueBox:
	var j = Paths.json(Paths.data("dialogue/conversations/" + id + ".json"))
	if not (j is Dictionary) or not j.has("dialogue"):
		return null
	var d := DialogueBox.new()
	d.conv = j
	d.lines = j["dialogue"]
	return d

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var vs := Vector2(1280, 720)
	backdrop = ColorRect.new()
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.size = vs * 3.0
	backdrop.position = -vs
	var bd: Dictionary = conv.get("backdrop", {})
	var col := _argb(str(bd.get("color", "#00000000")))
	backdrop.color = Color(col.r, col.g, col.b, 0.0)
	add_child(backdrop)
	create_tween().tween_property(backdrop, "color:a", col.a, maxf(0.01, float(bd.get("fadeTime", 0.5))))
	var mus: Dictionary = conv.get("music", {})
	if str(mus.get("asset", "")) != "":
		var st = Paths.audio(Paths.music(str(mus["asset"])))
		if st:
			if bool(mus.get("looped", false)) and "loop" in st:
				st = st.duplicate()
				st.loop = true
			music = AudioStreamPlayer.new()
			music.stream = st
			music.volume_db = linear_to_db(0.01)
			add_child(music)
			music.play()
			create_tween().tween_property(music, "volume_db", linear_to_db(0.8), maxf(0.01, float(mus.get("fadeTime", 1.0))))
	speaker = FunkinSprite.new()
	add_child(speaker)
	box = FunkinSprite.new()
	add_child(box)
	box.animation_finished.connect(_on_box_anim_done)
	text_label = Label.new()
	text_label.position = Vector2(225, 450)
	text_label.size = Vector2(860, 200)
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var f := load("res://assets/fonts/pixel.otf") as Font
	if f: text_label.add_theme_font_override("font", f)
	text_label.add_theme_font_size_override("font_size", 32)
	add_child(text_label)
	_next_line()

static func _argb(s: String) -> Color:
	# V-Slice colours are #AARRGGBB when 8 digits
	var h := s.trim_prefix("#")
	if h.length() == 8:
		return Color.html("#" + h.substr(2) + h.substr(0, 2))
	return Color.html(s)

func _load_box(id: String) -> void:
	if id == _box_id:
		return
	_box_id = id
	var j = Paths.json(Paths.data("dialogue/boxes/" + id + ".json"))
	_box_data = j if j is Dictionary else {}
	box.anims.clear()
	box.cur_anim = {}
	box.cur_anim_name = ""
	box.load_sparrow(str(_box_data.get("assetPath", "")))
	for a in _box_data.get("animations", []):
		box.add_by_prefix(str(a["name"]), str(a["prefix"]), float(a.get("frameRate", 24)), bool(a.get("looped", false)), a.get("frameIndices", []))
	var sc := float(_box_data.get("scale", 5.4))
	box.scale = Vector2(sc, sc)
	var td: Dictionary = _box_data.get("text", {})
	text_label.add_theme_color_override("font_color", Color.html(str(td.get("color", "#3F2021"))))
	var sh := _argb(str(td.get("shadowColor", "#00000000")))
	text_label.add_theme_color_override("font_shadow_color", sh)
	text_label.add_theme_constant_override("shadow_offset_x", int(td.get("shadowWidth", 0)))
	text_label.add_theme_constant_override("shadow_offset_y", int(td.get("shadowWidth", 0)))

func _layout_box() -> void:
	var off: Array = _box_data.get("offsets", [0, 0])
	box.position = Vector2(640.0 + float(off[0]), 360.0 + float(off[1]))
	var td: Dictionary = _box_data.get("text", {})
	var to: Array = td.get("offsets", [0, 0])
	text_label.position = box.position + Vector2(float(to[0]), float(to[1]))
	text_label.size = Vector2(float(td.get("width", 300)), 240)
	text_label.add_theme_font_size_override("font_size", int(td.get("size", 32)))

func _load_speaker(id: String) -> void:
	if id == _speaker_id:
		return
	_speaker_id = id
	var j = Paths.json(Paths.data("dialogue/speakers/" + id + ".json"))
	var d: Dictionary = j if j is Dictionary else {}
	speaker.anims.clear()
	speaker.cur_anim = {}
	speaker.cur_anim_name = ""
	speaker.load_sparrow(str(d.get("assetPath", "")))
	for a in d.get("animations", []):
		speaker.add_by_prefix(str(a["name"]), str(a["prefix"]), float(a.get("frameRate", 24)), bool(a.get("looped", false)))
	var sc := float(d.get("scale", 5.4))
	speaker.scale = Vector2(sc, sc)
	speaker.flip_x = bool(d.get("flipX", false))
	_speaker_data = d
	_speaker_anim_off = Vector2.ZERO
	speaker.set_meta("player", id.begins_with("bf") or id.begins_with("pico") or id.begins_with("nene"))

func _layout_speaker() -> void:
	var fs := Vector2.ZERO
	if speaker._sparrow and not speaker._sparrow.frames.is_empty():
		fs = speaker._sparrow.frames[0]["size"]
	var off: Array = _speaker_data.get("offsets", [0, 0])
	speaker.position = (Vector2(1280, 720) - fs) / 2.0 + Vector2(float(off[0]), float(off[1])) + _speaker_anim_off

func _speaker_anim_offsets(anim: String) -> void:
	# Speaker.playAnimation -> applyAnimationOffsets: only non-zero offsets replace the current ones
	for a in _speaker_data.get("animations", []):
		if str(a.get("name", "")) == anim:
			var o = a.get("offsets", [0, 0])
			if o is Array and o.size() >= 2 and not (float(o[0]) == 0.0 and float(o[1]) == 0.0):
				_speaker_anim_off = Vector2(float(o[0]), float(o[1]))

func _next_line() -> void:
	index += 1
	if index >= lines.size():
		_end()
		return
	var l: Dictionary = lines[index]
	_load_box(str(l.get("box", "default")))
	_load_speaker(str(l.get("speaker", "")))
	var banim := str(l.get("boxAnimation", "speaking"))
	if index > 0 and box.anims.has("click") and banim != "enter":
		banim = "click"
	if box.anims.has(banim):
		box.play(banim, true)
	elif box.anims.has("speaking"):
		box.play("speaking", true)
	var sanim := str(l.get("speakerAnimation", "talk"))
	if speaker.anims.has(sanim):
		speaker.play(sanim, true)
		_speaker_anim_offsets(sanim)
	_layout_box()
	_layout_speaker()
	var parts: Array = l.get("text", [])
	full_text = ""
	for p in parts:
		full_text += str(p)
	shown = 0
	type_time = 0.0
	typing = true
	text_label.text = ""

func _on_box_anim_done(n: String) -> void:
	match n:
		"enter", "click":
			if box.anims.has("speaking") and typing: box.play("speaking", true)
			elif box.anims.has("idle"): box.play("idle", true)
		"sentenceEnd":
			if box.anims.has("idle"): box.play("idle", true)
	_layout_box()

var _bot_wait := 0.0

func _process(delta: float) -> void:
	# botplay (debug/showcase): advance by itself 1 s after a line is fully typed
	if not typing and not ending and HxApi.play_state and is_instance_valid(HxApi.play_state) and HxApi.play_state.botplay:
		_bot_wait += delta
		if _bot_wait > 1.0:
			_bot_wait = 0.0
			advance()
		return
	_bot_wait = 0.0
	if not typing or ending:
		return
	type_time += delta
	while type_time >= TYPE_DELAY and shown < full_text.length():
		type_time -= TYPE_DELAY
		shown += 1
		if shown % 2 == 1 and full_text[shown - 1] != " ":
			GlobalAudio.play_sound(Paths.sound("pixelText"), 0.6)
	text_label.text = full_text.substr(0, shown)
	if shown >= full_text.length():
		_typing_done()

func _typing_done() -> void:
	typing = false
	text_label.text = full_text
	if box.anims.has("sentenceEnd") and box.cur_anim_name != "enter":
		box.play("sentenceEnd", true)

func advance() -> void:
	if ending:
		return
	if typing:
		_typing_done()
		return
	GlobalAudio.play_sound(Paths.sound("clickText"), 0.8)
	_next_line()

func _end() -> void:
	if ending:
		return
	ending = true
	typing = false
	var fade := float(conv.get("outro", {}).get("fadeTime", 1.0))
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "modulate:a", 0.0, maxf(0.01, fade))
	if music:
		tw.tween_property(music, "volume_db", -60.0, maxf(0.01, fade))
	tw.chain().tween_callback(func():
		finished.emit()
		queue_free())

func _input(event: InputEvent) -> void:
	if ending:
		return
	var tap: bool = (event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
	if tap or event.is_action_pressed("accept"):
		get_viewport().set_input_as_handled()
		advance()
	elif event.is_action_pressed("back"):
		get_viewport().set_input_as_handled()
		_end()

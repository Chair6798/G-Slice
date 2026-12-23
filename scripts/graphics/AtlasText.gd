class_name AtlasText
extends Node2D
## Port of funkin.ui.AtlasText (the "Alphabet" menu font) using images/fonts/bold.xml / default.xml.

const SPACE_WIDTH := 40.0

var font_name := "bold"
var text := "":
	set(v):
		text = v
		_rebuild()
var _atlas: SparrowAtlas
var _glyphs: Array = []   # [frames, pos]
var _max_height := 0.0
var _case := 0            # 0 both, 1 upper, 2 lower
var _time := 0.0
var _frame := 0
var width := 0.0
var tint := Color.WHITE

static var _font_info := {}

func _init(t := "", font := "bold") -> void:
	font_name = font
	_atlas = SparrowAtlas.get_atlas(Paths.image("fonts/" + font, ".png"), Paths.image("fonts/" + font, ".xml"))
	_compute_font_info()
	text = t

func _compute_font_info() -> void:
	if _font_info.has(font_name):
		_max_height = _font_info[font_name][0]
		_case = _font_info[font_name][1]
		return
	var has_upper := false
	var has_lower := false
	for f in _atlas.frames:
		_max_height = maxf(_max_height, f["size"].y)
		var n: String = f["name"]
		if n.length() > 0:
			var ch := n[0]
			if ch >= "A" and ch <= "Z": has_upper = true
			if ch >= "a" and ch <= "z": has_lower = true
	_case = 0
	if has_upper != has_lower:
		_case = 1 if has_upper else 2
	_font_info[font_name] = [_max_height, _case]

static func anim_prefix(ch: String) -> String:
	match ch:
		"&": return "-andpersand-"
		"'": return "-apostraphie-"
		"\\": return "-back slash-"
		",": return "-comma-"
		"-": return "-dash-"
		"↓": return "-down arrow-"
		"”": return "-end quote-"
		"!": return "-exclamation point-"
		"/": return "-forward slash-"
		">": return "-greater than-"
		"♥", "♡": return "-heart-"
		"←": return "-left arrow-"
		"<": return "-less than-"
		"*": return "-multiply x-"
		".": return "-period-"
		"?": return "-question mark-"
		"→": return "-right arrow-"
		"“": return "-start quote-"
		"↑": return "-up arrow-"
	return ch

func _rebuild() -> void:
	_glyphs.clear()
	if _atlas == null:
		return
	var t := text
	if _case == 1: t = t.to_upper()
	elif _case == 2: t = t.to_lower()
	var x := 0.0
	var y := 0.0
	for ch in t:
		if ch == " ":
			x += SPACE_WIDTH
			continue
		if ch == "\n":
			x = 0; y += _max_height
			continue
		var frames := _atlas.get_prefix_frames(anim_prefix(ch))
		if frames.is_empty():
			x += SPACE_WIDTH * 0.75
			continue
		var sz: Vector2 = frames[0]["size"]
		_glyphs.append([frames, Vector2(x, y + _max_height - sz.y)])
		x += sz.x
	width = x
	queue_redraw()

func get_height() -> float:
	return _max_height

func _process(delta: float) -> void:
	_time += delta
	var f := int(_time * 24.0)
	if f != _frame:
		_frame = f
		queue_redraw()

func _draw() -> void:
	for g in _glyphs:
		var frames: Array = g[0]
		var fr: Dictionary = frames[_frame % frames.size()]
		FunkinSprite.draw_frame(self, fr, Transform2D(0.0, g[1]), tint)
	draw_set_transform_matrix(Transform2D.IDENTITY)

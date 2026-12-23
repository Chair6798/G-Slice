class_name FPScrollText
extends Node2D
## Port of funkin.ui.freeplay.BGScrollingText: a 5by7 text repeated horizontally and scrolled
## (`speed` = px per 60 fps frame, positive = moving left).

var text := ""
var font: Font
var font_size := 48
var color := Color.WHITE
var speed := 1.0
var width_shit := 1280.0
var placement_offset := 20.0
var _w := 1.0
var _positions: Array = []

func setup(t: String, w: float, bold: bool, size: int) -> FPScrollText:
	font = load("res://assets/fonts/5by7_b.ttf" if bold else "res://assets/fonts/5by7.ttf")
	font_size = size
	width_shit = w
	update_text(t)
	return self

func update_text(t: String) -> void:
	text = t
	# FlxText frameWidth includes a 2px gutter on each side
	_w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 4.0
	_positions.clear()
	var needed := int(ceil(width_shit / _w)) + 1
	for i in needed:
		_positions.append(i * _w + i * 20.0)
	queue_redraw()

func _process(delta: float) -> void:
	if not visible or _positions.is_empty():
		return
	var mv := speed * (delta / (1.0 / 60.0))
	for i in _positions.size():
		_positions[i] -= mv
	if speed > 0:
		for i in _positions.size():
			if _positions[i] < -_w:
				_positions[i] = _positions.max() + _w + placement_offset
	elif speed < 0:
		for i in _positions.size():
			if _positions[i] > _w * 2.0:
				_positions[i] = _positions.min() - _w - placement_offset
	queue_redraw()

func _draw() -> void:
	var asc := font.get_ascent(font_size)
	for x in _positions:
		draw_string(font, Vector2(x + 2.0, 2.0 + asc), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

class_name Hitbox
extends Node2D
## Port of funkin.mobile.ui.FunkinHitbox (V-Slice mobile controls), multitouch.
## Schemes (FunkinHitboxControlSchemes): "Arrows" (default in V-Slice: invisible hit areas that follow the
## enlarged player strums) and "Four Lanes" (full-screen 4 columns with gradient hints).

signal lane_down(dir: int)
signal lane_up(dir: int)

const HINT_COLORS := [Color("#C34B9A"), Color("#00FFFF"), Color("#12FB06"), Color("#F9393F")]

var scheme := "Arrows"
var strumline: Strumline = null
var touches := {}          # touch index -> lane
var lane_counts := [0, 0, 0, 0]
var hint_alpha := [0.0, 0.0, 0.0, 0.0]
var blocked_rects: Array = []   # screen rects where touches are ignored (pause button)
var show_hints := true
var _grad_tex: GradientTexture2D

func _ready() -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([60.0 / 255.0, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1)])
	_grad_tex = GradientTexture2D.new()
	_grad_tex.gradient = g
	_grad_tex.fill = GradientTexture2D.FILL_RADIAL
	_grad_tex.fill_from = Vector2(0.5, 0.5)
	_grad_tex.fill_to = Vector2(1.0, 0.5)
	_grad_tex.width = 128
	_grad_tex.height = 128

func screen_size() -> Vector2:
	return get_viewport_rect().size

func lane_at(pos: Vector2) -> int:
	if DebugConsole.is_open or DebugConsole.is_corner_hit(pos):
		return -1
	for r in blocked_rects:
		if (r as Rect2).has_point(pos):
			return -1
	if HxShims.TouchUtilShim.hits_script_target(pos):
		return -1
	var size := screen_size()
	if scheme == "Four Lanes":
		return clampi(int(pos.x / (size.x / 4.0)), 0, 3)
	# Arrows: areas around each player strum (FunkinHint follows the StrumlineNote, width doubled)
	if strumline == null:
		return -1
	var best := -1
	var best_d := INF
	for i in 4:
		var c: Vector2 = strumline.global_position + strumline.lane_center(i) * strumline.global_scale
		# split strumline: the middle gap belongs to the nearest inner lane
		var half_w := Strumline.NOTE_SPACING * strumline.spacing_scale * strumline.strum_scale * 0.5 + strumline.split_gap * 0.5
		var half_h := Strumline.STRUMLINE_SIZE * strumline.strum_scale * 1.4
		if absf(pos.x - c.x) <= half_w and pos.y >= c.y - half_h and pos.y <= size.y:
			var d := absf(pos.x - c.x)
			if d < best_d:
				best_d = d; best = i
	return best

func _input(event: InputEvent) -> void:
	if not visible or DebugConsole.is_open:
		return
	if event is InputEventScreenTouch:
		var pos: Vector2 = get_viewport().get_canvas_transform().affine_inverse() * event.position
		pos = event.position
		if event.pressed:
			var lane := lane_at(pos)
			if lane >= 0:
				touches[event.index] = lane
				_press(lane)
		else:
			if touches.has(event.index):
				_release(touches[event.index])
				touches.erase(event.index)
	elif event is InputEventScreenDrag:
		if touches.has(event.index):
			var lane := lane_at(event.position)
			var old: int = touches[event.index]
			if lane != old:
				_release(old)
				if lane >= 0:
					touches[event.index] = lane
					_press(lane)
				else:
					touches.erase(event.index)

func _press(lane: int) -> void:
	lane_counts[lane] += 1
	if lane_counts[lane] == 1:
		lane_down.emit(lane)

func _release(lane: int) -> void:
	lane_counts[lane] = maxi(0, lane_counts[lane] - 1)
	if lane_counts[lane] == 0:
		lane_up.emit(lane)

func is_held(lane: int) -> bool:
	return lane_counts[lane] > 0

func release_all() -> void:
	for idx in touches.keys():
		_release(touches[idx])
	touches.clear()

func _process(delta: float) -> void:
	if scheme != "Four Lanes":
		return
	var changed := false
	for i in 4:
		# INVISIBLE_TILL_PRESS style: 0.3 when pressed, ~0 when released
		var target := 0.3 if lane_counts[i] > 0 else 0.0
		var a: float = move_toward(hint_alpha[i], target, delta / 0.08 * 0.3)
		if a != hint_alpha[i]:
			hint_alpha[i] = a
			changed = true
	if changed:
		queue_redraw()

func _draw() -> void:
	if scheme != "Four Lanes" or not show_hints:
		return
	var size := screen_size()
	var w := size.x / 4.0
	var label_h := size.y * 0.035
	for i in 4:
		var col: Color = HINT_COLORS[i]
		var r := Rect2(i * w, 0, w, size.y)
		if hint_alpha[i] > 0.001:
			draw_texture_rect(_grad_tex, r, false, Color(col.r, col.g, col.b, hint_alpha[i]))
		# Lane labels (thin gradient bars) are visible while not pressed
		var la: float = (0.3 + 0.00001) - hint_alpha[i]
		var c1 := Color(col.r, col.g, col.b, la)
		var c0 := Color(col.r, col.g, col.b, 0)
		draw_polygon(PackedVector2Array([r.position, r.position + Vector2(w, 0), r.position + Vector2(w, label_h), r.position + Vector2(0, label_h)]),
			PackedColorArray([c1, c1, c0, c0]))
		var by := size.y - label_h
		draw_polygon(PackedVector2Array([Vector2(i * w, by), Vector2(i * w + w, by), Vector2(i * w + w, size.y), Vector2(i * w, size.y)]),
			PackedColorArray([c0, c0, c1, c1]))

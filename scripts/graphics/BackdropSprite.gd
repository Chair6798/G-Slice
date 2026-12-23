extends FunkinSprite
## flixel.addons.display.FlxBackdrop: an image repeated endlessly along X and/or Y (repeatAxes 0x01 = X,
## 0x10 = Y, 0x11 = both) with optional spacing; moves with velocity like any sprite. Only the tiles
## that cover the screen are drawn.

var repeat_x := true
var repeat_y := true
var spacing := Vector2.ZERO

func _process(delta: float) -> void:
	super._process(delta)
	queue_redraw()

func _draw() -> void:
	var f := current_frame()
	if f.is_empty() or f["cmds"].is_empty():
		return
	var c: Array = f["cmds"][0]
	var region: Rect2 = c[1]
	var step := region.size + spacing
	if step.x <= 0.0 or step.y <= 0.0:
		return
	var inv := get_global_transform_with_canvas().affine_inverse()
	var vis := inv * get_viewport_rect()
	var x0 := 0.0
	var x1 := 0.0
	var y0 := 0.0
	var y1 := 0.0
	if repeat_x:
		x0 = floor(vis.position.x / step.x) * step.x
		x1 = vis.end.x
	if repeat_y:
		y0 = floor(vis.position.y / step.y) * step.y
		y1 = vis.end.y
	var col: Color = tint * (c[3] as Color)
	var guard := 0
	var y := y0
	while y <= y1 and guard < 4000:
		var x := x0
		while x <= x1 and guard < 4000:
			draw_texture_rect_region(c[0], Rect2(Vector2(x, y) - offset, region.size), region, col)
			x += step.x
			guard += 1
		y += step.y

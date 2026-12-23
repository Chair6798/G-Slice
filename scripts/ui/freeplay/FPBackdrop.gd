class_name FPBackdrop
extends Node2D
## FlxBackdrop (X axis only): repeats a texture (or the current frame of a sparrow sprite) across the screen.

var tex: Texture2D
var spacing := 0.0
var velocity_x := 0.0
var flip := false
var scroll := 0.0
var view_w := 1280.0

func _process(delta: float) -> void:
	scroll += velocity_x * delta
	queue_redraw()

func _draw() -> void:
	if tex == null:
		return
	var w := tex.get_width() + spacing
	var x := fposmod(scroll, w) - w
	while x < view_w:
		if flip:
			draw_texture_rect(tex, Rect2(Vector2(x + tex.get_width(), 0), Vector2(-tex.get_width(), tex.get_height())), false)
		else:
			draw_texture(tex, Vector2(x, 0))
		x += w

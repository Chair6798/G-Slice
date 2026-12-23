class_name HxTextSprite
extends FunkinSprite
## FlxText for scripts: a FunkinSprite holding a Label (so position/scroll/cameras/zIndex work like sprites).

var label: Label

func _init() -> void:
	label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 8)
	label.add_theme_font_override("font", Paths.font())
	add_child(label)

func frame_size() -> Vector2:
	if label.is_inside_tree():
		var m := label.get_combined_minimum_size()
		return Vector2(maxf(m.x, label.custom_minimum_size.x), m.y)
	# Before entering the scene tree, Label.get_combined_minimum_size() ignores theme font/size overrides.
	var f: Font = label.get_theme_font("font")
	var sz: int = label.get_theme_font_size("font_size")
	if f != null and label.text != "":
		var max_w: float = label.custom_minimum_size.x if label.custom_minimum_size.x > 0.0 else -1.0
		var ts: Vector2 = f.get_multiline_string_size(label.text, label.horizontal_alignment, max_w, sz)
		return Vector2(maxf(ts.x, label.custom_minimum_size.x), ts.y)
	var m := label.get_combined_minimum_size()
	return Vector2(maxf(m.x, label.custom_minimum_size.x), m.y)

func set_font_path(p: String) -> void:
	if p == "":
		return
	for c in [p, "res://assets/preload/fonts/" + p.get_file(), "res://assets/fonts/" + p.get_file()]:
		var f: Font = null
		var real := Paths.real_path(c)
		if real.begins_with("res://"):
			if ResourceLoader.exists(real): f = load(real)
		elif FileAccess.file_exists(real):
			var ff := FontFile.new()
			if ff.load_dynamic_font(real) == OK: f = ff
		if f:
			label.add_theme_font_override("font", f)
			return

## FlxText scale/angle pivot around origin (default frame centre) with FlxSprite.offset:
## node maps L -> P + R*S*L, Flixel maps q -> P - offset + o + R*S*(q - o);
## solving R*S*L = (o - offset) - R*S*o gives L = (o - offset).rotated(-rot)/S - o.
var flx_origin = null  # Vector2 or null (= frame centre)

func _ready() -> void:
	_sync_label_pivot()

func _process(delta: float) -> void:
	super(delta)
	_sync_label_pivot()

func _sync_label_pivot() -> void:
	if scale == Vector2.ONE and rotation == 0.0:
		label.position = -offset
		return
	if scale.x == 0.0 or scale.y == 0.0:
		return
	var o: Vector2 = flx_origin if flx_origin is Vector2 else frame_size() * 0.5
	label.position = (o - offset).rotated(-rotation) / scale - o


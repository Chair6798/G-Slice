class_name HealthIcon
extends Node2D
## Port of funkin.play.components.HealthIcon: icons/icon-<id>.png, 150px frames
## (1 frame = neutral, 2 = neutral/losing, 3 = neutral/losing/winning).

var char_id := "face"
var tex: Texture2D
var frame_count := 1
var is_player := false
var flip_x := false
var cur := 0
var icon_scale := 1.0
var bop_scale := 1.0
var should_bop := true
var icon_offset := Vector2.ZERO
var is_pixel := false
var frame_px := 150.0     # HEALTH_ICON_SIZE (150) or PIXEL_ICON_SIZE (32)
var _px_scale := 1.0      # pixel icons are drawn at the 150 px size (setGraphicSize), nearest filter

func setup(id: String, player: bool, pixel := false, p_scale := 1.0, p_flip_x: Variant = null, p_offset := Vector2.ZERO, p_should_bop := true) -> void:
	is_pixel = pixel
	frame_px = 32.0 if pixel else 150.0
	_px_scale = 150.0 / 32.0 if pixel else 1.0
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if pixel else CanvasItem.TEXTURE_FILTER_PARENT_NODE
	is_player = player
	flip_x = bool(p_flip_x) if p_flip_x != null else player
	char_id = id
	cur = 0
	icon_scale = maxf(0.0, p_scale)
	bop_scale = 1.0
	should_bop = p_should_bop
	icon_offset = p_offset
	scale = Vector2(icon_scale, icon_scale)
	_anims = {}
	_anim = ""
	_anim_t = 0.0
	tex = null
	frame_count = 1
	var p := Paths.image("icons/icon-" + id)
	if not Paths.exists(p):
		if id == "" or id == "nothing" or id == "none":
			queue_redraw()
			return
		p = Paths.image("icons/icon-face")
		# placeholder face is a normal 150 px sheet
		is_pixel = false
		frame_px = 150.0
		_px_scale = 1.0
		texture_filter = CanvasItem.TEXTURE_FILTER_PARENT_NODE
	# New-style icons: a Sparrow sheet with idle/winning/losing/toWinning/... (HealthIcon.loadAnimationNew)
	if not pixel and Paths.exists(Paths.image("icons/icon-" + id, ".xml")):
		var sp := SparrowAtlas.get_atlas(p, Paths.image("icons/icon-" + id, ".xml"))
		if sp:
			for an in ["idle", "winning", "losing", "toWinning", "toLosing", "fromWinning", "fromLosing"]:
				var fr := sp.get_prefix_frames(an)
				if not fr.is_empty():
					_anims[an] = fr
		if _anims.has("idle"):
			var sz: Vector2 = _anims["idle"][0].get("size", Vector2(150, 150))
			_sparrow_scale = 150.0 / maxf(sz.x, 1.0) if sz.x >= sz.y else 150.0 / maxf(sz.y, 1.0)
			_play("idle")
			queue_redraw()
			return
	tex = Paths.texture(p)
	if tex:
		frame_count = max(1, int(round(tex.get_width() / frame_px)))
	queue_redraw()

func configure(data: Variant) -> void:
	if not (data is Dictionary):
		setup("face", is_player, false, 1.0, false, Vector2.ZERO, true)
		return
	var d: Dictionary = data
	var id := str(d.get("id", d.get("icon", "face")))
	var pixel := bool(d.get("isPixel", false))
	var sc := float(d.get("scale", 1.0))
	var sb := bool(d.get("shouldBop", true))
	var fx: Variant = d["flipX"] if d.has("flipX") and d["flipX"] != null else is_player
	var off := Vector2.ZERO
	var offs = d.get("offsets", null)
	if offs is Array and offs.size() >= 2:
		off = Vector2(float(offs[0]), float(offs[1]))
	else:
		off = Vector2(float(d.get("offsetX", 0.0)), float(d.get("offsetY", 0.0)))
	setup(id, is_player, pixel, sc, fx, off, sb)

var auto_update := true
var _anims := {}
var _anim := ""
var _anim_t := 0.0
var _sparrow_scale := 1.0
const _LOOPED := ["idle", "winning", "losing"]

func _play(n: String, fallback := "") -> void:
	if not _anims.has(n):
		n = fallback
	if n == "" or not _anims.has(n) or n == _anim:
		return
	_anim = n
	_anim_t = 0.0
	queue_redraw()

func _anim_done() -> bool:
	return _anims.has(_anim) and _anim_t * 24.0 >= _anims[_anim].size()

func play_animation(anim: String) -> void:
	if not _anims.is_empty():
		_play(anim, "idle")
		return
	match anim:
		"losing": cur = 1 if frame_count >= 2 else 0
		"winning": cur = 2 if frame_count >= 3 else 0
		_: cur = 0
	queue_redraw()

## health is 0..2 (V-Slice), from this icon's point of view
func update_health(health_percent: float) -> void:
	if not _anims.is_empty():
		# HealthIcon.updateHealthIcon state machine (thresholds 0.2 / 0.8 of max health)
		match _anim:
			"idle":
				if health_percent < 0.2: _play("toLosing", "losing")
				elif health_percent > 0.8: _play("toWinning", "winning")
			"winning":
				if health_percent < 0.8: _play("fromWinning", "idle")
			"losing":
				if health_percent > 0.2: _play("fromLosing", "idle")
			"toLosing":
				if _anim_done(): _play("losing", "idle")
			"toWinning":
				if _anim_done(): _play("winning", "idle")
			_:
				if _anim_done(): _play("idle")
		return
	var f := 0
	if health_percent < 0.2 and frame_count >= 2:
		f = 1
	elif health_percent > 0.8 and frame_count >= 3:
		f = 2
	if f != cur:
		cur = f
		queue_redraw()

func bop() -> void:
	if not should_bop:
		return
	bop_scale = 1.2

func _process(delta: float) -> void:
	if not _anims.is_empty():
		var before := int(_anim_t * 24.0)
		_anim_t += delta
		if int(_anim_t * 24.0) != before:
			queue_redraw()
	if bop_scale != 1.0:
		bop_scale = lerpf(1.0, bop_scale, exp(-delta * 9.0))
		if absf(bop_scale - 1.0) < 0.002:
			bop_scale = 1.0
		scale = Vector2(icon_scale * bop_scale, icon_scale * bop_scale)

func _draw() -> void:
	if not _anims.is_empty():
		var fr: Array = _anims.get(_anim, _anims["idle"])
		var i := int(_anim_t * 24.0)
		var f: Dictionary = fr[i % fr.size()] if _LOOPED.has(_anim) else fr[mini(i, fr.size() - 1)]
		var sz: Vector2 = f.get("size", Vector2(150, 150))
		var k := _sparrow_scale
		var base := Transform2D(Vector2((-k if flip_x else k), 0), Vector2(0, k), icon_offset) * Transform2D(0.0, -sz / 2.0)
		FunkinSprite.draw_frame(self, f, base)
		draw_set_transform_matrix(Transform2D.IDENTITY)
		return
	if tex == null:
		return
	var w := tex.get_width() / float(frame_count)
	var region := Rect2(cur * w, 0, w, tex.get_height())
	# Drawn centered; player icon is mirrored by default (icons face right by default)
	var xf := Transform2D(Vector2((-1.0 if flip_x else 1.0) * _px_scale, 0), Vector2(0, _px_scale), icon_offset)
	draw_set_transform_matrix(xf)
	draw_texture_rect_region(tex, Rect2(Vector2(-w / 2.0, -tex.get_height() / 2.0), Vector2(w, tex.get_height())), region)
	draw_set_transform_matrix(Transform2D.IDENTITY)

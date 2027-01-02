class_name FunkinSprite
extends Node2D
## Flixel-like sprite: static image, Sparrow atlas animations or flattened Animate atlas animations.
## Position = top-left corner (like FlxSprite after updateHitbox), node `scale` = sprite scale.

signal animation_finished(name: String)
signal frame_changed(name: String, frame: int)

var velocity := Vector2.ZERO        # FlxSprite.velocity (px/s, moves world_pos)
var acceleration := Vector2.ZERO
var tile_size := Vector2.ZERO       # FlxTiledSprite: repeat the static frame over this area (0 = off)
var tile_scroll := Vector2.ZERO     # FlxTiledSprite.scrollX/scrollY

var anims := {}             # name -> {"frames": Array, "fps": float, "loop": bool, "offsets": Vector2}
var cur_anim_name := ""
var cur_anim: Dictionary = {}
var frame_index := 0
var frame_time := 0.0
var finished := true
var anim_paused := false
var anim_speed := 1.0

var flip_x := false:
	set(v):
		flip_x = v
		queue_redraw()
var flip_y := false
var offset := Vector2.ZERO          # subtracted from the draw position (FlxSprite.offset)
## makeGraphic(w, h) sprites (a 1x1 frame scaled to w x h): FlxSprite scales around the frame centre and only
## updateHitbox() re-anchors the top-left, so remember the graphic size and the scale at the last updateHitbox.
var flx_graphic_size := Vector2.ZERO
var flx_hb_scale := Vector2.ONE
var centered := false               # draw each frame centered on (0,0)
var flip_width := -1.0              # width used for mirroring (defaults to frame size)
var apply_stage_matrix := false           # flixel-animate applyStageMatrix: draw in authored stage/symbol space (+ stage_matrix), no -bounds shift
var stage_matrix := Transform2D.IDENTITY  # applied to atlas contents after content_shift (applyStageMatrix)
var content_shift := Vector2.ZERO   # moves the frame contents into the frame rect (atlas bounds); applied inside the flip
var scroll_factor := Vector2.ONE
var world_pos := Vector2.ZERO       # position before scroll factor is applied
var tint := Color.WHITE:
	set(v):
		tint = v
		queue_redraw()
var static_frame: Dictionary = {}
## Replaces the texture of every draw command (FlxAnimate replaceSymbolGraphic for single-sprite atlases,
## e.g. the Freeplay album art placeholder).
var tex_override: Texture2D = null

## FlxSprite.clipRect (frame space, before flip/scale): an object with x/y/width/height read every frame
## (scripts mutate clipRect.x in place, e.g. Tricky's health bar glow). null = no clipping.
var clip_obj = null
var _clip_last := Rect2()

func clip_rect_now() -> Rect2:
	var o = clip_obj
	if o == null:
		return Rect2()
	if o is Rect2:
		return o
	var g := func(k: String) -> float:
		var v = o.hx_get_any(k) if o.has_method("hx_get_any") else o.get(k)
		return float(v) if v != null else 0.0
	return Rect2(g.call("x"), g.call("y"), g.call("width"), g.call("height"))

var _sparrow: SparrowAtlas = null
var _animate: AnimateAtlas = null
var _cg: CanvasGroup = null
var _cg_draw: Node2D = null
var _clip_root: Node2D = null       # allocated lazily only for frames with AnimateAtlas clipping masks
var _clip_vp: SubViewport = null    # allocated lazily only when a clipped frame ALSO uses _cg (CanvasGroup)
var _clip_vp_origin := Vector2.ZERO
var _clip_mask_vp: SubViewport = null   # mask-only render used to clip inside _clip_vp (clip_children is broken there)
var _clip_mask_draw: Node2D = null
var _clip_mask_cmds: Array = []
var _clip_mask_base := Transform2D.IDENTITY
var _clip_manual := false

class _MaskDraw extends Node2D:
	var cmds: Array = []
	var base_xf := Transform2D.IDENTITY
	func _draw() -> void:
		if cmds.is_empty():
			return
		FunkinSprite._draw_mask_cmds(self, cmds, base_xf)
		draw_set_transform_matrix(Transform2D.IDENTITY)

const _CLIP_MASK_SHADER := """shader_type canvas_item;
uniform sampler2D mask_tex : filter_nearest;
void fragment() {
	float m = texture(mask_tex, FRAGCOORD.xy / vec2(textureSize(mask_tex, 0))).a;
	COLOR.a *= m;
}
"""
static var _clip_mask_shader: Shader = null
var _clip_self_mod := Color.WHITE

class _ClipLayer extends Node2D:
	var cmds: Array = []
	var base_xf := Transform2D.IDENTITY
	var mod := Color.WHITE
	var mask_mode := false
	var skip_mask_draw := false   # clip viewport: mask is rendered into _clip_mask_vp instead
	var tex_ov: Texture2D = null
	var use_rect_clip := false
	var rect_clip := Rect2()

	func _draw() -> void:
		if cmds.is_empty():
			return
		if mask_mode:
			if skip_mask_draw:
				return
			FunkinSprite._draw_mask_cmds(self, cmds, base_xf)
		elif tex_ov != null:
			FunkinSprite._draw_tex_override_cmds(self, cmds, base_xf, mod, tex_ov)
		elif use_rect_clip:
			FunkinSprite._draw_cmds_clipped(self, cmds, base_xf, mod, rect_clip)
		else:
			FunkinSprite._draw_cmds(self, cmds, base_xf, mod)
		draw_set_transform_matrix(Transform2D.IDENTITY)
var _attached_elements: Array = []  # FunkinSprite children drawn inside AnimateAtlas frames (FlxSpriteElement)
var _injected_atlases: Array = []   # [AnimateAtlas, FunkinSprite] pairs to detach on exit
var _anim_sources := {}             # name -> {"prefix", "indices", "prefer_symbol"} for AnimateAtlas frame rebuilds
var _atlas_dirty := false           # true after layer visibility change or FlxSpriteElement injection until frames are rebuilt

func is_composite_atlas() -> bool:
	if _animate != null:
		return true
	var f := current_frame()
	if not f.is_empty() and (bool(f.get("atlas", false)) or (f.get("cmds", []) as Array).size() > 1):
		return true
	for k in anims.keys():
		var frs: Array = anims[k].get("frames", [])
		if not frs.is_empty() and (bool(frs[0].get("atlas", false)) or (frs[0].get("cmds", []) as Array).size() > 1):
			return true
	return false

## Base drop-shadow distance (sprite pixels) while the CanvasGroup screen shader is active.
## V-Slice shades the flattened atlas render texture, so `dist` is in sprite pixels and shrinks with camera zoom.
## The screen variant measures pixels in screen space, so the distance is multiplied by the sprite's screen scale.
var _cg_ds_base := -1.0
var _cg_ds_written := -1.0

func set_canvas_group_material(mat: Material) -> void:
	_cg_ds_base = -1.0
	_cg_ds_written = -1.0
	if mat == null:
		if _cg != null and is_instance_valid(_cg):
			_cg.visible = false
			_cg.material = null
		queue_redraw()
		return
	if _cg == null or not is_instance_valid(_cg):
		_cg = CanvasGroup.new()
		_cg.fit_margin = 64.0
		_cg.clear_margin = 64.0
		_cg_draw = Node2D.new()
		_cg_draw.draw.connect(_draw_into_cg)
		_cg.add_child(_cg_draw)
		add_child(_cg)
	_cg.material = mat
	_cg.visible = true
	material = null
	queue_redraw()
	_cg_draw.queue_redraw()

func _draw_into_cg() -> void:
	_draw_sprite(_cg_draw)

# ---------------------------------------------------------------- loading
func load_image(res_path: String) -> FunkinSprite:
	return load_texture(Paths.texture(res_path))

func load_texture(tex: Texture2D) -> FunkinSprite:
	if tex:
		static_frame = {"cmds": [[tex, Rect2(Vector2.ZERO, tex.get_size()), Transform2D.IDENTITY, Color.WHITE]], "size": tex.get_size()}
	queue_redraw()
	return self

## asset_path like "shared:notes" or "storymenu/props/bf"
func load_sparrow(asset_path: String) -> FunkinSprite:
	_sparrow = SparrowAtlas.get_atlas(Paths.image(asset_path, ".png"), Paths.image(asset_path, ".xml"))
	return self

func load_sparrow_res(png: String, xml := "") -> FunkinSprite:
	_sparrow = SparrowAtlas.get_atlas(png, xml)
	return self

func load_sparrow_atlas(atlas: SparrowAtlas) -> FunkinSprite:
	_sparrow = atlas
	return self

func load_animate(asset_path: String) -> FunkinSprite:
	_animate = AnimateAtlas.get_atlas(Paths.image(asset_path, ""))
	return self

var _pivot_rot := 0.0

## Script atlas sprites (FlxAtlasSprite / loadTextureAtlas): flixel-animate draws frame-label animations
## translated by -timeline bounds (the union of the main timeline), symbol animations by their own bounds.
var flx_label_shift := false
## Stage.buildStage() calls updateHitbox() on every stage prop; remember the scale used for that hitbox.
var stage_prop_hitbox := false
var stage_prop_hitbox_scale := Vector2.ONE
## Script sprites (image / Sparrow) whose script called updateHitbox(): the scale at that call.
## Flixel updateHitbox() sets offset = frame centre * (1 - scale), which anchors x/y at the scaled
## top-left for THAT scale; a later scale change then scales around the frame centre and the graphic
## moves relative to x/y (QT Rewired go-go-go end card: rewiredLogo updateHitbox at scale 2, then
## tweened to 0.88, ended up in the top-left corner).
var script_hitbox := false
var script_hitbox_scale := Vector2.ONE
## Node scale at the last _compute_base() call (redraw when it changes, see _notification).
var _script_hitbox_drawn_scale := Vector2.INF

func add_frames_anim(name: String, frames: Array, fps := 24.0, loop := false, offsets := Vector2.ZERO) -> void:
	if frames.is_empty():
		push_warning("FunkinSprite: no frames for animation '%s'" % name)
		return
	if flx_label_shift and _animate != null and frames[0].get("atlas", false) and not frames[0].get("symbol_aligned", false) \
			and not frames[0].has("atlas_shift"):
		var d: Vector2 = -_animate.main_bounds().position
		if d != Vector2.ZERO:
			var shifted: Array = []
			for fr in frames:
				var f2: Dictionary = fr.duplicate()
				f2["atlas_shift"] = d
				shifted.append(f2)
			frames = shifted
	anims[name] = {"frames": frames, "fps": fps, "loop": loop, "offsets": offsets}

func set_apply_stage_matrix(v: bool) -> void:
	var nv := bool(v)
	var changed := (apply_stage_matrix != nv)
	apply_stage_matrix = nv
	stage_matrix = _animate.stage_matrix if (nv and _animate != null) else Transform2D.IDENTITY
	if changed and _animate != null and not _anim_sources.is_empty():
		for aname in _anim_sources.keys():
			if anims.has(aname) and not (anims[aname]["frames"] as Array).is_empty() and bool(anims[aname]["frames"][0].get("symbol_aligned", false)):
				mark_atlas_dirty()
				break
	queue_redraw()

func add_animate_anim(name: String, prefix: String, fps := 24.0, loop := false, indices: Array = [], prefer_symbol := false, offsets := Vector2.ZERO) -> void:
	if _animate == null:
		return
	var fr: Array = _animate.build_frames(prefix, indices, prefer_symbol, apply_stage_matrix)
	add_frames_anim(name, fr, fps, loop, offsets)
	if anims.has(name):
		_anim_sources[name] = {"prefix": prefix, "indices": indices.duplicate(), "prefer_symbol": prefer_symbol}

func rebuild_atlas_anims() -> void:
	_atlas_dirty = false
	if _animate == null or _anim_sources.is_empty():
		return
	var saved_anim := cur_anim_name
	var saved_frame := frame_index
	var saved_time := frame_time
	var saved_fin := finished
	for aname in _anim_sources.keys():
		if not anims.has(aname):
			continue
		var src: Dictionary = _anim_sources[aname]
		var fr: Array = _animate.build_frames(src["prefix"], src["indices"], src["prefer_symbol"], apply_stage_matrix)
		if fr.is_empty():
			continue
		if flx_label_shift and fr[0].get("atlas", false) and not fr[0].get("symbol_aligned", false) \
				and not fr[0].has("atlas_shift"):
			var d: Vector2 = -_animate.main_bounds().position
			if d != Vector2.ZERO:
				var shifted: Array = []
				for f in fr:
					var f2: Dictionary = f.duplicate()
					f2["atlas_shift"] = d
					shifted.append(f2)
				fr = shifted
		anims[aname]["frames"] = fr
	if anims.has(saved_anim) and (saved_anim != "" or (_anim_sources.has(saved_anim) and not cur_anim.is_empty())):
		cur_anim = anims[saved_anim]
		frame_index = clampi(saved_frame, 0, maxi(0, (cur_anim["frames"] as Array).size() - 1))
		frame_time = saved_time
		finished = saved_fin
		queue_redraw()
		frame_changed.emit(cur_anim_name, frame_index)
	else:
		queue_redraw()

## Ensures `at` is a per-sprite mutable copy (not shared in AnimateAtlas._cache).
func ensure_unique_atlas(at: AnimateAtlas) -> AnimateAtlas:
	if at == null or not at._is_cached:
		return at
	var c := at.duplicate_mutable()
	if _animate == at:
		_animate = c
	return c

func mark_atlas_dirty() -> void:
	if not _atlas_dirty:
		_atlas_dirty = true
		call_deferred("rebuild_atlas_anims")

func add_by_prefix(name: String, prefix: String, fps := 24.0, loop := false, indices: Array = [], offsets := Vector2.ZERO) -> void:
	if _sparrow:
		add_frames_anim(name, _sparrow.get_prefix_frames(prefix, indices), fps, loop, offsets)
	elif _animate:
		add_animate_anim(name, prefix, fps, loop, indices, false, offsets)
	else:
		add_frames_anim(name, [], fps, loop, offsets)

func has_anim(name: String) -> bool:
	return anims.has(name)

# ---------------------------------------------------------------- playback
func play(name: String, force := false, start_frame := 0) -> void:
	if not anims.has(name):
		return
	if not force and cur_anim_name == name and not finished:
		anim_paused = false
		return
	cur_anim_name = name
	cur_anim = anims[name]
	frame_index = clampi(start_frame, 0, cur_anim["frames"].size() - 1)
	frame_time = 0.0
	anim_paused = false
	finished = cur_anim["frames"].size() <= 1 and not cur_anim["loop"]
	queue_redraw()
	frame_changed.emit(cur_anim_name, frame_index)

func stop_anim() -> void:
	finished = true

func is_finished() -> bool:
	return finished

func _sync_canvas_group_drop_distance() -> void:
	if _cg == null or not is_instance_valid(_cg) or not _cg.visible:
		return
	var mat := _cg.material as ShaderMaterial
	if mat == null:
		return
	var cur = mat.get_shader_parameter("dist")
	if cur == null:
		return
	var curf := float(cur)
	if _cg_ds_base < 0.0 or not is_equal_approx(curf, _cg_ds_written):
		_cg_ds_base = curf
	var gs := get_global_transform().get_scale()
	var sc := (absf(gs.x) + absf(gs.y)) * 0.5
	if sc <= 0.0:
		return
	var want := _cg_ds_base * sc
	if not is_equal_approx(curf, want):
		mat.set_shader_parameter("dist", want)
	_cg_ds_written = want

func _process(delta: float) -> void:
	_sync_canvas_group_drop_distance()
	# Scale changes do not re-record the draw commands, and the script-hitbox correction depends on the scale.
	if script_hitbox and _animate == null and scale != _script_hitbox_drawn_scale:
		queue_redraw()
		if _cg_draw != null and is_instance_valid(_cg_draw):
			_cg_draw.queue_redraw()
	advance(delta)
	apply_motion(delta)
	for el_spr in _attached_elements:
		if el_spr != null and is_instance_valid(el_spr) and not el_spr.is_inside_tree():
			el_spr.advance(delta)
			var cf: int = el_spr.frame_index
			var ca: String = el_spr.cur_anim_name
			if cf != int(el_spr.get_meta("_attached_f", -1)) or ca != str(el_spr.get_meta("_attached_a", "")):
				el_spr.set_meta("_attached_f", cf)
				el_spr.set_meta("_attached_a", ca)
				queue_redraw()
	if clip_obj != null and clip_rect_now() != _clip_last:
		queue_redraw()
	if _clip_root != null and is_instance_valid(_clip_root) and _clip_root.visible and self_modulate != _clip_self_mod:
		_clip_self_mod = self_modulate
		queue_redraw()

func _exit_tree() -> void:
	for pair in _injected_atlases:
		if pair[0] != null:
			(pair[0] as AnimateAtlas).detach_sprite(pair[1])
	_injected_atlases.clear()
	for el_spr in _attached_elements:
		if el_spr != null and is_instance_valid(el_spr) and not el_spr.is_inside_tree():
			el_spr.queue_free()
	_attached_elements.clear()

func _enter_tree() -> void:
	set_notify_transform(true)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		# The atlas pivot correction depends on the node rotation, and Godot does not redraw on transform changes.
		if _animate != null and rotation != _pivot_rot:
			_pivot_rot = rotation
			queue_redraw()
			if _cg_draw != null and is_instance_valid(_cg_draw):
				_cg_draw.queue_redraw()
		# The script-hitbox correction depends on the node scale, which can change without a redraw
		# (a scale tween on a static image: QT Rewired go-go-go end card).
		if script_hitbox and _animate == null and scale != _script_hitbox_drawn_scale:
			queue_redraw()
			if _cg_draw != null and is_instance_valid(_cg_draw):
				_cg_draw.queue_redraw()
	if what == NOTIFICATION_PREDELETE:
		if has_meta("hx_shim"):
			var sh = get_meta("hx_shim")
			remove_meta("hx_shim")
			if sh != null and sh.has_method("_detach"):
				sh._detach()

func apply_motion(delta: float) -> void:
	if acceleration != Vector2.ZERO:
		velocity += acceleration * delta
	if velocity != Vector2.ZERO:
		world_pos += velocity * delta

func advance(delta: float) -> void:
	if cur_anim.is_empty() or anim_paused or finished:
		return
	var fps: float = cur_anim["fps"]
	if fps <= 0:
		return
	frame_time += delta * anim_speed
	var dur := 1.0 / fps
	var nframes: int = cur_anim["frames"].size()
	var changed := false
	while frame_time >= dur:
		frame_time -= dur
		if frame_index + 1 >= nframes:
			if cur_anim["loop"]:
				frame_index = 0
				changed = true
			else:
				finished = true
				animation_finished.emit(cur_anim_name)
				break
		else:
			frame_index += 1
			changed = true
	if changed:
		queue_redraw()
		frame_changed.emit(cur_anim_name, frame_index)

func current_frame() -> Dictionary:
	if not cur_anim.is_empty():
		return cur_anim["frames"][frame_index]
	return static_frame

func get_anim_offsets() -> Vector2:
	if cur_anim.is_empty():
		return Vector2.ZERO
	return cur_anim["offsets"]

## Size of the current frame (unscaled), like FlxSprite.frameWidth/frameHeight.
## FlxAnimate (script atlas sprites / animateatlas stage props, flx_label_shift) reports the timeline bounds
## size instead: constant for the whole animation, independent of how much the current frame draws.
func frame_size() -> Vector2:
	var f := current_frame()
	if f.is_empty():
		return Vector2.ZERO
	if flx_label_shift and f.has("timeline_size"):
		var ts: Vector2 = f["timeline_size"]
		if ts.x > 0.0 and ts.y > 0.0:
			return ts
	return f["size"]

## Scaled size (FlxSprite.width/height after updateHitbox)
func get_size() -> Vector2:
	return frame_size() * scale.abs()

# ---------------------------------------------------------------- drawing
func _hide_clip_root() -> void:
	if _clip_root != null and is_instance_valid(_clip_root):
		_clip_root.visible = false

func _ensure_clip_root(use_cg: bool) -> Node2D:
	var target_parent: Node = self
	if use_cg:
		if _clip_vp == null or not is_instance_valid(_clip_vp):
			_clip_vp = SubViewport.new()
			_clip_vp.name = "_ClipVP"
			_clip_vp.transparent_bg = true
			_clip_vp.disable_3d = true
			_clip_vp.handle_input_locally = false
			_clip_vp.gui_disable_input = true
			_clip_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
			_clip_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
			add_child(_clip_vp)
			_clip_mask_vp = SubViewport.new()
			_clip_mask_vp.name = "_ClipMaskVP"
			_clip_mask_vp.transparent_bg = true
			_clip_mask_vp.disable_3d = true
			_clip_mask_vp.handle_input_locally = false
			_clip_mask_vp.gui_disable_input = true
			_clip_mask_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
			_clip_mask_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
			add_child(_clip_mask_vp)
			_clip_mask_draw = _MaskDraw.new()
			_clip_mask_draw.name = "_ClipMaskDraw"
			_clip_mask_vp.add_child(_clip_mask_draw)
		target_parent = _clip_vp
	if _clip_root == null or not is_instance_valid(_clip_root):
		_clip_root = Node2D.new()
		_clip_root.name = "_ClipRoot"
		target_parent.add_child(_clip_root)
	elif _clip_root.get_parent() != target_parent:
		_clip_root.get_parent().remove_child(_clip_root)
		target_parent.add_child(_clip_root)
	_clip_root.visible = true
	return _clip_root

## Allocate clipping / blending layers during song loading instead of on the first visible clipped frame.
func prewarm_clip_layers() -> bool:
	if _clip_root != null and is_instance_valid(_clip_root):
		return false
	if tile_size != Vector2.ZERO:
		return false
	var clipped: Dictionary = {}
	var cur := current_frame()
	if not cur.is_empty() and bool(cur.get("has_clip", false)):
		clipped = cur
	else:
		for an in anims.values():
			for fr in an.get("frames", []):
				if bool(fr.get("has_clip", false)):
					clipped = fr
					break
			if not clipped.is_empty():
				break
	if clipped.is_empty():
		return false
	var use_cg := _cg != null and is_instance_valid(_cg) and _cg.visible
	var root := _ensure_clip_root(use_cg)
	var use_rect_clip := clip_obj != null and tex_override == null
	if use_cg:
		var fb: Rect2 = clipped.get("bounds", Rect2(Vector2.ZERO, clipped["size"]))
		var pad := 2.0
		_clip_vp_origin = Vector2(floorf(fb.position.x - pad), floorf(fb.position.y - pad))
		_clip_vp.size = Vector2i(maxi(2, int(ceilf(fb.size.x + pad * 2.0))), maxi(2, int(ceilf(fb.size.y + pad * 2.0))))
		_clip_mask_vp.size = _clip_vp.size
		_clip_manual = true
		_clip_mask_cmds = []
		_sync_clip_layers(root, clipped["cmds"], Transform2D(0.0, -_clip_vp_origin), tint, use_rect_clip, clip_rect_now(), false, true)
	else:
		root.use_parent_material = material != null
		_sync_clip_layers(root, clipped["cmds"], _compute_base(clipped), tint * self_modulate, use_rect_clip, clip_rect_now(), material != null)
	root.visible = false
	queue_redraw()
	if _cg_draw != null and is_instance_valid(_cg_draw):
		_cg_draw.queue_redraw()
	return true

## Godot rotates and scales the node around its position (the frame top-left); FlxSprite does both around
## origin = frame centre and adds `origin - offset` after the transform. Screen difference for a point:
## (I - R*S) * (origin - offset). In local space (before the node's R*S) that is ((R*S)^-1 - I) * (origin - offset).
func _atlas_pivot_shift(f: Dictionary) -> Vector2:
	if _animate == null or (rotation == 0.0 and scale == Vector2.ONE):
		return Vector2.ZERO
	if scale.x == 0.0 or scale.y == 0.0:
		return Vector2.ZERO
	var size := Vector2.ZERO
	if self is Character:
		size = (self as Character).base_size / scale.abs()
	elif f.has("timeline_size"):
		size = f["timeline_size"]
	if size == Vector2.ZERO:
		size = frame_size()
	var o := size * 0.5 - offset - get_anim_offsets()
	var inv := Transform2D(rotation, scale, 0.0, Vector2.ZERO).affine_inverse()
	return inv * o - o

func _compute_base(f: Dictionary) -> Transform2D:
	var size: Vector2 = f["size"]
	var base := Transform2D(0.0, -offset - get_anim_offsets())
	if flx_graphic_size != Vector2.ZERO and scale.x != 0.0 and scale.y != 0.0:
		# FlxSprite: scale and angle act around origin = graphic centre; updateHitbox() offset = o * (1 - hitbox scale)
		var sp := scale / flx_graphic_size
		var o := flx_graphic_size / 2.0
		var v := (o - o * (Vector2.ONE - flx_hb_scale)).rotated(-rotation) - sp * o
		base = Transform2D(0.0, v / scale) * base
	if centered:
		base = base * Transform2D(0.0, -size / 2.0)
	# FlxSprite.checkFlipX/Y: the sprite flip XOR the current animation's own flip (animation flipX in the json)
	var fx := flip_x != bool(cur_anim.get("flip_x", false))
	var fy := flip_y != bool(cur_anim.get("flip_y", false))
	if fx or fy:
		var w := flip_width if flip_width >= 0.0 else size.x
		var h := size.y
		# FlxAnimate.prepareAnimateMatrix mirrors within the whole timeline bounds, not the current frame.
		# Using the current frame put flipped script atlases (Tricky's downscroll health clown) off screen
		# or at a different position on every animation frame.
		if flx_label_shift and _animate != null and not (self is Character) and f.has("timeline_size"):
			var ts: Vector2 = f["timeline_size"]
			if flip_width < 0.0 and ts.x > 0.0:
				w = ts.x
			if ts.y > 0.0:
				h = ts.y
		if f.has("flip_w"):
			w = float(f["flip_w"])  # multi-atlas sub-atlas frame: its own timeline bounds width
		base = base * Transform2D(Vector2(-1 if fx else 1, 0), Vector2(0, -1 if fy else 1), Vector2(w if fx else 0.0, h if fy else 0.0))
	var cs: Vector2 = Vector2.ZERO
	if not apply_stage_matrix:
		cs = (Vector2.ZERO if bool(f.get("symbol_aligned", false)) else content_shift) + f.get("atlas_shift", Vector2.ZERO)
	if cs != Vector2.ZERO:
		base = base * Transform2D(0.0, cs)
	if stage_matrix != Transform2D.IDENTITY:
		base = base * stage_matrix
	if stage_prop_hitbox and flx_label_shift and _animate != null and rotation == 0.0 and scale.x != 0.0 and scale.y != 0.0:
		# Flixel with updateHitbox(): offset = frame centre * (1 - hitbox scale).
		# Draw shift = frame centre * (hitbox scale - current scale); zero at the stage's own scale.
		var h := frame_size() * 0.5 * (stage_prop_hitbox_scale - scale)
		if h != Vector2.ZERO:
			base = Transform2D(0.0, h / scale) * base
	elif flx_label_shift and _animate != null and rotation == 0.0 and scale.x != 0.0 and scale.y != 0.0 \
			and (not is_equal_approx(scale.x, 1.0) or not is_equal_approx(scale.y, 1.0)):
		# FlxSprite scales (and rotates) around origin = frame centre; the node scale acts around the top-left.
		# Without updateHitbox() (which sets offset = origin * (1 - scale) and re-anchors the top-left) a scaled
		# atlas sprite must move by origin * (1 - scale): local shift = that / scale, since the node scales it.
		# (Whitty X-PANSION overhead pico: PicoFourthWall screenCenter() then scale 0.7 ended up ~600 px left.)
		# Screen shift = (origin - offset) * (1 - scale): the node's own -offset is scaled by the node, while
		# Flixel adds origin - offset after scaling, so after updateHitbox() (offset = origin * (1 - scale))
		# the shift is zero and the top-left stays anchored, as in Flixel.
		var o := frame_size() * 0.5 - offset - get_anim_offsets()
		var l := Vector2(o.x * (1.0 - scale.x) / scale.x, o.y * (1.0 - scale.y) / scale.y)
		base = Transform2D(0.0, l) * base
	if script_hitbox and _animate == null and rotation == 0.0 and scale.x != 0.0 and scale.y != 0.0 \
			and flx_graphic_size == Vector2.ZERO and not script_hitbox_scale.is_equal_approx(scale):
		# Flixel: offset = centre * (1 - hitbox scale) stays fixed while the scale changes, and the draw
		# position is pos - offset + origin * (1 - scale). Screen shift relative to the anchored top-left:
		# centre * (hitbox scale - current scale); local shift = that / scale (the node scales it).
		var o := frame_size() * 0.5 - get_anim_offsets()
		var h := Vector2(o.x * (script_hitbox_scale.x - scale.x) / scale.x, o.y * (script_hitbox_scale.y - scale.y) / scale.y)
		if h != Vector2.ZERO:
			base = Transform2D(0.0, h) * base
	if script_hitbox:
		_script_hitbox_drawn_scale = scale
	if rotation != 0.0 and _animate != null:
		var ps := _atlas_pivot_shift(f)
		if ps != Vector2.ZERO:
			base = Transform2D(0.0, ps) * base
	return base


func _apply_clip_mask_shader(mask_layer: Node2D) -> void:
	if _clip_mask_vp == null or not is_instance_valid(_clip_mask_vp):
		return
	if _clip_mask_shader == null:
		_clip_mask_shader = Shader.new()
		_clip_mask_shader.code = _CLIP_MASK_SHADER
	for ch in mask_layer.get_children():
		if ch is CanvasItem:
			var ci := ch as CanvasItem
			var sm := ci.material as ShaderMaterial
			if sm == null or sm.shader != _clip_mask_shader:
				sm = ShaderMaterial.new()
				sm.shader = _clip_mask_shader
				ci.material = sm
			sm.set_shader_parameter("mask_tex", _clip_mask_vp.get_texture())

func _sync_clip_layers(container: Node2D, cmds: Array, base: Transform2D, mod: Color, use_rect_clip: bool, rect_clip: Rect2, inherit_mat: bool, manual_mask := false) -> void:
	var slot := 0
	var pending: Array = []
	for original in cmds:
		if original[0] is String and original[0] == "__dynamic__":
			var expanded: Array = []
			for item in cmds:
				if item[0] is String and item[0] == "__dynamic__":
					expanded.append_array(item[1].resolve(item[2], item[3]))
				else:
					expanded.append(item)
			cmds = expanded
			break
	for c in cmds:
		if c[0] is String and c[0] == "__clip__":
			if not pending.is_empty():
				_set_normal_clip_layer(container, slot, pending, base, mod, use_rect_clip, rect_clip, inherit_mat)
				slot += 1
				pending = []
			var mask_layer := _get_or_create_clip_layer(container, slot)
			slot += 1
			mask_layer.visible = true
			mask_layer.clip_children = CanvasItem.CLIP_CHILDREN_DISABLED if manual_mask else CanvasItem.CLIP_CHILDREN_ONLY
			mask_layer.skip_mask_draw = manual_mask
			mask_layer.use_parent_material = false
			mask_layer.material = null
			_set_layer_backbuffer(mask_layer, false)
			mask_layer.mask_mode = true
			mask_layer.cmds = c[1]
			mask_layer.base_xf = base
			mask_layer.mod = Color.WHITE
			mask_layer.tex_ov = null
			mask_layer.use_rect_clip = false
			mask_layer.queue_redraw()
			if manual_mask:
				_clip_mask_cmds = c[1]
				_clip_mask_base = base
			_sync_clip_layers(mask_layer, c[2], base, mod, use_rect_clip, rect_clip, inherit_mat, false)
			if manual_mask:
				_apply_clip_mask_shader(mask_layer)
		elif c[0] is String and c[0] == "__blend__":
			if not pending.is_empty():
				_set_normal_clip_layer(container, slot, pending, base, mod, use_rect_clip, rect_clip, inherit_mat)
				slot += 1
				pending = []
			var blend_code: int = int(c[1])
			var sub_cmds: Array = c[2]
			var b_layer := _get_or_create_clip_layer(container, slot)
			slot += 1
			b_layer.visible = true
			b_layer.clip_children = CanvasItem.CLIP_CHILDREN_DISABLED
			b_layer.mask_mode = false
			# Avoid double-multiplying if the parent FunkinSprite already has a multiply material (e.g. barThing).
			if blend_code == 9 and inherit_mat and material != null:
				b_layer.use_parent_material = true
				b_layer.material = null
				_set_layer_backbuffer(b_layer, false)
			else:
				b_layer.use_parent_material = false
				b_layer.material = HxShims.blend_material(blend_code)
				_set_layer_backbuffer(b_layer, b_layer.material is ShaderMaterial and HxShims.blend_needs_backbuffer(blend_code))
			if AnimateAtlas.cmds_has_clip(sub_cmds):
				b_layer.cmds = []
				b_layer.queue_redraw()
				_sync_clip_layers(b_layer, sub_cmds, base, mod, use_rect_clip, rect_clip, false)
			else:
				b_layer.cmds = sub_cmds
				b_layer.base_xf = base
				b_layer.mod = mod
				b_layer.tex_ov = tex_override
				b_layer.use_rect_clip = use_rect_clip
				b_layer.rect_clip = rect_clip
				for ch in b_layer.get_children():
					if ch is _ClipLayer:
						(ch as CanvasItem).visible = false
				b_layer.queue_redraw()
		else:
			pending.append(c)
	if not pending.is_empty():
		_set_normal_clip_layer(container, slot, pending, base, mod, use_rect_clip, rect_clip, inherit_mat)
		slot += 1
	var seen := 0
	for ch in container.get_children():
		if ch is _ClipLayer:
			if seen >= slot:
				(ch as CanvasItem).visible = false
			seen += 1

static func _set_layer_backbuffer(layer: Node2D, needed: bool) -> void:
	var bb := layer.get_node_or_null("_hx_blend_bbc") as BackBufferCopy
	if needed:
		if bb == null:
			bb = BackBufferCopy.new()
			bb.name = "_hx_blend_bbc"
			bb.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
			bb.show_behind_parent = true
			layer.add_child(bb)
	elif bb != null:
		bb.queue_free()

func _get_or_create_clip_layer(container: Node2D, slot: int) -> _ClipLayer:
	var seen := 0
	for ch in container.get_children():
		if ch is _ClipLayer:
			if seen == slot:
				return ch as _ClipLayer
			seen += 1
	var layer := _ClipLayer.new()
	container.add_child(layer)
	return layer

func _set_normal_clip_layer(container: Node2D, slot: int, cmds: Array, base: Transform2D, mod: Color, use_rect_clip: bool, rect_clip: Rect2, inherit_mat: bool) -> void:
	var layer := _get_or_create_clip_layer(container, slot)
	layer.visible = true
	layer.clip_children = CanvasItem.CLIP_CHILDREN_DISABLED
	layer.use_parent_material = inherit_mat
	layer.material = null
	_set_layer_backbuffer(layer, false)
	layer.mask_mode = false
	layer.cmds = cmds
	layer.base_xf = base
	layer.mod = mod
	layer.tex_ov = tex_override
	layer.use_rect_clip = use_rect_clip
	layer.rect_clip = rect_clip
	for ch in layer.get_children():
		if ch is _ClipLayer:
			(ch as CanvasItem).visible = false
	layer.queue_redraw()

func _draw() -> void:
	if _atlas_dirty:
		rebuild_atlas_anims()
	var use_cg := _cg != null and is_instance_valid(_cg) and _cg.visible
	var f := current_frame()
	if not f.is_empty() and bool(f.get("has_clip", false)) and tile_size == Vector2.ZERO:
		var use_rect_clip := clip_obj != null and tex_override == null
		if use_rect_clip:
			_clip_last = clip_rect_now()
		var root := _ensure_clip_root(use_cg)
		_clip_self_mod = self_modulate
		if use_cg:
			# Godot's gl_compatibility renderer cannot nest CLIP_CHILDREN_ONLY inside CanvasGroup;
			# render the clipped layers into a compact SubViewport and draw its texture into _cg_draw.
			var fb: Rect2 = f.get("bounds", Rect2(Vector2.ZERO, f["size"]))
			var pad := 2.0
			_clip_vp_origin = Vector2(floorf(fb.position.x - pad), floorf(fb.position.y - pad))
			var vp_w := maxi(2, int(ceilf(fb.size.x + pad * 2.0)))
			var vp_h := maxi(2, int(ceilf(fb.size.y + pad * 2.0)))
			if _clip_vp.size != Vector2i(vp_w, vp_h):
				_clip_vp.size = Vector2i(vp_w, vp_h)
			var local_base := Transform2D(0.0, -_clip_vp_origin)
			_clip_manual = true
			_clip_mask_cmds = []
			_sync_clip_layers(root, f["cmds"], local_base, tint, use_rect_clip, _clip_last, false, true)
			_clip_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			if _clip_mask_vp != null and is_instance_valid(_clip_mask_vp):
				if _clip_mask_vp.size != _clip_vp.size:
					_clip_mask_vp.size = _clip_vp.size
				_clip_mask_draw.cmds = _clip_mask_cmds
				_clip_mask_draw.base_xf = _clip_mask_base
				_clip_mask_draw.queue_redraw()
				_clip_mask_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			if _cg_draw != null and is_instance_valid(_cg_draw):
				_cg_draw.queue_redraw()
		else:
			root.use_parent_material = material != null
			var base := _compute_base(f)
			_sync_clip_layers(root, f["cmds"], base, tint * self_modulate, use_rect_clip, _clip_last, material != null)
		return
	_hide_clip_root()
	if use_cg:
		if _cg_draw != null and is_instance_valid(_cg_draw):
			_cg_draw.queue_redraw()
		return
	_draw_sprite(self)

func _draw_sprite(ci: CanvasItem) -> void:
	var f := current_frame()
	if f.is_empty():
		return
	if bool(f.get("has_clip", false)) and tile_size == Vector2.ZERO:
		if ci == _cg_draw and _clip_vp != null and is_instance_valid(_clip_vp):
			var base := _compute_base(f)
			ci.draw_set_transform_matrix(base * Transform2D(0.0, _clip_vp_origin))
			ci.draw_texture(_clip_vp.get_texture(), Vector2.ZERO, Color.WHITE)
			ci.draw_set_transform_matrix(Transform2D.IDENTITY)
		return  # drawn via _clip_root child layers to preserve mask order
	if tile_size != Vector2.ZERO and not f["cmds"].is_empty():
		if ci == self:
			_draw_tiled(f)
		return
	var base := _compute_base(f)
	if tex_override:
		_draw_tex_override_cmds(ci, f["cmds"], base, tint, tex_override)
	elif clip_obj != null:
		_clip_last = clip_rect_now()
		draw_frame_clipped(ci, f, base, tint, _clip_last)
	else:
		draw_frame(ci, f, base, tint)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)

static func _draw_mask_cmds(ci: CanvasItem, cmds: Array, base: Transform2D) -> void:
	for c in cmds:
		if c[0] is String:
			if c[0] == "__dynamic__":
				_draw_mask_cmds(ci, c[1].resolve(c[2], c[3]), base)
				continue
			if c[0] == "__sprite__":
				_draw_sub_sprite(ci, c, base, Color.WHITE)
			elif c[0] == "__clip__":
				_draw_mask_cmds(ci, c[2], base)
			continue
		var region: Rect2 = c[1]
		var a := clampf((c[3] as Color).a, 0.0, 1.0)
		ci.draw_set_transform_matrix(base * (c[2] as Transform2D))
		ci.draw_texture_rect_region(c[0], Rect2(Vector2.ZERO, region.size), region, Color(1.0, 1.0, 1.0, a))

static func _draw_tex_override_cmds(ci: CanvasItem, cmds: Array, base: Transform2D, mod: Color, tex_ov: Texture2D) -> void:
	for c in cmds:
		if c[0] is String:
			if c[0] == "__dynamic__":
				_draw_tex_override_cmds(ci, c[1].resolve(c[2], c[3]), base, mod, tex_ov)
			continue
		var region: Rect2 = c[1]
		ci.draw_set_transform_matrix(base * (c[2] as Transform2D))
		ci.draw_texture_rect(tex_ov, Rect2(Vector2.ZERO, region.size), false, mod * (c[3] as Color))

## draw_frame limited to `clip` in frame space (axis-aligned commands are cut exactly, rotated ones are kept whole).
static func draw_frame_clipped(ci: CanvasItem, f: Dictionary, base: Transform2D, mod: Color, clip: Rect2) -> void:
	_draw_cmds_clipped(ci, f["cmds"], base, mod, clip)

static func _draw_cmds_clipped(ci: CanvasItem, cmds: Array, base: Transform2D, mod: Color, clip: Rect2) -> void:
	for c in cmds:
		if c[0] is String:
			if c[0] == "__dynamic__":
				_draw_cmds_clipped(ci, c[1].resolve(c[2], c[3]), base, mod, clip)
				continue
			if c[0] == "__sprite__":
				_draw_sub_sprite(ci, c, base, mod)
			continue
		var region: Rect2 = c[1]
		var t: Transform2D = c[2]
		if not (t.x.is_equal_approx(Vector2(1, 0)) and t.y.is_equal_approx(Vector2(0, 1))):
			ci.draw_set_transform_matrix(base * t)
			ci.draw_texture_rect_region(c[0], Rect2(Vector2.ZERO, region.size), region, mod * (c[3] as Color))
			continue
		var dst := Rect2(t.origin, region.size).intersection(clip)
		if dst.size.x <= 0.0 or dst.size.y <= 0.0:
			continue
		var src := Rect2(region.position + (dst.position - t.origin), dst.size)
		ci.draw_set_transform_matrix(base)
		ci.draw_texture_rect_region(c[0], dst, src, mod * (c[3] as Color))

func _draw_tiled(f: Dictionary) -> void:
	var c: Array = f["cmds"][0]
	var region: Rect2 = c[1]
	var sz := region.size
	if sz.x <= 0 or sz.y <= 0:
		return
	var ox := fposmod(tile_scroll.x, sz.x) - sz.x
	var oy := fposmod(tile_scroll.y, sz.y) - sz.y
	var y := oy
	while y < tile_size.y:
		var x := ox
		while x < tile_size.x:
			draw_texture_rect_region(c[0], Rect2(Vector2(x, y) - offset, sz), region, tint)
			x += sz.x
		y += sz.y

static func _draw_sub_sprite(ci: CanvasItem, c: Array, base: Transform2D, mod: Color) -> void:
	var sub: FunkinSprite = c[1]
	if sub == null or not is_instance_valid(sub) or not sub.visible:
		return
	var sf: Dictionary = sub.current_frame()
	if sf.is_empty():
		return
	var sub_base: Transform2D = base * (c[2] as Transform2D)
	if sub.world_pos != Vector2.ZERO:
		sub_base = sub_base * Transform2D(0.0, sub.world_pos)
	if sub.rotation != 0.0 or sub.scale != Vector2.ONE:
		sub_base = sub_base * Transform2D(sub.rotation, sub.scale, 0.0, Vector2.ZERO)
	var sub_off: Vector2 = -sub.offset - sub.get_anim_offsets()
	if sub_off != Vector2.ZERO:
		sub_base = sub_base * Transform2D(0.0, sub_off)
	var sub_cs: Vector2 = Vector2.ZERO
	if not sub.apply_stage_matrix:
		sub_cs = (Vector2.ZERO if bool(sf.get("symbol_aligned", false)) else sub.content_shift) + sf.get("atlas_shift", Vector2.ZERO)
	if sub_cs != Vector2.ZERO:
		sub_base = sub_base * Transform2D(0.0, sub_cs)
	if sub.stage_matrix != Transform2D.IDENTITY:
		sub_base = sub_base * sub.stage_matrix
	draw_frame(ci, sf, sub_base, mod * (c[3] as Color) * sub.tint * sub.modulate)

static func draw_frame(ci: CanvasItem, f: Dictionary, base: Transform2D, mod := Color.WHITE) -> void:
	_draw_cmds(ci, f["cmds"], base, mod)

static func _draw_cmds(ci: CanvasItem, cmds: Array, base: Transform2D, mod := Color.WHITE) -> void:
	for c in cmds:
		if c[0] is String:
			if c[0] == "__dynamic__":
				_draw_cmds(ci, c[1].resolve(c[2], c[3]), base, mod)
				continue
			if c[0] == "__sprite__":
				_draw_sub_sprite(ci, c, base, mod)
			continue
		var region: Rect2 = c[1]
		ci.draw_set_transform_matrix(base * (c[2] as Transform2D))
		ci.draw_texture_rect_region(c[0], Rect2(Vector2.ZERO, region.size), region, mod * (c[3] as Color))

## Convenience: build an animated sparrow sprite in one call.
static func sparrow(asset_path: String, anims_def: Array, fps := 24.0) -> FunkinSprite:
	var s := FunkinSprite.new()
	s.load_sparrow(asset_path)
	for a in anims_def:
		# a = [name, prefix, loop(optional), indices(optional)]
		s.add_by_prefix(a[0], a[1], fps, a[2] if a.size() > 2 else false, a[3] if a.size() > 3 else [])
	if anims_def.size() > 0:
		s.play(anims_def[0][0])
	return s

static func image(res_path: String) -> FunkinSprite:
	var s := FunkinSprite.new()
	s.load_image(res_path)
	return s

static func from_texture(tex: Texture2D) -> FunkinSprite:
	var s := FunkinSprite.new()
	s.load_texture(tex)
	return s

class_name AnimateAtlas
extends RefCounted
## Minimal Adobe Animate "Texture Atlas" renderer in pure GDScript (replacement for FlxAnimate,
## which V-Slice uses for "animateatlas"/"multianimateatlas" characters such as bf, gf and dad).
## Reads Animation.json (optimized "AN/SD/TL/L/FR/E/SI/ASI/MX" keys, or the long-key format)
## and spritemap1..N.json + png, then flattens nested symbol timelines into per-frame draw
## commands [texture, region, Transform2D, Color] that FunkinSprite draws.

static var _cache := {}
static var _used := {}   # cache key -> generation of the last state that used it
static var _gen := 0

## Called by Transition on every state switch: drops atlases the finished state did not use,
## so memory stays bounded (about two states' worth) instead of growing with every song.
static func next_generation() -> void:
	for k in _cache.keys():
		if int(_used.get(k, -1)) < _gen:
			_cache.erase(k)
			_used.erase(k)
	_gen += 1

static func flush_unused() -> void:
	_cache.clear()
	_used.clear()
	_gen += 1

## Drops cached atlases whose only remaining reference is this cache (refcount <= 2 with local var).
static func evict_unreferenced() -> void:
	for k in _cache.keys():
		var v = _cache[k]
		if v == null or (v is RefCounted and v.get_reference_count() <= 2):
			_cache.erase(k)
			_used.erase(k)

var _is_cached := false
var dir := ""
var sprites := {}        # sprite name -> [tex, region, base_xform]
var symbols := {}        # symbol name -> layers (Array)
var symbol_lengths := {}
var main_layers: Array = []
var main_name := ""
var labels := {}         # label -> [start, duration]
var framerate := 24.0
var stage_matrix := Transform2D.IDENTITY   # AN.STI (StageInstance) matrix: flixel-animate applyStageMatrix
var _blur_cache := {}                      # "sp|rx|ry|passes" -> [ImageTexture, Rect2, Transform2D]
var _tex_images := {}                      # Texture2D -> Image (RGBA8 cache for BlurFilter baking)

const LONG_KEYS := {
	"ANIMATION": "AN", "SYMBOL_DICTIONARY": "SD", "Symbols": "S", "TIMELINE": "TL", "LAYERS": "L",
	"Layer_name": "LN", "Frames": "FR", "elements": "E", "SYMBOL_Instance": "SI", "ATLAS_SPRITE_instance": "ASI",
	"SYMBOL_name": "SN", "name": "N", "index": "I", "duration": "DU", "firstFrame": "FF", "symbolType": "ST",
	"loop": "LP", "Matrix3D": "M3D", "color": "C", "mode": "M", "metadata": "MD", "framerate": "FRT",
	"Instance_Name": "IN", "transformationPoint": "TRP", "alphaMultiplier": "AM", "redMultiplier": "RM",
	"greenMultiplier": "GM", "blueMultiplier": "BM", "alphaOffset": "AO", "redOffset": "RO", "greenOffset": "GO",
	"blueOffset": "BO", "tintColor": "TC", "tintMultiplier": "TM", "brightness": "BRT", "Layer_type": "LT",
	"Clipped_by": "Clpb", "ClippedBy": "Clpb", "StageInstance": "STI",
	"filters": "F", "BlurFilter": "BLF", "blurX": "BLX", "blurY": "BLY", "quality": "Q",
	"AdjustColorFilter": "ACF", "blendMode": "B"
}

static func get_atlas(dir_path: String) -> AnimateAtlas:
	var key := Paths.real_path(dir_path + "/Animation.json") + "|" + Paths.texture_cache_key(dir_path + "/spritemap1.png")
	_used[key] = _gen
	if _cache.has(key):
		return _cache[key]
	var a := AnimateAtlas.new()
	if not a._load(dir_path):
		return null
	a._is_cached = true
	_cache[key] = a
	return a

## Returns an isolated mutable copy of this atlas so per-sprite mutations (replaceSymbolGraphic,
## element.visible, element.matrix, FlxSpriteElement injection) never corrupt AnimateAtlas._cache.
## Shares Texture2D references (sprites dict is shallow-copied); deep-copies symbol/main timelines.
func duplicate_mutable() -> AnimateAtlas:
	var c := AnimateAtlas.new()
	c._is_cached = false
	c.dir = dir
	c.sprites = sprites.duplicate()
	c.symbols = symbols.duplicate(true)
	c.symbol_lengths = symbol_lengths.duplicate()
	c.main_layers = main_layers.duplicate(true)
	c.main_name = main_name
	c.labels = labels.duplicate(true)
	c.framerate = framerate
	c.stage_matrix = stage_matrix
	c._main_bounds = _main_bounds
	c._symbol_bounds = _symbol_bounds.duplicate()
	c._blur_cache = _blur_cache.duplicate()
	return c

## Replaces the graphic drawn by elements inside `symbol_name` with `tex`, preserving each
## element's transform matrix (MX/M3D) so subsequent `element.matrix.tx/ty` shifts work.
func replace_symbol_graphic(symbol_name: String, tex: Texture2D, keep_size := false) -> bool:
	if tex == null:
		return false
	var layers: Array
	if symbols.has(symbol_name):
		layers = symbols[symbol_name]
	elif symbol_name == main_name:
		layers = main_layers
	else:
		return false
	var tex_size := tex.get_size()
	var base_rep_key := "__rep_%s_%d" % [symbol_name, sprites.size()]
	sprites[base_rep_key] = [tex, Rect2(Vector2.ZERO, tex_size), Transform2D.IDENTITY]
	var replaced := false
	for layer in layers:
		for fr in layer.get("FR", []):
			for el in fr.get("E", []):
				if not (el is Dictionary):
					continue
				if el.has("ASI"):
					var a: Dictionary = el["ASI"]
					var rep_key := base_rep_key
					if keep_size and tex_size.x > 0.0 and tex_size.y > 0.0:
						var old_sp = sprites.get(str(a.get("N", "")))
						if old_sp != null:
							var old_reg: Rect2 = old_sp[1]
							var old_xf: Transform2D = old_sp[2]
							var old_w := (old_xf.x * old_reg.size.x + old_xf.y * old_reg.size.y).abs()
							var sx := old_w.x / tex_size.x
							var sy := old_w.y / tex_size.y
							rep_key = "__rep_%s_%d" % [symbol_name, sprites.size()]
							sprites[rep_key] = [tex, Rect2(Vector2.ZERO, tex_size), Transform2D.IDENTITY.scaled(Vector2(sx, sy))]
					a["N"] = rep_key
					replaced = true
				elif el.has("SI"):
					var s: Dictionary = el["SI"]
					var a2 := {"N": base_rep_key}
					if s.has("MX"):
						a2["MX"] = s["MX"]
					elif s.has("M3D"):
						a2["M3D"] = s["M3D"]
					el.erase("SI")
					el["ASI"] = a2
					replaced = true
	if replaced:
		_symbol_bounds.erase(symbol_name)
	return replaced

static func _norm(v):
	if v is Dictionary:
		var out := {}
		for k in v.keys():
			out[LONG_KEYS.get(k, k)] = _norm(v[k])
		return out
	if v is Array:
		var arr: Array = []
		for e in v:
			arr.append(_norm(e))
		return arr
	return v

static func _read_json(path: String):
	var txt := Paths.read_text(path)
	if txt == "":
		return null
	var j := JSON.new()
	if j.parse(txt) != OK:
		push_error("AnimateAtlas: JSON parse error in %s line %d: %s (len=%d)" % [path, j.get_error_line(), j.get_error_message(), txt.length()])
		return null
	return j.data

func _load(dir_path: String) -> bool:
	dir = dir_path
	var anim = _read_json(dir_path + "/Animation.json")
	if anim == null:
		push_error("AnimateAtlas: missing " + dir_path + "/Animation.json")
		return false
	anim = _norm(anim)
	# Spritemaps
	var i := 1
	while true:
		var sm_path := dir_path + "/spritemap%d.json" % i
		if not Paths.exists(sm_path):
			break
		var sm = _read_json(sm_path)
		if sm == null:
			break
		var tex := Paths.texture(dir_path + "/spritemap%d.png" % i)
		var list: Array = sm.get("ATLAS", {}).get("SPRITES", [])
		for s in list:
			var sp: Dictionary = s.get("SPRITE", s)
			var region := Rect2(float(sp["x"]), float(sp["y"]), float(sp["w"]), float(sp["h"]))
			var xf := Transform2D.IDENTITY
			if sp.get("rotated", false):
				xf = SparrowAtlas.rotated_xform(region.size)
			sprites[str(sp["name"])] = [tex, region, xf]
		i += 1
	if anim.has("MD"):
		framerate = float(anim["MD"].get("FRT", 24.0))
	if anim.has("SD"):
		for s in anim["SD"].get("S", []):
			symbols[str(s["SN"])] = s["TL"]["L"]
	var an: Dictionary = anim["AN"]
	if an.has("STI") and an["STI"] is Dictionary:
		var si = an["STI"].get("SI", an["STI"])
		if si is Dictionary:
			stage_matrix = _matrix(si)
	main_name = str(an.get("SN", an.get("N", "")))
	main_layers = an["TL"]["L"]
	# Frame labels live on main timeline keyframes ("N")
	for layer in main_layers:
		for fr in layer.get("FR", []):
			if fr.has("N") and str(fr["N"]) != "":
				labels[str(fr["N"])] = [int(fr["I"]), int(fr["DU"])]
	return true

static func timeline_length(layers: Array) -> int:
	var l := 0
	for layer in layers:
		for fr in layer.get("FR", []):
			l = max(l, int(fr["I"]) + int(fr["DU"]))
	return l

func symbol_length(sn: String) -> int:
	if not symbol_lengths.has(sn):
		symbol_lengths[sn] = timeline_length(symbols.get(sn, []))
	return symbol_lengths[sn]

static func _matrix(e: Dictionary) -> Transform2D:
	if e.has("MX"):
		var m: Array = e["MX"]
		return Transform2D(Vector2(m[0], m[1]), Vector2(m[2], m[3]), Vector2(m[4], m[5]))
	if e.has("M3D"):
		var m = e["M3D"]
		if m is Array:
			return Transform2D(Vector2(m[0], m[1]), Vector2(m[4], m[5]), Vector2(m[12], m[13]))
		if m is Dictionary:
			return Transform2D(Vector2(m.get("m00", 1), m.get("m01", 0)), Vector2(m.get("m10", 0), m.get("m11", 1)), Vector2(m.get("m30", 0), m.get("m31", 0)))
	return Transform2D.IDENTITY

static func _color_effect(c: Dictionary) -> Color:
	var mode := str(c.get("M", ""))
	match mode:
		"CA", "Alpha", "alpha":
			return Color(1, 1, 1, float(c.get("AM", 1.0)))
		"AD", "Advanced", "advanced":
			return Color(
				maxf(0.0, float(c.get("RM", 1)) + float(c.get("RO", 0)) / 255.0),
				maxf(0.0, float(c.get("GM", 1)) + float(c.get("GO", 0)) / 255.0),
				maxf(0.0, float(c.get("BM", 1)) + float(c.get("BO", 0)) / 255.0),
				clampf(float(c.get("AM", 1)) + float(c.get("AO", 0)) / 255.0, 0.0, 1.0))
		"T", "Tint", "tint":
			var tc := Color.html(str(c.get("TC", "#ffffff")))
			return Color.WHITE.lerp(tc, float(c.get("TM", 0)))
		"CBRT", "Brightness", "brightness":
			var b := float(c.get("BRT", 0))
			return Color(1 + b, 1 + b, 1 + b, 1)
	return Color.WHITE

static func _is_clipper_layer(layer: Dictionary) -> bool:
	var lt := str(layer.get("LT", ""))
	return lt == "Clp" or lt == "Clipper" or lt == "mask"

static func _extract_blur(si: Dictionary) -> Vector3:
	if not si.has("F"):
		return Vector3.ZERO
	var fv = si["F"]
	if fv is Array:
		for item in fv:
			if item is Dictionary and str(item.get("N", "")) in ["BLF", "BlurFilter"]:
				return Vector3(maxf(0.0, float(item.get("BLX", 0.0))), maxf(0.0, float(item.get("BLY", 0.0))), clampf(float(item.get("Q", 1.0)), 1.0, 3.0))
	elif fv is Dictionary:
		var blf = fv.get("BLF", fv.get("BlurFilter", null))
		if blf is Dictionary:
			return Vector3(maxf(0.0, float(blf.get("BLX", 0.0))), maxf(0.0, float(blf.get("BLY", 0.0))), clampf(float(blf.get("Q", 1.0)), 1.0, 3.0))
	return Vector3.ZERO

static func _extract_blend(si: Dictionary) -> int:
	if si.has("B"):
		var bv = si["B"]
		if bv is int or bv is float:
			var bi := int(bv)
			return bi if bi != 10 else -1
		if bv is String:
			match bv.to_lower().strip_edges():
				"add", "0": return 0
				"darken", "2": return 2
				"difference", "3": return 3
				"hardlight", "5": return 5
				"lighten", "8": return 8
				"multiply", "9": return 9
				"overlay", "11": return 11
				"screen", "12": return 12
				"subtract", "14": return 14
	if si.has("IN"):
		var inst_name := str(si["IN"])
		if inst_name.begins_with("_bl") and inst_name.ends_with("_") and inst_name.length() > 4:
			var mid := inst_name.substr(3, inst_name.length() - 4)
			if mid.is_valid_int():
				var bi := int(mid)
				return bi if bi != 10 else -1
	return -1

## Premultiplied separable box blur (Flash BlurFilter equivalent), cached per (sprite, rx, ry, passes).
func _get_blurred_sprite(sp_name: String, sp: Array, blur: Vector3) -> Array:
	var q := clampi(int(roundf(blur.z)), 1, 3)
	# Use at least 2 box passes for smooth gradients (Q=1 single box pass looks blocky on soft glows/blush).
	var passes := maxi(2, q)
	var scale_div := sqrt(float(passes))
	var rx := int(roundf(blur.x * 0.5 / scale_div)) if blur.x > 1.0 else 0
	var ry := int(roundf(blur.y * 0.5 / scale_div)) if blur.y > 1.0 else 0
	if rx <= 0 and ry <= 0:
		return sp
	var key := "%s|%d|%d|%d" % [sp_name, rx, ry, passes]
	if _blur_cache.has(key):
		return _blur_cache[key]
	var tex: Texture2D = sp[0]
	var region: Rect2 = sp[1]
	var xf: Transform2D = sp[2]
	if tex == null:
		return sp
	var src_img: Image = _tex_images.get(tex, null)
	if src_img == null:
		src_img = tex.get_image()
		if src_img == null:
			return sp
		if src_img.is_compressed():
			src_img.decompress()
		if src_img.get_format() != Image.FORMAT_RGBA8:
			src_img.convert(Image.FORMAT_RGBA8)
		_tex_images[tex] = src_img
	var reg_i := Rect2i(int(region.position.x), int(region.position.y), maxi(1, int(region.size.x)), maxi(1, int(region.size.y)))
	var sub := src_img.get_region(reg_i)
	var is_rot := xf.x.is_equal_approx(Vector2(0, -1))
	if is_rot:
		sub.rotate_90(COUNTERCLOCKWISE)
	var pad_x := rx * passes + 1 if rx > 0 else 0
	var pad_y := ry * passes + 1 if ry > 0 else 0
	var sw := sub.get_width()
	var sh := sub.get_height()
	var w := sw + pad_x * 2
	var h := sh + pad_y * 2
	var padded := Image.create(w, h, false, Image.FORMAT_RGBA8)
	padded.blit_rect(sub, Rect2i(0, 0, sw, sh), Vector2i(pad_x, pad_y))
	var maxr := maxi(rx, ry)
	var out_img: Image
	# Large Animate blur radii (Pico haymaker game-over atlas: blur up to 255 on ~600px sprites, a different
	# radius almost every frame) made this GDScript pixel loop take ~19 s while loading Pico mixes.
	# For wide blurs, blur a downscaled premultiplied copy (native resize) and scale the result back up:
	# the blur already removes fine detail, so the result is visually the same (mean error < 1/255).
	var k := 1
	if maxr >= 2 and w * h >= 16384:
		k = clampi(int(roundf(float(maxr) / 3.0)), 2, 8)
	if k > 1:
		out_img = _box_blur_downscaled(padded, rx, ry, passes, k)
	else:
		out_img = _box_blur_exact(padded, rx, ry, passes)
	var out_tex := ImageTexture.create_from_image(out_img)
	var res := [out_tex, Rect2(Vector2.ZERO, Vector2(w, h)), Transform2D(0.0, Vector2(-pad_x, -pad_y))]
	_blur_cache[key] = res
	return res

## Exact premultiplied separable box blur of `padded` (in place result as a new RGBA8 image).
func _box_blur_exact(padded: Image, rx: int, ry: int, passes: int) -> Image:
	var w := padded.get_width()
	var h := padded.get_height()
	var bytes := padded.get_data()
	var n := w * h
	# Premultiply RGBA into float arrays for halo-free alpha blur.
	var r0 := PackedFloat32Array(); r0.resize(n)
	var g0 := PackedFloat32Array(); g0.resize(n)
	var b0 := PackedFloat32Array(); b0.resize(n)
	var a0 := PackedFloat32Array(); a0.resize(n)
	for i in n:
		var bi := i * 4
		var av := float(bytes[bi + 3]) / 255.0
		r0[i] = float(bytes[bi]) * av
		g0[i] = float(bytes[bi + 1]) * av
		b0[i] = float(bytes[bi + 2]) * av
		a0[i] = float(bytes[bi + 3])
	var r1 := PackedFloat32Array(); r1.resize(n)
	var g1 := PackedFloat32Array(); g1.resize(n)
	var b1 := PackedFloat32Array(); b1.resize(n)
	var a1 := PackedFloat32Array(); a1.resize(n)
	for _p in passes:
		if rx > 0:
			var inv_w := 1.0 / float(rx * 2 + 1)
			for y in h:
				var row := y * w
				var sr := 0.0; var sg := 0.0; var sb := 0.0; var sa := 0.0
				for k in range(-rx, rx + 1):
					var idx := row + clampi(k, 0, w - 1)
					sr += r0[idx]; sg += g0[idx]; sb += b0[idx]; sa += a0[idx]
				for x in w:
					var oi := row + x
					r1[oi] = sr * inv_w; g1[oi] = sg * inv_w; b1[oi] = sb * inv_w; a1[oi] = sa * inv_w
					var rem := row + clampi(x - rx, 0, w - 1)
					var add := row + clampi(x + rx + 1, 0, w - 1)
					sr += r0[add] - r0[rem]; sg += g0[add] - g0[rem]; sb += b0[add] - b0[rem]; sa += a0[add] - a0[rem]
			var tr := r0; r0 = r1; r1 = tr
			var tg := g0; g0 = g1; g1 = tg
			var tb := b0; b0 = b1; b1 = tb
			var ta := a0; a0 = a1; a1 = ta
		if ry > 0:
			var inv_h := 1.0 / float(ry * 2 + 1)
			for x in w:
				var sr := 0.0; var sg := 0.0; var sb := 0.0; var sa := 0.0
				for k in range(-ry, ry + 1):
					var idx := clampi(k, 0, h - 1) * w + x
					sr += r0[idx]; sg += g0[idx]; sb += b0[idx]; sa += a0[idx]
				for y in h:
					var oi := y * w + x
					r1[oi] = sr * inv_h; g1[oi] = sg * inv_h; b1[oi] = sb * inv_h; a1[oi] = sa * inv_h
					var rem := clampi(y - ry, 0, h - 1) * w + x
					var add := clampi(y + ry + 1, 0, h - 1) * w + x
					sr += r0[add] - r0[rem]; sg += g0[add] - g0[rem]; sb += b0[add] - b0[rem]; sa += a0[add] - a0[rem]
			var tr2 := r0; r0 = r1; r1 = tr2
			var tg2 := g0; g0 = g1; g1 = tg2
			var tb2 := b0; b0 = b1; b1 = tb2
			var ta2 := a0; a0 = a1; a1 = ta2
	# Unpremultiply back to straight RGBA8.
	for i in n:
		var bi := i * 4
		var av := a0[i]
		if av > 0.5:
			var inv_a := 255.0 / av
			bytes[bi] = clampi(int(roundf(r0[i] * inv_a)), 0, 255)
			bytes[bi + 1] = clampi(int(roundf(g0[i] * inv_a)), 0, 255)
			bytes[bi + 2] = clampi(int(roundf(b0[i] * inv_a)), 0, 255)
			bytes[bi + 3] = clampi(int(roundf(av)), 0, 255)
		else:
			bytes[bi] = 0; bytes[bi + 1] = 0; bytes[bi + 2] = 0; bytes[bi + 3] = 0
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, bytes)

## Approximate wide blur: premultiply, downscale by `k`, run the exact box blur with radii / k,
## unpremultiply at low resolution and scale back to the original padded size.
func _box_blur_downscaled(padded: Image, rx: int, ry: int, passes: int, k: int) -> Image:
	var w := padded.get_width()
	var h := padded.get_height()
	var pm := padded.duplicate() as Image
	pm.premultiply_alpha()
	var sw := maxi(1, int(roundf(float(w) / float(k))))
	var sh := maxi(1, int(roundf(float(h) / float(k))))
	pm.resize(sw, sh, Image.INTERPOLATE_BILINEAR)
	var srx := int(roundf(float(rx) * float(sw) / float(w))) if rx > 0 else 0
	var sry := int(roundf(float(ry) * float(sh) / float(h))) if ry > 0 else 0
	if rx > 0 and srx < 1:
		srx = 1
	if ry > 0 and sry < 1:
		sry = 1
	# The small image is premultiplied; turn it back to straight alpha so the exact blur (which
	# premultiplies its input) sees the right colours. Done at low resolution, so it is cheap.
	_unpremultiply(pm)
	var blurred := _box_blur_exact(pm, srx, sry, passes)
	blurred.resize(w, h, Image.INTERPOLATE_BILINEAR)
	return blurred

## Straight alpha -> nothing; premultiplied RGBA8 -> straight RGBA8 (transparent pixels become black).
func _unpremultiply(img: Image) -> void:
	var bytes := img.get_data()
	var n := img.get_width() * img.get_height()
	for i in n:
		var bi := i * 4
		var av := int(bytes[bi + 3])
		if av > 0:
			bytes[bi] = mini(255, int(roundf(float(bytes[bi]) * 255.0 / float(av))))
			bytes[bi + 1] = mini(255, int(roundf(float(bytes[bi + 1]) * 255.0 / float(av))))
			bytes[bi + 2] = mini(255, int(roundf(float(bytes[bi + 2]) * 255.0 / float(av))))
		else:
			bytes[bi] = 0; bytes[bi + 1] = 0; bytes[bi + 2] = 0
	img.set_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, bytes)

func _render_layer(layer: Dictionary, frame: int, xform: Transform2D, color: Color, out: Array, depth: int, blur := Vector3.ZERO) -> void:
	for fr in layer.get("FR", []):
		var start := int(fr["I"])
		var dur := int(fr["DU"])
		if frame < start or frame >= start + dur:
			continue
		for el in fr.get("E", []):
			if el is Dictionary and el.get("__hidden", false):
				continue
			_render_element(el, frame - start, xform, color, out, depth, blur)
		if fr.has("__flx_els"):
			for el_spr in fr["__flx_els"]:
				if el_spr != null and is_instance_valid(el_spr):
					out.append(["__sprite__", el_spr, xform, color])
		break

## Recursively renders `frame` of a timeline (layers) into `out` (draw commands).
## Supports Adobe Animate clipping mask layers (LT: "Clp"/"Clipper", Clpb: <clipper layer name>)
## by emitting ["__clip__", mask_cmds, clipped_cmds] in exact draw order, plus BlurFilter (F/BLF)
## and per-symbol blend modes (B / IN:_blN_) via ["__blend__", blend_code, sub_cmds].
func render_timeline(layers: Array, frame: int, xform: Transform2D, color: Color, out: Array, depth := 0, blur := Vector3.ZERO) -> void:
	if depth > 32:
		return
	# Collect any clipper layers in this timeline (fast no-op for the 99% of timelines without masks).
	var clippers := {}
	for layer in layers:
		if _is_clipper_layer(layer):
			var ln := str(layer.get("LN", ""))
			if ln != "":
				clippers[ln] = layer
	if clippers.is_empty():
		# First layer in the JSON is the top-most one: draw from last to first.
		for li in range(layers.size() - 1, -1, -1):
			var layer: Dictionary = layers[li]
			if layer.get("__hidden", false):
				continue  # hidden by a script (getAtlasSettings().onSymbolCreate, e.g. monster's HAT layers)
			_render_layer(layer, frame, xform, color, out, depth, blur)
		return
	var mask_cache := {}
	var cur_clpb := ""
	var cur_clipped: Array = []
	for li in range(layers.size() - 1, -1, -1):
		var layer: Dictionary = layers[li]
		if layer.get("__hidden", false):
			continue
		if _is_clipper_layer(layer):
			continue  # mask layers are never drawn directly on screen
		var clpb := str(layer.get("Clpb", ""))
		if clpb != "" and clippers.has(clpb):
			if clpb != cur_clpb:
				if cur_clpb != "" and not cur_clipped.is_empty():
					_flush_clipped(clippers, mask_cache, cur_clpb, cur_clipped, frame, xform, out, depth)
				cur_clpb = clpb
				cur_clipped = []
			_render_layer(layer, frame, xform, color, cur_clipped, depth, blur)
		else:
			if cur_clpb != "" and not cur_clipped.is_empty():
				_flush_clipped(clippers, mask_cache, cur_clpb, cur_clipped, frame, xform, out, depth)
			cur_clpb = ""
			cur_clipped = []
			_render_layer(layer, frame, xform, color, out, depth, blur)
	if cur_clpb != "" and not cur_clipped.is_empty():
		_flush_clipped(clippers, mask_cache, cur_clpb, cur_clipped, frame, xform, out, depth)

func _flush_clipped(clippers: Dictionary, mask_cache: Dictionary, clpb: String, clipped_cmds: Array, frame: int, xform: Transform2D, out: Array, depth: int) -> void:
	var mask_cmds: Array
	if mask_cache.has(clpb):
		mask_cmds = mask_cache[clpb]
	else:
		mask_cmds = []
		var clp_layer: Dictionary = clippers[clpb]
		if not clp_layer.get("__hidden", false):
			_render_layer(clp_layer, frame, xform, Color.WHITE, mask_cmds, depth)
		mask_cache[clpb] = mask_cmds
	if not mask_cmds.is_empty():
		out.append(["__clip__", mask_cmds, clipped_cmds])

func _render_element(el: Dictionary, local_frame: int, xform: Transform2D, color: Color, out: Array, depth: int, blur := Vector3.ZERO) -> void:
	if el.has("__animate_instance"):
		out.append(["__dynamic__", el["__animate_instance"], xform, color])
	elif el.has("ASI"):
		var a: Dictionary = el["ASI"]
		var sp_name := str(a["N"])
		var sp = sprites.get(sp_name)
		if sp == null:
			return
		if blur.x > 1.0 or blur.y > 1.0:
			sp = _get_blurred_sprite(sp_name, sp, blur)
		out.append([sp[0], sp[1], xform * _matrix(a) * sp[2], color])
	elif el.has("SI"):
		var s: Dictionary = el["SI"]
		var sn := str(s["SN"])
		if not symbols.has(sn):
			return
		var length := symbol_length(sn)
		if length <= 0:
			return
		var ff := int(s.get("FF", 0))
		var lp := str(s.get("LP", "LP"))
		var st := str(s.get("ST", "G"))
		var f := ff
		if st == "B" or st == "button":
			f = 0
		elif lp == "SF" or lp == "singleframe":
			f = ff
		elif lp == "PO" or lp == "playonce":
			f = mini(ff + local_frame, length - 1)
		else:
			f = (ff + local_frame) % length
		var c := color
		if s.has("C") and s["C"] is Dictionary:
			c = color * _color_effect(s["C"])
		var sub_blur := blur
		var own_blur := _extract_blur(s)
		if own_blur.x > 0.0 or own_blur.y > 0.0:
			sub_blur = Vector3(maxf(blur.x, own_blur.x), maxf(blur.y, own_blur.y), maxf(blur.z, own_blur.z))
		var blend_code := _extract_blend(s)
		if blend_code >= 0:
			var sub_out: Array = []
			render_timeline(symbols[sn], f, xform * _matrix(s), c, sub_out, depth + 1, sub_blur)
			if not sub_out.is_empty():
				out.append(["__blend__", blend_code, sub_out])
		else:
			render_timeline(symbols[sn], f, xform * _matrix(s), c, out, depth + 1, sub_blur)

static func cmds_has_clip(cmds: Array) -> bool:
	for c in cmds:
		if c[0] is String and (c[0] == "__clip__" or c[0] == "__blend__"):
			return true
	return false

static func cmds_bounds(cmds: Array) -> Rect2:
	var r := Rect2()
	var first := true
	for c in cmds:
		if c[0] is String:
			if c[0] == "__dynamic__":
				var dynamic_cmds: Array = c[1].resolve(c[2], c[3])
				if not dynamic_cmds.is_empty():
					var db := cmds_bounds(dynamic_cmds)
					r = db if first else r.merge(db)
					first = false
			elif c[0] == "__clip__":
				var mb := cmds_bounds(c[1])
				var cb := cmds_bounds(c[2])
				if mb.has_area() and cb.has_area() and mb.intersects(cb):
					var inter := mb.intersection(cb)
					if inter.has_area():
						r = inter if first else r.merge(inter)
						first = false
			elif c[0] == "__blend__":
				var bb := cmds_bounds(c[2])
				if bb.has_area():
					r = bb if first else r.merge(bb)
					first = false
			continue
		var reg: Rect2 = c[1]
		var xf: Transform2D = c[2]
		for p in [Vector2.ZERO, Vector2(reg.size.x, 0), Vector2(0, reg.size.y), reg.size]:
			var q: Vector2 = xf * p
			if first:
				r = Rect2(q, Vector2.ZERO); first = false
			else:
				r = r.expand(q)
	return r

## Builds frames (Array of {"cmds","size","bounds"}) for a label (or symbol name) like FlxAnimate.
## `indices` are relative to the label start, like V-Slice's frameIndices.
func build_frames(prefix: String, indices: Array = [], prefer_symbol := false, keep_symbol_space := false) -> Array:
	var frame_list: Array = []
	var layers: Array = main_layers
	var start := 0
	var length := 0
	if not prefer_symbol and labels.has(prefix):
		start = labels[prefix][0]
		length = labels[prefix][1]
	elif symbols.has(prefix):
		layers = symbols[prefix]
		length = symbol_length(prefix)
	elif labels.has(prefix):
		start = labels[prefix][0]
		length = labels[prefix][1]
	elif prefix == "" or prefix == main_name:
		length = timeline_length(main_layers)
	else:
		# Try a label that starts with the prefix, then a symbol that starts with the prefix
		for l in labels.keys():
			if str(l).begins_with(prefix):
				start = labels[l][0]; length = labels[l][1]
				break
		if length == 0:
			for sn in symbols.keys():
				if str(sn).begins_with(prefix):
					layers = symbols[sn]
					length = symbol_length(sn)
					break
		if length == 0:
			return []
	var idx_list: Array = []
	if indices.is_empty():
		for i in length:
			idx_list.append(i)
	else:
		# Like flixel-animate's addByFrameLabelIndices: indices outside the label are dropped
		# (dad's "idle-hold" is [11, 12, 0, 1] on a 12-frame label; frame 12 would be the "Up" pose).
		for i in indices:
			if int(i) >= 0 and int(i) < length:
				idx_list.append(int(i))
	# flixel-animate (FlxAnimate.drawAnimate) draws a timeline translated by -timeline._bounds, the union of
	# ALL frames of that timeline. For a symbol animation (addBySymbol) the timeline is the symbol itself, so
	# every symbol is aligned to its own top-left -- symbols are authored in unrelated local spaces
	# (mom-car: idle at -310,-453 but "MOM DOWN POSE" at 8,5) and the JSON offsets assume this alignment.
	var shift := Transform2D.IDENTITY
	var from_symbol: bool = layers != main_layers
	# keep_symbol_space: FlxAnimate with applyStageMatrix translates by -bounds and then back by +bounds, so a
	# symbol animation is drawn in its own local space (+ stage matrix) instead of aligned to its top-left.
	if from_symbol and not keep_symbol_space:
		var union: Rect2
		if _symbol_bounds.has(prefix):
			union = _symbol_bounds[prefix]
		else:
			union = Rect2()
			var first := true
			for i in length:
				var cm: Array = []
				render_timeline(layers, i, Transform2D.IDENTITY, Color.WHITE, cm)
				if cm.is_empty():
					continue
				var bb := cmds_bounds(cm)
				union = bb if first else union.merge(bb)
				first = false
			_symbol_bounds[prefix] = union
		shift = Transform2D(0.0, -union.position)
	for i in idx_list:
		var cmds: Array = []
		render_timeline(layers, start + int(i), shift, Color.WHITE, cmds)
		var b := cmds_bounds(cmds)
		# Remember the unshifted bounds of main-timeline frames so main_bounds() does not
		# render the whole timeline a second time (picoHaymaker: ~0.8 s).
		if not from_symbol and shift == Transform2D.IDENTITY:
			_main_frame_bounds[start + int(i)] = b if not cmds.is_empty() else null
		frame_list.append({"cmds": cmds, "size": b.size, "bounds": b, "atlas": true, "symbol_aligned": from_symbol, "has_clip": cmds_has_clip(cmds)})
	# flixel-animate: FlxSprite.frameWidth/frameHeight of an atlas sprite = the CURRENT timeline's _bounds
	# (union of all its frames), not the drawn extent of the current frame. Scripts that centre a sprite
	# (screenCenter) or read width/height rely on that (Whitty X-PANSION overhead pico: PicoFourthWall).
	var tl_size := Vector2.ZERO
	if from_symbol:
		if _symbol_bounds.has(prefix):
			tl_size = (_symbol_bounds[prefix] as Rect2).size
		else:
			var su := Rect2()
			var sfirst := true
			for i in length:
				var cm2: Array = []
				render_timeline(layers, i, Transform2D.IDENTITY, Color.WHITE, cm2)
				if cm2.is_empty():
					continue
				var bb2 := cmds_bounds(cm2)
				su = bb2 if sfirst else su.merge(bb2)
				sfirst = false
			_symbol_bounds[prefix] = su
			tl_size = su.size
	else:
		tl_size = main_bounds().size
	for fr in frame_list:
		fr["timeline_size"] = tl_size
	return frame_list

var _main_bounds = null
var _main_frame_bounds := {}   # main-timeline frame index -> Rect2 bounds, or null if the frame is empty
var _symbol_bounds := {}

## Union of all frames of the main timeline = flixel-animate's `timeline._bounds` for frame-label animations.
## It sets the sprite's frame size (width/height -> character feet) and the draw origin.
func main_bounds() -> Rect2:
	if _main_bounds == null:
		var u := Rect2()
		var first := true
		for i in timeline_length(main_layers):
			var b: Rect2
			if _main_frame_bounds.has(i):
				var cached = _main_frame_bounds[i]
				if cached == null:
					continue
				b = cached
			else:
				var cm: Array = []
				render_timeline(main_layers, i, Transform2D.IDENTITY, Color.WHITE, cm)
				if cm.is_empty():
					_main_frame_bounds[i] = null
					continue
				b = cmds_bounds(cm)
				_main_frame_bounds[i] = b
			u = b if first else u.merge(b)
			first = false
		_main_bounds = u
	return _main_bounds

func has_anim(prefix: String) -> bool:
	return labels.has(prefix) or symbols.has(prefix)

## V-Slice FunkinSprite.getFramesWithKeyword(keyword): every frame of every symbol whose name contains keyword.
## Falls back to case-insensitive symbol match, then main-timeline layer/frame names if no symbol matched.
func get_frames_with_keyword(keyword: String) -> Array:
	var out: Array = []
	if keyword == "":
		return out
	for sn in symbols.keys():
		if str(sn).contains(keyword):
			for layer in symbols[sn]:
				for fr in layer.get("FR", []):
					out.append(fr)
	if not out.is_empty():
		return out
	var kw_low := keyword.to_lower()
	for sn in symbols.keys():
		if str(sn).to_lower().contains(kw_low):
			for layer in symbols[sn]:
				for fr in layer.get("FR", []):
					out.append(fr)
	if not out.is_empty():
		return out
	for layer in main_layers:
		var ln_match := str(layer.get("LN", "")).to_lower().contains(kw_low)
		for fr in layer.get("FR", []):
			if ln_match or str(fr.get("N", "")).to_lower().contains(kw_low):
				out.append(fr)
	return out

func attach_sprite_to_frame(fr: Dictionary, spr: FunkinSprite) -> void:
	if spr == null or not is_instance_valid(spr):
		return
	var list: Array = fr.get("__flx_els", [])
	var clean: Array = []
	for s in list:
		if s != null and is_instance_valid(s) and s != spr:
			clean.append(s)
	clean.append(spr)
	fr["__flx_els"] = clean

func detach_sprite(spr: FunkinSprite) -> void:
	for sn in symbols.keys():
		for layer in symbols[sn]:
			for fr in layer.get("FR", []):
				if fr.has("__flx_els"):
					(fr["__flx_els"] as Array).erase(spr)
	for layer in main_layers:
		for fr in layer.get("FR", []):
			if fr.has("__flx_els"):
				(fr["__flx_els"] as Array).erase(spr)

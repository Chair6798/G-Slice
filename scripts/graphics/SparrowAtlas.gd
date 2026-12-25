class_name SparrowAtlas
extends RefCounted
## Sparrow v2 (TextureAtlas XML) parser, equivalent to FlxAtlasFrames.fromSparrow.
## Each parsed frame is a Dictionary: {"name", "cmds": [[tex, region, xform, color]], "size": Vector2}
## so it can be drawn by FunkinSprite.draw_frame() just like flattened Animate atlas frames.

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

var texture: Texture2D
var frames: Array = []   # Array[Dictionary]

static func get_atlas(png_path: String, xml_path := "") -> SparrowAtlas:
	if xml_path == "":
		xml_path = png_path.get_basename() + ".xml"
	var key := Paths.texture_cache_key(png_path) + "|" + Paths.real_path(xml_path)
	_used[key] = _gen
	if _cache.has(key):
		return _cache[key]
	var a := SparrowAtlas.new()
	a.texture = Paths.texture(png_path)
	if a.texture == null:
		return null
	a._parse(Paths.read_text(xml_path))
	_cache[key] = a
	return a

static func from_texture_and_xml(tex: Texture2D, xml_text: String, cache_key := "") -> SparrowAtlas:
	if tex == null or xml_text == "":
		return null
	if cache_key != "":
		_used[cache_key] = _gen
		if _cache.has(cache_key):
			return _cache[cache_key]
	var a := SparrowAtlas.new()
	a.texture = tex
	a._parse(xml_text)
	if a.frames.is_empty():
		return null
	if cache_key != "":
		_cache[cache_key] = a
	return a

## Packer atlas (FlxAtlasFrames.fromSpriteSheetPacker): "name_000 = x y w h" per line (spirit.txt).
static func get_packer(png_path: String, txt_path := "") -> SparrowAtlas:
	if txt_path == "":
		txt_path = png_path.get_basename() + ".txt"
	var key := Paths.texture_cache_key(png_path) + "|" + Paths.real_path(txt_path)
	_used[key] = _gen
	if _cache.has(key):
		return _cache[key]
	var a := SparrowAtlas.new()
	a.texture = Paths.texture(png_path)
	if a.texture == null:
		return null
	for line in Paths.read_text(txt_path).split("\n"):
		var parts := line.strip_edges().split("=")
		if parts.size() != 2:
			continue
		var nums := parts[1].strip_edges().split(" ", false)
		if nums.size() < 4:
			continue
		var region := Rect2(float(nums[0]), float(nums[1]), float(nums[2]), float(nums[3]))
		a.frames.append({"name": parts[0].strip_edges(), "cmds": [[a.texture, region, Transform2D.IDENTITY, Color.WHITE]], "size": region.size})
	_cache[key] = a
	return a

## Rotated frames are stored 90deg clockwise in the sheet (TexturePacker/Animate); restore CCW.
static func rotated_xform(region_size: Vector2) -> Transform2D:
	return Transform2D(Vector2(0, -1), Vector2(1, 0), Vector2(0, region_size.x))

func _parse(xml_text: String) -> void:
	if xml_text == "":
		return
	var p := XMLParser.new()
	if p.open_buffer(xml_text.to_utf8_buffer()) != OK:
		return
	while p.read() == OK:
		if p.get_node_type() != XMLParser.NODE_ELEMENT or p.get_node_name() != "SubTexture":
			continue
		var attrs := {}
		for i in p.get_attribute_count():
			attrs[p.get_attribute_name(i)] = p.get_attribute_value(i)
		var region := Rect2(float(attrs.get("x", 0)), float(attrs.get("y", 0)), float(attrs.get("width", 0)), float(attrs.get("height", 0)))
		var rotated: bool = attrs.get("rotated", "false") == "true"
		var trimmed := attrs.has("frameX")
		var disp_size := Vector2(region.size.y, region.size.x) if rotated else region.size
		var size := disp_size
		var off := Vector2.ZERO
		if trimmed:
			off = Vector2(-float(attrs["frameX"]), -float(attrs["frameY"]))
			size = Vector2(float(attrs.get("frameWidth", disp_size.x)), float(attrs.get("frameHeight", disp_size.y)))
			if size.x <= 0 or size.y <= 0:
				size = disp_size
		var xf := Transform2D(0.0, off)
		if rotated:
			xf = xf * rotated_xform(region.size)
		frames.append({"name": str(attrs.get("name", "")), "cmds": [[texture, region, xf, Color.WHITE]], "size": size})

## Like FlxAnimationController.addByPrefix / addByIndices: frames whose names start with `prefix`,
## ordered by their numeric suffix. With `indices`, picks frames whose suffix number matches.
func get_prefix_frames(prefix: String, indices: Array = []) -> Array:
	var found: Array = []
	for f in frames:
		var n: String = f["name"]
		if n.begins_with(prefix):
			var suffix := n.substr(prefix.length())
			var num := -1
			var digits := ""
			for i in range(suffix.length() - 1, -1, -1):
				if suffix[i] >= "0" and suffix[i] <= "9":
					digits = suffix[i] + digits
				else:
					break
			if digits != "":
				num = int(digits)
			found.append([num, f])
	found.sort_custom(func(a, b): return a[0] < b[0])
	var out: Array = []
	if indices.is_empty():
		for e in found:
			out.append(e[1])
		return out
	for idx in indices:
		var picked = null
		for e in found:
			if e[0] == int(idx):
				picked = e[1]
				break
		if picked == null and int(idx) < found.size() and int(idx) >= 0:
			picked = found[int(idx)][1]
		if picked != null:
			out.append(picked)
	return out

func get_frame(name: String) -> Dictionary:
	for f in frames:
		if f["name"] == name:
			return f
	return {}

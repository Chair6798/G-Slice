class_name Stage
extends Node2D
## Port of funkin.play.stage.Stage: builds props from StageData, adds characters at their stage positions.

var stage_id := ""
var _built := false
var data := {}
var props := {}       # name -> FunkinSprite
var boppers: Array = []
var characters := {}  # "bf"/"dad"/"gf" -> Character
var world_objects: Array = []  # all FunkinSprites to apply scroll factor to

func build(p_stage_id: String) -> bool:
	stage_id = p_stage_id
	data = StageData.fetch(stage_id)
	if data.is_empty():
		return false
	_built = true
	for p in data["props"]:
		var spr := FunkinSprite.new()
		var asset: String = p["assetPath"]
		var color_hex := asset if asset.begins_with("#") else (asset.get_file() if asset.get_file().begins_with("#") else "")
		if color_hex != "" and Color.html_is_valid(color_hex):
			# Solid color prop: scale = size in pixels
			var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
			img.fill(Color.html(color_hex))
			var tex := ImageTexture.create_from_image(img)
			spr.static_frame = {"cmds": [[tex, Rect2(0, 0, 1, 1), Transform2D.IDENTITY, Color.WHITE]], "size": Vector2.ONE}
		elif p["animations"].size() > 0:
			if p["animType"] == "animateatlas":
				spr.load_animate(_lib(asset))
				spr.flx_label_shift = true
				var ats = p.get("atlasSettings", {})
				if ats is Dictionary and bool(ats.get("applyStageMatrix", false)):
					# Stage.buildStage(): loadTextureAtlas(..., dataProp.atlasSettings) -> applyStageMatrix.
					# Without it the prop is aligned to its timeline bounds instead of its authored place on the
					# Animate stage (tankmanBattlefieldErect sniper/guy sitting soldiers, mallXmasErect bottomBoppers).
					spr.set_apply_stage_matrix(true)
			elif p["animType"] == "packer":
				spr._sparrow = SparrowAtlas.get_packer(Paths.image(_lib(asset), ".png"), Paths.image(_lib(asset), ".txt"))
			else:
				spr.load_sparrow(_lib(asset))
			for a in p["animations"]:
				if p["animType"] == "animateatlas" and spr._animate:
					spr.add_animate_anim(a["name"], a["prefix"], a["frameRate"], a["looped"], a["frameIndices"], a.get("animType", "framelabel") == "symbol", a["offsets"])
				else:
					spr.add_by_prefix(a["name"], a["prefix"], a["frameRate"], a["looped"], a["frameIndices"], a["offsets"])
				if spr.anims.has(a["name"]):
					if a.get("flipX", false): spr.anims[a["name"]]["flip_x"] = true
					if a.get("flipY", false): spr.anims[a["name"]]["flip_y"] = true
			if p["startingAnimation"] != null and str(p["startingAnimation"]) != "":
				spr.play(str(p["startingAnimation"]))
			elif spr.anims.has("idle"):
				spr.play("idle")
			elif spr.anims.size() > 0:
				spr.play(spr.anims.keys()[0])
		else:
			spr.load_image(Paths.image(_lib(asset), ".png", [data["directory"]]))
		spr.scale = p["scale"]
		# V-Slice Stage.buildStage(): propSprite.updateHitbox() after setting the prop's scale.
		# This anchors scaled atlas props at their top-left (x/y), unlike script sprites that only set scale.
		spr.stage_prop_hitbox = true
		spr.stage_prop_hitbox_scale = spr.scale.abs()
		spr.flip_x = p["flipX"]
		spr.flip_y = p["flipY"]
		spr.world_pos = p["position"]
		spr.scroll_factor = p["scroll"]
		if str(p.get("color", "#FFFFFF")).to_upper() != "#FFFFFF":
			spr.tint = Color.html(str(p["color"]))
		var bl := str(p.get("blend", "")).to_lower()
		if bl != "":
			HxShims.apply_blend(spr, bl)
		spr.modulate.a = p["alpha"]
		spr.rotation_degrees = p["angle"]
		if spr.apply_stage_matrix and spr.stage_matrix != Transform2D.IDENTITY:
			# flixel-animate concatenates the stage matrix AFTER the sprite's scale/rotation, so the stage
			# translation is not scaled. Godot's node transform scales what _draw() produced, which multiplied
			# the stage translation by the prop scale (1.15 pushed tankmanBattlefieldErect sniper/guy right/down).
			# Conjugate: local stage matrix = N^-1 * M * N, with N the node linear transform.
			var lin := Transform2D(spr.transform.x, spr.transform.y, Vector2.ZERO)
			if absf(lin.determinant()) > 0.000001:
				spr.stage_matrix = lin.affine_inverse() * spr.stage_matrix * lin
		spr.z_index = clampi(int(p["zIndex"]), -4096, 4096)
		if p.get("isPixel", false):
			spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		spr.name = p["name"] if p["name"] != "" else "prop"
		spr.set_meta("danceEvery", p["danceEvery"])
		if p["danceEvery"] > 0:
			boppers.append(spr)
		props[p["name"]] = spr
		add_child(spr)
		world_objects.append(spr)
	return true

static func _lib_for(d: Dictionary, asset: String) -> String:
	if asset.contains(":"):
		return asset
	var dir := str(d.get("directory", ""))
	if dir != "" and dir != "shared" and dir != "preload":
		var png := Paths.ROOT + dir + "/images/" + asset
		if Paths.exists(png + ".png") or Paths.exists(png + "/Animation.json"):
			return dir + ":" + asset
	return asset

static var _precached_stages := {}

## Eagerly load and cache a stage's JSON data, textures, Sparrow atlases and Animate atlases
## so mid-song stage switches do not stall gameplay.
static func precache(p_stage_id: String) -> void:
	if p_stage_id == "" or _precached_stages.has(p_stage_id):
		return
	var d := StageData.fetch(p_stage_id)
	if d.is_empty():
		return
	_precached_stages[p_stage_id] = true
	var dir := str(d.get("directory", "shared"))
	for p in d.get("props", []):
		var asset: String = str(p.get("assetPath", ""))
		if asset == "" or asset.begins_with("#") or asset.get_file().begins_with("#"):
			continue
		var resolved := _lib_for(d, asset)
		if p.get("animations", []).size() > 0:
			var atype := str(p.get("animType", "sparrow"))
			if atype == "animateatlas":
				AnimateAtlas.get_atlas(Paths.image(resolved, ""))
			elif atype == "packer":
				SparrowAtlas.get_packer(Paths.image(resolved, ".png"), Paths.image(resolved, ".txt"))
			else:
				SparrowAtlas.get_atlas(Paths.image(resolved, ".png"), Paths.image(resolved, ".xml"))
		else:
			Paths.texture(Paths.image(resolved, ".png", [dir]))

## Stage assets without a library prefix are looked up in the stage's "directory" library first
## (e.g. "week2"), like V-Slice's Paths with the current level library.
func _lib(asset: String) -> String:
	if asset.contains(":"):
		return asset
	var d := str(data.get("directory", ""))
	if d != "" and d != "shared" and d != "preload":
		var png := Paths.ROOT + d + "/images/" + asset
		if Paths.exists(png + ".png") or Paths.exists(png + "/Animation.json"):
			return d + ":" + asset
	return asset

## type: "bf" | "dad" | "gf". Mirrors Stage.addCharacter (+ gf.hxc which places a GF opponent at the GF spot).
func add_character(ch: Character, type: String) -> void:
	var sc: Dictionary = data["characters"].get(type, {})
	var pos: Vector2 = sc.get("position", Vector2.ZERO)
	var final_scale: float = ch.data["scale"] * sc.get("scale", 1.0)
	ch.scale = Vector2(final_scale, final_scale)
	ch.base_size = ch.base_size / maxf(ch.data["scale"], 0.0001) * final_scale
	ch.z_index = clampi(int(sc.get("zIndex", 0)), -4096, 4096)
	if type == "dad" and ch.char_id.begins_with("gf"):
		# gf.hxc: when GF is the opponent (Tutorial), she stands at the girlfriend position.
		var gsc: Dictionary = data["characters"].get("gf", {})
		ch.place_at(sc, gsc.get("position", pos))
	else:
		ch.place_at(sc, pos)
	characters[type] = ch
	add_child(ch)
	world_objects.append(ch)

func on_beat(beat: int) -> void:
	for b in boppers:
		if not is_instance_valid(b) or float(b.get_meta("danceEvery", 0.0)) <= 0.0:
			continue
		var every := maxi(1, int(round(float(b.get_meta("danceEvery")))))
		if beat % every == 0:
			var sfx := str(b.get_meta("idleSuffix", ""))  # Bopper.idleSuffix (school 'freaks' -scared in Roses)
			if not b.anims.has("danceLeft" + sfx) and not b.anims.has("idle" + sfx):
				sfx = ""
			if b.anims.has("danceLeft" + sfx) and b.anims.has("danceRight" + sfx):
				var d: bool = not b.get_meta("danced", false)
				b.set_meta("danced", d)
				b.play(("danceLeft" if d else "danceRight") + sfx, true)
			elif b.anims.has("idle" + sfx):
				b.play("idle" + sfx, true)

var extra_characters: Array = []

func add_extra_character(ch: Character) -> void:
	if extra_characters.has(ch):
		return
	extra_characters.append(ch)
	if ch.get_parent() == null:
		add_child(ch)
	if not world_objects.has(ch):
		world_objects.append(ch)

func get_character(type: String) -> Character:
	if not characters.has(type):
		return null
	var c = characters[type]
	if not is_instance_valid(c):
		characters.erase(type)
		return null
	return c

## Apply camera scroll with per-object scroll factors (see PlayState camera math).
func apply_scroll(cam_scroll: Vector2) -> void:
	for o in world_objects:
		if not is_instance_valid(o):
			continue
		if o is HxGroupNode:
			for c in o.get_children():
				if c is FunkinSprite:
					c.position = c.world_pos + cam_scroll * (Vector2.ONE - c.scroll_factor)
			continue
		o.position = o.world_pos + cam_scroll * (Vector2.ONE - o.scroll_factor)

## Re-apply stage character placements/scales/z-indices (V-Slice Stage.resetStage).
func reset_stage() -> void:
	if data.is_empty() or not data.has("characters"):
		return
	for k in ["gf", "dad", "bf"]:
		var ch: Character = get_character(k)
		if ch == null:
			continue
		var sc: Dictionary = data["characters"].get(k, {})
		var pos: Vector2 = sc.get("position", Vector2.ZERO)
		var final_scale: float = ch.data["scale"] * sc.get("scale", 1.0)
		ch.scale = Vector2(final_scale, final_scale)
		ch.base_size = ch.base_size / maxf(ch.data["scale"], 0.0001) * final_scale
		ch.z_index = clampi(int(sc.get("zIndex", 0)), -4096, 4096)
		if k == "dad" and ch.char_id.begins_with("gf"):
			var gsc: Dictionary = data["characters"].get("gf", {})
			ch.place_at(sc, gsc.get("position", pos))
		else:
			ch.place_at(sc, pos)
		ch.dance(true)

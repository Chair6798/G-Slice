class_name Character
extends FunkinSprite
## Port of funkin.play.character.BaseCharacter (+ Sparrow/MultiSparrow/AnimateAtlas/MultiAnimateAtlas
## render types) for GDScript. Positioning follows Stage.addCharacter: feet = stage position.

const DIRS := ["LEFT", "DOWN", "UP", "RIGHT"]

var char_id := ""
var data := {}
var char_type := "bf"           # "bf" | "dad" | "gf"
var is_player := false
var dance_every := 1.0
var sing_time_steps := 8.0
var global_offsets := Vector2.ZERO
var hold_timer := 0.0
var _danced := false
var has_dance_lr := false
var original_position := Vector2.ZERO
var camera_focus_point := Vector2.ZERO
var base_size := Vector2.ZERO
var _ref_shift := Vector2.ZERO
var hx_script = null            # HxInterp.HxInstance of the character's .hxc script (if any)
var _hx_draw := -1
var hx_created := false         # whether onCreate has been dispatched on hx_script
var anim_locked := false        # playAnimation(..., ignoreOther = true) until the animation ends
var can_play_other_anims := true # BaseCharacter.canPlayOtherAnims (false blocks engine sing/dance overrides)
var idle_suffix := ""           # Bopper.idleSuffix (e.g. "-alt", "-erect")
var should_alternate = null     # Bopper.shouldAlternate (Null<Bool>: true forces danceLeft/danceRight)
var _script_play_seq := 0       # bumped whenever a script/event plays an animation (protects post-super custom anims)
var _atlases: Array = []        # unique AnimateAtlas refs (for MultiAnimateAtlasCharacter.getFramesWithKeyword)
var _atlas_by_dir := {}         # dir_path -> AnimateAtlas (preserves per-character isolated clones across rebuilds)

## BaseCharacter.set_characterType: re-derives the player mirroring (setup with "other", then made BF/DAD/GF).
func set_type(type: String, update_flip := true) -> void:
	char_type = type
	is_player = type == "bf"
	if update_flip and not data.is_empty():
		flip_x = (not data["flipX"]) if is_player else data["flipX"]

func setup_character(id: String, type: String, load_script := true) -> bool:
	char_id = id
	char_type = type
	is_player = type == "bf"
	data = CharacterData.fetch(id)
	if data.is_empty():
		return false
	dance_every = data["danceEvery"]
	sing_time_steps = data["singTime"]
	global_offsets = data["offsets"]
	scale = Vector2(data["scale"], data["scale"])
	can_play_other_anims = true
	idle_suffix = ""
	should_alternate = null
	anim_locked = false
	hx_script = null
	hx_created = false
	_hx_draw = -1
	_atlases.clear()
	_atlas_by_dir.clear()
	_atlas_dirty = false
	var rt: String = data["renderType"]
	var is_atlas := rt == "animateatlas" or rt == "multianimateatlas"
	if is_atlas and Paths.exists(Paths.image(str(data["assetPath"]), "") + "/Animation.json"):
		var main_dir := Paths.image(str(data["assetPath"]), "")
		_animate = AnimateAtlas.get_atlas(main_dir)
		if _animate != null:
			_atlases.append(_animate)
			_atlas_by_dir[main_dir] = _animate
	# Character script (preload/scripts/characters/<id>.hxc), e.g. monster hides its HAT layers.
	var atlas_settings = null
	if load_script and HxBridge.has_script("character", id):
		hx_script = HxBridge.create("character", id, HxApi.SpriteShim.wrap(self))
		if hx_script and is_atlas:
			atlas_settings = hx_script.call_hx("getAtlasSettings")
	for a in data["animations"]:
		var asset: String = a["assetPath"] if a["assetPath"] != "" else data["assetPath"]
		var frames: Array = []
		if is_atlas:
			if not Paths.exists(Paths.image(asset, "") + "/Animation.json"):
				continue  # e.g. pico's "-censor" animations (only used with naughtyness off) are not an atlas
			var adir := Paths.image(asset, "")
			var atlas: AnimateAtlas = _atlas_by_dir.get(adir, null)
			if atlas == null:
				atlas = AnimateAtlas.get_atlas(adir)
			if atlas == null:
				continue
			_atlas_by_dir[adir] = atlas
			if not _atlases.has(atlas):
				_atlases.append(atlas)
			if atlas_settings != null:
				HxApi.apply_atlas_settings(atlas_settings, atlas)
			frames = atlas.build_frames(a["prefix"], a["frameIndices"], a["animType"] == "symbol")
			# Multi-atlas characters (pico-playable): flixel-animate draws each atlas's frame-label animation
			# translated by ITS OWN main-timeline bounds, the main atlas's shift (content_shift) is only right
			# for main-atlas frames. Store the difference per frame (pico's intro/cock/shoot were ~too high).
			var from_other: bool = a["assetPath"] != "" and a["assetPath"] != data["assetPath"]
			if rt == "multianimateatlas" and not _atlas_has_label(atlas, a["prefix"], a["animType"] == "symbol"):
				# FlxAnimateFrames.combineAtlas: a frame label missing from the main timeline is looked up in the
				# other merged atlases (QT Rewired pico-qt danceLeft-alt/danceRight-alt "dance" live in
				# characters/PICO/all but name no assetPath), and plays on that atlas's own timeline.
				var found := _multiatlas_label_lookup(a["prefix"], a["frameIndices"], a["animType"] == "symbol")
				if not found.is_empty():
					atlas = found[0]
					frames = found[1]
					from_other = true
			if rt == "multianimateatlas" and from_other \
					and not frames.is_empty() and not frames[0].get("symbol_aligned", false):
				var main_a := AnimateAtlas.get_atlas(Paths.image(str(data["assetPath"]), ""))
				if main_a and main_a != atlas:
					# Applied after the loop (see _apply_pending_atlas_shifts): main_bounds() can then reuse
					# the frame bounds recorded by build_frames instead of rendering whole timelines again.
					_pending_atlas_shift.append([a["name"], atlas, main_a])
		else:
			var sp: SparrowAtlas
			if rt == "packer":
				sp = SparrowAtlas.get_packer(Paths.image(asset, ".png"), Paths.image(asset, ".txt"))
			else:
				sp = SparrowAtlas.get_atlas(Paths.image(asset, ".png"), Paths.image(asset, ".xml"))
			if sp == null:
				continue
			frames = sp.get_prefix_frames(a["prefix"], a["frameIndices"])
			if frames.is_empty() and rt == "multisparrow":
				# MultiSparrowCharacter merges every atlas into one frame collection: a prefix is found in any of
				# them (Accelerant's Tricky idle names a missing "tiky" sheet but its frames are in "tricky").
				frames = _multisparrow_lookup(a["prefix"], a["frameIndices"])
		if frames.is_empty():
			continue
		add_frames_anim(a["name"], frames, a["frameRate"], a["looped"], a["offsets"])
		if a.get("flipX", false): anims[a["name"]]["flip_x"] = true
		if a.get("flipY", false): anims[a["name"]]["flip_y"] = true
	_apply_pending_atlas_shifts()
	has_dance_lr = anims.has("danceLeft") and anims.has("danceRight")
	# Reference frame = first frame of the idle animation (V-Slice resets to idle before measuring).
	var idle_name := "danceRight" if has_dance_lr else "idle"
	if not anims.has(idle_name) and anims.size() > 0:
		idle_name = anims.keys()[0]
	if anims.has(idle_name):
		var f0: Dictionary = anims[idle_name]["frames"][0]
		var ref_size: Vector2 = f0["size"]
		if f0.get("symbol_aligned", false):
			_ref_shift = Vector2.ZERO  # already aligned to the symbol timeline bounds (flixel-animate)
		elif f0.has("bounds"):
			# Animate atlas, frame-label animations: like flixel-animate, the reference is the union of the
			# whole main timeline (not the first idle frame). Matters for darnell/nene, whose other
			# animations reach far outside the idle pose (Nene floated above her ABot speaker).
			var main_atlas := AnimateAtlas.get_atlas(Paths.image(str(data["assetPath"]), "")) if is_atlas else null
			var ub: Rect2 = main_atlas.main_bounds() if main_atlas else (f0["bounds"] as Rect2)
			if ub.size == Vector2.ZERO:
				ub = f0["bounds"]
			_ref_shift = -ub.position
			ref_size = ub.size
		base_size = ref_size * scale
		flip_width = ref_size.x
	# The atlas-bounds shift moves the frame contents into the frame rect, so it must be applied inside the
	# mirroring (FunkinSprite.content_shift); in `offset` it was doubled for flipX characters (2 * shift.x).
	offset = -global_offsets
	content_shift = _ref_shift
	flip_x = (not data["flipX"]) if is_player else data["flipX"]
	if data.get("isPixel", false):
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if hx_script:
		# BaseCharacter.onAnimationFinished / onAnimationFrame overrides in character scripts (nene, pico...)
		if HxInterp.find_method(hx_script.cls, "onAnimationFinished") != null:
			animation_finished.connect(func(n: String): hx_script.call_hx("onAnimationFinished", [n]))
		if HxInterp.find_method(hx_script.cls, "onAnimationFrame") != null:
			frame_changed.connect(func(n: String, f: int): hx_script.call_hx("onAnimationFrame", [n, f, f]))
	dance(true)
	return true


## Exact frame label (or symbol) present in this atlas, like flixel-animate findFrameLabelIndices.
func _atlas_has_label(atlas: AnimateAtlas, prefix: String, symbol: bool) -> bool:
	if atlas == null:
		return false
	if symbol:
		# flixel-animate also adds an atlas's main timeline to its symbol library (FlxAnimateFrames).
		# Nightmare Funkin tankmanPlayerNC "lookAtGuy" is the main timeline of tankman-mock; without this,
		# the multi-atlas lookup replaced its 61 frames with an 8-frame symbol of the same name from tankman-runKiss.
		return atlas.symbols.has(prefix) or (prefix != "" and prefix == atlas.main_name)
	return atlas.labels.has(prefix) or atlas.symbols.has(prefix)

## MultiAnimateAtlasCharacter: label not found in the animation's own atlas -> search the other atlases
## merged into the character (main atlas first, then sub-atlases in animation order). [] or [atlas, frames].
func _multiatlas_label_lookup(prefix: String, indices: Array, symbol: bool) -> Array:
	var assets: Array = [str(data["assetPath"])]
	for b in data["animations"]:
		var ap := str(b["assetPath"])
		if ap != "" and not assets.has(ap) and str(b.get("renderType", "")) != "sparrow":
			assets.append(ap)
	for ap in assets:
		var adir := Paths.image(ap, "")
		if not Paths.exists(adir + "/Animation.json"):
			continue
		var at: AnimateAtlas = _atlas_by_dir.get(adir, null)
		if at == null:
			at = AnimateAtlas.get_atlas(adir)
		if at == null:
			continue
		_atlas_by_dir[adir] = at
		if not _atlases.has(at):
			_atlases.append(at)
		if not _atlas_has_label(at, prefix, symbol):
			continue
		var fr: Array = at.build_frames(prefix, indices, symbol)
		if not fr.is_empty():
			return [at, fr]
	return []

## Multi-atlas alignment shifts, deferred until every animation of the character is built.
var _pending_atlas_shift: Array = []
func _apply_pending_atlas_shifts() -> void:
	for item in _pending_atlas_shift:
		var aname: String = item[0]
		var atlas: AnimateAtlas = item[1]
		var main_a: AnimateAtlas = item[2]
		if not anims.has(aname):
			continue
		var d: Vector2 = main_a.main_bounds().position - atlas.main_bounds().position
		if OS.get_cmdline_user_args().has("--singlog"):
			print("[atlas-shift] ", char_id, " ", aname, " ", d)
		if d == Vector2.ZERO and is_equal_approx(atlas.main_bounds().size.x, main_a.main_bounds().size.x):
			continue
		var shifted: Array = []
		for fr in anims[aname]["frames"]:
			var f2: Dictionary = (fr as Dictionary).duplicate()
			f2["atlas_shift"] = d
			# flixel-animate mirrors around the CURRENT timeline's bounds width (the sub-atlas's own).
			f2["flip_w"] = atlas.main_bounds().size.x
			shifted.append(f2)
		anims[aname]["frames"] = shifted
	_pending_atlas_shift.clear()

func _multisparrow_lookup(prefix: String, indices: Array) -> Array:
	var assets: Array = [str(data["assetPath"])]
	for b in data["animations"]:
		var ap := str(b["assetPath"])
		if ap != "" and not assets.has(ap):
			assets.append(ap)
	for ap in assets:
		if not Paths.exists(Paths.image(ap, ".png")):
			continue
		var sp := SparrowAtlas.get_atlas(Paths.image(ap, ".png"), Paths.image(ap, ".xml"))
		if sp:
			var fr := sp.get_prefix_frames(prefix, indices)
			if not fr.is_empty():
				return fr
	return []

## Mod character scripts that override playAnimation (Accelerant's GF turns every request into "<name>-clown"
## once Tricky took her place) get every animation the engine plays, like BaseCharacter.playAnimation in V-Slice.
var _hx_play := -1
var _in_hx_play := false
func _hx_routes_play() -> bool:
	if _in_hx_play:
		return false
	if _hx_play == -1:
		_hx_play = 1 if hx_script != null and HxInterp.find_method(hx_script.cls, "playAnimation") != null \
			and HxBridge.is_mod_script("character", char_id) else 0
	return _hx_play == 1

func _hx_play_anim(name: String, restart: bool, ignore_other := false) -> void:
	_in_hx_play = true
	hx_script.call_hx("playAnimation", [name, restart, ignore_other, false])
	_in_hx_play = false

## The character origin is at its feet (bottom-center of the idle frame).
func character_origin() -> Vector2:
	return Vector2(base_size.x / 2.0, base_size.y)

func place_at(stage_char: Dictionary, feet_position: Vector2) -> void:
	# V-Slice Stage.addCharacter -> BaseCharacter.setScale(): move x/y by the unscaled globalOffsets.
	# Bopper.getScreenPosition() ALSO draws the sprite shifted by globalOffsets * scale (kept in offset).
	world_pos = feet_position - character_origin() + global_offsets
	original_position = world_pos
	scroll_factor = stage_char.get("scroll", Vector2.ONE)
	modulate.a = stage_char.get("alpha", 1.0)
	reset_camera_focus_point()
	camera_focus_point += stage_char.get("cameraOffsets", Vector2.ZERO)

func reset_camera_focus_point() -> void:
	# V-Slice: Stage.addCharacter -> setScale() moves x/y by globalOffsets (data "offsets") BEFORE
	# originalPosition is captured, so the focus point includes them (e.g. "none"/blank GF with
	# offsets [-100,-500] centres the camera 500px higher).
	camera_focus_point = original_position + base_size / 2.0 + (data["cameraOffsets"] as Vector2)

func current_anim() -> String:
	return cur_anim_name

func is_singing() -> bool:
	return cur_anim_name.begins_with("sing")

func play_anim(name: String, force := false) -> void:
	if _hx_routes_play():
		_hx_play_anim(name, force, false)
		return
	if anims.has(name):
		_script_play_seq += 1
		play(name, force)

func ensure_unique_atlas(at: AnimateAtlas) -> AnimateAtlas:
	if at == null or not at._is_cached:
		return at
	var c := super.ensure_unique_atlas(at)
	for i in _atlases.size():
		if _atlases[i] == at:
			_atlases[i] = c
	if at.dir != "":
		_atlas_by_dir[at.dir] = c
	return c

## Rebuild AnimateAtlas frames after a script injects a FlxSpriteElement (e.g. gf-qt.hxc speaker).
func rebuild_atlas_anims() -> void:
	_atlas_dirty = false
	if data.is_empty():
		return
	var rt: String = data.get("renderType", "")
	if rt != "animateatlas" and rt != "multianimateatlas":
		return
	var saved_anim := cur_anim_name
	var saved_frame := frame_index
	var saved_time := frame_time
	var saved_fin := finished
	var main_a: AnimateAtlas = _animate
	for a in data["animations"]:
		var asset: String = a["assetPath"] if a["assetPath"] != "" else data["assetPath"]
		if not Paths.exists(Paths.image(asset, "") + "/Animation.json"):
			continue
		var adir := Paths.image(asset, "")
		var atlas: AnimateAtlas = _atlas_by_dir.get(adir, null)
		if atlas == null:
			atlas = AnimateAtlas.get_atlas(adir)
		if atlas == null:
			continue
		var frames: Array = atlas.build_frames(a["prefix"], a["frameIndices"], a["animType"] == "symbol")
		var from_other: bool = a["assetPath"] != "" and a["assetPath"] != data["assetPath"]
		if rt == "multianimateatlas" and not _atlas_has_label(atlas, a["prefix"], a["animType"] == "symbol"):
			var found := _multiatlas_label_lookup(a["prefix"], a["frameIndices"], a["animType"] == "symbol")
			if not found.is_empty():
				atlas = found[0]
				frames = found[1]
				from_other = true
		if frames.is_empty():
			continue
		if rt == "multianimateatlas" and from_other \
				and not frames[0].get("symbol_aligned", false) and main_a != null and main_a != atlas:
			var d: Vector2 = main_a.main_bounds().position - atlas.main_bounds().position
			if d != Vector2.ZERO or not is_equal_approx(atlas.main_bounds().size.x, main_a.main_bounds().size.x):
				var shifted: Array = []
				for fr in frames:
					var f2: Dictionary = fr.duplicate()
					f2["atlas_shift"] = d
					f2["flip_w"] = atlas.main_bounds().size.x
					shifted.append(f2)
				frames = shifted
		if anims.has(a["name"]):
			anims[a["name"]]["frames"] = frames
		else:
			add_frames_anim(a["name"], frames, a["frameRate"], a["looped"], a["offsets"])
			if a.get("flipX", false): anims[a["name"]]["flip_x"] = true
			if a.get("flipY", false): anims[a["name"]]["flip_y"] = true
	if saved_anim != "" and anims.has(saved_anim):
		cur_anim = anims[saved_anim]
		frame_index = clampi(saved_frame, 0, maxi(0, (cur_anim["frames"] as Array).size() - 1))
		frame_time = saved_time
		finished = saved_fin
		queue_redraw()
		frame_changed.emit(cur_anim_name, frame_index)
	else:
		queue_redraw()

func reset_character() -> void:
	can_play_other_anims = true
	anim_locked = false
	idle_suffix = ""
	should_alternate = null
	hold_timer = 0.0
	dance(true)

## Bopper.getCorrectAnimationName: a missing name drops its last "-suffix" until one exists
## (dj-opponent.hxc after standupanim plays name + "-scratch", so "singDOWN-stand" becomes
## "singDOWN-stand-scratch" and must fall back to "singDOWN-stand"). "" when nothing matches.
func correct_animation_name(name: String) -> String:
	while not anims.has(name):
		var i := name.rfind("-")
		if i <= 0:
			return ""
		name = name.substr(0, i)
	return name

## BaseCharacter.playAnimation(name, restart, ignoreOther) as called by scripts/events.
func play_script_animation(name: String, restart := false, ignore_other := false, bypass_hx := false, start_frame := 0) -> void:
	_script_play_seq += 1
	if not can_play_other_anims and not ignore_other:
		return
	if not bypass_hx and _hx_routes_play():
		_hx_play_anim(name, restart, ignore_other)
		return
	if not anims.has(name):
		# Suffix fallback only for sing poses (dj-opponent). A missing idle/dance variant
		# (e.g. a speaker-swap "danceLeft-tricky") must be ignored like before, not fall back
		# to the base GF "danceLeft" and flash the other character for a beat.
		if not name.begins_with("sing"):
			return
		name = correct_animation_name(name)
		if name == "":
			return
	if name.begins_with("sing"):
		hold_timer = 0.0
	if anim_locked and not ignore_other and not finished:
		return
	play(name, restart or cur_anim_name != name, start_frame)
	# Never permanently lock on a looping/cyclic animation (Tricky Song 2 PlayAnimation force:true on 'tweak'):
	# finished is never true for a looped anim, so anim_locked would freeze singing/dancing forever.
	var is_loop := bool(anims[name].get("loop", false))
	anim_locked = ignore_other and not is_loop

## Bopper.dance
func dance(force := false) -> void:
	if not can_play_other_anims:
		return
	if anim_locked and not finished:
		return
	anim_locked = false
	if not force:
		if is_singing():
			return
		var n := cur_anim_name
		var idle_like := n == "idle" or n == "danceLeft" or n == "danceRight" or n.ends_with("-hold") \
			or n.begins_with("danceLeft-") or n.begins_with("danceRight-") or n.begins_with("idle-")
		if not idle_like and not finished:
			return  # let special animations (hey, cheer, hair...) finish
	var suf := idle_suffix
	var has_lr_suf := suf != "" and anims.has("danceLeft" + suf) and anims.has("danceRight" + suf)
	var use_alt := bool(should_alternate) if should_alternate != null else (has_lr_suf or has_dance_lr)
	if use_alt and has_lr_suf:
		_danced = not _danced
		var dn := ("danceLeft" if _danced else "danceRight") + suf
		if _hx_routes_play():
			_hx_play_anim(dn, true)
			return
		play(dn, true)
	elif use_alt and has_dance_lr:
		_danced = not _danced
		var dn := "danceLeft" if _danced else "danceRight"
		if _hx_routes_play():
			_hx_play_anim(dn, true)
			return
		play(dn, true)
	elif suf != "" and anims.has("idle" + suf):
		var iname := "idle" + suf
		if _hx_routes_play():
			_hx_play_anim(iname, force or finished or not cur_anim_name.begins_with(iname))
			return
		play(iname, force or finished or cur_anim_name != iname)
	elif anims.has("idle"):
		if _hx_routes_play():
			_hx_play_anim("idle", force or finished or not cur_anim_name.begins_with("idle"))
			return
		play("idle", force or finished or cur_anim_name != "idle")
	else:
		# Only "danceLeft" and no idle (TrickyClownedOut's Tiky): V-Slice Bopper sets shouldAlternate =
		# hasAnimation('danceLeft') and alternates danceLeft/danceRight; the missing danceRight silently
		# fails to play, so the single step bops only every other dance call.
		if anims.has("danceLeft") and (should_alternate == null or bool(should_alternate)):
			_danced = not _danced
			if not _danced:
				return
			if _hx_routes_play():
				_hx_play_anim("danceLeft", true)
				return
			play("danceLeft", true)
			return
		if anims.has("danceRight"):
			if _hx_routes_play():
				_hx_play_anim("danceRight", true)
				return
			play("danceRight", true)

## Runs a character script's playAnimation override for a sing pose without letting it replace the
## animation a module already started (AnimationSuffixEventHandler sets canPlayOtherAnims = false).
## V-Slice calls the override itself (BaseCharacter.onNoteHit -> playSingAnimation -> playAnimation),
## and the override body runs before Bopper.playAnimation checks canPlayOtherAnims, so side effects
## such as skyanxious hiding screamFX still happen.
func hx_notify_sing_animation(dir: int, miss := false, suffix := "") -> void:
	if not _hx_routes_play():
		return
	var name: String = "sing" + DIRS[dir] + ("miss" if miss else "")
	if suffix != "" and anims.has(name + "-" + suffix):
		name = name + "-" + suffix
	if not anims.has(name):
		if miss:
			return
		name = "sing" + DIRS[dir]
	_hx_play_anim(name, true)

func play_sing_animation(dir: int, miss := false, suffix := "") -> void:
	if not can_play_other_anims:
		# The override still runs in V-Slice; super.playAnimation then bails out on canPlayOtherAnims.
		hx_notify_sing_animation(dir, miss, suffix)
		return
	if anim_locked and not finished:
		return  # e.g. "scared" played with ignoreOther (V-Slice canPlayOtherAnims)
	anim_locked = false
	var name: String = "sing" + DIRS[dir] + ("miss" if miss else "")
	if suffix != "" and anims.has(name + "-" + suffix):
		name = name + "-" + suffix
	if _hx_routes_play():
		if not anims.has(name):
			var any := false
			for k in anims.keys():
				if (k as String).begins_with(name):
					any = true
					break
			if not any:
				if miss:
					return
				name = "sing" + DIRS[dir]
		hold_timer = 0.0
		_hx_play_anim(name, true)
		return
	if not anims.has(name):
		if miss:
			return
		name = "sing" + DIRS[dir]
	hold_timer = 0.0
	play(name, true)

## BaseCharacter.playComboAnimation / playComboDropAnimation: playAnimation(name, true, true).
## ignoreOther locks the character (canPlayOtherAnims = false) until the animation finishes, so the
## beat dance cannot cut it off (Whitty X-PANSION nene-standing combo50 / combo200 / drop70).
func play_special(name: String) -> void:
	if anims.has(name):
		play_script_animation(name, true, true)

## On beat/step hit (Bopper.onStepHit with danceEvery in beats)
func on_beat(beat: int) -> void:
	if dance_every <= 0:
		return
	var every := maxi(1, int(round(dance_every)))
	if beat % every == 0:
		_bopper_dance(false)

## Mod character scripts that override dance() (e.g. a boombox that bumps with GF) get the call like
## Bopper.dance in V-Slice. Base-game scripts keep the native dance (their overrides are ported natively).
var _hx_dance := -1
func _bopper_dance(force: bool) -> void:
	if _hx_dance == -1:
		_hx_dance = 1 if hx_script != null and HxInterp.find_method(hx_script.cls, "dance") != null \
			and HxBridge.is_mod_script("character", char_id) else 0
	if _hx_dance == 1:
		hx_script.call_hx("dance", [force])
	else:
		dance(force)

func _process(delta: float) -> void:
	super._process(delta)
	if hx_script == null or not hx_created:
		return
	if _hx_draw == -1:
		_hx_draw = 1 if HxInterp.find_method(hx_script.cls, "draw") != null else 0
	if _hx_draw == 1 and is_visible_in_tree():
		hx_script.call_hx("draw")

func update_character(delta: float, step_length_ms: float, holding := false) -> void:
	# "-hold" follow-up animations (V-Slice ANIMATION_HOLD_SUFFIX)
	if finished and cur_anim_name != "" and anims.has(cur_anim_name + "-hold"):
		play(cur_anim_name + "-hold", true)
	if is_singing():
		hold_timer += delta
		var sing_sec := sing_time_steps * step_length_ms / 1000.0
		if cur_anim_name.ends_with("miss"):
			sing_sec *= 2.0
		var should_stop := (not holding) if is_player else true
		if hold_timer > sing_sec and should_stop:
			hold_timer = 0.0
			dance(true)

## V-Slice CharacterDataParser.fetchCharacter() dispatches CREATE on the character right after it is built,
## before Stage.addCharacter() places it: at that moment x/y are still (0, 0) and zIndex is the default.
## Scripts that spawn props relative to `this.x` / `this.y` in onCreate (Sky Reborn skyanxious
## skyScreamingFX at this.x + 200, this.y + 280) rely on that, so call this before add_character().
func hx_dispatch_create() -> void:
	if hx_script != null and not hx_created:
		hx_created = true
		HxBridge.dispatch([hx_script], "onCreate", {})

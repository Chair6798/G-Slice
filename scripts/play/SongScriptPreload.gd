extends RefCounted
## Eagerly loads assets that song scripts would otherwise first use during gameplay.

static func run(ps: Node, retain: Array) -> void:
	var started := Time.get_ticks_msec()
	var instances: Array = ps.get("hx_scripts").duplicate()
	for kind in (ps.get("note_kinds") as Dictionary).values():
		if kind != null and kind.inst != null:
			instances.append(kind.inst)
	for ev in (ps.get("song_event_scripts") as Dictionary).values():
		if ev != null:
			instances.append(ev)

	var files := {}
	var song_id := str(ps.get("song_id"))
	for inst in instances:
		if not (inst is HxInterp.HxInstance):
			continue
		var hi: HxInterp.HxInstance = inst
		var only_song = hi.fields.get("validSong", null)
		if only_song is String and only_song != "" and only_song != song_id:
			continue
		var c = hi.cls
		var guard := 0
		while c is Dictionary and guard < 32:
			var path := str(c.get("script_path", ""))
			if path != "" and not files.has(path):
				files[path] = Paths.read_text(path)
			c = c.get("parent_cls", null)
			guard += 1

	var source := ""
	for txt in files.values():
		source += str(txt) + char(10)
	var asset_re := RegEx.create_from_string("(?:Paths\\s*[.]\\s*(sound|music|image|animateAtlas|getSparrowAtlas)|[.]\\s*(loadTextureAtlas|loadGraphic))\\s*[(]\\s*([\"'])([^\"'\\r\\n]+)([\"'])")
	var lib_re := RegEx.create_from_string("^\\s*,\\s*[\"']([^\"']*)[\"']\\s*[,)]")
	var seen := {}
	for m in asset_re.search_all(source):
		var kind := m.get_string(1) if m.get_string(1) != "" else m.get_string(2)
		var key := m.get_string(4)
		if key == "" or key.contains("$") or key.begins_with("res://"):
			continue
		var tail := source.substr(m.get_end(), 160)
		var trimmed := tail.strip_edges(true, false)
		if not (trimmed.begins_with(")") or trimmed.begins_with(",")):
			continue  # concatenated / dynamic path
		var lm := lib_re.search(tail)
		if lm != null and lm.get_string(1) != "" and not key.contains(":"):
			key = lm.get_string(1) + ":" + key
		var id := kind + "|" + key
		if seen.has(id):
			continue
		seen[id] = true
		match kind:
			"sound":
				var p := Paths.sound(key)
				if Paths.exists(p):
					retain.append(Paths.audio(p))
			"music":
				var p := Paths.music(key)
				if Paths.exists(p):
					retain.append(Paths.audio(p))
			"image", "loadGraphic":
				var p := Paths.image(key)
				if Paths.exists(p):
					retain.append(Paths.texture(p))
			"animateAtlas", "loadTextureAtlas":
				var p := Paths.image(key, "")
				if Paths.exists(p + "/Animation.json"):
					retain.append(AnimateAtlas.get_atlas(p))
			"getSparrowAtlas":
				var p := Paths.image(key, ".png")
				if Paths.exists(p):
					retain.append(SparrowAtlas.get_atlas(p, Paths.image(key, ".xml")))

	var sprites: Array = []
	var ids := {}
	var stack: Array = [ps]
	stack.append_array(ps.get("hx_screen_objects"))
	while not stack.is_empty():
		var node = stack.pop_back()
		if node == null or not is_instance_valid(node) or not (node is Node):
			continue
		var nid: int = node.get_instance_id()
		if ids.has(nid):
			continue
		ids[nid] = true
		if node is FunkinSprite:
			sprites.append(node)
		stack.append_array(node.get_children())

	var built := 0
	var warmed := 0
	var shared := {}
	for spr: FunkinSprite in sprites:
		if spr.is_queued_for_deletion():
			continue
		var sh = spr.get_meta("hx_shim") if spr.has_meta("hx_shim") else null
		var script_atlas: bool = sh is HxApi.SpriteShim and sh.atlas_mode
		if script_atlas and spr._animate != null and not (spr is Character):
			var at: AnimateAtlas = spr._animate
			var fps: float = float(sh._atlas_fps)
			if fps <= 0.0:
				fps = at.framerate if at.framerate > 0.0 else 24.0
			var names: Array = at.labels.keys()
			# Symbol animations are only used when the script names them.
			for sn in at.symbols.keys():
				if not at.labels.has(sn) and (source.contains('"' + str(sn) + '"') or source.contains("'" + str(sn) + "'")):
					names.append(sn)
			for label in names:
				var n := str(label)
				if spr.anims.has(n):
					continue
				var cache_key := str(at.get_instance_id()) + "|" + str(spr.apply_stage_matrix) + "|" + n
				var frames: Array = []
				var pref_sym := false
				if shared.has(cache_key):
					for fr in shared[cache_key][0]:
						frames.append((fr as Dictionary).duplicate())
					pref_sym = bool(shared[cache_key][1])
				else:
					frames = at.build_frames(n, [], false, spr.apply_stage_matrix)
					if frames.is_empty():
						frames = at.build_frames(n, [], true, spr.apply_stage_matrix)
						pref_sym = true
					shared[cache_key] = [frames, pref_sym]
				if not frames.is_empty():
					var own: Array = []
					for fr in frames:
						own.append((fr as Dictionary).duplicate())
					spr.add_frames_anim(n, own, fps, false)
					spr._anim_sources[n] = {"prefix": n, "indices": [], "prefer_symbol": pref_sym}
					built += 1
		if spr.prewarm_clip_layers():
			warmed += 1

	Paths.crumb("preloaded script assets: %d references, %d animations, %d clipping sprites (%d ms)" % [seen.size(), built, warmed, Time.get_ticks_msec() - started])

extends Node
## Entry point: holds the current "state" (like FlxG.switchState).
## Debug command line (after `--`): --state=res://...gd  --song=tutorial --diff=hard --botplay
##   --shot=/path/prefix --shot-times=2,5,8 --quit-at=10  --audio-offset=500 --cdlog

var _shots: Array = []
var _shot_prefix := ""
var _quit_at := -1.0
var _t := 0.0
var _taps: Array = []  # [time, Vector2]
var _drags: Array = []  # [time, from, to, duration, hold]
var _keys: Array = []   # [time, action]
var _drag_cur: Array = []
var _drag_t := 0.0
var _chain: Array = []  # [time, script or song id]
var _perf := false
var _perf_t := 0.0
var _perf_frames := 0
var _perf_proc := 0.0
var _perf_max := 0.0
var _resize_at := -1.0
var _resize_to := Vector2i.ZERO
static var botplay := false

func _ready() -> void:
	Transition.root_holder = self
	Paths.crumb("app start")
	# Normal boot defers mod scanning, HScript loading and menu audio preload to BootState (with progress bar).
	# Direct CLI launches (--song / --state) run the synchronous path below before entering the target state.
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "true"
	botplay = args.has("botplay")
	if args.has("touch"):
		Save.force_touch_controls = true
	if args.has("scheme"):
		Save.controls_scheme = "Four Lanes" if args["scheme"] == "lanes" else "Arrows"
	if args.has("shot"):
		_shot_prefix = args["shot"]
		for s in str(args.get("shot-times", "3")).split(","):
			_shots.append(float(s))
	if args.has("taps"):
		# --taps=t:x:y,t:x:y  (simulated touch taps, for automated testing)
		for e in str(args["taps"]).split(","):
			var p := e.split(":")
			_taps.append([float(p[0]), Vector2(float(p[1]), float(p[2]))])
	if args.has("drags"):
		# --drags=t:x1:y1:x2:y2:dur[:hold]  (simulated touch drag; hold = seconds held still before release)
		for e in str(args["drags"]).split(","):
			var p := e.split(":")
			_drags.append([float(p[0]), Vector2(float(p[1]), float(p[2])), Vector2(float(p[3]), float(p[4])), float(p[5]), float(p[6]) if p.size() > 6 else 0.0])
	if args.has("keys"):
		# --keys=t:action,t:action  (simulated input actions, e.g. 3:menu_down)
		for e in str(args["keys"]).split(","):
			var p := e.split(":")
			_keys.append([float(p[0]), p[1]])
	if args.has("resize"):
		# --resize=t:WxH  (simulates a window size change, e.g. Android rotation / immersive mode)
		var rp := str(args["resize"]).split(":")
		var wh := rp[1].split("x")
		_resize_at = float(rp[0])
		_resize_to = Vector2i(int(wh[0]), int(wh[1]))
	if args.has("safe-inset"):
		# --safe-inset=l,t,r,b  (simulates an Android notch / cutout safe area)
		var v := str(args["safe-inset"]).split(",")
		MenuBase.debug_safe_inset = Vector4(float(v[0]), float(v[1]), float(v[2]), float(v[3]))
	if args.has("chain"):
		# --chain=t:song,t:menu  (switch to another song / back to freeplay at time t, for testing state resets)
		for e in str(args["chain"]).split(","):
			var p := e.split(":")
			_chain.append([float(p[0]), p[1]])
	_perf = args.has("perf")
	_story = args.has("story")
	if args.has("audio-offset"):
		# --audio-offset=500  (test value for Save.audio_offset_ms, not saved)
		Save.audio_offset_ms = float(args["audio-offset"])
	if args.has("opt"):
		# --opt=split_strumline:true,split_gap:200,ch.tgtScroll:true,coolhud:false  (test settings, not saved)
		for e in str(args["opt"]).split(","):
			var p := e.split(":")
			var v = str_to_var(p[1])
			if p[0].begins_with("ch."):
				Save.coolhud_opts[p[0].substr(3)] = bool(v)
			elif p[0] == "mute_vocals_on_miss":
				Save.mute_vocals_on_miss = Save.normalize_mute_vocals(p[1])
			else:
				Save.set(p[0], v)
	if args.has("quit-at"):
		_quit_at = float(args["quit-at"])
	if args.has("story-level"):
		load("res://scripts/ui/StoryMenuState.gd").last_level = int(args["story-level"])
	if args.has("fp-char"):
		load("res://scripts/ui/FreeplayState.gd").remembered_char = str(args["fp-char"])
	if args.has("fp-song"):
		load("res://scripts/ui/FreeplayState.gd").remembered_song = str(args["fp-song"])
		if args.has("diff"):
			load("res://scripts/ui/FreeplayState.gd").remembered_diff = str(args["diff"])
	if args.has("fpchar"):
		# --fpchar=<players id>: Freeplay DJ / playable character for a direct --state launch (testing)
		load("res://scripts/ui/FreeplayState.gd").remembered_char = str(args["fpchar"])
	if args.has("song"):
		Paths.ensure_mods_loaded()
		Paths.preload_common_audio()
		HxBridge.load_all()
		# --story: run as story mode (cutscenes / dialogue), playlist = just this song
		var story := args.has("story")
		Transition.switch_state("res://scripts/play/PlayState.gd", {"song": args["song"], "difficulty": args.get("diff", "normal"), "variation": str(args.get("variation", "default")), "story": story, "playlist": (Array(str(args["playlist"]).split(",")) if args.has("playlist") else [args["song"]]) if story else []}, false)
	elif args.has("state"):
		if str(args["state"]) != "res://scripts/ui/BootState.gd":
			Paths.ensure_mods_loaded()
			Paths.preload_common_audio()
			HxBridge.load_all()
		Transition.switch_state(args["state"], {}, false)
	else:
		Transition.switch_state("res://scripts/ui/BootState.gd", {"next": "res://scripts/ui/TitleState.gd"}, false)

var _story := false

func _process(delta: float) -> void:
	_t += delta
	if _perf:
		# --perf: average/max script+engine process time per frame (ms) every 2 s
		var p := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		_perf_proc += p; _perf_max = maxf(_perf_max, p); _perf_frames += 1; _perf_t += delta
		if _perf_t >= 2.0:
			print("[perf] state=%s fps=%d process_avg=%.2fms process_max=%.2fms nodes=%d objects=%d orphans=%d mem=%.0fMB tex=%.0fMB vram=%.0fMB" % [
				Transition.current.get_script().resource_path.get_file() if Transition.current else "-",
				Engine.get_frames_per_second(), _perf_proc / _perf_frames, _perf_max,
				Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT),
				Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
				Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
			_perf_t = 0.0; _perf_frames = 0; _perf_proc = 0.0; _perf_max = 0.0
	if _shots.size() > 0 and _t >= _shots[0]:
		var at: float = _shots.pop_front()
		var img := get_viewport().get_texture().get_image()
		if img:
			img.save_png("%s_%04.1f.png" % [_shot_prefix, at])
			print("[shot] saved at ", at)
			var hs := get_tree().root.find_children("*", "HxSpriteNode", true, false)
			var vis := 0
			var dead := 0
			for h in hs:
				if h.get_meta("hx_dead", false): dead += 1
				elif h.is_visible_in_tree(): vis += 1
			print("[hxsprites] total=", hs.size(), " visible_alive=", vis, " dead=", dead)
			if OS.get_cmdline_user_args().has("--charlog"):
				for c in get_tree().root.find_children("*", "Character", true, false):
					print("[char] ", c.char_id, " world_pos=", c.world_pos, " pos=", c.position, " off=", c.offset, " scale=", c.scale, " anim=", c.cur_anim_name)
	if _taps.size() > 0 and _t >= _taps[0][0]:
		var tap: Array = _taps.pop_front()
		for pressed in [true, false]:
			var ev := InputEventScreenTouch.new()
			ev.index = 0
			ev.position = tap[1]
			ev.pressed = pressed
			Input.parse_input_event(ev)
		print("[tap] ", tap[1], " state=", Transition.current.get_script().resource_path if Transition.current else "")
	if _keys.size() > 0 and _t >= _keys[0][0]:
		var k: Array = _keys.pop_front()
		for pressed in [true, false]:
			var ka := InputEventAction.new()
			ka.action = k[1]
			ka.pressed = pressed
			Input.parse_input_event(ka)
		print("[key] ", k[1])
	if _drag_cur.is_empty() and _drags.size() > 0 and _t >= _drags[0][0]:
		_drag_cur = _drags.pop_front()
		_drag_t = 0.0
		var ev := InputEventScreenTouch.new()
		ev.index = 0
		ev.position = _drag_cur[1]
		ev.pressed = true
		Input.parse_input_event(ev)
		_drag_cur.append(_drag_cur[1])
	elif not _drag_cur.is_empty():
		_drag_t += get_process_delta_time()
		var k2 := clampf(_drag_t / maxf(0.001, float(_drag_cur[3])), 0.0, 1.0)
		var pos: Vector2 = (_drag_cur[1] as Vector2).lerp(_drag_cur[2], k2)
		if pos != _drag_cur[5]:
			var dv := InputEventScreenDrag.new()
			dv.index = 0
			dv.position = pos
			dv.relative = pos - _drag_cur[5]
			Input.parse_input_event(dv)
			_drag_cur[5] = pos
		if _drag_t >= float(_drag_cur[3]) + float(_drag_cur[4]):
			var up := InputEventScreenTouch.new()
			up.index = 0
			up.position = pos
			up.pressed = false
			Input.parse_input_event(up)
			print("[drag] ", _drag_cur[1], " -> ", _drag_cur[2])
			_drag_cur = []
	if _chain.size() > 0 and _t >= _chain[0][0]:
		var c: Array = _chain.pop_front()
		print("[chain] -> ", c[1])
		if c[1] == "menu":
			Transition.switch_state("res://scripts/ui/FreeplayState.gd")
		else:
			Transition.switch_state("res://scripts/play/PlayState.gd", {"song": c[1], "difficulty": "hard", "story": _story, "playlist": [c[1]] if _story else []})
	if _resize_at > 0 and _t >= _resize_at:
		_resize_at = -1.0
		DisplayServer.window_set_size(_resize_to)
		print("[resize] ", _resize_to)
	if _quit_at > 0 and _t >= _quit_at:
		get_tree().quit()

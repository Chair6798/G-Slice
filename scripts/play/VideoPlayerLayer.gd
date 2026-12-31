extends CanvasLayer
## Fullscreen video cutscene (V-Slice VideoCutscene / hxvlc FlxVideoSprite) played through the godot-vlc
## GDExtension (libVLC; Android arm64 + Linux x64). Tap / click / accept skips it after a short grace period.
## Emits `finished(skipped)` once, when the video ends, fails or is skipped.

signal started
signal finished(skipped: bool)

var _player: Control = null
var _view: TextureRect = null   # shows the player's ImageTexture (the player Control itself draws nothing here)
var _done := false
var _age := 0.0
var _started := false
var _last_time := -1.0
var _stall := 0.0
var path := ""

static func available() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		var startup := tree.root.get_node_or_null("VLCStartup")
		if startup != null and startup.pending:
			startup.ensure_loaded()
	return ClassDB.class_exists("VLCMediaPlayer") and ClassDB.class_exists("VLCMedia")

## Resolves Paths.videos()-style keys ("videos/foo", "foo", a res:// path or a mod file) to a playable file.
static func resolve(p: String) -> String:
	var s := p
	if s.begins_with("res://") or s.begins_with("/"):
		return Paths.real_path(s) if Paths.exists(s) else ""
	var exts: Array = [".mp4", ".mkv", ".webm", ".ogv"]
	var explicit_ext := ""
	for ext in exts:
		if s.to_lower().ends_with(ext):
			explicit_ext = ext
			s = s.substr(0, s.length() - ext.length())
			break
	var try_exts: Array = [explicit_ext] if explicit_ext != "" else []
	for ext in exts:
		if not try_exts.has(ext):
			try_exts.append(ext)
	var key := s.get_file()
	var bases: Array = [
		Paths.ROOT + "videos/" + s,
		Paths.ROOT + "videos/videos/" + key,
		Paths.ROOT + "preload/videos/" + key,
		Paths.ROOT + "shared/videos/" + key,
		Paths.ROOT + s,
	]
	for ext in try_exts:
		for b in bases:
			var c: String = b + ext
			if Paths.exists(c):
				return Paths.real_path(c)
	return ""

## libVLC reads real files only: a video packed in the game (res://) is copied once to user://video_cache.
static func _real_file(f: String) -> String:
	if not f.begins_with("res://"):
		return f
	var dst := "user://video_cache/" + f.get_file()
	if not FileAccess.file_exists(dst):
		DirAccess.make_dir_recursive_absolute("user://video_cache")
		var data := FileAccess.get_file_as_bytes(f)
		if data.is_empty():
			return ""
		var out := FileAccess.open(dst, FileAccess.WRITE)
		if out == null:
			return ""
		out.store_buffer(data)
		out.close()
	return ProjectSettings.globalize_path(dst)

func _ready() -> void:
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var file := _real_file(resolve(path))
	if file == "" or not available():
		Paths.crumb("video: not playable (%s) file=%s vlc=%s" % [path, file, available()])
		print("[VideoCutscene] cannot play ", path, " (file=", file, ", vlc=", available(), ")")
		_finish.call_deferred(false)
		return
	var media = ClassDB.class_call_static("VLCMedia", "load_from_file", file)
	if media == null:
		_finish.call_deferred(false)
		return
	_player = ClassDB.instantiate("VLCMediaPlayer")
	_player.set_anchors_preset(Control.PRESET_FULL_RECT)
	_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if "stretch_mode" in _player:
		_player.set("stretch_mode", 5)  # keep aspect, centered (TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	add_child(_player)
	_view = TextureRect.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)
	for sig in ["stopped", "error"]:
		if _player.has_signal(sig):
			_player.connect(sig, func(_a = null, _b = null): _finish(false))
	if _player.has_signal("playing"):
		_player.connect("playing", func(_a = null): _on_playing())
	_player.call("set_media", media)
	_player.call("play")
	Paths.crumb("video: play " + file.get_file())
	print("[VideoCutscene] playing ", file)

func _on_playing() -> void:
	if not _started:
		_started = true
		started.emit()

func _process(delta: float) -> void:
	if _done:
		return
	_age += delta
	if _player == null:
		return
	if _view.texture == null and _player.has_method("get_texture"):
		_view.texture = _player.call("get_texture")
	# end-of-media detection (libVLC stops itself; also guard against a stalled decoder)
	var t := -1.0
	if _player.has_method("get_time"):
		t = float(_player.call("get_time"))
	var len := -1.0
	if _player.has_method("get_length"):
		len = float(_player.call("get_length"))
	if OS.get_cmdline_user_args().has("--videolog") and int(_age * 2.0) != int((_age - delta) * 2.0):
		var tx = _player.call("get_texture") if _player.has_method("get_texture") else null
		print("[video] age=%.1f t=%s len=%s tex=%s size=%s vis=%s" % [_age, t, len, tx, (tx.get_size() if tx else null), _player.size])
	if t != _last_time:
		_last_time = t
		_stall = 0.0
	else:
		_stall += delta
	if _started and len > 0.0 and t >= len - 50.0 and _stall > 0.3:
		_finish(false)
	elif _stall > (8.0 if not _started else 4.0):
		_finish(false)

func _input(event: InputEvent) -> void:
	if _done or _age < 0.6:
		return
	var skip := false
	if event is InputEventScreenTouch and event.pressed:
		skip = true
	elif event is InputEventMouseButton and event.pressed:
		skip = true
	elif event.is_action_pressed("accept") if InputMap.has_action("accept") else false:
		skip = true
	if skip:
		get_viewport().set_input_as_handled()
		_finish(true)

func _finish(skipped: bool) -> void:
	if _done:
		return
	_done = true
	Paths.crumb("video: finished%s" % (" (skipped)" if skipped else ""))
	if _player and is_instance_valid(_player):
		if _player.has_method("stop_async"):
			_player.call("stop_async")
		elif _player.has_method("stop"):
			_player.call("stop")
	if not _started:
		started.emit()
	finished.emit(skipped)
	queue_free()

func set_video_paused(p: bool) -> void:
	if _player and is_instance_valid(_player):
		if p: _player.call("pause")
		else: _player.call("play")

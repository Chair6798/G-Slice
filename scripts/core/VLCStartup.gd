extends Node
## Windows exports load godot-vlc during the initial loading screen, after the first frame.
## Android and editor runs load the extension automatically, as before.

const DEFERRED := "res://addons/godot-vlc/godot_vlc_deferred.cfg"

var pending := false
var _frames := 0
var _drawn := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var os_name := OS.get_name()
	if os_name == "Windows" or os_name == "Linux":
		if not Engine.has_singleton("VLCInstance") and FileAccess.file_exists(DEFERRED):
			pending = true
			Paths.crumb("video: VLC initialization deferred to loading screen")
	set_process(pending)
	if pending and DisplayServer.get_name() != "headless":
		RenderingServer.frame_post_draw.connect(_on_frame_drawn, CONNECT_ONE_SHOT)

func _on_frame_drawn() -> void:
	_drawn = true

func _process(_delta: float) -> void:
	if not pending:
		set_process(false)
		return
	_frames += 1
	# Give BootState time to display its status. This is also a fallback for other entry scenes.
	if (_drawn or DisplayServer.get_name() == "headless") and _frames >= 4:
		ensure_loaded()

func ensure_loaded() -> void:
	if not pending:
		return
	pending = false
	set_process(false)
	var start := Time.get_ticks_msec()
	var windows := OS.get_name() == "Windows"
	var root := OS.get_executable_path().get_base_dir()
	if not windows:
		root = OS.get_environment("VLC_LIB_PATH")
		if root == "":
			root = OS.get_executable_path().get_base_dir().path_join("vlc")

	var ext := ".dll" if windows else ".so"
	var plugins := root.path_join("plugins")
	var files := _list_plugins(plugins, ext)
	var fingerprint := _fingerprint(root, plugins, files, windows)
	var user_root := OS.get_user_data_dir().path_join("vlc_runtime").path_join(root.to_lower().sha256_text().substr(0, 16))
	var manifest_path := user_root.path_join("cache.json")
	var previous := _read_manifest(manifest_path)
	var mode := str(previous.get("mode", ""))
	var cached := false

	if mode != "" and str(previous.get("source", "")) == fingerprint:
		if mode == "install":
			cached = _cache_valid(previous, plugins, fingerprint)
		elif mode == "user":
			var copied := user_root.path_join("plugins")
			var copied_fingerprint := _fingerprint(user_root, copied, _list_plugins(copied, ext), windows, root)
			cached = _cache_valid(previous, copied, copied_fingerprint)

	if not cached:
		if _writable(plugins):
			mode = "install"
		elif _copy_runtime(plugins, user_root.path_join("plugins"), files, ext):
			mode = "user"
		else:
			mode = "none"

	if mode == "user":
		plugins = user_root.path_join("plugins")
		OS.set_environment("VLC_LIB_PATH", user_root.replace("/", "\\") if windows else user_root)

	var rebuild := mode != "none" and not cached
	var had_args := ProjectSettings.has_setting("vlc/arguments")
	var old_args = ProjectSettings.get_setting("vlc/arguments", [])
	if rebuild:
		if FileAccess.file_exists(manifest_path):
			DirAccess.remove_absolute(manifest_path)
		var args: Array[String] = []
		if old_args is Array or old_args is PackedStringArray:
			for a in old_args:
				args.append(str(a))
		args.append("--reset-plugins-cache")
		ProjectSettings.set_setting("vlc/arguments", args)

	var status := GDExtensionManager.load_extension(DEFERRED)

	if rebuild:
		if had_args:
			ProjectSettings.set_setting("vlc/arguments", old_args)
		else:
			var empty: Array[String] = []
			ProjectSettings.set_setting("vlc/arguments", empty)

	var loaded := status == GDExtensionManager.LOAD_STATUS_OK or status == GDExtensionManager.LOAD_STATUS_ALREADY_LOADED
	if not loaded:
		push_error("Could not load VLC video extension (status %d)." % status)
	elif rebuild:
		var cache := plugins.path_join("plugins.dat")
		if FileAccess.file_exists(cache):
			DirAccess.make_dir_recursive_absolute(user_root)
			var data := {
				"mode": mode,
				"source": fingerprint,
				"runtime": _fingerprint(user_root, plugins, _list_plugins(plugins, ext), windows, root) if mode == "user" else fingerprint,
				"cache_md5": FileAccess.get_md5(cache),
			}
			var out := FileAccess.open(manifest_path, FileAccess.WRITE)
			if out != null:
				out.store_string(JSON.stringify(data))
				out.close()
		else:
			Paths.crumb("video: VLC could not write its plugin cache")

	Paths.crumb("video: VLC loaded=%s cache=%s mode=%s plugins=%d time=%d ms" % [
		loaded, "reused" if cached else ("rebuilt" if rebuild else "unavailable"), mode, files.size(), Time.get_ticks_msec() - start])

func _list_plugins(dir_path: String, ext: String, prefix := "") -> PackedStringArray:
	var result := PackedStringArray()
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return result
	for name in dir.get_directories():
		result.append_array(_list_plugins(dir_path.path_join(name), ext, prefix + name + "/"))
	for name in dir.get_files():
		if name.begins_with("lib") and name.ends_with("_plugin" + ext):
			result.append(prefix + name)
	result.sort()
	return result

func _file_id(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return "missing"
	var size := f.get_length()
	f.close()
	return "%d:%d" % [size, FileAccess.get_modified_time(path)]

func _fingerprint(root: String, plugins: String, files: PackedStringArray, windows: bool, core_root := "") -> String:
	var core_dir := core_root if core_root != "" else root
	var core := core_dir.path_join("libvlccore.dll") if windows else OS.get_executable_path().get_base_dir().path_join("libvlccore.so.9")
	var lines := PackedStringArray(["gslice-vlc-cache-1", _file_id(core)])
	for rel in files:
		lines.append(rel + "|" + _file_id(plugins.path_join(rel)))
	return "\n".join(lines).sha256_text()

func _writable(plugins: String) -> bool:
	if not DirAccess.dir_exists_absolute(plugins):
		return false
	var cache := plugins.path_join("plugins.dat")
	if FileAccess.file_exists(cache):
		var existing := FileAccess.open(cache, FileAccess.READ_WRITE)
		if existing == null:
			return false
		existing.close()
	var probe := plugins.path_join(".gslice-write-%d" % OS.get_process_id())
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return false
	f.close()
	DirAccess.remove_absolute(probe)
	return true

func _copy_runtime(source: String, dest: String, files: PackedStringArray, ext: String) -> bool:
	if files.is_empty():
		return false
	# This directory belongs only to G-Slice's per-user VLC runtime.
	for old in _list_plugins(dest, ext):
		if not files.has(old):
			DirAccess.remove_absolute(dest.path_join(old))
	for rel in files:
		var target := dest.path_join(rel)
		DirAccess.make_dir_recursive_absolute(target.get_base_dir())
		var err := DirAccess.copy_absolute(source.path_join(rel), target)
		if err != OK:
			Paths.crumb("video: cannot copy VLC plugin " + rel + " (error %d)" % err)
			return false
	return true

func _read_manifest(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	return json.data if json.data is Dictionary else {}

func _cache_valid(previous: Dictionary, plugins: String, runtime: String) -> bool:
	var cache := plugins.path_join("plugins.dat")
	return FileAccess.file_exists(cache) and str(previous.get("runtime", "")) == runtime \
		and str(previous.get("cache_md5", "")) == FileAccess.get_md5(cache)

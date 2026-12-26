extends Node
## Asset path resolution that mirrors V-Slice's `Paths` + library syntax ("shared:characters/bf").
## Assets live in res://assets/<library>/... exactly like the funkin.assets repo layout.

const ROOT := "res://assets/"
const SEARCH_LIBS := ["preload", "shared"]
## Extra library searched for sounds/images (the current stage "directory", e.g. "week2").
var current_library := ""

var _tex_cache := {}
var _json_cache := {}
var _used := {}   # cache key -> generation (state) that last used it
var _gen := 0

## Called by Transition on every state switch: forget textures/JSON the finished state did not use,
## so GPU/CPU memory stays bounded (about two states' worth) instead of growing with every week.
func _ready() -> void:
	# first thing at boot: resolve the game folder and open fnf-log.txt there
	crumb("boot")

func next_generation() -> void:
	for c in [_tex_cache, _json_cache]:
		for k in c.keys():
			if int(_used.get(k, -1)) < _gen:
				c.erase(k)
	for k in _used.keys():
		if int(_used[k]) < _gen:
			_used.erase(k)
	_gen += 1

## Drops all cached texture/JSON references immediately on non-retry state switches so freed
## states' GPU textures are released right away instead of lingering for another state.
func flush_unused() -> void:
	_tex_cache.clear()
	_json_cache.clear()
	_used.clear()
	_gen += 1

## Drops cached textures whose only remaining strong reference is _tex_cache (refcount <= 2 with local var).
func evict_unreferenced() -> void:
	for k in _tex_cache.keys():
		var v = _tex_cache[k]
		if v == null or (v is RefCounted and v.get_reference_count() <= 2):
			_tex_cache.erase(k)
			_used.erase(k)

## Evicts unreferenced atlases first so their texture refs drop, then evicts unreferenced GPU textures.
## Safe to call inside long-lived browsing states (Freeplay, StoryMenu, CharSelect) without reloading live sprites.
func evict_unreferenced_textures() -> void:
	SparrowAtlas.evict_unreferenced()
	AnimateAtlas.evict_unreferenced()
	evict_unreferenced()

## Splits "lib:path" into [lib, path]. "default" maps to "preload".
func split_lib(asset_path: String) -> Array:
	var idx := asset_path.find(":")
	if idx == -1:
		return ["", asset_path]
	var lib := asset_path.substr(0, idx)
	if lib == "default":
		lib = "preload"
	return [lib, asset_path.substr(idx + 1)]

## Absolute file of a mod file for a virtual res:// path, or the path itself.
func real_path(res_path: String) -> String:
	var r := _resolve_mod_entry(res_path)
	return r[0] if r[0] != "" else res_path

func exists(res_path: String) -> bool:
	if _mod_files.has(res_path):
		return true
	if FileAccess.file_exists(res_path) or ResourceLoader.exists(res_path):
		return true
	if _mod_lower.has(res_path.to_lower()):
		return true
	# mobile V-Slice builds ship foo.astc instead of foo.png
	return res_path.ends_with(".png") and _astc_key(res_path) != ""

## Mods are made on Windows, where "greyGradient" finds "greygradient.png": when no file has the exact
## name, a mod file whose path matches case-insensitively is used.
var _mod_lower := {}

## Resolves a virtual res:// path to [abs_path, mod_id, matched_virtual_key] or ["", "", ""].
## Checks active_mod_priority in order before falling back to the global mod index.
func _resolve_mod_entry(res_path: String) -> Array:
	if not active_mod_priority.is_empty():
		for mid in active_mod_priority:
			var files: Dictionary = _mod_files_by_mod.get(mid, {})
			if files.has(res_path):
				return [files[res_path], mid, res_path]
		if not FileAccess.file_exists(res_path) and not ResourceLoader.exists(res_path):
			var low := res_path.to_lower()
			for mid in active_mod_priority:
				var k: String = _mod_lower_by_mod.get(mid, {}).get(low, "")
				if k != "":
					return [_mod_files_by_mod[mid][k], mid, k]
	if _mod_files.has(res_path):
		return [_mod_files[res_path], str(_mod_owner.get(res_path, "")), res_path]
	var gk: String = _mod_lower.get(res_path.to_lower(), "")
	if gk != "" and not FileAccess.file_exists(res_path) and not ResourceLoader.exists(res_path):
		return [_mod_files[gk], str(_mod_owner.get(gk, "")), gk]
	return ["", "", ""]

## Resolves a texture res:// path to [abs_path, is_astc] or ["", false] for built-in/missing.
## Prioritized mods are checked for both the requested image and a mobile .astc sibling before global fallback.
func _resolve_texture_source(res_path: String) -> Array:
	var has_astc := res_path.ends_with(".png")
	var astc_path := (res_path.trim_suffix(".png") + ".astc") if has_astc else ""
	if not active_mod_priority.is_empty():
		var low := res_path.to_lower()
		var astc_low := astc_path.to_lower() if has_astc else ""
		var has_base := FileAccess.file_exists(res_path) or ResourceLoader.exists(res_path)
		for mid in active_mod_priority:
			var files: Dictionary = _mod_files_by_mod.get(mid, {})
			if files.has(res_path):
				return [files[res_path], false]
			if not has_base:
				var lk: String = _mod_lower_by_mod.get(mid, {}).get(low, "")
				if lk != "":
					return [files[lk], false]
			if has_astc:
				if files.has(astc_path):
					return [files[astc_path], true]
				var alk: String = _mod_lower_by_mod.get(mid, {}).get(astc_low, "")
				if alk != "":
					return [files[alk], true]
	if _mod_files.has(res_path):
		return [_mod_files[res_path], false]
	var gk: String = _mod_lower.get(res_path.to_lower(), "")
	if gk != "" and not FileAccess.file_exists(res_path) and not ResourceLoader.exists(res_path):
		return [_mod_files[gk], false]
	if has_astc:
		var ak := _astc_key(res_path)
		if ak != "":
			return [_mod_files[ak], true]
	return ["", false]

## Stable cache key for a texture res:// path (resolved absolute mod path, or res_path for built-ins).
func texture_cache_key(res_path: String) -> String:
	var src := _resolve_texture_source(res_path)
	return src[0] if src[0] != "" else res_path

## Returns the res:// path for an image-ish asset (no extension) searching libraries.
## `ext` may be ".png", ".xml", "" (for directories like animate atlases), etc.
func image(asset_path: String, ext := ".png", extra_libs: Array = []) -> String:
	if asset_path.begins_with("res://"):
		return asset_path if (ext == "" or asset_path.ends_with(ext)) else asset_path + ext
	var s := split_lib(asset_path)
	var libs: Array = []
	if s[0] != "":
		libs.append(s[0])
	libs.append_array(extra_libs)
	if current_library != "" and not libs.has(current_library):
		libs.append(current_library)
	for l in SEARCH_LIBS:
		if not libs.has(l):
			libs.append(l)
	if not active_mod_priority.is_empty():
		for mid in active_mod_priority:
			for l in libs:
				for base in [ROOT + l + "/images/", ROOT + "preload/" + l + "/images/"]:
					var p: String = base + s[1] + ext
					if ext == "":
						if mod_has_file(mid, p + "/Animation.json"):
							return p
					elif mod_has_file(mid, p) or (p.ends_with(".png") and mod_has_file(mid, p.trim_suffix(".png") + ".astc")):
						return p
	for l in libs:
		for base in [ROOT + l + "/images/", ROOT + "preload/" + l + "/images/"]:
			var p: String = base + s[1] + ext
			if ext == "":
				if exists(p + "/Animation.json"):
					return p
			elif exists(p):
				return p
	return ROOT + (libs[0] if libs.size() > 0 else "preload") + "/images/" + s[1] + ext

func sound(asset_path: String) -> String:
	var s := split_lib(asset_path)
	var libs: Array = ([s[0]] if s[0] != "" else []) + ([current_library] if current_library != "" else []) + SEARCH_LIBS
	if not active_mod_priority.is_empty():
		for mid in active_mod_priority:
			for l in libs:
				var p: String = ROOT + l + "/sounds/" + s[1] + ".ogg"
				if mod_has_file(mid, p):
					return p
	for l in libs:
		var p: String = ROOT + l + "/sounds/" + s[1] + ".ogg"
		if exists(p):
			return p
	return ROOT + "preload/sounds/" + s[1] + ".ogg"

func music(asset_path: String) -> String:
	var s := split_lib(asset_path)
	var libs: Array = ([s[0]] if s[0] != "" else []) + ([current_library] if current_library != "" else []) + SEARCH_LIBS
	if not active_mod_priority.is_empty():
		for mid in active_mod_priority:
			for l in libs:
				var p: String = ROOT + l + "/music/" + s[1] + ".ogg"
				if mod_has_file(mid, p):
					return p
	for l in libs:
		var p: String = ROOT + l + "/music/" + s[1] + ".ogg"
		if exists(p):
			return p
	return ROOT + "preload/music/" + s[1] + ".ogg"

func data(path: String) -> String:
	return ROOT + "preload/data/" + path

func song_audio(song_id: String, file: String) -> String:
	return ROOT + "songs/" + song_id + "/" + file + ".ogg"

## Mod file key of foo.astc for a missing foo.png (case-insensitive), "" if there is none.
func _astc_key(png_path: String) -> String:
	var a := png_path.trim_suffix(".png") + ".astc"
	if _mod_files.has(a):
		return a
	return _mod_lower.get(a.to_lower(), "")

## ASTC texture file (as V-Slice mobile mods ship them): 16-byte header 13 AB A1 5C, block x/y/z, size x/y/z (3-byte LE).
## Godot has ASTC 4x4 and 8x8 only; the GPU may lack ASTC (desktop), then the image is decompressed.
func load_astc(abs_path: String) -> Image:
	var data := FileAccess.get_file_as_bytes(abs_path)
	if data.size() < 16 or data[0] != 0x13 or data[1] != 0xAB or data[2] != 0xA1 or data[3] != 0x5C:
		mod_warn("bad ASTC header: " + abs_path.get_file())
		return null
	var bx := int(data[4]); var by := int(data[5]); var bz := int(data[6])
	var w := int(data[7]) | (int(data[8]) << 8) | (int(data[9]) << 16)
	var h := int(data[10]) | (int(data[11]) << 8) | (int(data[12]) << 16)
	var fmt := -1
	if _gpu_astc():
		# The GPU samples these two block sizes directly (smaller in VRAM); everything else is decoded to RGBA8.
		if bx == 4 and by == 4 and bz == 1: fmt = Image.FORMAT_ASTC_4x4
		elif bx == 8 and by == 8 and bz == 1: fmt = Image.FORMAT_ASTC_8x8
	if fmt < 0:
		if bz != 1:
			mod_warn("ASTC 3D block %dx%dx%d is not supported: %s" % [bx, by, bz, abs_path.get_file()])
			return null
		if not ClassDB.class_exists("AstcNative"):
			mod_warn("ASTC block %dx%d needs the native astc_native extension (not loaded): %s" % [bx, by, abs_path.get_file()])
			return null
		var rgba: PackedByteArray = ClassDB.class_call_static("AstcNative", "decode_file", abs_path)
		if rgba.size() != w * h * 4:
			mod_warn("ASTC %dx%d decode failed: %s" % [bx, by, abs_path.get_file()])
			return null
		return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, rgba)
	var blocks_x := (w + bx - 1) / bx
	var blocks_y := (h + by - 1) / by
	if data.size() - 16 < blocks_x * blocks_y * 16:
		mod_warn("truncated ASTC data: " + abs_path.get_file())
		return null
	var img := Image.create_from_data(w, h, false, fmt, data.slice(16))
	if img == null:
		mod_warn("could not create ASTC image: " + abs_path.get_file())
	return img

var _astc_ok := -1
func _gpu_astc() -> bool:
	if _astc_ok < 0:
		_astc_ok = 1 if RenderingServer.has_os_feature("astc") else 0
	return _astc_ok == 1

func texture(res_path: String) -> Texture2D:
	var src := _resolve_texture_source(res_path)
	var abs_path: String = src[0]
	var is_astc: bool = src[1]
	var cache_key := abs_path if abs_path != "" else res_path
	_used[cache_key] = _gen
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key]
	var t: Texture2D = null
	if abs_path != "" and is_astc:
		var aimg := load_astc(abs_path)
		if aimg:
			t = ImageTexture.create_from_image(aimg)
	elif abs_path != "":
		var img := Image.load_from_file(abs_path)
		if img:
			t = ImageTexture.create_from_image(img)
		else:
			mod_warn("could not decode image " + abs_path)
	elif ResourceLoader.exists(res_path):
		t = load(res_path)
	else:
		push_warning("Missing texture: " + res_path)
		if not mods.is_empty():
			mod_warn("missing image " + res_path.replace(ROOT, "assets/"))
	_tex_cache[cache_key] = t
	return t

var _audio_cache := {}

## Sounds and menu music stay cached: a one-shot AudioStreamPlayer frees its stream when it finishes,
## so without this every SFX was loaded from the APK again on each play (adds delay on phones).
func audio(res_path: String) -> AudioStream:
	var r := _resolve_mod_entry(res_path)
	var abs_path: String = r[0]
	var cache_key := abs_path if abs_path != "" else res_path
	if _audio_cache.has(cache_key):
		return _audio_cache[cache_key]
	if abs_path != "":
		var s := _load_mod_audio(abs_path)
		if s and not res_path.contains("/songs/"):
			_audio_cache[cache_key] = s
		return s
	if ResourceLoader.exists(res_path):
		var s: AudioStream = load(res_path)
		if not res_path.contains("/songs/"):
			_audio_cache[cache_key] = s
		return s
	push_warning("Missing audio: " + res_path)
	return null

## Loads the menu music and common SFX up front (called at boot, before the title is shown).
func preload_common_audio() -> void:
	audio(music("freakyMenu/freakyMenu"))
	for n in ["scrollMenu", "confirmMenu", "cancelMenu"]:
		audio(sound(n))

func read_text(res_path: String) -> String:
	var txt0 := _read_raw(res_path)
	if txt0 == "":
		return ""
	return _apply_text_patches(res_path, txt0)

func _read_raw(res_path0: String) -> String:
	var r := _resolve_mod_entry(res_path0)
	var res_path: String = r[0] if r[0] != "" else res_path0
	if not FileAccess.file_exists(res_path):
		push_warning("Paths.read_text: file not found: " + res_path)
		return ""
	var txt := FileAccess.get_file_as_string(res_path)
	if txt == "":
		push_error("Paths.read_text: empty or unreadable (%s): %s" % [error_string(FileAccess.get_open_error()), res_path])
		return ""
	# Strip UTF-8 BOM by code point (a "\\ufeff" string literal breaks in exported, tokenized scripts).
	if txt.unicode_at(0) == 0xFEFF:
		txt = txt.substr(1)
	return txt

func json(res_path: String, use_cache := true) -> Variant:
	var cache_key := real_path(res_path)
	if use_cache:
		_used[cache_key] = _gen
	if use_cache and _json_cache.has(cache_key):
		return _json_cache[cache_key]
	var txt := read_text(res_path)
	if txt == "":
		return null
	var j := JSON.new()
	var err := j.parse(txt)
	if err != OK:
		push_error("JSON parse error in %s line %d: %s" % [res_path, j.get_error_line(), j.get_error_message()])
		return null
	if use_cache:
		_json_cache[cache_key] = j.data
	return j.data

func font() -> Font:
	return load(ROOT + "fonts/vcr.ttf")

## Debug: --fake-android makes scripts see the Android/mobile defines (#if mobile) on desktop.
var _fake_android := -1
func fake_android() -> bool:
	if _fake_android < 0:
		_fake_android = 1 if OS.get_cmdline_user_args().has("--fake-android") else 0
	return _fake_android == 1

func is_mobile() -> bool:
	if fake_android():
		return true
	return OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") or DisplayServer.is_touchscreen_available()


# ================================================================== Polymod-style mods
## Prototype of V-Slice's PolymodHandler: every folder in the mods root with a _polymod_meta.json is a mod.
## Its files are layered over res://assets (later mods win): <mod>/<path> maps to assets/preload/<path>,
## and <mod>/<library>/<path> (shared, songs, week1...) to assets/<library>/<path>, like the
## assetLibraryPaths of V-Slice. _append/<path> (text) and _merge/<path>.json (JSON Patch or object merge)
## are applied on read.
const MOD_LIBRARIES := ["preload", "shared", "songs", "tutorial", "week1", "week2", "week3", "week4", "week5", "week6", "week7", "weekend1", "videos"]
var mods: Array = []            # every mod found: {id, dir, title, description, version, api_version, enabled, files}
var _mod_files := {}            # virtual res path -> absolute file of the winning (last loaded) mod
var _mod_owner := {}            # virtual res path -> mod id
var _mod_files_by_mod := {}     # mod_id -> { virtual res path -> absolute file }
var _mod_lower_by_mod := {}     # mod_id -> { virtual_lower -> virtual res path }
var active_mod_priority: Array[String] = []
var _mod_appends := {}          # virtual res path -> [absolute _append files]
var _mod_merges := {}           # virtual res path -> [absolute _merge files]
var mod_log: Array = []         # warnings shown in the Mods menu
var mods_dir_override := ""
var mods_loaded := false        # true after reload_mods() or finish_mod_load() has completed
var _mod_load_active := false
var _mod_load_queue: Array = []
var _mod_load_index := 0
var _mod_load_dir_stack: Array = []
var _mod_load_cur_files := 0
var _mod_load_root := ""

func mod_warn(msg: String) -> void:
	if mod_log.size() < 300 and not mod_log.has(msg):
		mod_log.append(msg)
	print("[Mods] " + msg)
	crumb("[Mods] " + msg)

## Android: app-specific external storage (Context.getExternalFilesDir(null)), reachable by the user in a
## file manager or over USB: /storage/emulated/0/Android/data/<package>/files/mods.
## Desktop export: "mods" next to the executable. Editor: user://mods. --mods-dir=<path> overrides.
func mods_root() -> String:
	if mods_dir_override != "":
		return mods_dir_override
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mods-dir="):
			return a.substr(11)
	if is_android():
		# never relative: android_files_dir() always ends on an absolute, writable folder
		return android_files_dir().path_join("mods")
	if not OS.has_feature("editor"):
		return OS.get_executable_path().get_base_dir().path_join("mods")
	return ProjectSettings.globalize_path("user://mods")

## How the Android files dir was found (shown in the Mods menu): "getExternalFilesDir", "get_system_dir" or "fallback".
var android_dir_source := ""
var _android_dir := ""

## Android/data/<package>/files. Asked from the Java side (Context.getExternalFilesDir(null)), which also makes
## the system create the folder; OS.get_system_dir and a hard-coded path are only fallbacks.
# ---------------------------------------------------------------- on-device breadcrumb log
## fnf-log.txt (and the previous session as fnf-log.prev.txt) in the game folder (Android: Files app -> G-Slice).
## Every line is flushed at once, so after a hard native crash the last lines show where it happened.
var _crumb_file: FileAccess = null
var _crumb_t0 := 0
var _crumb_failed := false
var log_path := ""
func crumb(msg: String) -> void:
	if _crumb_failed:
		return
	if _crumb_file == null:
		_crumb_t0 = Time.get_ticks_msec()
		var dirs: Array = [android_files_dir() if is_android() else OS.get_user_data_dir(), OS.get_user_data_dir()]
		for dir in dirs:
			var cur: String = (dir as String).path_join("fnf-log.txt")
			if FileAccess.file_exists(cur):
				DirAccess.rename_absolute(cur, (dir as String).path_join("fnf-log.prev.txt"))
			_crumb_file = FileAccess.open(cur, FileAccess.WRITE)
			if _crumb_file != null:
				log_path = cur
				break
		if _crumb_file == null:
			_crumb_failed = true
			return
		_crumb_file.store_line("G-Slice log, %s, %s, %s" % [Time.get_datetime_string_from_system(), OS.get_model_name(), OS.get_version()])
		_crumb_file.store_line("renderer=%s gpu=%s" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name()])
		_crumb_file.store_line("log=%s mods=%s folder via %s" % [log_path, mods_root(), android_dir_source if is_android() else "desktop"])
		for r in android_dir_report:
			_crumb_file.store_line("  folder candidate " + str(r))
	_crumb_file.store_line("[%6.2f] %s | %s" % [(Time.get_ticks_msec() - _crumb_t0) / 1000.0, msg, _crumb_mem()])
	_crumb_file.flush()

func _crumb_mem() -> String:
	var out := "tex=%dMB vram=%dMB nodes=%d" % [int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0),
		int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))]
	if OS.has_feature("linuxbsd") or OS.has_feature("android"):
		var st := FileAccess.get_file_as_string("/proc/self/status")
		for line in st.split("\n"):
			if line.begins_with("VmRSS:"):
				out += " rss=" + line.substr(6).strip_edges()
		var mi := FileAccess.get_file_as_string("/proc/meminfo")
		for line in mi.split("\n"):
			if line.begins_with("MemAvailable:"):
				out += " avail=" + line.substr(13).strip_edges()
	return out

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED: crumb("APP PAUSED (sent to background)")
		NOTIFICATION_APPLICATION_RESUMED: crumb("APP RESUMED")
		NOTIFICATION_APPLICATION_FOCUS_OUT: crumb("focus out")
		NOTIFICATION_APPLICATION_FOCUS_IN: crumb("focus in")
		NOTIFICATION_CRASH: crumb("NOTIFICATION_CRASH")
		NOTIFICATION_OS_MEMORY_WARNING: crumb("OS MEMORY WARNING")

const ANDROID_PKG := "com.chair.gslice"
## Every Android folder candidate that was tried and the result (written to fnf-log.txt and shown in the Mods menu).
var android_dir_report: Array = []

## True on Android. --fake-android-paths (debug) runs the Android folder resolution on desktop.
func is_android() -> bool:
	return OS.has_feature("android") or OS.get_name() == "Android" or OS.get_cmdline_user_args().has("--fake-android-paths")

## Android/data/<package>/files (the folder the "G-Slice" Files-app root shows). v13 asked only the Java side;
## when that call failed, the script error aborted the whole function before its fallbacks and the game used the
## relative path "mods". Now each JNI attempt runs in its own function (an error only aborts that attempt), every
## candidate must be absolute and writable, and the chain always ends on an absolute folder.
func android_files_dir() -> String:
	if _android_dir != "":
		return _android_dir
	android_dir_report.clear()
	var cands: Array = []
	cands.append(["getExternalFilesDir(activity)", _as_path(_jni_files_dir_activity())])
	cands.append(["getExternalFilesDir(context)", _as_path(_jni_files_dir_context())])
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS, false)
	cands.append(["get_system_dir", docs.get_base_dir() if docs.contains("/Android/data/") else ""])
	cands.append(["/storage/emulated/0", "/storage/emulated/0/Android/data/%s/files" % ANDROID_PKG])
	cands.append(["/sdcard", "/sdcard/Android/data/%s/files" % ANDROID_PKG])
	cands.append(["user data dir", OS.get_user_data_dir()])
	for c in cands:
		var path: String = c[1]
		var ok := _usable_dir(path)
		android_dir_report.append("%s: %s -> %s" % [c[0], path if path != "" else "(empty)", "OK" if ok else "no"])
		if ok:
			_android_dir = path
			android_dir_source = c[0]
			return _android_dir
	_android_dir = OS.get_user_data_dir()
	android_dir_source = "user data dir (unverified)"
	return _android_dir

func _as_path(v) -> String:
	if v == null:
		return ""
	var p := str(v).strip_edges()
	return p if p.begins_with("/") else ""

func _jni_files_dir_activity():
	if not Engine.has_singleton("AndroidRuntime"):
		return ""
	var rt = Engine.get_singleton("AndroidRuntime")
	var act = rt.getActivity() if rt else null
	if act == null:
		return ""
	var f = act.getExternalFilesDir(null)
	return str(f.getAbsolutePath()) if f else ""

func _jni_files_dir_context():
	if not Engine.has_singleton("AndroidRuntime"):
		return ""
	var rt = Engine.get_singleton("AndroidRuntime")
	var ctx = rt.getApplicationContext() if rt else null
	if ctx == null:
		return ""
	var f = ctx.getExternalFilesDir("")
	return str(f.getAbsolutePath()) if f else ""

## Absolute, exists (created if needed) and a file can be written there.
func _usable_dir(path: String) -> bool:
	if path == "" or not path.begins_with("/"):
		return false
	if not DirAccess.dir_exists_absolute(path):
		DirAccess.make_dir_recursive_absolute(path)
		if not DirAccess.dir_exists_absolute(path):
			return false
	var probe := path.path_join(".fnf_probe")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string("ok")
	f.close()
	DirAccess.remove_absolute(probe)
	return true

func enabled_mod_ids() -> Array:
	var out: Array = []
	for m in mods:
		if m["enabled"]:
			out.append(m["id"])
	return out

## Ensures mods have been scanned and indexed at least once (synchronous fallback for CLI / direct state entry).
func ensure_mods_loaded() -> void:
	if not mods_loaded:
		reload_mods()

## Phase 1 of incremental mod loading: discovers mod folders and parses _polymod_meta.json.
## Returns {total_mods, enabled_count, root, accessible}.
func begin_mod_load() -> Dictionary:
	mods.clear()
	_mod_files.clear()
	_mod_lower.clear()
	_mod_owner.clear()
	_mod_files_by_mod.clear()
	_mod_lower_by_mod.clear()
	active_mod_priority.clear()
	_mod_appends.clear()
	_mod_merges.clear()
	mod_log.clear()
	mods_loaded = false
	_mod_load_active = false
	_mod_load_queue.clear()
	_mod_load_index = 0
	_mod_load_dir_stack.clear()
	_mod_load_cur_files = 0
	var root := mods_root()
	_mod_load_root = root
	if is_android():
		mod_log.append("Android: folder found via %s" % android_dir_source)
		for r in android_dir_report:
			mod_log.append("  " + str(r))
	if not DirAccess.dir_exists_absolute(root):
		var mk := DirAccess.make_dir_recursive_absolute(root)
		if mk != OK:
			mod_warn("failed to create mods folder (%s): %s" % [error_string(mk), root])
	if DirAccess.dir_exists_absolute(root) and not FileAccess.file_exists(root.path_join("README.txt")):
		var f := FileAccess.open(root.path_join("README.txt"), FileAccess.WRITE)
		if f == null:
			mod_warn("failed to write README.txt: " + error_string(FileAccess.get_open_error()))
		if f:
			f.store_string("G-Slice: put V-Slice mods here, one folder per mod with _polymod_meta.json inside.\n" +
				"Example: mods/MyMod/_polymod_meta.json, mods/MyMod/data/songs/<song>/..., mods/MyMod/songs/<song>/Inst.ogg\n")
			f.close()
	var disabled: Array = Save.cfg.get_value("mods", "disabled", []) if Save and Save.cfg else []
	var da := DirAccess.open(root)
	if da == null:
		mod_warn("mods folder not accessible: " + root)
		_clear_caches()
		mods_loaded = true
		return {"total_mods": 0, "enabled_count": 0, "root": root, "accessible": false}
	var names: Array = Array(da.get_directories())
	names.sort()
	for n in names:
		var dir := root.path_join(n)
		if not FileAccess.file_exists(dir.path_join("_polymod_meta.json")):
			if n.ends_with(".zip"):
				pass
			mod_warn("%s: no _polymod_meta.json, skipped" % n)
			continue
		var meta = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("_polymod_meta.json")))
		if not (meta is Dictionary):
			mod_warn("%s: _polymod_meta.json is not valid JSON, skipped" % n)
			continue
		var api := str(meta.get("api_version", "0.0.0"))
		var m := {"id": n, "dir": dir, "title": str(meta.get("title", n)), "description": str(meta.get("description", "")),
			"version": str(meta.get("mod_version", "")), "api_version": api, "enabled": not disabled.has(n), "files": 0}
		if api.split(".").size() >= 2 and int(api.split(".")[0]) == 0 and int(api.split(".")[1]) < 5:
			mod_warn("%s: api_version %s is older than 0.5 (pre-V-Slice mods are not supported, loading anyway)" % [n, api])
		mods.append(m)
		crumb("[Mods] found %s (%s, api %s)%s" % [n, m["title"], api, "" if m["enabled"] else " - disabled"])
	for m in mods:
		if m["enabled"]:
			_mod_load_queue.append(m)
	_mod_load_active = true
	return {"total_mods": mods.size(), "enabled_count": _mod_load_queue.size(), "root": root, "accessible": true}

## Phase 2 of incremental mod loading: indexes at most one mod per call, pausing early if budget_ms (>0) expires
## on a large mod. Returns {done, current, total, mod_id, mod_title, files, mod_done}.
func step_mod_load(budget_ms := 12) -> Dictionary:
	var total := _mod_load_queue.size()
	if not _mod_load_active or _mod_load_index >= total:
		return {"done": true, "current": total, "total": total, "mod_id": "", "mod_title": "", "files": _mod_files.size(), "mod_done": true}
	var t0 := Time.get_ticks_msec()
	var m: Dictionary = _mod_load_queue[_mod_load_index]
	if _mod_load_dir_stack.is_empty():
		_mod_load_dir_stack.append("")
		_mod_load_cur_files = 0
	while not _mod_load_dir_stack.is_empty():
		var rel: String = _mod_load_dir_stack.pop_back()
		_mod_load_cur_files += _index_mod_dir(m["id"], m["dir"], rel, _mod_load_dir_stack)
		if budget_ms > 0 and not _mod_load_dir_stack.is_empty() and Time.get_ticks_msec() - t0 >= budget_ms:
			return {"done": false, "current": _mod_load_index + 1, "total": total, "mod_id": m["id"], "mod_title": m["title"], "files": _mod_files.size(), "mod_done": false}
	m["files"] = _mod_load_cur_files
	_mod_load_index += 1
	var done := _mod_load_index >= total
	return {"done": done, "current": _mod_load_index, "total": total, "mod_id": m["id"], "mod_title": m["title"], "files": _mod_files.size(), "mod_done": true}

## Phase 3 of incremental mod loading: validates _merge targets, logs summary, clears caches and marks mods_loaded.
func finish_mod_load() -> void:
	if not _mod_load_active:
		return
	_mod_load_active = false
	_mod_load_queue.clear()
	_mod_load_dir_stack.clear()
	for k in _mod_merges.keys():
		if not _mod_files.has(k) and not ResourceLoader.exists(k) and not FileAccess.file_exists(k):
			mod_warn("_merge target does not exist: " + k)
	print("[Mods] root=%s mods=%d enabled=%s files=%d" % [_mod_load_root, mods.size(), str(enabled_mod_ids()), _mod_files.size()])
	crumb("[Mods] root=%s mods=%d enabled=%s files=%d" % [_mod_load_root, mods.size(), str(enabled_mod_ids()), _mod_files.size()])
	_clear_caches()
	mods_loaded = true
	var gml := get_node_or_null("/root/GdModLoader")
	if gml:
		gml.reload_all()

## Scans the mods root, reads _polymod_meta.json and builds the virtual file index of the enabled mods.
## Disabled ids come from Save ("mods"/"disabled"). Clears every asset/data/script cache.
func reload_mods() -> void:
	begin_mod_load()
	while _mod_load_active:
		if step_mod_load(0)["done"]:
			break
	finish_mod_load()

func _virtual(rel: String) -> String:
	var first := rel.get_slice("/", 0)
	if first in MOD_LIBRARIES:
		return ROOT + rel
	return ROOT + "preload/" + rel

func _index_mod_dir(id: String, abs_dir: String, rel: String, dir_stack: Array) -> int:
	var count := 0
	var da := DirAccess.open(abs_dir.path_join(rel) if rel != "" else abs_dir)
	if da == null:
		return 0
	da.include_hidden = false
	for f in da.get_files():
		if rel == "" and f.begins_with("_polymod_"):
			continue
		var r := f if rel == "" else rel + "/" + f
		var absf := abs_dir.path_join(r)
		if r.begins_with("_append/"):
			var v := _virtual(r.substr(8))
			if not _mod_appends.has(v): _mod_appends[v] = []
			_mod_appends[v].append(absf)
		elif r.begins_with("_merge/"):
			var v2 := _virtual(r.substr(7))
			if not _mod_merges.has(v2): _mod_merges[v2] = []
			_mod_merges[v2].append(absf)
		else:
			var v3 := _virtual(r)
			_mod_files[v3] = absf
			_mod_owner[v3] = id
			_mod_lower[v3.to_lower()] = v3
			if not _mod_files_by_mod.has(id):
				_mod_files_by_mod[id] = {}
				_mod_lower_by_mod[id] = {}
			_mod_files_by_mod[id][v3] = absf
			_mod_lower_by_mod[id][v3.to_lower()] = v3
		count += 1
	var subdirs := da.get_directories()
	for i in range(subdirs.size() - 1, -1, -1):
		var d: String = subdirs[i]
		dir_stack.append(d if rel == "" else rel + "/" + d)
	return count

## Virtual files the enabled mods add below a res:// directory (e.g. "res://assets/preload/data/songs/").
func mod_files_under(res_dir: String) -> Array:
	var out: Array = []
	if not res_dir.ends_with("/"):
		res_dir += "/"
	for k in _mod_files.keys():
		if (k as String).begins_with(res_dir):
			out.append(k)
	return out

## Sub-directory names the enabled mods add directly below res_dir.
func mod_dirs_under(res_dir: String) -> Array:
	var out: Array = []
	if not res_dir.ends_with("/"):
		res_dir += "/"
	for k in _mod_files.keys():
		var ks := k as String
		if ks.begins_with(res_dir):
			var rest := ks.substr(res_dir.length())
			if rest.contains("/"):
				var d := rest.get_slice("/", 0)
				if not out.has(d):
					out.append(d)
	return out

func is_mod_file(res_path: String) -> bool:
	return _mod_files.has(res_path)

func set_active_mod_priority(mod_ids: Array) -> void:
	var next: Array[String] = []
	for raw_id in mod_ids:
		var mid := str(raw_id).strip_edges()
		if mid != "" and _mod_files_by_mod.has(mid) and not next.has(mid):
			next.append(mid)
	active_mod_priority = next

func clear_active_mod_priority() -> void:
	active_mod_priority.clear()

func mod_has_file(mod_id: String, res_path: String) -> bool:
	var files: Dictionary = _mod_files_by_mod.get(mod_id, {})
	if files.is_empty():
		return false
	if files.has(res_path):
		return true
	var low_map: Dictionary = _mod_lower_by_mod.get(mod_id, {})
	return low_map.has(res_path.to_lower())

## Owning mod id for a virtual res:// path under global load order (ignoring active_mod_priority).
func global_mod_owner(res_path: String) -> String:
	if _mod_owner.has(res_path):
		return str(_mod_owner[res_path])
	var k: String = _mod_lower.get(res_path.to_lower(), "")
	if k != "" and not FileAccess.file_exists(res_path) and not ResourceLoader.exists(res_path):
		return str(_mod_owner.get(k, ""))
	return ""

## Owning mod id for a virtual res:// path under current resolution (respecting active_mod_priority).
func owner_mod_of(res_path: String) -> String:
	var r := _resolve_mod_entry(res_path)
	return str(r[1])

func mod_owner(res_path: String) -> String:
	return owner_mod_of(res_path)

## Finds which mod owns the playable character JSON for a stage character id (via data/players/*.json).
func player_mod_for_character(char_id: String) -> String:
	if char_id == "":
		return ""
	var direct := global_mod_owner(data("players/" + char_id + ".json"))
	if direct != "":
		return direct
	for k in mod_files_under(data("players")):
		var ks := k as String
		if not ks.ends_with(".json"):
			continue
		var pj = json(ks)
		if pj is Dictionary:
			for c in pj.get("ownedChars", []):
				if str(c) == char_id:
					var owner := global_mod_owner(ks)
					if owner != "":
						return owner
	return ""

## Computes contextual mod priority for a song/variation/playable character:
## [variation_mod, song_mod, player_mod] (deduplicated, non-empty).
func song_mod_priority(song_id: String, variation := "default", player_id := "", stage_player_char := "") -> Array[String]:
	var out: Array[String] = []
	var sdir := data("songs/" + song_id + "/")
	if variation != "" and variation != "default":
		for vp in [sdir + song_id + "-chart-" + variation + ".json", sdir + song_id + "-metadata-" + variation + ".json"]:
			var vm := global_mod_owner(vp)
			if vm != "" and not out.has(vm):
				out.append(vm)
	for bp in [sdir + song_id + "-chart.json", sdir + song_id + "-metadata.json", sdir + song_id + ".json"]:
		var bm := global_mod_owner(bp)
		if bm != "" and not out.has(bm):
			out.append(bm)
	if player_id != "":
		var pm := global_mod_owner(data("players/" + player_id + ".json"))
		if pm != "" and not out.has(pm):
			out.append(pm)
	if stage_player_char != "":
		var cm := player_mod_for_character(stage_player_char)
		if cm != "" and not out.has(cm):
			out.append(cm)
	return out

## Display name of the mod owning a (virtual res://) file, "Base Game" for built-in files.
func mod_label(res_path: String) -> String:
	var id := mod_owner(res_path)
	if id == "":
		return "Base Game"
	for m in mods:
		if str(m.get("id", "")) == id:
			var t := str(m.get("title", "")).strip_edges()
			return t if t == id or t == "" else "%s (%s)" % [t, id]
	return id

func _load_mod_audio(abs_path: String) -> AudioStream:
	var ext := abs_path.get_extension().to_lower()
	var s: AudioStream = null
	match ext:
		"ogg": s = AudioStreamOggVorbis.load_from_file(abs_path)
		"mp3": s = AudioStreamMP3.load_from_file(abs_path)
		"wav": s = AudioStreamWAV.load_from_file(abs_path)
	if s == null:
		mod_warn("could not load audio " + abs_path)
	return s

func _patch_list(table: Dictionary, res_path: String) -> Array:
	if table.has(res_path):
		return table[res_path]
	var low := res_path.to_lower()
	for k in table.keys():
		if (k as String).to_lower() == low:
			return table[k]
	return []

func _apply_text_patches(res_path: String, txt: String) -> String:
	for a in _patch_list(_mod_appends, res_path):
		txt += "\n" + FileAccess.get_file_as_string(a)
	var merges := _patch_list(_mod_merges, res_path)
	if not merges.is_empty() and res_path.to_lower().ends_with(".json"):
		var base = JSON.parse_string(txt)
		if base != null:
			for mpath in merges:
				var mtxt := FileAccess.get_file_as_string(mpath)
				if mtxt.length() > 0 and mtxt.unicode_at(0) == 0xFEFF:
					mtxt = mtxt.substr(1)
				var patch = JSON.parse_string(mtxt)
				if patch is Array:
					base = _json_patch(base, patch, mpath)
				elif patch is Dictionary and base is Dictionary:
					_deep_merge(base, patch)
				else:
					mod_warn("unsupported _merge file " + mpath)
			txt = JSON.stringify(base)
	return txt

static func _deep_merge(dst: Dictionary, src: Dictionary) -> void:
	for k in src.keys():
		if dst.get(k) is Dictionary and src[k] is Dictionary:
			_deep_merge(dst[k], src[k])
		elif dst.get(k) is Array and src[k] is Array:
			var arr: Array = dst[k]
			for item in src[k]:
				if not arr.has(item):
					arr.append(item)
		else:
			dst[k] = src[k]

## Minimal RFC 6902 (add / replace / remove) with JSON-Pointer paths, as used by Polymod's _merge.
func _json_patch(doc, ops: Array, src: String):
	for op in ops:
		if not (op is Dictionary):
			continue
		var path := str(op.get("path", ""))
		var parts: Array = []
		for p in path.split("/", false):
			parts.append(p.replace("~1", "/").replace("~0", "~"))
		if parts.is_empty():
			if str(op.get("op")) in ["add", "replace"]:
				doc = op.get("value")
			continue
		var op_kind := str(op.get("op", ""))
		var parent = doc
		for i in parts.size() - 1:
			var key = parts[i]
			if parent is Array:
				parent = parent[int(key)] if int(key) < parent.size() else null
			elif parent is Dictionary:
				if not parent.has(key) and op_kind == "add" and i == parts.size() - 2 and parts[parts.size() - 1] == "-":
					parent[key] = []
				parent = parent.get(key)
			if parent == null:
				break
		if parent == null:
			mod_warn("%s: _merge path not found %s" % [src.get_file(), path])
			continue
		var last: String = parts[parts.size() - 1]
		match str(op.get("op", "")):
			"add":
				if parent is Array:
					if last == "-": parent.append(op.get("value"))
					else: parent.insert(int(last), op.get("value"))
				else: parent[last] = op.get("value")
			"replace":
				if parent is Array: parent[int(last)] = op.get("value")
				else: parent[last] = op.get("value")
			"remove":
				if parent is Array: parent.remove_at(int(last))
				else: parent.erase(last)
			var other:
				mod_warn("%s: _merge op '%s' not supported" % [src.get_file(), other])
	return doc


## Menu background & music picker helpers (base resources + per-mod overrides/additions).
const MENU_BG_EXTS := [".png", ".jpg", ".jpeg", ".webp", ".astc"]
const MENU_MUSIC_EXTS := [".ogg", ".mp3", ".wav"]

func is_mod_enabled(mod_id: String) -> bool:
	for m in mods:
		if str(m.get("id", "")) == mod_id:
			return bool(m.get("enabled", false))
	return false

func mod_display_title(mod_id: String) -> String:
	return _mod_display_title(mod_id)

func _mod_display_title(mod_id: String) -> String:
	for m in mods:
		if str(m.get("id", "")) == mod_id:
			var t := str(m.get("title", "")).strip_edges()
			return t if t != "" else mod_id
	return mod_id

static func _truncate_label(text: String, max_len := 46) -> String:
	if text.length() <= max_len:
		return text
	return text.substr(0, max_len - 3).strip_edges() + "..."

func _lookup_mod_file(mod_id: String, vpath: String) -> String:
	var m_files: Dictionary = _mod_files_by_mod.get(mod_id, {})
	if m_files.has(vpath):
		return m_files[vpath]
	var m_low: Dictionary = _mod_lower_by_mod.get(mod_id, {})
	var k: String = m_low.get(vpath.to_lower(), "")
	return m_files[k] if k != "" and m_files.has(k) else ""

func _scan_res_files(res_dir: String, exts: Array, recursive := false, seen: Dictionary = {}) -> Array[String]:
	var out: Array[String] = []
	var da := DirAccess.open(res_dir)
	if da == null:
		return out
	da.list_dir_begin()
	var f := da.get_next()
	while f != "":
		if not f.begins_with("."):
			if da.current_is_dir():
				if recursive:
					for sub in _scan_res_files(res_dir.path_join(f), exts, true, seen):
						out.append(sub)
			elif not f.ends_with(".uid"):
				var clean := f.trim_suffix(".import").trim_suffix(".remap")
				var ext := "." + clean.get_extension().to_lower()
				if ext in exts:
					var full := res_dir.path_join(clean)
					if not seen.has(full) and ResourceLoader.exists(full):
						seen[full] = true
						out.append(full)
		f = da.get_next()
	da.list_dir_end()
	out.sort()
	return out

const MENU_BG_ATLAS_EXTS := [".xml", ".json", ".txt", ".atlas"]
const MENU_BG_SCAN_DIRS := ["menus", "menu", "mainmenu", "main_menu", "bg", "bgs", "background", "backgrounds", "menubackgrounds", "menu_backgrounds"]
const MENU_BG_SKIP_DIRS := ["characters", "character", "icons", "notes", "note", "stages", "stage", "weeb", "dialogue", "dialogues", "cutscenes"]
const MENU_BG_SKIP_FREEPLAY_DIRS := ["icons", "albumroll", "capsule", "freeplaycapsule", "freeplayselector"]
const MENU_BG_BAD_PREFIXES := ["stage", "logo", "alphabet", "cursor", "icon", "note", "strum", "healthbar", "health_bar", "combo", "sick", "good", "bad", "shit", "num", "ready", "set", "go", "fps", "touch", "pad", "button", "arrow", "splash", "holdcover", "digital_numbers", "digitalnumbers"]
const MENU_BG_BAD_CONTAINS := ["logo", "gradient", "vignette", "spotlight", "alphabet", "spritesheet", "spritemap", "atlas"]

## True for the classic menu background names (menuBG, menuBGBlue, menuBGMagenta, menu_bg_*, menuDesat...).
static func _is_standard_menu_bg_stem(stem_low: String) -> bool:
	return stem_low.begins_with("menubg") or stem_low.begins_with("menu_bg") or stem_low.begins_with("menudesat") or stem_low.begins_with("menu_desat")

static func _is_menu_bg_dir_name(dir_name: String) -> bool:
	var low := dir_name.to_lower()
	return low.begins_with("menubg") or low.begins_with("menu_bg") or low in MENU_BG_SCAN_DIRS

## Whether a folder below images/ may hold menu backgrounds (rel_dir is relative to images/, "" = images root).
static func _menu_bg_dir_allowed(rel_dir: String) -> bool:
	if rel_dir == "":
		return true
	var segs := rel_dir.to_lower().split("/", false)
	for s in segs:
		if s in MENU_BG_SKIP_DIRS:
			return false
	var first: String = segs[0]
	if _is_menu_bg_dir_name(first):
		return true
	if first == "freeplay":
		# Only images directly inside images/freeplay/ (freeplayBGweek1-bf etc.); nested folders hold
		# album art, backing cards, capsules and icons, which are not menu backgrounds.
		return segs.size() == 1
	if first == "ui":
		for s in segs:
			if s.begins_with("menu"):
				return true
		return false
	return false

static func _menu_bg_name_excluded(stem_low: String) -> bool:
	if _is_standard_menu_bg_stem(stem_low):
		return false
	for p in MENU_BG_BAD_PREFIXES:
		if stem_low.begins_with(p):
			return true
	for c in MENU_BG_BAD_CONTAINS:
		if stem_low.contains(c):
			return true
	return false

## Cheap name/folder filter for a candidate image path (virtual res:// path). Standard menuBG*/menuDesat*
## files are accepted anywhere below images/; other images only in images/ or menu/background folders.
static func _menu_bg_candidate(vpath: String) -> bool:
	var ext := "." + vpath.get_extension().to_lower()
	if not (ext in MENU_BG_EXTS):
		return false
	var idx := vpath.find("/images/")
	if idx < 0:
		return false
	var rel := vpath.substr(idx + 8)
	var stem := rel.get_file().get_basename().to_lower()
	if _is_standard_menu_bg_stem(stem):
		for s in rel.get_base_dir().to_lower().split("/", false):
			if s in MENU_BG_SKIP_DIRS:
				return false
		return true
	if not _menu_bg_dir_allowed(rel.get_base_dir()):
		return false
	return not _menu_bg_name_excluded(stem)

static func _be16(b: PackedByteArray, o: int) -> int:
	return (int(b[o]) << 8) | int(b[o + 1])

static func _be32(b: PackedByteArray, o: int) -> int:
	return (int(b[o]) << 24) | (int(b[o + 1]) << 16) | (int(b[o + 2]) << 8) | int(b[o + 3])

static func _le24(b: PackedByteArray, o: int) -> int:
	return int(b[o]) | (int(b[o + 1]) << 8) | (int(b[o + 2]) << 16)

## Image size from the file header only (PNG IHDR, ASTC header, WebP VP8/VP8L/VP8X, JPEG SOF).
## Never decodes pixels, so scanning a big modpack costs no VRAM/RAM. Returns Vector2i(-1, -1) if unknown.
static func _image_header_size(path: String) -> Vector2i:
	var unknown := Vector2i(-1, -1)
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return unknown
	var b := f.get_buffer(32)
	if b.size() < 16:
		return unknown
	# PNG
	if b[0] == 0x89 and b[1] == 0x50 and b[2] == 0x4E and b[3] == 0x47:
		if b.size() >= 24 and b[12] == 0x49 and b[13] == 0x48 and b[14] == 0x44 and b[15] == 0x52:
			return Vector2i(_be32(b, 16), _be32(b, 20))
		return unknown
	# ASTC
	if b[0] == 0x13 and b[1] == 0xAB and b[2] == 0xA1 and b[3] == 0x5C:
		return Vector2i(_le24(b, 7), _le24(b, 10))
	# WebP
	if b.size() >= 30 and b[0] == 0x52 and b[1] == 0x49 and b[2] == 0x46 and b[3] == 0x46 \
			and b[8] == 0x57 and b[9] == 0x45 and b[10] == 0x42 and b[11] == 0x50:
		var fourcc := char(b[12]) + char(b[13]) + char(b[14]) + char(b[15])
		if fourcc == "VP8X":
			return Vector2i(_le24(b, 24) + 1, _le24(b, 27) + 1)
		if fourcc == "VP8L":
			if b[20] != 0x2F:
				return unknown
			var bits := int(b[21]) | (int(b[22]) << 8) | (int(b[23]) << 16) | (int(b[24]) << 24)
			return Vector2i((bits & 0x3FFF) + 1, ((bits >> 14) & 0x3FFF) + 1)
		if fourcc == "VP8 ":
			return Vector2i((int(b[26]) | (int(b[27]) << 8)) & 0x3FFF, (int(b[28]) | (int(b[29]) << 8)) & 0x3FFF)
		return unknown
	# JPEG
	if b[0] == 0xFF and b[1] == 0xD8:
		f.seek(2)
		var guard := 0
		while guard < 4096 and f.get_position() + 4 <= f.get_length():
			guard += 1
			var m := f.get_8()
			if m != 0xFF:
				continue
			var marker := f.get_8()
			while marker == 0xFF and f.get_position() < f.get_length():
				marker = f.get_8()
			if marker == 0xD8 or marker == 0x01 or (marker >= 0xD0 and marker <= 0xD7):
				continue
			if marker == 0xDA or marker == 0xD9:
				return unknown
			var seg_len := (int(f.get_8()) << 8) | int(f.get_8())
			if seg_len < 2:
				return unknown
			var is_sof := marker >= 0xC0 and marker <= 0xCF and marker != 0xC4 and marker != 0xC8 and marker != 0xCC
			if is_sof:
				if seg_len < 7:
					return unknown
				f.get_8()
				var jh := (int(f.get_8()) << 8) | int(f.get_8())
				var jw := (int(f.get_8()) << 8) | int(f.get_8())
				return Vector2i(jw, jh)
			f.seek(f.get_position() + seg_len - 2)
		return unknown
	return unknown

## Full-size background check: >= 800x450 and a landscape-ish aspect (0.9 .. 3.0), so strips/gradients drop out.
static func _menu_bg_size_ok(sz: Vector2i) -> bool:
	if sz.x < 800 or sz.y < 450:
		return false
	var aspect := float(sz.x) / float(sz.y)
	return aspect >= 0.9 and aspect <= 3.0

func _base_has_atlas(res_path: String) -> bool:
	var stem_path := res_path.get_basename()
	for e in MENU_BG_ATLAS_EXTS:
		if FileAccess.file_exists(stem_path + e) or ResourceLoader.exists(stem_path + e):
			return true
	return false

func _mod_has_atlas(mod_id: String, vpath: String) -> bool:
	var stem_path := vpath.get_basename()
	for e in MENU_BG_ATLAS_EXTS:
		if _lookup_mod_file(mod_id, stem_path + e) != "":
			return true
	return false

## Collects menu background images of the base game: [{path, stem, rel}]
func _collect_base_menu_bgs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen := {}
	for lib in SEARCH_LIBS:
		var img_dir: String = ROOT + str(lib) + "/images"
		var stack: Array[String] = [""]
		while not stack.is_empty():
			var rel: String = stack.pop_back()
			var dir := img_dir.path_join(rel) if rel != "" else img_dir
			var da := DirAccess.open(dir)
			if da == null:
				continue
			for d in da.get_directories():
				if d.begins_with("."):
					continue
				var sub := d if rel == "" else rel + "/" + d
				var sub_low := sub.to_lower()
				# descend into allowed folders, and look for standard menuBG* files elsewhere (except skipped folders)
				var skip := false
				for s in sub_low.split("/", false):
					if s in MENU_BG_SKIP_DIRS:
						skip = true
				if skip:
					continue
				stack.append(sub)
			for fname in da.get_files():
				if fname.begins_with("."):
					continue
				var clean := fname.trim_suffix(".import").trim_suffix(".remap")
				var full := dir.path_join(clean)
				if seen.has(full):
					continue
				seen[full] = true
				if not _menu_bg_candidate(full):
					continue
				if not (FileAccess.file_exists(full) or ResourceLoader.exists(full)):
					continue
				var stem := clean.get_basename()
				if not _is_standard_menu_bg_stem(stem.to_lower()):
					if _base_has_atlas(full):
						continue
					if not FileAccess.file_exists(full):
						continue
					if not _menu_bg_size_ok(_image_header_size(full)):
						continue
				var rel_file := full.substr(img_dir.length() + 1)
				out.append({"path": full, "stem": stem, "rel": rel_file.get_basename()})
	return out

func _collect_mod_menu_bgs(mod_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var mod_map: Dictionary = _mod_files_by_mod.get(mod_id, {})
	if mod_map.is_empty():
		return out
	var dedup := {}  # lower(dir/stem) -> chosen vpath (prefer the non-.astc file, which Paths loads first)
	for vpath in mod_map.keys():
		var vp := str(vpath)
		if not _menu_bg_candidate(vp):
			continue
		var key: String = (vp.get_base_dir() + "/" + vp.get_file().get_basename()).to_lower()
		var is_astc: bool = vp.get_extension().to_lower() == "astc"
		if not dedup.has(key):
			dedup[key] = vp
		elif dedup[key].get_extension().to_lower() == "astc" and not is_astc:
			dedup[key] = vp
		elif is_astc:
			pass
		elif dedup[key].get_extension().to_lower() != "png" and vp.get_extension().to_lower() == "png":
			dedup[key] = vp
	for vp in dedup.values():
		var vps := str(vp)
		var stem := vps.get_file().get_basename()
		if not _is_standard_menu_bg_stem(stem.to_lower()):
			if _mod_has_atlas(mod_id, vps):
				continue
			var abs_path := str(mod_map.get(vps, ""))
			if abs_path == "" or not _menu_bg_size_ok(_image_header_size(abs_path)):
				continue
		var idx := vps.find("/images/")
		var rel := vps.substr(idx + 8).get_basename() if idx >= 0 else stem
		out.append({"path": vps, "stem": stem, "rel": rel})
	return out

static func _menu_bg_sort(a: Dictionary, b: Dictionary) -> bool:
	var sa := str(a["stem"]).to_lower()
	var sb := str(b["stem"]).to_lower()
	var pa := 0 if sa == "menubg" else (1 if _is_standard_menu_bg_stem(sa) else 2)
	var pb := 0 if sb == "menubg" else (1 if _is_standard_menu_bg_stem(sb) else 2)
	if pa != pb:
		return pa < pb
	return str(a["rel"]).naturalnocasecmp_to(str(b["rel"])) < 0

## "menus/skyBGPurple" -> "skyBGPurple"; keeps the folder when it disambiguates.
static func _menu_bg_pretty(rel: String) -> String:
	return rel.get_file()

func list_menu_backgrounds() -> Array[Dictionary]:
	ensure_mods_loaded()
	var result: Array[Dictionary] = [{"id": "default", "label": "Default"}]
	var base_list := _collect_base_menu_bgs()
	base_list.sort_custom(_menu_bg_sort)
	var base_stem_count := {}
	for e in base_list:
		var k := str(e["stem"]).to_lower()
		base_stem_count[k] = int(base_stem_count.get(k, 0)) + 1
	for e in base_list:
		var nm := _menu_bg_pretty(str(e["rel"]))
		if int(base_stem_count.get(str(e["stem"]).to_lower(), 0)) > 1:
			nm = str(e["rel"])
		result.append({"id": "base:" + str(e["path"]), "label": _truncate_label("Base Game — " + nm, 56)})
	for m in mods:
		if not bool(m.get("enabled", false)):
			continue
		var mod_id := str(m.get("id", ""))
		var mod_list := _collect_mod_menu_bgs(mod_id)
		if mod_list.is_empty():
			continue
		mod_list.sort_custom(_menu_bg_sort)
		var stem_count := {}
		for e in mod_list:
			var k := str(e["stem"]).to_lower()
			stem_count[k] = int(stem_count.get(k, 0)) + 1
		var mod_title := _mod_display_title(mod_id)
		for e in mod_list:
			var nm := _menu_bg_pretty(str(e["rel"]))
			if int(stem_count.get(str(e["stem"]).to_lower(), 0)) > 1:
				nm = str(e["rel"])
			result.append({
				"id": "mod:%s:%s" % [mod_id, str(e["path"])],
				"label": _truncate_label("%s — %s" % [mod_title, nm], 56),
			})
	return result

static func _is_menu_music_excluded(stem_low: String) -> bool:
	return stem_low.ends_with("-intro") or stem_low.begins_with("gameoverend")

func list_menu_music() -> Array[Dictionary]:
	ensure_mods_loaded()
	var result: Array[Dictionary] = [{"id": "default", "label": "Default"}]
	var base_seen := {}
	var base_paths: Array[String] = []
	for lib in SEARCH_LIBS:
		var mus_dir: String = ROOT + str(lib) + "/music"
		for p in _scan_res_files(mus_dir, MENU_MUSIC_EXTS, true, base_seen):
			var stem_low := p.get_file().get_basename().to_lower()
			if _is_menu_music_excluded(stem_low):
				continue
			base_paths.append(p)
	base_paths.sort_custom(func(a: String, b: String) -> bool:
		var sa := a.get_file().get_basename().to_lower()
		var sb := b.get_file().get_basename().to_lower()
		if sa == "freakymenu" and sb != "freakymenu": return true
		if sb == "freakymenu" and sa != "freakymenu": return false
		return a.naturalnocasecmp_to(b) < 0)
	for p in base_paths:
		var stem := p.get_file().get_basename()
		result.append({"id": "base:" + p, "label": _truncate_label("Base: " + stem, 46)})
	var ext_rank := {"ogg": 0, "mp3": 1, "wav": 2}
	for m in mods:
		if not bool(m.get("enabled", false)):
			continue
		var mod_id := str(m.get("id", ""))
		var mod_map: Dictionary = _mod_files_by_mod.get(mod_id, {})
		if mod_map.is_empty():
			continue
		var dedup := {}  # lower(dir/stem) -> chosen vpath
		for vpath in mod_map.keys():
			if not vpath.contains("/music/"):
				continue
			var ext_l: String = vpath.get_extension().to_lower()
			if not ext_rank.has(ext_l):
				continue
			var stem_low: String = vpath.get_file().get_basename().to_lower()
			if _is_menu_music_excluded(stem_low):
				continue
			var key: String = (vpath.get_base_dir() + "/" + stem_low).to_lower()
			if not dedup.has(key) or int(ext_rank[ext_l]) < int(ext_rank.get(dedup[key].get_extension().to_lower(), 99)):
				dedup[key] = vpath
		var mod_paths: Array[String] = []
		for vpath in dedup.values():
			mod_paths.append(vpath)
		mod_paths.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
		var mod_title := _mod_display_title(mod_id)
		for vpath in mod_paths:
			var stem := vpath.get_file().get_basename()
			result.append({
				"id": "mod:%s:%s" % [mod_id, vpath],
				"label": _truncate_label("%s (%s)" % [stem, mod_title], 46),
			})
	return result

func _load_texture_abs(abs_path: String) -> Texture2D:
	if abs_path == "":
		return null
	_used[abs_path] = _gen
	if _tex_cache.has(abs_path):
		return _tex_cache[abs_path]
	var t: Texture2D = null
	if abs_path.get_extension().to_lower() == "astc":
		var aimg := load_astc(abs_path)
		if aimg:
			t = ImageTexture.create_from_image(aimg)
	else:
		var img := Image.load_from_file(abs_path)
		if img:
			t = ImageTexture.create_from_image(img)
		else:
			mod_warn("could not decode image " + abs_path)
	if t != null:
		_tex_cache[abs_path] = t
	return t

func load_menu_bg_texture(choice_id: String) -> Texture2D:
	ensure_mods_loaded()
	if choice_id.begins_with("base:"):
		var res_path := choice_id.substr(5)
		var cache_key := "base:" + res_path
		_used[cache_key] = _gen
		if _tex_cache.has(cache_key):
			return _tex_cache[cache_key]
		if ResourceLoader.exists(res_path):
			var t: Texture2D = load(res_path)
			if t != null:
				_tex_cache[cache_key] = t
				return t
	elif choice_id.begins_with("mod:"):
		var rest := choice_id.substr(4)
		var sep := rest.find(":")
		if sep > 0:
			var mod_id := rest.substr(0, sep)
			var vpath := rest.substr(sep + 1)
			var abs_path := _lookup_mod_file(mod_id, vpath)
			if abs_path == "" and vpath.ends_with(".png"):
				abs_path = _lookup_mod_file(mod_id, vpath.get_basename() + ".astc")
			if abs_path != "":
				var t := _load_texture_abs(abs_path)
				if t != null:
					return t
	return texture(image("menuBG"))

static func _parse_music_metadata(data: Variant, default_bpm := 102.0) -> Dictionary:
	var bpm := default_bpm
	var loop := true
	var loop_start := 0.0
	if data is Dictionary:
		if data.has("looped"):
			loop = bool(data["looped"])
		if data.has("loopStart"):
			loop_start = maxf(0.0, float(data["loopStart"]))
		var tcs = data.get("timeChanges", [])
		if tcs is Array and not tcs.is_empty() and tcs[0] is Dictionary:
			var tc_bpm := float(tcs[0].get("bpm", 0.0))
			if tc_bpm > 0.0:
				bpm = tc_bpm
	return {"bpm": bpm, "loop": loop, "loop_start": loop_start}

func load_menu_music_stream(choice_id: String) -> Dictionary:
	ensure_mods_loaded()
	if choice_id.begins_with("base:"):
		var res_path := choice_id.substr(5)
		if ResourceLoader.exists(res_path):
			var cache_key := "base:" + res_path
			var s: AudioStream = _audio_cache.get(cache_key, null)
			if s == null:
				s = load(res_path)
				if s != null:
					_audio_cache[cache_key] = s
			if s != null:
				var meta_path := res_path.get_base_dir().path_join(res_path.get_file().get_basename() + "-metadata.json")
				var meta_data: Variant = null
				if FileAccess.file_exists(meta_path):
					meta_data = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
				var meta := _parse_music_metadata(meta_data, 102.0)
				return {
					"stream": s,
					"bpm": meta["bpm"],
					"loop": meta["loop"],
					"loop_start": meta["loop_start"],
					"id": choice_id,
					"res_path": res_path,
				}
	elif choice_id.begins_with("mod:"):
		var rest := choice_id.substr(4)
		var sep := rest.find(":")
		if sep > 0:
			var mod_id := rest.substr(0, sep)
			var vpath := rest.substr(sep + 1)
			var abs_path := _lookup_mod_file(mod_id, vpath)
			if abs_path != "":
				var s: AudioStream = _audio_cache.get(abs_path, null)
				if s == null:
					s = _load_mod_audio(abs_path)
					if s != null:
						_audio_cache[abs_path] = s
				if s != null:
					var meta_vpath := vpath.get_base_dir().path_join(vpath.get_file().get_basename() + "-metadata.json")
					var abs_meta := _lookup_mod_file(mod_id, meta_vpath)
					var meta_data: Variant = null
					if abs_meta != "" and FileAccess.file_exists(abs_meta):
						meta_data = JSON.parse_string(FileAccess.get_file_as_string(abs_meta))
					var meta := _parse_music_metadata(meta_data, 102.0)
					return {
						"stream": s,
						"bpm": meta["bpm"],
						"loop": meta["loop"],
						"loop_start": meta["loop_start"],
						"id": choice_id,
						"res_path": vpath,
					}
	var def_path := music("freakyMenu/freakyMenu")
	var def_stream := audio(def_path)
	var def_meta_path := def_path.get_base_dir().path_join("freakyMenu-metadata.json")
	var def_meta_data: Variant = json(def_meta_path) if exists(def_meta_path) else null
	var def_meta := _parse_music_metadata(def_meta_data, 102.0)
	return {
		"stream": def_stream,
		"bpm": def_meta["bpm"],
		"loop": def_meta["loop"],
		"loop_start": def_meta["loop_start"],
		"id": "default:" + real_path(def_path),
		"res_path": def_path,
	}


func _load_base_texture(res_path: String) -> Texture2D:
	if res_path == "":
		return null
	var cache_key := "base:" + res_path
	_used[cache_key] = _gen
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key]
	if ResourceLoader.exists(res_path):
		var t: Texture2D = load(res_path)
		if t != null:
			_tex_cache[cache_key] = t
			return t
	return null

func _find_mod_magenta_in_dir(mod_id: String, dir_vpath: String, stem_base: String) -> String:
	var candidates: Array[String] = []
	if stem_base != "" and stem_base.to_lower() != "menubg":
		candidates.append(stem_base + "Magenta")
		candidates.append(stem_base + "_magenta")
	candidates.append("menuBGMagenta")
	candidates.append("menubgmagenta")
	candidates.append("menu_bg_magenta")
	for c in candidates:
		for ext in MENU_BG_EXTS:
			var p := _lookup_mod_file(mod_id, dir_vpath.path_join(c + ext))
			if p != "":
				return p
	return ""

## Loads a matching confirm/magenta variant for the selected Main Menu background, or null if none exists
## (in which case MainMenuState flashes a magenta-tinted version of the selected background itself).
func load_menu_bg_magenta_texture(choice_id: String) -> Texture2D:
	ensure_mods_loaded()
	if choice_id.begins_with("base:"):
		var res_path := choice_id.substr(5)
		var stem_low := res_path.get_file().get_basename().to_lower()
		if stem_low == "menubg":
			var mag_res := res_path.get_base_dir().path_join("menuBGMagenta.png")
			return _load_base_texture(mag_res)
		# Custom background: use a "<stem>Magenta" sibling if the base game ships one.
		if not stem_low.ends_with("magenta"):
			for suffix in ["Magenta", "_magenta", "-magenta"]:
				for ext in [".png", ".jpg", ".jpeg", ".webp"]:
					var sib: String = res_path.get_base_dir().path_join(res_path.get_file().get_basename() + suffix + ext)
					var t := _load_base_texture(sib)
					if t != null:
						return t
		return null
	elif choice_id.begins_with("mod:"):
		var rest := choice_id.substr(4)
		var sep := rest.find(":")
		if sep > 0:
			var mod_id := rest.substr(0, sep)
			if not is_mod_enabled(mod_id):
				return load_menu_bg_magenta_texture("default")
			var vpath := rest.substr(sep + 1)
			var stem := vpath.get_file().get_basename()
			var stem_low := stem.to_lower()
			if stem_low == "menubg" or stem_low == "menu_bg":
				var abs_mag := _find_mod_magenta_in_dir(mod_id, vpath.get_base_dir(), stem)
				if abs_mag != "":
					return _load_texture_abs(abs_mag)
			elif not stem_low.ends_with("magenta"):
				# Custom background: only a matching "<stem>Magenta" sibling counts; otherwise MainMenuState
				# flashes a magenta-tinted copy of the selected background itself.
				for suffix in ["Magenta", "_magenta", "-magenta"]:
					for ext in MENU_BG_EXTS:
						var sib := _lookup_mod_file(mod_id, vpath.get_base_dir().path_join(stem + suffix + ext))
						if sib != "":
							var t := _load_texture_abs(sib)
							if t != null:
								return t
		return null
	# Default ("default" or fallback): match whichever source owns menuBG
	var bg_res := image("menuBG")
	var bg_owner := mod_owner(bg_res)
	if bg_owner != "":
		var abs_mag := _find_mod_magenta_in_dir(bg_owner, bg_res.get_base_dir(), "menuBG")
		if abs_mag != "":
			return _load_texture_abs(abs_mag)
		return null
	var base_mag := bg_res.get_base_dir().path_join("menuBGMagenta.png")
	return _load_base_texture(base_mag)

static func _is_title_asset_dir(rel_dir: String) -> bool:
	if rel_dir == "":
		return true
	var low := rel_dir.to_lower()
	return low == "title" or low == "titlescreen" or low == "intro"

static func _is_title_logo_path(vpath: String) -> bool:
	var ext := "." + vpath.get_extension().to_lower()
	if not (ext in MENU_BG_EXTS):
		return false
	var idx := vpath.find("/images/")
	if idx < 0:
		return false
	var rel_dir := vpath.substr(idx + 8).get_base_dir()
	if not _is_title_asset_dir(rel_dir):
		return false
	var stem := vpath.get_file().get_basename().to_lower()
	return stem == "logobumpin" or stem == "logo" or stem == "titlelogo" or stem == "title_logo" \
		or stem.begins_with("logobumpin") or stem.begins_with("titlelogo") or stem.begins_with("title_logo")

static func _is_title_character_path(vpath: String) -> bool:
	var ext := "." + vpath.get_extension().to_lower()
	if not (ext in MENU_BG_EXTS):
		return false
	var idx := vpath.find("/images/")
	if idx < 0:
		return false
	var rel_dir := vpath.substr(idx + 8).get_base_dir()
	if not _is_title_asset_dir(rel_dir):
		return false
	var stem := vpath.get_file().get_basename().to_lower()
	return stem == "gfdancetitle" or stem == "gfdance" or stem == "titlechar" or stem == "title_char" \
		or stem == "titlecharacter" or stem == "title_character" \
		or stem.begins_with("gfdancetitle") or stem.begins_with("titlechar") or stem.begins_with("title_char")

func _list_title_assets(is_logo: bool) -> Array[Dictionary]:
	ensure_mods_loaded()
	var result: Array[Dictionary] = [{"id": "default", "label": "Auto (Default)"}]
	var default_stem := "logobumpin" if is_logo else "gfdancetitle"
	var base_seen := {}
	var base_paths: Array[String] = []
	for lib in SEARCH_LIBS:
		var img_dir: String = ROOT + str(lib) + "/images"
		for p in _scan_res_files(img_dir, [".png", ".jpg", ".jpeg", ".webp"], false, base_seen):
			if (is_logo and _is_title_logo_path(p)) or (not is_logo and _is_title_character_path(p)):
				base_paths.append(p)
		for sub in ["title", "titlescreen", "intro"]:
			for p in _scan_res_files(img_dir.path_join(sub), [".png", ".jpg", ".jpeg", ".webp"], false, base_seen):
				if (is_logo and _is_title_logo_path(p)) or (not is_logo and _is_title_character_path(p)):
					base_paths.append(p)
	base_paths.sort_custom(func(a: String, b: String) -> bool:
		var sa := a.get_file().get_basename().to_lower()
		var sb := b.get_file().get_basename().to_lower()
		if sa == default_stem and sb != default_stem: return true
		if sb == default_stem and sa != default_stem: return false
		return a.naturalnocasecmp_to(b) < 0)
	for p in base_paths:
		var stem := p.get_file().get_basename()
		var lbl := "Base Game" if stem.to_lower() == default_stem else _truncate_label("Base: " + stem, 46)
		result.append({"id": "base:" + p, "label": lbl})
	for m in mods:
		if not bool(m.get("enabled", false)):
			continue
		var mod_id := str(m.get("id", ""))
		var mod_map: Dictionary = _mod_files_by_mod.get(mod_id, {})
		if mod_map.is_empty():
			continue
		var dedup := {}
		for vpath in mod_map.keys():
			if is_logo and not _is_title_logo_path(vpath):
				continue
			if not is_logo and not _is_title_character_path(vpath):
				continue
			var key: String = (vpath.get_base_dir() + "/" + vpath.get_file().get_basename()).to_lower()
			var is_astc: bool = vpath.get_extension().to_lower() == "astc"
			if not dedup.has(key) or (dedup[key].get_extension().to_lower() == "astc" and not is_astc):
				dedup[key] = vpath
		var mod_paths: Array[String] = []
		for vpath in dedup.values():
			mod_paths.append(vpath)
		mod_paths.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
		var mod_title := _mod_display_title(mod_id)
		for vpath in mod_paths:
			var stem := vpath.get_file().get_basename()
			result.append({
				"id": "mod:%s:%s" % [mod_id, vpath],
				"label": _truncate_label("%s (%s)" % [stem, mod_title], 46),
			})
	return result

func list_title_logos() -> Array[Dictionary]:
	return _list_title_assets(true)

func list_title_characters() -> Array[Dictionary]:
	return _list_title_assets(false)

func _load_title_asset(choice_id: String, default_name: String) -> Dictionary:
	ensure_mods_loaded()
	if choice_id.begins_with("base:"):
		var res_path := choice_id.substr(5)
		var t := _load_base_texture(res_path)
		if t != null:
			var xml_res := res_path.get_basename() + ".xml"
			if FileAccess.file_exists(xml_res):
				var xml_text := FileAccess.get_file_as_string(xml_res)
				if xml_text != "":
					return {"kind": "sparrow", "tex": t, "xml": xml_text, "key": "base:" + res_path + "|" + xml_res}
			return {"kind": "image", "tex": t}
	elif choice_id.begins_with("mod:"):
		var rest := choice_id.substr(4)
		var sep := rest.find(":")
		if sep > 0:
			var mod_id := rest.substr(0, sep)
			if is_mod_enabled(mod_id):
				var vpath := rest.substr(sep + 1)
				var abs_path := _lookup_mod_file(mod_id, vpath)
				if abs_path == "" and vpath.ends_with(".png"):
					abs_path = _lookup_mod_file(mod_id, vpath.get_basename() + ".astc")
				if abs_path != "":
					var t := _load_texture_abs(abs_path)
					if t != null:
						var abs_xml := _lookup_mod_file(mod_id, vpath.get_basename() + ".xml")
						if abs_xml != "" and FileAccess.file_exists(abs_xml):
							var xml_text := FileAccess.get_file_as_string(abs_xml)
							if xml_text != "":
								return {"kind": "sparrow", "tex": t, "xml": xml_text, "key": abs_path + "|" + abs_xml}
						return {"kind": "image", "tex": t}
	# Auto (Default) or safe fallback if chosen mod was disabled/removed
	var png_res := image(default_name, ".png")
	var xml_res := image(default_name, ".xml")
	var def_t := texture(png_res)
	var png_owner := mod_owner(png_res)
	var xml_owner := mod_owner(xml_res) if exists(xml_res) else ""
	var def_xml := read_text(xml_res) if (exists(xml_res) and png_owner == xml_owner) else ""
	if def_t != null and def_xml != "":
		return {"kind": "sparrow", "tex": def_t, "xml": def_xml, "key": texture_cache_key(png_res) + "|" + real_path(xml_res)}
	return {"kind": "image", "tex": def_t}

func load_title_logo(choice_id: String) -> Dictionary:
	return _load_title_asset(choice_id, "logoBumpin")

func load_title_character(choice_id: String) -> Dictionary:
	return _load_title_asset(choice_id, "gfDanceTitle")

func _clear_caches() -> void:
	_tex_cache.clear()
	_json_cache.clear()
	_audio_cache.clear()
	_used.clear()
	for cls in [LevelData, SongRegistry, CharacterData, StageData, NoteStyle, SparrowAtlas, AnimateAtlas]:
		cls._cache.clear()
	HxBridge.reset()
	HxApi.sweep_orphan_nodes()

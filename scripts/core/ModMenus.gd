class_name ModMenus
extends RefCounted
## Mod custom menus (main menu / pause menu): detection of mods that provide one, and the
## "a mod offers a custom menu" prompt bookkeeping.
##
## Both mod menus are OFF by default (vanilla menus). When an enabled mod ships a custom menu and the
## matching option is off, the vanilla menu shows an offer (Use Mod Menu / Keep Vanilla) until the
## player picks one. The dismissal is remembered per set of enabled mods that provide that menu, so a
## newly added mod with a custom menu offers again.

static var _cache := {}
static var _cache_key := ""

static func _enabled_key() -> String:
	Paths.ensure_mods_loaded()
	var ids: Array = Paths.enabled_mod_ids()
	ids.sort()
	return ",".join(PackedStringArray(ids.map(func(i): return str(i))))

## Mod script files (enabled mods only), as absolute paths.
static func _mod_script_files() -> Array:
	HxBridge.load_all()
	var out: Array = []
	for name in HxBridge.class_index.keys():
		var p := str(HxBridge.class_index[name].get("path", ""))
		if p != "" and Paths.is_mod_file(p) and not out.has(p):
			out.append(p)
	return out

static func _scan() -> void:
	var key := _enabled_key()
	if key == _cache_key and not _cache.is_empty():
		return
	_cache_key = key
	var main_mods := {}
	var pause_mods := {}
	for p in _mod_script_files():
		var src := FileAccess.get_file_as_string(Paths.real_path(p))
		if src == "":
			continue
		var mod_id := _mod_of(p)
		# Custom main menu: a mod script that hooks MainMenuState (module onStateChangeEnd, scripted state...).
		if src.contains("MainMenuState") and (src.contains("onStateChangeEnd") or src.contains("onCreate") or src.contains("extends MainMenuState") or src.contains("extends ScriptedMainMenuState")):
			main_mods[mod_id] = true
		# Custom pause menu: a song/module onPause that opens its own substate, or a scripted pause substate.
		var opens_sub := src.contains("openSubState") or src.contains("ScriptedMusicBeatSubState") or src.contains("ScriptedFlxSubState")
		if (src.contains("onPause") and opens_sub) or src.contains("extends MusicBeatSubState") or src.contains("extends ScriptedMusicBeatSubState"):
			pause_mods[mod_id] = true
	_cache = {"main": main_mods.keys(), "pause": pause_mods.keys()}

static func _mod_of(p: String) -> String:
	var r: Array = Paths._resolve_mod_entry(p)
	return str(r[1]) if str(r[1]) != "" else p.get_base_dir()

static func custom_main_menu_mods() -> Array:
	_scan()
	return _cache.get("main", [])

static func custom_pause_menu_mods() -> Array:
	_scan()
	return _cache.get("pause", [])

static func has_custom_main_menu() -> bool:
	return not custom_main_menu_mods().is_empty()

static func has_custom_pause_menu() -> bool:
	return not custom_pause_menu_mods().is_empty()

static func _signature(mods: Array) -> String:
	var ids := mods.duplicate()
	ids.sort()
	return ",".join(PackedStringArray(ids.map(func(i): return str(i))))

static func main_signature() -> String:
	return _signature(custom_main_menu_mods())

static func pause_signature() -> String:
	return _signature(custom_pause_menu_mods())

## Whether the vanilla Main Menu should offer the mod's custom main menu.
static func offer_main_menu() -> bool:
	if Save.mod_main_menu or not has_custom_main_menu():
		return false
	return Save.mod_main_menu_dismissed != main_signature()

## Whether the vanilla Pause menu should offer the mod's custom pause menu.
static func offer_pause_menu() -> bool:
	if Save.mod_pause_menu or not has_custom_pause_menu():
		return false
	return Save.mod_pause_menu_dismissed != pause_signature()

static func accept_main_menu() -> void:
	Save.mod_main_menu = true
	Save.save_settings()

static func dismiss_main_menu() -> void:
	Save.mod_main_menu_dismissed = main_signature()
	Save.save_settings()

static func accept_pause_menu() -> void:
	Save.mod_pause_menu = true
	Save.save_settings()

static func dismiss_pause_menu() -> void:
	Save.mod_pause_menu_dismissed = pause_signature()
	Save.save_settings()

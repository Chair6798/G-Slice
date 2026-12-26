extends Node
## Settings + highscores (user://save.cfg). Also registers input actions.

const PATH := "user://save.cfg"
var cfg := ConfigFile.new()

# Settings (mirrors a subset of V-Slice Preferences / mobile options)
var controls_scheme := "Arrows"   # "Arrows" (V-Slice mobile default) or "Four Lanes"
var downscroll := false
var ghost_tapping := true
## Audio offset (ms): how much later the sound is heard than the engine mixes it. Notes, judgements and
## menu beat animations are shifted by this. Godot's Android OpenSL driver is fixed at 44.1 kHz with
## 2x1024-frame buffers and reports no output latency (get_output_latency() == 0), so on Android the
## whole output path (Godot queue + AudioFlinger resampling/mixer + device) is otherwise uncompensated.
const DEFAULT_AUDIO_OFFSET_ANDROID := 100.0
var audio_offset_ms := 0.0
var show_hitbox_hints := true
var flashing_lights := true
var subtitles := true
var extended_freeplay := false
var camera_zoom_bop := true
var force_touch_controls := false
## Vibration (V-Slice "Haptics"): on/off + strength in % (scales amplitude and duration, see Haptics.gd).
var haptics := true
var haptics_strength := 70.0
## Split strumline (Round 14 F): the player's arrows centred, left pair / right pair pulled apart by split_gap px.
var split_strumline := false
var split_gap := 120.0
var menu_bg := "default"
var menu_music := "default"
var title_logo := "default"
var title_character := "default"
var show_fps := false
## Mod custom menus: off by default (vanilla menus). When off and an enabled mod provides a custom
## menu, the vanilla menu offers it once (see ModMenus / ModMenuOffer).
var mod_main_menu := false
var mod_pause_menu := false
var mod_main_menu_dismissed := ""
var mod_pause_menu_dismissed := ""
## CoolHUD 2 (v2.0.4, native): master switch + the mod's own options (same keys as its FlxSave).
var coolhud := true
const COOLHUD_DEFAULTS := {"c2_showHits": true, "c2_mergeMisses": false, "c2_mergeBadShit": false,
	"c2_showComboLine": true, "c2_showBreaks": true, "c2_showCurCombo": true, "c2_showBestCombo": true,
	"c2_showComboList": true, "c2_errorFlash": true, "c2_ghostAcc": false, "classicHolds": false,
	"centeredNotes": false, "tgtScroll": false}
var coolhud_opts := COOLHUD_DEFAULTS.duplicate()

func ch(key: String) -> bool:
	return bool(coolhud_opts.get(key, COOLHUD_DEFAULTS.get(key, false)))

func _ready() -> void:
	_register_inputs()
	audio_offset_ms = DEFAULT_AUDIO_OFFSET_ANDROID if OS.get_name() == "Android" else 0.0
	haptics = true  # on by default (on Android; on PC there is nothing to vibrate)
	if cfg.load(PATH) == OK:
		controls_scheme = cfg.get_value("settings", "controls_scheme", controls_scheme)
		downscroll = cfg.get_value("settings", "downscroll", downscroll)
		ghost_tapping = cfg.get_value("settings", "ghost_tapping", ghost_tapping)
		audio_offset_ms = float(cfg.get_value("settings", "audio_offset_ms", audio_offset_ms))
		show_hitbox_hints = cfg.get_value("settings", "show_hitbox_hints", show_hitbox_hints)
		flashing_lights = cfg.get_value("settings", "flashing_lights", flashing_lights)
		subtitles = bool(cfg.get_value("settings", "subtitles", subtitles))
		extended_freeplay = bool(cfg.get_value("settings", "extended_freeplay", extended_freeplay))
		camera_zoom_bop = cfg.get_value("settings", "camera_zoom_bop", camera_zoom_bop)
		force_touch_controls = cfg.get_value("settings", "force_touch_controls", force_touch_controls)
		haptics = bool(cfg.get_value("settings", "haptics", haptics))
		haptics_strength = clampf(float(cfg.get_value("settings", "haptics_strength", haptics_strength)), 10.0, 100.0)
		split_strumline = bool(cfg.get_value("settings", "split_strumline", split_strumline))
		split_gap = clampf(float(cfg.get_value("settings", "split_gap", split_gap)), 0.0, 400.0)
		menu_bg = str(cfg.get_value("settings", "menu_bg", menu_bg))
		menu_music = str(cfg.get_value("settings", "menu_music", menu_music))
		title_logo = str(cfg.get_value("settings", "title_logo", title_logo))
		title_character = str(cfg.get_value("settings", "title_character", title_character))
		show_fps = bool(cfg.get_value("settings", "show_fps", show_fps))
		mod_main_menu = bool(cfg.get_value("settings", "mod_main_menu", mod_main_menu))
		mod_pause_menu = bool(cfg.get_value("settings", "mod_pause_menu", mod_pause_menu))
		mod_main_menu_dismissed = str(cfg.get_value("settings", "mod_main_menu_dismissed", mod_main_menu_dismissed))
		mod_pause_menu_dismissed = str(cfg.get_value("settings", "mod_pause_menu_dismissed", mod_pause_menu_dismissed))
		coolhud = bool(cfg.get_value("coolhud", "enabled", coolhud))
		for k in COOLHUD_DEFAULTS:
			coolhud_opts[k] = bool(cfg.get_value("coolhud", k, COOLHUD_DEFAULTS[k]))
	# Mod scanning/indexing is deferred to BootState (or Paths.ensure_mods_loaded() for direct CLI launches)
	# so autoload _ready() finishes immediately and the boot splash does not freeze on large mod packs.

## Polymod prototype: mods are enabled unless listed here (by folder name).
func set_mod_enabled(mod_id: String, on: bool) -> void:
	var dis: Array = cfg.get_value("mods", "disabled", [])
	if on:
		dis.erase(mod_id)
	elif not dis.has(mod_id):
		dis.append(mod_id)
	cfg.set_value("mods", "disabled", dis)
	cfg.save(PATH)

func save_settings() -> void:
	cfg.set_value("settings", "controls_scheme", controls_scheme)
	cfg.set_value("settings", "downscroll", downscroll)
	cfg.set_value("settings", "ghost_tapping", ghost_tapping)
	cfg.set_value("settings", "audio_offset_ms", audio_offset_ms)
	cfg.set_value("settings", "show_hitbox_hints", show_hitbox_hints)
	cfg.set_value("settings", "flashing_lights", flashing_lights)
	cfg.set_value("settings", "subtitles", subtitles)
	cfg.set_value("settings", "extended_freeplay", extended_freeplay)
	cfg.set_value("settings", "camera_zoom_bop", camera_zoom_bop)
	cfg.set_value("settings", "force_touch_controls", force_touch_controls)
	cfg.set_value("settings", "haptics", haptics)
	cfg.set_value("settings", "haptics_strength", haptics_strength)
	cfg.set_value("settings", "split_strumline", split_strumline)
	cfg.set_value("settings", "split_gap", split_gap)
	cfg.set_value("settings", "menu_bg", menu_bg)
	cfg.set_value("settings", "menu_music", menu_music)
	cfg.set_value("settings", "title_logo", title_logo)
	cfg.set_value("settings", "title_character", title_character)
	cfg.set_value("settings", "show_fps", show_fps)
	cfg.set_value("settings", "mod_main_menu", mod_main_menu)
	cfg.set_value("settings", "mod_pause_menu", mod_pause_menu)
	cfg.set_value("settings", "mod_main_menu_dismissed", mod_main_menu_dismissed)
	cfg.set_value("settings", "mod_pause_menu_dismissed", mod_pause_menu_dismissed)
	cfg.set_value("coolhud", "enabled", coolhud)
	for k in COOLHUD_DEFAULTS:
		cfg.set_value("coolhud", k, ch(k))
	cfg.save(PATH)

static func _song_key(id: String, diff: String, variation: String = "default") -> String:
	if variation == "" or variation == "default":
		return id + ":" + diff
	return id + ":" + diff + ":" + variation

func get_song_score(song_id: String, diff: String, variation: String = "default") -> int:
	return cfg.get_value("songs", _song_key(song_id, diff, variation), 0)

func set_song_score(song_id: String, diff: String, score: int, variation: String = "default") -> void:
	if score > get_song_score(song_id, diff, variation):
		cfg.set_value("songs", _song_key(song_id, diff, variation), score)
		cfg.save(PATH)

## V-Slice SaveScoreData.tallies: keep the best result (by completion) per song+difficulty+variation key.
func get_song_tallies(song_id: String, diff: String, variation: String = "default") -> Dictionary:
	return cfg.get_value("tallies", _song_key(song_id, diff, variation), {})

func set_song_tallies(song_id: String, diff: String, t: Dictionary, variation: String = "default") -> void:
	if int(t.get("total", 0)) <= 0:
		return
	var old := get_song_tallies(song_id, diff, variation)
	if old.is_empty() or tally_completion(t) >= tally_completion(old):
		cfg.set_value("tallies", _song_key(song_id, diff, variation), t.duplicate())
		cfg.save(PATH)

## Scoring.tallyCompletion: (sick + good - missed) / totalNotes, clamped 0..1
static func tally_completion(t: Dictionary) -> float:
	var total := float(t.get("total", 0))
	if total <= 0:
		return 0.0
	return clampf((float(t.get("sick", 0)) + float(t.get("good", 0)) - float(t.get("missed", 0))) / total, 0.0, 1.0)

## Scoring.calculateRank -> "PERFECT_GOLD"/"PERFECT"/"EXCELLENT"/"GREAT"/"GOOD"/"SHIT" or "" (not played)
func get_song_rank(song_id: String, diff: String, variation: String = "default") -> String:
	var t := get_song_tallies(song_id, diff, variation)
	if int(t.get("total", 0)) <= 0:
		return ""
	if int(t.get("sick", 0)) == int(t["total"]):
		return "PERFECT_GOLD"
	var c := tally_completion(t)
	if c >= 1.0: return "PERFECT"
	if c >= 0.9: return "EXCELLENT"
	if c >= 0.8: return "GREAT"
	if c >= 0.6: return "GOOD"
	return "SHIT"

func is_favorite(song_id: String) -> bool:
	return bool(cfg.get_value("favorites", song_id, false))

func set_favorite(song_id: String, fav: bool) -> void:
	if fav:
		cfg.set_value("favorites", song_id, true)
	elif cfg.has_section_key("favorites", song_id):
		cfg.erase_section_key("favorites", song_id)
	cfg.save(PATH)

func get_level_score(level_id: String, diff: String) -> int:
	return cfg.get_value("levels", level_id + ":" + diff, 0)

func set_level_score(level_id: String, diff: String, score: int) -> void:
	if score > get_level_score(level_id, diff):
		cfg.set_value("levels", level_id + ":" + diff, score)
		cfg.save(PATH)

## Touch controls are used on mobile, or when forced in options (for testing on desktop).
func use_touch() -> bool:
	return force_touch_controls or OS.has_feature("mobile")

func _add_action(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)

func _register_inputs() -> void:
	_add_action("note_left", [KEY_LEFT, KEY_A, KEY_D])
	_add_action("note_down", [KEY_DOWN, KEY_S, KEY_F])
	_add_action("note_up", [KEY_UP, KEY_W, KEY_J])
	_add_action("note_right", [KEY_RIGHT, KEY_K])
	_add_action("pause", [KEY_ENTER, KEY_ESCAPE, KEY_P])
	_add_action("reset", [KEY_R])
	_add_action("back", [KEY_ESCAPE, KEY_BACKSPACE])
	_add_action("accept", [KEY_ENTER, KEY_SPACE, KEY_KP_ENTER])
	_add_action("menu_up", [KEY_UP, KEY_W])
	_add_action("menu_down", [KEY_DOWN, KEY_S])
	_add_action("menu_left", [KEY_LEFT, KEY_A])
	_add_action("menu_right", [KEY_RIGHT, KEY_D])
	# Gamepad
	var pads := {"note_left": JOY_BUTTON_DPAD_LEFT, "note_down": JOY_BUTTON_DPAD_DOWN, "note_up": JOY_BUTTON_DPAD_UP, "note_right": JOY_BUTTON_DPAD_RIGHT,
		"menu_left": JOY_BUTTON_DPAD_LEFT, "menu_down": JOY_BUTTON_DPAD_DOWN, "menu_up": JOY_BUTTON_DPAD_UP, "menu_right": JOY_BUTTON_DPAD_RIGHT,
		"accept": JOY_BUTTON_A, "back": JOY_BUTTON_B, "pause": JOY_BUTTON_START}
	for a in pads:
		var ev := InputEventJoypadButton.new()
		ev.button_index = pads[a]
		InputMap.action_add_event(a, ev)

## V-Slice "Haptics" preference (Options → Haptics).
func haptics_enabled() -> bool:
	return haptics

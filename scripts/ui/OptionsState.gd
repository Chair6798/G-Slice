extends MenuBase
## V-Slice style Options menu with top-level Codex page ("options") and scrollable Preferences page
## ("preferences"), plus HScript mod preferences environment (optionsCodex, PreferencesMenu, onStateChangeEnd).

const HEADER_H := 78.0
const FOOTER_H := 78.0
const OPT_ROW_H := 82.0
const PREF_ROW_H := 64.0
const DRAG_THRESHOLD := 14.0
const WHEEL_STEP := 96.0
const SCROLLBAR_W := 8.0

static var _saved_page := "options"
static var _saved_opt_cur := 0
static var _saved_pref_cur := 0
static var _saved_pref_scroll := 0.0

var page := "options"
var opt_cur := 0
var pref_cur := 0

var _bg_choices: Array[Dictionary] = []
var _music_choices: Array[Dictionary] = []

# Top-level Options items: [{id, label, desc, badge}]
var opt_items: Array[Dictionary] = []
# Preferences items: [{id, name, desc, type, is_mod, ...}]
var pref_items: Array[Dictionary] = []

# HScript shims
var _hx_codex = null
var _hx_options_page = null
var _hx_prefs_page = null
var _hx_state_shim = null
var _ui_built := false

# Layout rects
var frame_left := 0.0
var frame_w := 1280.0
var back_pill_rect := Rect2()
var opt_list_rect := Rect2()
var pref_list_rect := Rect2()

# UI containers
var header_title: Label
var header_badge: Label
var desc_label: Label
var page_options_root: Node2D
var page_prefs_root: Node2D

# Top-level Options UI refs
var opt_row_nodes: Array[Dictionary] = []

# Preferences scroll & UI refs
var pref_clip: Control
var pref_content: Node2D
var pref_sel_bg: Panel
var pref_sel_accent: ColorRect
var pref_row_nodes: Array[Dictionary] = []
var scrollbar_track: ColorRect
var scrollbar_thumb: ColorRect
var scroll_up_ind: Label
var scroll_down_ind: Label

var scroll_y := 0.0
var target_scroll_y := 0.0
var max_scroll := 0.0
var _scroll_vel := 0.0
var _drag_active := false
var _drag_moved := false
var _drag_started_in_list := false
var _drag_start := Vector2.ZERO
var _drag_last := Vector2.ZERO
var _drag_last_t := 0.0
var _drag_vel := 0.0

func _ready() -> void:
	Paths.ensure_mods_loaded()
	_bg_choices = Paths.list_menu_backgrounds()
	_music_choices = Paths.list_menu_music()
	GlobalAudio.play_menu_music()

	# Layout metrics
	var vp := vs()
	frame_w = minf(vp.x - 40.0, 1200.0)
	frame_left = (vp.x - frame_w) * 0.5

	# Background: V-Slice Options violet-blue menuDesat + subtle dark veil for crisp contrast
	var bg := FunkinSprite.image(Paths.image("menuDesat"))
	var sc := maxf(vp.x / bg.frame_size().x, vp.y / bg.frame_size().y)
	bg.scale = Vector2(sc, sc)
	bg.position = (vp - bg.get_size()) * 0.5
	bg.tint = Color("#7A80F5")
	add_child(bg)

	var veil := ColorRect.new()
	veil.color = Color(0.05, 0.05, 0.12, 0.42)
	veil.size = vp
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)

	# Initialize core items + HScript mod preferences environment
	_build_core_options()
	_build_core_prefs()
	_init_hx_environment()

	# Determine initial page & selection from params or saved state (for relayout)
	var params := Transition.current_params
	if params.has("page"):
		page = str(params.get("page", "options")).to_lower()
	elif params.has("select"):
		page = "options"
	else:
		page = _saved_page
	if page != "options" and page != "preferences":
		page = "options"

	opt_cur = clampi(_saved_opt_cur, 0, maxi(0, opt_items.size() - 1))
	if params.has("select"):
		var sel := str(params.get("select", ""))
		for i in opt_items.size():
			if str(opt_items[i]["id"]) == sel:
				opt_cur = i
				break
	pref_cur = clampi(_saved_pref_cur, 0, maxi(0, pref_items.size() - 1))
	scroll_y = maxf(0.0, _saved_pref_scroll)
	target_scroll_y = scroll_y

	# Build UI layers
	_build_chrome(vp)
	_build_options_page(vp)
	_build_prefs_page(vp)
	_ui_built = true

	_apply_page_visibility()
	_refresh_options()
	_refresh_prefs()
	_ensure_pref_visible(true)
	_apply_scroll()

# ================================================================== HScript V-Slice Options environment
func _init_hx_environment() -> void:
	HxBridge.load_all()
	_hx_codex = HxShims.OptionsCodexShim.new(self)
	_hx_options_page = HxShims.OptionsPageShim.new(self)
	_hx_prefs_page = HxShims.PreferencesMenuShim.new(self)
	_hx_codex.pages["options"] = _hx_options_page
	_hx_codex.pages["preferences"] = _hx_prefs_page
	_hx_state_shim = HxShims.OptionsStateShim.new(self, _hx_codex)
	var mods := HxBridge.get_all_modules()
	if not mods.is_empty():
		HxBridge.dispatch(mods, "onStateChangeEnd", {"targetState": _hx_state_shim})

func _exit_tree() -> void:
	if _hx_codex != null:
		_hx_codex.pages.clear()
		_hx_codex.state = null
	if _hx_options_page != null:
		_hx_options_page.state = null
	if _hx_prefs_page != null:
		_hx_prefs_page.state = null
	if _hx_state_shim != null:
		_hx_state_shim.state = null
		_hx_state_shim.optionsCodex = null

func get_hx_state_shim():
	return _hx_state_shim

func get_hx_codex():
	return _hx_codex

func current_page_name() -> String:
	return page

func switch_page(target: String) -> void:
	var p := target.to_lower()
	if p != "options" and p != "preferences":
		return
	if page == p:
		return
	page = p
	_saved_page = page
	_scroll_vel = 0.0
	_drag_active = false
	_drag_moved = false
	if _ui_built:
		_apply_page_visibility()
		if page == "preferences":
			_refresh_prefs()
			_ensure_pref_visible(true)
			_apply_scroll()
		else:
			_refresh_options()

# ================================================================== Mod Preferences API (called by PreferencesMenuShim)
func add_mod_pref_checkbox(pref_name: String, pref_desc: String, on_change, default_val: bool) -> Dictionary:
	var entry := {
		"id": "mod_pref_%d" % pref_items.size(),
		"name": pref_name,
		"desc": pref_desc if pref_desc != "" else "Mod preference.",
		"type": "checkbox",
		"is_mod": true,
		"value": bool(default_val),
		"on_change": on_change,
	}
	pref_items.append(entry)
	if _ui_built:
		_rebuild_pref_rows()
		_refresh_header()
	return entry

func add_mod_pref_number(pref_name: String, pref_desc: String, on_change, value_formatter, default_val: float, min_val: float, max_val: float, step_val: float, precision: int) -> Dictionary:
	var lo := minf(min_val, max_val)
	var hi := maxf(min_val, max_val)
	var st := absf(step_val)
	if st <= 0.0:
		st = 1.0
	var prec := clampi(precision, 0, 6)
	var val := _round_precision(clampf(default_val, lo, hi), prec)
	var entry := {
		"id": "mod_pref_%d" % pref_items.size(),
		"name": pref_name,
		"desc": pref_desc if pref_desc != "" else "Mod preference.",
		"type": "number",
		"is_mod": true,
		"value": val,
		"min": lo,
		"max": hi,
		"step": st,
		"precision": prec,
		"formatter": value_formatter,
		"on_change": on_change,
	}
	pref_items.append(entry)
	if _ui_built:
		_rebuild_pref_rows()
		_refresh_header()
	return entry

func add_mod_pref_percentage(pref_name: String, pref_desc: String, on_change, default_val: int, min_val: int, max_val: int) -> Dictionary:
	var lo := mini(min_val, max_val)
	var hi := maxi(min_val, max_val)
	var st := 5 if (hi - lo) >= 25 else 1
	var entry := {
		"id": "mod_pref_%d" % pref_items.size(),
		"name": pref_name,
		"desc": pref_desc if pref_desc != "" else "Mod preference.",
		"type": "percentage",
		"is_mod": true,
		"value": clampi(default_val, lo, hi),
		"min": lo,
		"max": hi,
		"step": st,
		"on_change": on_change,
	}
	pref_items.append(entry)
	if _ui_built:
		_rebuild_pref_rows()
		_refresh_header()
	return entry

func add_mod_pref_enum(pref_name: String, pref_desc: String, values, on_change, default_val) -> Dictionary:
	var choices: Array[Dictionary] = []
	if values is Dictionary:
		for k in (values as Dictionary).keys():
			choices.append({"label": str(k), "value": (values as Dictionary)[k]})
	elif values is Array:
		for v in (values as Array):
			choices.append({"label": str(v), "value": v})
	if choices.is_empty():
		choices.append({"label": "Default", "value": default_val})
	var idx := 0
	if default_val != null:
		var found := false
		for i in choices.size():
			if str(choices[i]["label"]) == str(default_val):
				idx = i
				found = true
				break
		if not found:
			for i in choices.size():
				var cv = choices[i]["value"]
				if typeof(cv) == typeof(default_val) and cv == default_val:
					idx = i
					break
	var entry := {
		"id": "mod_pref_%d" % pref_items.size(),
		"name": pref_name,
		"desc": pref_desc if pref_desc != "" else "Mod preference.",
		"type": "enum",
		"is_mod": true,
		"choices": choices,
		"index": idx,
		"on_change": on_change,
	}
	pref_items.append(entry)
	if _ui_built:
		_rebuild_pref_rows()
		_refresh_header()
	return entry

static func _round_precision(v: float, precision: int) -> float:
	if precision <= 0:
		return float(roundi(v))
	var p := pow(10.0, float(precision))
	return round(v * p) / p

# ================================================================== Core items
func _build_core_options() -> void:
	opt_items = [
		{
			"id": "preferences",
			"label": "PREFERENCES",
			"desc": "Customize gameplay, controls, audio, visuals, and mod preferences.",
		},
		{
			"id": "coolhud",
			"label": "COOLHUD 2",
			"desc": "Configure CoolHUD 2 counters, combo display, and strumline layout.",
		},
		{
			"id": "calibrate",
			"label": "CALIBRATE OFFSET",
			"desc": "Tap to the beat to calibrate your audio offset.",
		},
		{
			"id": "mods",
			"label": "MODS",
			"desc": "Enable, disable, and reload installed Polymod mods.",
		},
		{
			"id": "exit",
			"label": "EXIT",
			"desc": "Return to the Main Menu.",
		},
	]

func _build_core_prefs() -> void:
	pref_items = [
		{
			"id": "downscroll",
			"name": "Downscroll",
			"desc": "If enabled, notes scroll downwards instead of upwards.",
			"type": "checkbox",
			"is_mod": false,
		},
		{
			"id": "ghost_tapping",
			"name": "Ghost Tapping",
			"desc": "If enabled, pressing arrows when no notes are present will not count as a miss.",
			"type": "checkbox",
			"is_mod": false,
		},
		{
			"id": "controls_scheme",
			"name": "Controls Scheme",
			"desc": "Choose the mobile touch layout: Arrows (V-Slice default) or Four Lanes.",
			"type": "enum",
			"is_mod": false,
		},
		{
			"id": "split_strumline",
			"name": "Split Strumline",
			"desc": "Split the player's arrows into left and right pairs for thumb play.",
			"type": "checkbox",
			"is_mod": false,
		},
		{
			"id": "split_gap",
			"name": "Split Gap",
			"desc": "Horizontal gap between the left and right halves of a split strumline.",
			"type": "number",
			"is_mod": false,
		},
		{
			"id": "audio_offset_ms",
			"name": "Audio Offset",
			"desc": "Shift note timing in milliseconds. Notes arriving early? Increase the offset.",
			"type": "number",
			"is_mod": false,
		},
		{
			"id": "show_hitbox_hints",
			"name": "Hitbox Hints",
			"desc": "Display translucent touch lane hints during gameplay.",
			"type": "checkbox",
			"is_mod": false,
		},
		{
			"id": "camera_zoom_bop",
			"name": "Camera Zoom on Beat",
			"desc": "Zoom the game camera slightly in time with the music.",
			"type": "checkbox",
			"is_mod": false,
		},
		{
			"id": "flashing_lights",
			"name": "Flashing Lights",
			"desc": "Disable this if you are sensitive to bright flashing effects.",
			"type": "checkbox",
			"is_mod": false,
		},
		{
			"id": "subtitles",
			"name": "Subtitles",
			"desc": "Show song and cutscene subtitles when available.",
			"type": "checkbox",
			"is_mod": false,
		},
		{
			"id": "show_fps",
			"name": "Show FPS",
			"desc": "Display an FPS counter in-game.",
			"type": "checkbox",
			"is_mod": false,
		},
		{
			"id": "extended_freeplay",
			"name": "Extended Freeplay",
			"desc": "Show extra song info and animated opponent preview in Freeplay.",
			"type": "checkbox",
			"is_mod": false,
		},
		{
			"id": "menu_bg",
			"name": "Menu Background",
			"desc": "Choose the Main Menu background from base assets or enabled mods.",
			"type": "enum",
			"is_mod": false,
		},
		{
			"id": "menu_music",
			"name": "Menu Music",
			"desc": "Choose the Main Menu music track from base assets or enabled mods (previews live).",
			"type": "enum",
			"is_mod": false,
		},
		{
			"id": "force_touch_controls",
			"name": "Touch Controls on PC",
			"desc": "Show mobile touch controls and back button even on desktop.",
			"type": "checkbox",
			"is_mod": false,
		},
		{
			"id": "haptics",
			"name": "Haptics",
			"desc": "Enable vibration feedback on supported devices.",
			"type": "checkbox",
			"is_mod": false,
		},
		{
			"id": "haptics_strength",
			"name": "Haptics Strength",
			"desc": "Adjust vibration intensity for haptic feedback.",
			"type": "percentage",
			"is_mod": false,
		},
		{
			"id": "haptics_test",
			"name": "Test Haptics",
			"desc": "Trigger a short vibration pulse to preview the current haptic strength.",
			"type": "action",
			"is_mod": false,
		},
	]

# ================================================================== UI Construction
static func _make_panel_style(bg: Color, border := Color(1, 1, 1, 0), border_w := 0, radius := 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	if border_w > 0:
		sb.border_color = border
		sb.border_width_left = border_w
		sb.border_width_right = border_w
		sb.border_width_top = border_w
		sb.border_width_bottom = border_w
	return sb

func _build_chrome(vp: Vector2) -> void:
	# Header bar
	var header_bg := ColorRect.new()
	header_bg.color = Color(0.06, 0.06, 0.14, 0.86)
	header_bg.position = Vector2.ZERO
	header_bg.size = Vector2(vp.x, HEADER_H)
	header_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(header_bg)

	var header_line := ColorRect.new()
	header_line.color = Color(0.55, 0.60, 1.0, 0.45)
	header_line.position = Vector2(0.0, HEADER_H - 2.0)
	header_line.size = Vector2(vp.x, 2.0)
	header_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(header_line)

	# Touch-friendly < BACK pill in header left
	back_pill_rect = Rect2(maxf(frame_left, 72.0), 16.0, 126.0, 46.0)
	var back_panel := Panel.new()
	back_panel.position = back_pill_rect.position
	back_panel.size = back_pill_rect.size
	back_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.16, 0.18, 0.34, 0.92), Color(0.62, 0.67, 1.0, 0.55), 2, 10))
	add_child(back_panel)

	var back_lbl := MenuBase.make_label("< BACK", 22, Color.WHITE)
	back_lbl.position = back_pill_rect.position
	back_lbl.size = back_pill_rect.size
	back_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	back_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	back_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back_lbl)

	header_title = MenuBase.make_label("OPTIONS", 40, Color.WHITE)
	header_title.position = Vector2(back_pill_rect.end.x + 22.0, 14.0)
	header_title.size = Vector2(frame_w - 420.0, 52.0)
	header_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(header_title)

	header_badge = MenuBase.make_label("", 20, Color("#B9C3FF"))
	header_badge.position = Vector2(frame_left + frame_w - 280.0, 18.0)
	header_badge.size = Vector2(280.0, 42.0)
	header_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(header_badge)

	# Bottom description bar
	var foot_y := vp.y - FOOTER_H
	var foot_bg := ColorRect.new()
	foot_bg.color = Color(0.06, 0.06, 0.14, 0.90)
	foot_bg.position = Vector2(0.0, foot_y)
	foot_bg.size = Vector2(vp.x, FOOTER_H)
	foot_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(foot_bg)

	var foot_line := ColorRect.new()
	foot_line.color = Color(0.55, 0.60, 1.0, 0.45)
	foot_line.position = Vector2(0.0, foot_y)
	foot_line.size = Vector2(vp.x, 2.0)
	foot_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(foot_line)

	desc_label = MenuBase.make_label("", 22, Color("#EAEFFF"))
	desc_label.position = Vector2(frame_left, foot_y + 10.0)
	desc_label.size = Vector2(frame_w, FOOTER_H - 18.0)
	desc_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.clip_text = true
	desc_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	desc_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(desc_label)

func _build_options_page(vp: Vector2) -> void:
	page_options_root = Node2D.new()
	add_child(page_options_root)

	var card_w := minf(frame_w, 760.0)
	var total_h := opt_items.size() * OPT_ROW_H
	var avail_h := vp.y - HEADER_H - FOOTER_H
	var start_y := HEADER_H + maxf(24.0, (avail_h - total_h) * 0.5)
	var card_x := (vp.x - card_w) * 0.5
	opt_list_rect = Rect2(card_x, start_y, card_w, total_h)

	opt_row_nodes.clear()
	for i in opt_items.size():
		var ry := start_y + i * OPT_ROW_H
		var row_rect := Rect2(card_x, ry + 6.0, card_w, OPT_ROW_H - 12.0)

		var panel := Panel.new()
		panel.position = row_rect.position
		panel.size = row_rect.size
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		page_options_root.add_child(panel)

		var accent := ColorRect.new()
		accent.color = Color("#FFE45E")
		accent.position = Vector2(row_rect.position.x, row_rect.position.y + 8.0)
		accent.size = Vector2(6.0, row_rect.size.y - 16.0)
		accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
		page_options_root.add_child(accent)

		var lbl := MenuBase.make_label(str(opt_items[i]["label"]), 34, Color.WHITE)
		lbl.position = Vector2(row_rect.position.x + 28.0, row_rect.position.y)
		lbl.size = Vector2(row_rect.size.x - 210.0, row_rect.size.y)
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		page_options_root.add_child(lbl)

		var badge := MenuBase.make_label("", 22, Color("#C6D0FF"))
		badge.position = Vector2(row_rect.end.x - 190.0, row_rect.position.y)
		badge.size = Vector2(166.0, row_rect.size.y)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		page_options_root.add_child(badge)

		opt_row_nodes.append({
			"rect": row_rect,
			"panel": panel,
			"accent": accent,
			"label": lbl,
			"badge": badge,
		})

func _build_prefs_page(vp: Vector2) -> void:
	page_prefs_root = Node2D.new()
	add_child(page_prefs_root)

	var pad_y := 14.0
	var list_y := HEADER_H + pad_y
	var list_h := vp.y - HEADER_H - FOOTER_H - pad_y * 2.0
	var list_w := frame_w - 22.0  # leave room for scrollbar on right
	pref_list_rect = Rect2(frame_left, list_y, list_w, list_h)

	# Soft container backing behind the scrollable list
	var list_bg := Panel.new()
	list_bg.position = Vector2(frame_left - 8.0, list_y - 6.0)
	list_bg.size = Vector2(frame_w + 16.0, list_h + 12.0)
	list_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list_bg.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.07, 0.16, 0.68), Color(0.55, 0.60, 1.0, 0.25), 1, 14))
	page_prefs_root.add_child(list_bg)

	pref_clip = Control.new()
	pref_clip.position = pref_list_rect.position
	pref_clip.size = pref_list_rect.size
	pref_clip.clip_contents = true
	pref_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_prefs_root.add_child(pref_clip)

	pref_content = Node2D.new()
	pref_clip.add_child(pref_content)

	# Selection highlight inside pref_content
	pref_sel_bg = Panel.new()
	pref_sel_bg.size = Vector2(list_w - 8.0, PREF_ROW_H - 6.0)
	pref_sel_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pref_sel_bg.add_theme_stylebox_override("panel", _make_panel_style(Color(0.26, 0.30, 0.62, 0.78), Color(0.75, 0.80, 1.0, 0.55), 2, 10))
	pref_content.add_child(pref_sel_bg)

	pref_sel_accent = ColorRect.new()
	pref_sel_accent.color = Color("#FFE45E")
	pref_sel_accent.size = Vector2(5.0, PREF_ROW_H - 18.0)
	pref_sel_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pref_content.add_child(pref_sel_accent)

	# Scrollbar on right of list
	var sb_x := pref_list_rect.end.x + 10.0
	scrollbar_track = ColorRect.new()
	scrollbar_track.color = Color(1.0, 1.0, 1.0, 0.14)
	scrollbar_track.position = Vector2(sb_x, list_y + 18.0)
	scrollbar_track.size = Vector2(SCROLLBAR_W, list_h - 36.0)
	scrollbar_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_prefs_root.add_child(scrollbar_track)

	scrollbar_thumb = ColorRect.new()
	scrollbar_thumb.color = Color(0.78, 0.82, 1.0, 0.85)
	scrollbar_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrollbar_track.add_child(scrollbar_thumb)

	scroll_up_ind = MenuBase.make_label("▲", 14, Color(0.85, 0.88, 1.0, 0.85))
	scroll_up_ind.position = Vector2(sb_x - 3.0, list_y - 2.0)
	scroll_up_ind.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_prefs_root.add_child(scroll_up_ind)

	scroll_down_ind = MenuBase.make_label("▼", 14, Color(0.85, 0.88, 1.0, 0.85))
	scroll_down_ind.position = Vector2(sb_x - 3.0, list_y + list_h - 16.0)
	scroll_down_ind.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_prefs_root.add_child(scroll_down_ind)

	_rebuild_pref_rows()

func _rebuild_pref_rows() -> void:
	for rn in pref_row_nodes:
		var container: Node = rn.get("root", null)
		if container and is_instance_valid(container):
			container.queue_free()
	pref_row_nodes.clear()

	var row_w := pref_list_rect.size.x
	var ctrl_w := minf(420.0, row_w * 0.42)
	var ctrl_x := row_w - ctrl_w - 16.0
	var name_w := ctrl_x - 36.0

	for i in pref_items.size():
		var item: Dictionary = pref_items[i]
		var ry := i * PREF_ROW_H
		var root := Node2D.new()
		root.position = Vector2(0.0, ry)
		pref_content.add_child(root)

		# Subtle divider between rows
		if i > 0:
			var sep := ColorRect.new()
			sep.color = Color(1.0, 1.0, 1.0, 0.07)
			sep.position = Vector2(18.0, 0.0)
			sep.size = Vector2(row_w - 36.0, 1.0)
			sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
			root.add_child(sep)

		var name_x := 22.0
		var actual_name_w := name_w
		if bool(item.get("is_mod", false)):
			var tag_bg := Panel.new()
			tag_bg.position = Vector2(20.0, (PREF_ROW_H - 26.0) * 0.5)
			tag_bg.size = Vector2(54.0, 26.0)
			tag_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tag_bg.add_theme_stylebox_override("panel", _make_panel_style(Color("#5C47C9"), Color("#A79BFF"), 1, 6))
			root.add_child(tag_bg)
			var tag_lbl := MenuBase.make_label("MOD", 14, Color.WHITE)
			tag_lbl.position = tag_bg.position
			tag_lbl.size = tag_bg.size
			tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tag_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			root.add_child(tag_lbl)
			name_x = 84.0
			actual_name_w = maxf(120.0, name_w - 62.0)

		var name_lbl := MenuBase.make_label(str(item["name"]), 26, Color.WHITE)
		name_lbl.position = Vector2(name_x, 0.0)
		name_lbl.size = Vector2(actual_name_w, PREF_ROW_H)
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(name_lbl)

		var row_info := {
			"root": root,
			"name_lbl": name_lbl,
			"type": str(item["type"]),
			"left_rect": Rect2(),
			"right_rect": Rect2(),
			"action_rect": Rect2(),
		}

		var t := str(item["type"])
		if t == "checkbox":
			var pill_w := 124.0
			var pill_h := 40.0
			var pill_rect := Rect2(row_w - pill_w - 20.0, (PREF_ROW_H - pill_h) * 0.5, pill_w, pill_h)
			var pill := Panel.new()
			pill.position = pill_rect.position
			pill.size = pill_rect.size
			pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			root.add_child(pill)

			var pill_lbl := MenuBase.make_label("", 22, Color.WHITE)
			pill_lbl.position = pill_rect.position
			pill_lbl.size = pill_rect.size
			pill_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			pill_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			pill_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			root.add_child(pill_lbl)

			row_info["pill"] = pill
			row_info["pill_lbl"] = pill_lbl
			row_info["action_rect"] = pill_rect.grow(8.0)
		elif t == "action":
			var btn_w := 168.0
			var btn_h := 40.0
			var btn_rect := Rect2(row_w - btn_w - 20.0, (PREF_ROW_H - btn_h) * 0.5, btn_w, btn_h)
			var pill := Panel.new()
			pill.position = btn_rect.position
			pill.size = btn_rect.size
			pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pill.add_theme_stylebox_override("panel", _make_panel_style(Color(0.24, 0.28, 0.55, 0.95), Color(0.70, 0.76, 1.0, 0.65), 2, 10))
			root.add_child(pill)

			var pill_lbl := MenuBase.make_label("TEST", 20, Color.WHITE)
			pill_lbl.position = btn_rect.position
			pill_lbl.size = btn_rect.size
			pill_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			pill_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			pill_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			root.add_child(pill_lbl)

			row_info["pill"] = pill
			row_info["pill_lbl"] = pill_lbl
			row_info["action_rect"] = btn_rect.grow(6.0)
		else:
			# Stepper: [ < ]  value  [ > ]
			var btn_w := 48.0
			var btn_h := 42.0
			var btn_y := (PREF_ROW_H - btn_h) * 0.5
			var left_rect := Rect2(ctrl_x, btn_y, btn_w, btn_h)
			var right_rect := Rect2(row_w - btn_w - 16.0, btn_y, btn_w, btn_h)
			var val_x := left_rect.end.x + 8.0
			var val_w := maxf(80.0, right_rect.position.x - val_x - 8.0)

			var l_btn := Panel.new()
			l_btn.position = left_rect.position
			l_btn.size = left_rect.size
			l_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
			l_btn.add_theme_stylebox_override("panel", _make_panel_style(Color(0.16, 0.19, 0.36, 0.95), Color(0.62, 0.68, 1.0, 0.45), 1, 8))
			root.add_child(l_btn)

			var l_lbl := MenuBase.make_label("<", 24, Color.WHITE)
			l_lbl.position = left_rect.position
			l_lbl.size = left_rect.size
			l_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			l_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			root.add_child(l_lbl)

			var r_btn := Panel.new()
			r_btn.position = right_rect.position
			r_btn.size = right_rect.size
			r_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
			r_btn.add_theme_stylebox_override("panel", _make_panel_style(Color(0.16, 0.19, 0.36, 0.95), Color(0.62, 0.68, 1.0, 0.45), 1, 8))
			root.add_child(r_btn)

			var r_lbl := MenuBase.make_label(">", 24, Color.WHITE)
			r_lbl.position = right_rect.position
			r_lbl.size = right_rect.size
			r_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			r_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			r_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			root.add_child(r_lbl)

			var val_lbl := MenuBase.make_label("", 22, Color("#F4F6FF"))
			val_lbl.position = Vector2(val_x, 0.0)
			val_lbl.size = Vector2(val_w, PREF_ROW_H)
			val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			val_lbl.clip_text = true
			val_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			root.add_child(val_lbl)

			row_info["val_lbl"] = val_lbl
			row_info["left_rect"] = left_rect.grow(6.0)
			row_info["right_rect"] = right_rect.grow(6.0)

		pref_row_nodes.append(row_info)

	max_scroll = maxf(0.0, pref_items.size() * PREF_ROW_H - pref_list_rect.size.y)
	scroll_y = clampf(scroll_y, 0.0, max_scroll)
	target_scroll_y = clampf(target_scroll_y, 0.0, max_scroll)
	_refresh_prefs()
	_apply_scroll()

# ================================================================== Refresh & Display
func _count_mod_prefs() -> int:
	var n := 0
	for p in pref_items:
		if bool(p.get("is_mod", false)):
			n += 1
	return n

func _refresh_header() -> void:
	if header_title == null:
		return
	var mod_n := _count_mod_prefs()
	if page == "options":
		header_title.text = "OPTIONS"
		header_badge.text = ("%d MOD PREFS" % mod_n) if mod_n > 0 else "V-SLICE"
	else:
		header_title.text = "PREFERENCES"
		if mod_n > 0:
			header_badge.text = "%d SETTINGS (+%d MOD)" % [pref_items.size(), mod_n]
		else:
			header_badge.text = "%d SETTINGS" % pref_items.size()

func _apply_page_visibility() -> void:
	page_options_root.visible = (page == "options")
	page_prefs_root.visible = (page == "preferences")
	_refresh_header()

func _refresh_options() -> void:
	var mod_n := _count_mod_prefs()
	for i in opt_row_nodes.size():
		var rn: Dictionary = opt_row_nodes[i]
		var item: Dictionary = opt_items[i]
		var active := (i == opt_cur)
		var panel: Panel = rn["panel"]
		var accent: ColorRect = rn["accent"]
		var lbl: Label = rn["label"]
		var badge: Label = rn["badge"]

		if active:
			panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.24, 0.28, 0.60, 0.92), Color(0.82, 0.86, 1.0, 0.78), 2, 12))
			lbl.add_theme_color_override("font_color", Color("#FFFFFF"))
			lbl.text = ">  " + str(item["label"])
		else:
			panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.08, 0.09, 0.20, 0.76), Color(0.50, 0.55, 0.90, 0.25), 1, 12))
			lbl.add_theme_color_override("font_color", Color(0.82, 0.85, 0.96, 0.78))
			lbl.text = "   " + str(item["label"])
		accent.visible = active

		var id := str(item["id"])
		if id == "preferences":
			badge.text = ("+%d MOD" % mod_n) if mod_n > 0 else ">>"
		elif id == "coolhud":
			badge.text = "ON  >>" if Save.coolhud else "OFF  >>"
		elif id == "mods":
			badge.text = "%d MODS  >>" % Paths.mods.size()
		elif id == "calibrate":
			badge.text = "%d ms  >>" % int(round(Save.audio_offset_ms))
		else:
			badge.text = ""

	if page == "options" and opt_cur >= 0 and opt_cur < opt_items.size():
		desc_label.text = str(opt_items[opt_cur]["desc"])

func _choice_index(choices: Array[Dictionary], id: String) -> int:
	for i in choices.size():
		if str(choices[i].get("id", "")) == id:
			return i
	return -1

func _choice_label(choices: Array[Dictionary], id: String) -> String:
	var idx := _choice_index(choices, id)
	if idx >= 0:
		return str(choices[idx].get("label", "Default"))
	return "Default (missing)"

func _pref_bool_val(item: Dictionary) -> bool:
	if bool(item.get("is_mod", false)):
		return bool(item.get("value", false))
	return bool(Save.get(str(item["id"])))

func _pref_value_text(item: Dictionary) -> String:
	if bool(item.get("is_mod", false)):
		var t := str(item["type"])
		if t == "percentage":
			return "%d%%" % int(round(float(item.get("value", 0))))
		if t == "enum":
			var choices: Array = item.get("choices", [])
			var idx := clampi(int(item.get("index", 0)), 0, maxi(0, choices.size() - 1))
			return str(choices[idx].get("label", "")) if not choices.is_empty() else ""
		if t == "number":
			var v := float(item.get("value", 0.0))
			var fmt = item.get("formatter", null)
			if fmt != null:
				var formatted = HxApi.call_any(fmt, [v])
				if formatted != null:
					return str(formatted)
			var prec := int(item.get("precision", 0))
			if prec <= 0:
				return str(int(round(v)))
			return ("%." + str(prec) + "f") % v
		return str(item.get("value", ""))

	var key := str(item["id"])
	if key == "controls_scheme":
		return str(Save.controls_scheme)
	if key == "split_gap":
		return "%d px" % int(round(Save.split_gap))
	if key == "audio_offset_ms":
		return "%d ms" % int(round(Save.audio_offset_ms))
	if key == "haptics_strength":
		return "%d%%" % int(round(Save.haptics_strength))
	if key == "haptics_test":
		return "TEST" if Save.haptics else "OFF"
	if key == "menu_bg":
		return _choice_label(_bg_choices, str(Save.menu_bg))
	if key == "menu_music":
		return _choice_label(_music_choices, str(Save.menu_music))
	return str(Save.get(key))

func _refresh_prefs() -> void:
	pref_cur = clampi(pref_cur, 0, maxi(0, pref_items.size() - 1))
	_saved_pref_cur = pref_cur
	if pref_sel_bg:
		pref_sel_bg.position = Vector2(4.0, pref_cur * PREF_ROW_H + 3.0)
	if pref_sel_accent:
		pref_sel_accent.position = Vector2(6.0, pref_cur * PREF_ROW_H + 9.0)

	for i in pref_row_nodes.size():
		var item: Dictionary = pref_items[i]
		var rn: Dictionary = pref_row_nodes[i]
		var active := (i == pref_cur)
		var name_lbl: Label = rn["name_lbl"]
		name_lbl.modulate.a = 1.0 if active else 0.78

		var t := str(item["type"])
		if t == "checkbox":
			var on := _pref_bool_val(item)
			var pill: Panel = rn["pill"]
			var pill_lbl: Label = rn["pill_lbl"]
			if on:
				pill.add_theme_stylebox_override("panel", _make_panel_style(Color("#2BB862"), Color("#86F7AE"), 2, 10))
				pill_lbl.text = "✓  ON"
				pill_lbl.add_theme_color_override("font_color", Color.WHITE)
			else:
				pill.add_theme_stylebox_override("panel", _make_panel_style(Color("#242840"), Color("#565E8A"), 2, 10))
				pill_lbl.text = "OFF"
				pill_lbl.add_theme_color_override("font_color", Color("#AEB6D9"))
		elif t == "action":
			var pill_lbl: Label = rn["pill_lbl"]
			pill_lbl.text = _pref_value_text(item)
		else:
			var val_lbl: Label = rn["val_lbl"]
			val_lbl.text = _pref_value_text(item)
			val_lbl.add_theme_color_override("font_color", Color("#FFE45E") if active else Color("#E4E8FF"))

	if page == "preferences" and pref_cur >= 0 and pref_cur < pref_items.size():
		desc_label.text = str(pref_items[pref_cur]["desc"])

# ================================================================== Actions & Value Changes
func _activate_option(index: int) -> void:
	if index < 0 or index >= opt_items.size():
		return
	opt_cur = index
	_saved_opt_cur = opt_cur
	var id := str(opt_items[index]["id"])
	if id == "preferences":
		GlobalAudio.sfx("confirmMenu", 0.5)
		switch_page("preferences")
		return
	if id == "coolhud":
		input_locked = true
		GlobalAudio.sfx("confirmMenu", 0.6)
		Transition.switch_state("res://scripts/ui/CoolHUDOptionsState.gd")
		return
	if id == "calibrate":
		input_locked = true
		GlobalAudio.sfx("confirmMenu", 0.6)
		Transition.switch_state("res://scripts/ui/OffsetCalibrationState.gd")
		return
	if id == "mods":
		input_locked = true
		GlobalAudio.sfx("confirmMenu", 0.6)
		Transition.switch_state("res://scripts/ui/ModsState.gd")
		return
	if id == "exit":
		on_back()

func _change_pref(index: int, dir: int) -> void:
	if index < 0 or index >= pref_items.size():
		return
	pref_cur = index
	var item: Dictionary = pref_items[index]

	if bool(item.get("is_mod", false)):
		_change_mod_pref(item, dir)
		GlobalAudio.sfx("scrollMenu", 0.4)
		_refresh_prefs()
		return

	var key := str(item["id"])
	if key == "haptics_test":
		GlobalAudio.sfx("confirmMenu" if Haptics.test() else "cancelMenu", 0.5)
		return

	var v = Save.get(key)
	if v is bool:
		Save.set(key, not v)
	elif key == "controls_scheme":
		Save.controls_scheme = "Four Lanes" if str(v) == "Arrows" else "Arrows"
	elif key == "audio_offset_ms":
		Save.audio_offset_ms = clampf(float(v) + dir * 5.0, -300.0, 500.0)
	elif key == "haptics_strength":
		Save.haptics_strength = clampf(float(v) + dir * 10.0, 10.0, 100.0)
	elif key == "split_gap":
		Save.split_gap = clampf(float(v) + dir * 20.0, 0.0, 400.0)
	elif key == "menu_bg":
		if not _bg_choices.is_empty():
			var idx := _choice_index(_bg_choices, Save.menu_bg)
			if idx < 0:
				idx = 0
			Save.menu_bg = str(_bg_choices[wrapi(idx + dir, 0, _bg_choices.size())].get("id", "default"))
	elif key == "menu_music":
		if not _music_choices.is_empty():
			var idx := _choice_index(_music_choices, Save.menu_music)
			if idx < 0:
				idx = 0
			Save.menu_music = str(_music_choices[wrapi(idx + dir, 0, _music_choices.size())].get("id", "default"))

	Save.save_settings()
	if key == "show_fps":
		DebugConsole.refresh_fps_overlay()
	GlobalAudio.sfx("scrollMenu", 0.4)
	if key == "menu_music":
		GlobalAudio.play_menu_music(true)
	if key == "haptics_strength" or (key == "haptics" and Save.haptics):
		Haptics.vibrate(0.08, 1.0)
	_refresh_prefs()

func _change_mod_pref(item: Dictionary, dir: int) -> void:
	var t := str(item["type"])
	var cb = item.get("on_change", null)
	if t == "checkbox":
		var nv := not bool(item.get("value", false))
		item["value"] = nv
		if cb != null:
			HxApi.call_any(cb, [nv])
	elif t == "number":
		var lo := float(item.get("min", 0.0))
		var hi := float(item.get("max", 100.0))
		var st := float(item.get("step", 1.0))
		var prec := int(item.get("precision", 0))
		var nv := _round_precision(clampf(float(item.get("value", 0.0)) + dir * st, lo, hi), prec)
		item["value"] = nv
		if cb != null:
			HxApi.call_any(cb, [nv])
	elif t == "percentage":
		var lo := int(item.get("min", 0))
		var hi := int(item.get("max", 100))
		var st := int(item.get("step", 5))
		var nv := clampi(int(item.get("value", 50)) + dir * st, lo, hi)
		item["value"] = nv
		if cb != null:
			HxApi.call_any(cb, [nv])
	elif t == "enum":
		var choices: Array = item.get("choices", [])
		if choices.is_empty():
			return
		var idx := wrapi(int(item.get("index", 0)) + dir, 0, choices.size())
		item["index"] = idx
		var chosen: Dictionary = choices[idx]
		if cb != null:
			HxApi.call_any(cb, [str(chosen.get("label", "")), chosen.get("value", null)])

# ================================================================== Scrolling
func _ensure_pref_visible(immediate := false) -> void:
	if pref_items.is_empty():
		return
	var row_top := pref_cur * PREF_ROW_H
	var row_bottom := row_top + PREF_ROW_H
	var pad := 10.0
	if row_top < target_scroll_y + pad:
		target_scroll_y = clampf(row_top - pad, 0.0, max_scroll)
	elif row_bottom > target_scroll_y + pref_list_rect.size.y - pad:
		target_scroll_y = clampf(row_bottom - pref_list_rect.size.y + pad, 0.0, max_scroll)
	if immediate:
		scroll_y = target_scroll_y
	_saved_pref_scroll = target_scroll_y

func _apply_scroll() -> void:
	scroll_y = clampf(scroll_y, 0.0, max_scroll)
	if pref_content:
		pref_content.position.y = -scroll_y
	var overflows := max_scroll > 0.5
	if scrollbar_track:
		scrollbar_track.visible = overflows
	if scroll_up_ind:
		scroll_up_ind.visible = overflows and scroll_y > 2.0
	if scroll_down_ind:
		scroll_down_ind.visible = overflows and scroll_y < max_scroll - 2.0
	if overflows and scrollbar_track and scrollbar_thumb:
		var content_h := maxf(pref_list_rect.size.y, pref_items.size() * PREF_ROW_H)
		var track_h := scrollbar_track.size.y
		var thumb_h := clampf(track_h * (pref_list_rect.size.y / content_h), 28.0, track_h)
		var ratio := scroll_y / max_scroll
		scrollbar_thumb.position = Vector2(0.0, (track_h - thumb_h) * ratio)
		scrollbar_thumb.size = Vector2(SCROLLBAR_W, thumb_h)

func _process(delta: float) -> void:
	if page != "preferences":
		return
	if not _drag_active:
		if absf(_scroll_vel) > 12.0 and max_scroll > 0.5:
			target_scroll_y = clampf(target_scroll_y + _scroll_vel * delta, 0.0, max_scroll)
			scroll_y = target_scroll_y
			_saved_pref_scroll = target_scroll_y
			_scroll_vel *= exp(-6.5 * delta)
			if target_scroll_y <= 0.0 or target_scroll_y >= max_scroll:
				_scroll_vel = 0.0
			_apply_scroll()
		elif absf(scroll_y - target_scroll_y) > 0.25:
			scroll_y = lerpf(scroll_y, target_scroll_y, clampf(delta * 16.0, 0.0, 1.0))
			if absf(scroll_y - target_scroll_y) <= 0.5:
				scroll_y = target_scroll_y
			_apply_scroll()

# ================================================================== Input (Keyboard, Wheel, Touch)
func on_up() -> void:
	if page == "options":
		opt_cur = wrapi(opt_cur - 1, 0, opt_items.size())
		_saved_opt_cur = opt_cur
		GlobalAudio.sfx("scrollMenu", 0.4)
		_refresh_options()
	else:
		if pref_items.is_empty():
			return
		pref_cur = wrapi(pref_cur - 1, 0, pref_items.size())
		_scroll_vel = 0.0
		GlobalAudio.sfx("scrollMenu", 0.4)
		_ensure_pref_visible()
		_refresh_prefs()

func on_down() -> void:
	if page == "options":
		opt_cur = wrapi(opt_cur + 1, 0, opt_items.size())
		_saved_opt_cur = opt_cur
		GlobalAudio.sfx("scrollMenu", 0.4)
		_refresh_options()
	else:
		if pref_items.is_empty():
			return
		pref_cur = wrapi(pref_cur + 1, 0, pref_items.size())
		_scroll_vel = 0.0
		GlobalAudio.sfx("scrollMenu", 0.4)
		_ensure_pref_visible()
		_refresh_prefs()

func on_left() -> void:
	if page == "preferences":
		_change_pref(pref_cur, -1)

func on_right() -> void:
	if page == "preferences":
		_change_pref(pref_cur, 1)

func on_accept() -> void:
	if page == "options":
		_activate_option(opt_cur)
	else:
		_change_pref(pref_cur, 1)

func on_back() -> void:
	if page == "preferences":
		GlobalAudio.sfx("cancelMenu", 0.5)
		switch_page("options")
		return
	input_locked = true
	_saved_page = "options"
	GlobalAudio.sfx("cancelMenu", 0.6)
	Transition.switch_state("res://scripts/ui/MainMenuState.gd")

func on_tap(pos: Vector2) -> void:
	if back_pill_rect.grow(8.0).has_point(pos):
		_do_back()
		return
	if page == "options":
		for i in opt_row_nodes.size():
			var r: Rect2 = opt_row_nodes[i]["rect"]
			if r.has_point(pos):
				_activate_option(i)
				return
		return

	# Preferences page tap
	if not pref_list_rect.has_point(pos):
		return
	var local_x := pos.x - pref_list_rect.position.x
	var local_y := (pos.y - pref_list_rect.position.y) + scroll_y
	var i := int(floor(local_y / PREF_ROW_H))
	if i < 0 or i >= pref_items.size():
		return
	var row_local := Vector2(local_x, local_y - i * PREF_ROW_H)
	var rn: Dictionary = pref_row_nodes[i]
	var t := str(rn["type"])

	if t == "checkbox" or t == "action":
		var act_r: Rect2 = rn["action_rect"]
		if act_r.has_point(row_local) or i == pref_cur:
			_change_pref(i, 1)
			_ensure_pref_visible()
			return
	else:
		var lr: Rect2 = rn["left_rect"]
		var rr: Rect2 = rn["right_rect"]
		if lr.has_point(row_local):
			_change_pref(i, -1)
			_ensure_pref_visible()
			return
		if rr.has_point(row_local):
			_change_pref(i, 1)
			_ensure_pref_visible()
			return

	# Otherwise select row cleanly without toggling
	if i != pref_cur:
		pref_cur = i
		GlobalAudio.sfx("scrollMenu", 0.4)
		_ensure_pref_visible()
		_refresh_prefs()

func _unhandled_input(event: InputEvent) -> void:
	if input_locked:
		return
	if event.is_action_pressed("menu_up"):
		on_up()
	elif event.is_action_pressed("menu_down"):
		on_down()
	elif event.is_action_pressed("menu_left"):
		on_left()
	elif event.is_action_pressed("menu_right"):
		on_right()
	elif event.is_action_pressed("accept"):
		on_accept()
	elif event.is_action_pressed("back"):
		_do_back()
	elif event is InputEventMouseButton and event.pressed:
		if page == "preferences" and max_scroll > 0.0:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_scroll_vel = 0.0
				target_scroll_y = clampf(target_scroll_y - WHEEL_STEP, 0.0, max_scroll)
				_saved_pref_scroll = target_scroll_y
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_scroll_vel = 0.0
				target_scroll_y = clampf(target_scroll_y + WHEEL_STEP, 0.0, max_scroll)
				_saved_pref_scroll = target_scroll_y
	elif event is InputEventScreenTouch:
		if event.index != 0:
			return
		if event.pressed:
			_drag_active = true
			_drag_moved = false
			_scroll_vel = 0.0
			_drag_vel = 0.0
			_drag_started_in_list = (page == "preferences" and pref_list_rect.has_point(event.position))
			_drag_start = event.position
			_drag_last = event.position
			_drag_last_t = Time.get_ticks_msec() * 0.001
		else:
			var was_drag := _drag_moved
			_drag_active = false
			_drag_moved = false
			if was_drag and _drag_started_in_list and page == "preferences":
				_scroll_vel = clampf(_drag_vel, -1800.0, 1800.0)
			elif not was_drag:
				on_tap(event.position)
	elif event is InputEventScreenDrag and _drag_active and event.index == 0:
		if not _drag_moved and event.position.distance_to(_drag_start) >= DRAG_THRESHOLD:
			_drag_moved = true
		if _drag_moved and _drag_started_in_list and page == "preferences" and max_scroll > 0.0:
			var now := Time.get_ticks_msec() * 0.001
			var dt := maxf(0.001, now - _drag_last_t)
			var dy: float = event.position.y - _drag_last.y
			var inst_vel := -dy / dt
			_drag_vel = lerpf(_drag_vel, inst_vel, 0.45)
			_drag_last_t = now
			target_scroll_y = clampf(target_scroll_y - dy, 0.0, max_scroll)
			scroll_y = target_scroll_y
			_saved_pref_scroll = target_scroll_y
			_apply_scroll()
		_drag_last = event.position

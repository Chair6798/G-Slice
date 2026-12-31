extends Node2D
## Lightweight boot / mod-loading screen shown on frame 1 so Android does not freeze on a static splash
## or black screen while indexing large mod packs and parsing HScript files.
## If 0 enabled mods are found, finishes immediately and transitions straight to TitleState.

signal progress_changed(phase: String, current: int, total: int, label: String, ratio: float)
signal loading_finished()

enum Phase { WAIT_FRAME, SCAN, MODS, SCRIPTS, FINALIZE, DONE, VIDEO }

var _phase: Phase = Phase.WAIT_FRAME
var _next_state := "res://scripts/ui/TitleState.gd"
var _next_params := {}
var _force_reload := false
var _auto_transition := true
var _budget_ms := 12
var _progress := 0.0
var _video_frames := 0

var ui_layer: CanvasLayer
var root_ctrl: Control
var bg_rect: ColorRect
var panel: Control
var title_label: Label
var status_label: Label
var bar_track: Panel
var bar_fill: Panel
var pct_label: Label
var detail_label: Label
var mod_label: Label

func setup(params: Dictionary) -> void:
	_next_state = str(params.get("next", _next_state))
	_next_params = params.get("next_params", {})
	_force_reload = bool(params.get("force_reload", false))
	_auto_transition = bool(params.get("auto_transition", true))
	_budget_ms = int(params.get("budget_ms", 12))

func _ready() -> void:
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 1
	add_child(ui_layer)

	root_ctrl = Control.new()
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(root_ctrl)

	bg_rect = ColorRect.new()
	bg_rect.color = Color(0.047, 0.047, 0.078, 1.0)
	bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(bg_rect)

	panel = Control.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(panel)

	title_label = MenuBase.make_label("G-Slice", 42, Color.WHITE)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel.add_child(title_label)

	status_label = MenuBase.make_label("Searching for mods...", 22, Color(0.95, 0.96, 1.0, 1.0))
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.clip_text = true
	status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	panel.add_child(status_label)

	bar_track = Panel.new()
	bar_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var track_sb := StyleBoxFlat.new()
	track_sb.bg_color = Color(0.114, 0.118, 0.180, 1.0)
	track_sb.border_color = Color(0.24, 0.26, 0.38, 1.0)
	track_sb.set_border_width_all(2)
	track_sb.set_corner_radius_all(8)
	bar_track.add_theme_stylebox_override("panel", track_sb)
	panel.add_child(bar_track)

	bar_fill = Panel.new()
	bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = Color(0.298, 0.788, 0.941, 1.0)
	fill_sb.set_corner_radius_all(6)
	bar_fill.add_theme_stylebox_override("panel", fill_sb)
	bar_track.add_child(bar_fill)

	pct_label = MenuBase.make_label("0%", 16, Color(0.86, 0.92, 1.0, 1.0))
	pct_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pct_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel.add_child(pct_label)

	detail_label = MenuBase.make_label("", 14, Color(0.66, 0.69, 0.78, 1.0))
	detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	detail_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	# Long Android paths wrap at any character onto at most 2 lines, then ellipsize.
	detail_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	detail_label.max_lines_visible = 2
	detail_label.clip_text = true
	detail_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	panel.add_child(detail_label)

	mod_label = MenuBase.make_label("", 16, Color(0.98, 0.84, 0.45, 1.0))
	mod_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	mod_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mod_label.clip_text = true
	mod_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	panel.add_child(mod_label)

	if not get_viewport().size_changed.is_connected(relayout):
		get_viewport().size_changed.connect(relayout)
	relayout()

func relayout() -> void:
	var vp := get_viewport_rect().size
	if vp.x <= 0 or vp.y <= 0:
		vp = Vector2(1280, 720)

	var pad_x := 60.0
	var box_w := clampf(vp.x - pad_x * 2.0, 320.0, 760.0)
	var box_h := 220.0
	panel.position = Vector2((vp.x - box_w) * 0.5, (vp.y - box_h) * 0.5)
	panel.size = Vector2(box_w, box_h)

	title_label.position = Vector2(0, 0)
	title_label.size = Vector2(box_w, 52)

	status_label.position = Vector2(0, 68)
	status_label.size = Vector2(box_w, 34)

	var bar_h := 28.0
	bar_track.position = Vector2(0, 114)
	bar_track.size = Vector2(box_w, bar_h)

	pct_label.position = Vector2(box_w - 64.0, 148)
	pct_label.size = Vector2(64.0, 24)

	detail_label.position = Vector2(0, 148)
	detail_label.size = Vector2(box_w - 72.0, 40)

	mod_label.position = Vector2(0, 192)
	mod_label.size = Vector2(box_w, 24)

	_apply_bar_fill()

func _apply_bar_fill() -> void:
	var inner_w := maxf(0.0, bar_track.size.x - 4.0)
	var inner_h := maxf(0.0, bar_track.size.y - 4.0)
	bar_fill.position = Vector2(2.0, 2.0)
	bar_fill.size = Vector2(inner_w * clampf(_progress, 0.0, 1.0), inner_h)
	pct_label.text = "%d%%" % int(round(clampf(_progress, 0.0, 1.0) * 100.0))

func _set_status(phase_name: String, current: int, total: int, label_text: String, status_text: String, detail_text: String, ratio: float) -> void:
	_progress = clampf(ratio, 0.0, 1.0)
	status_label.text = status_text
	detail_label.text = detail_text
	if phase_name != "scripts":
		mod_label.text = ""
	_apply_bar_fill()
	progress_changed.emit(phase_name, current, total, label_text, _progress)

func _process(_delta: float) -> void:
	match _phase:
		Phase.WAIT_FRAME:
			# Let frame 1 render so the Godot boot splash clears immediately before any filesystem work.
			if VLCStartup.pending:
				_set_status("video", 0, 1, "", "Preparing video playback...", "", 0.01)
				_video_frames = 0
				_phase = Phase.VIDEO
			else:
				_phase = Phase.SCAN
		Phase.VIDEO:
			# Render the loading screen before initializing VLC on the main thread.
			_video_frames += 1
			if _video_frames >= 2 or not VLCStartup.pending:
				VLCStartup.ensure_loaded()
				_phase = Phase.SCAN
		Phase.SCAN:
			if Paths.mods_loaded and not _force_reload:
				HxBridge.load_all()
				Paths.preload_common_audio()
				_finish_and_go()
				return
			var info := Paths.begin_mod_load()
			var enabled_count: int = int(info.get("enabled_count", 0))
			if enabled_count <= 0:
				Paths.finish_mod_load()
				if _force_reload:
					# Explicit reload with 0 enabled mods: still step through base script loading on the loading screen.
					var sinfo0 := HxBridge.begin_load_all()
					if bool(sinfo0.get("done", false)):
						_phase = Phase.FINALIZE
					else:
						_set_status("scripts", 0, maxi(1, int(sinfo0.get("total", 1))), "", "Loading scripts: 0 / %d" % int(sinfo0.get("total", 1)), "", 0.65)
						_phase = Phase.SCRIPTS
					return
				# 0 mods installed (or all disabled) on normal boot: finish immediately without stalling on the loading screen.
				HxBridge.load_all()
				Paths.preload_common_audio()
				_set_status("done", 0, 0, "", "Done", "", 1.0)
				_finish_and_go()
				return
			_set_status("scan", 0, enabled_count, "", "Loading mods: 0 / %d" % enabled_count, "Preparing index...", 0.02)
			_phase = Phase.MODS
		Phase.MODS:
			var step := Paths.step_mod_load(_budget_ms)
			var cur: int = int(step.get("current", 0))
			var tot: int = maxi(1, int(step.get("total", 1)))
			var mod_title := str(step.get("mod_title", "")).strip_edges()
			var mod_id := str(step.get("mod_id", ""))
			var mod_label := mod_title if mod_title != "" else mod_id
			var frac := (float(cur) if bool(step.get("mod_done", true)) else maxf(0.0, float(cur) - 0.5)) / float(tot)
			var ratio := 0.02 + 0.63 * clampf(frac, 0.0, 1.0)
			_set_status("mods", cur, tot, mod_label, "Loading mods: %d / %d — %s" % [cur, tot, mod_label], "Files indexed: %d" % int(step.get("files", 0)), ratio)
			if bool(step.get("done", false)):
				Paths.finish_mod_load()
				var sinfo := HxBridge.begin_load_all()
				if bool(sinfo.get("done", false)):
					_phase = Phase.FINALIZE
				else:
					_phase = Phase.SCRIPTS
		Phase.SCRIPTS:
			var sstep := HxBridge.step_load_all(_budget_ms)
			var scur: int = int(sstep.get("current", 0))
			var stot: int = maxi(1, int(sstep.get("total", 1)))
			var sfile := str(sstep.get("file", ""))
			var spath := str(sstep.get("path", sfile))
			var smod := str(sstep.get("mod", ""))
			var sratio := 0.65 + 0.25 * clampf(float(scur) / float(stot), 0.0, 1.0)
			mod_label.text = ("Mod: " + smod) if smod != "" else ""
			_set_status("scripts", scur, stot, sfile, "Loading scripts: %d / %d" % [scur, stot], spath, sratio)
			if bool(sstep.get("done", false)):
				_phase = Phase.FINALIZE
		Phase.FINALIZE:
			_set_status("finalize", 1, 1, "", "Finishing up...", "Initializing scripts and audio...", 0.95)
			HxBridge.finish_load_all()
			Paths.preload_common_audio()
			_set_status("done", 1, 1, "", "Done", "", 1.0)
			_finish_and_go()
		Phase.DONE:
			pass

func _finish_and_go() -> void:
	_phase = Phase.DONE
	loading_finished.emit()
	if _auto_transition and _next_state != "":
		Transition.switch_state(_next_state, _next_params, false)

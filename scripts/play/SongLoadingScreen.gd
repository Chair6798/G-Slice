extends CanvasLayer
## Song loading screen shown while PlayState builds a song (stage, characters, scripts, HUD, audio, notes).
## Same look as the boot / mod-loading screen (BootState): dark backdrop, centered title, status line,
## rounded progress bar with percentage, detail line underneath.

var root_ctrl: Control
var bg_rect: ColorRect
var panel: Control
var title_label: Label
var status_label: Label
var bar_track: Panel
var bar_fill: Panel
var pct_label: Label
var detail_label: Label
var _progress := 0.0
var _fading := false

func _init() -> void:
	# Above the stage (0) and HUD (1) so the half-built scene is hidden; below cutscenes / dialogues (camCutscene 3),
	# subtitles (4) and videos (95), and below the transition fade (100). Touch controls (2) do not exist yet while it is shown.
	layer = 2
	name = "SongLoadingScreen"

func _ready() -> void:
	root_ctrl = Control.new()
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_ctrl)

	bg_rect = ColorRect.new()
	bg_rect.color = Color(0.047, 0.047, 0.078, 1.0)
	bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(bg_rect)

	panel = Control.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(panel)

	title_label = MenuBase.make_label("Loading song...", 42, Color.WHITE)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_label.clip_text = true
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	panel.add_child(title_label)

	status_label = MenuBase.make_label("Loading chart...", 22, Color(0.95, 0.96, 1.0, 1.0))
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
	detail_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	detail_label.max_lines_visible = 2
	detail_label.clip_text = true
	detail_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	panel.add_child(detail_label)

	if not get_viewport().size_changed.is_connected(relayout):
		get_viewport().size_changed.connect(relayout)
	relayout()

func set_title(text: String) -> void:
	if title_label:
		title_label.text = text

func set_status(status_text: String, ratio: float, detail_text := "") -> void:
	_progress = maxf(_progress, clampf(ratio, 0.0, 1.0))  # never moves backwards
	if status_label:
		status_label.text = status_text
	if detail_label:
		detail_label.text = detail_text
	_apply_bar_fill()

func get_progress() -> float:
	return _progress

func relayout() -> void:
	if panel == null:
		return
	var vp := get_viewport().get_visible_rect().size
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

	_apply_bar_fill()

func _apply_bar_fill() -> void:
	if bar_track == null:
		return
	var inner_w := maxf(0.0, bar_track.size.x - 4.0)
	var inner_h := maxf(0.0, bar_track.size.y - 4.0)
	bar_fill.position = Vector2(2.0, 2.0)
	bar_fill.size = Vector2(inner_w * clampf(_progress, 0.0, 1.0), inner_h)
	pct_label.text = "%d%%" % int(round(clampf(_progress, 0.0, 1.0) * 100.0))

## Fades the overlay out and frees it. Awaitable.
func fade_out_and_free(duration := 0.2) -> void:
	if _fading:
		return
	_fading = true
	if root_ctrl == null or duration <= 0.0:
		queue_free()
		return
	var tw := create_tween()
	tw.tween_property(root_ctrl, "modulate:a", 0.0, duration)
	await tw.finished
	queue_free()

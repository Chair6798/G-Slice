extends MenuBase
## Polymod prototype: scrollable list of mods found in the mods folder, enable/disable, boot-style reload, warnings log.

const ROW_HEIGHT := 44.0
const DRAG_THRESHOLD := 12.0
const SCROLLBAR_W := 8.0
const SCROLLBAR_PAD := 6.0
const WHEEL_STEP := ROW_HEIGHT * 2.5

static var _saved_cur := 0
static var _saved_scroll := 0.0

var rows: Array = []      # [kind, mod_id]
var items: Array = []
var cur := 0
var status := ""

var list_rect := Rect2()
var list_bg: Panel
var list_clip: Control
var list_content: Control
var sel_bg: ColorRect
var scrollbar_track: Panel
var scrollbar_thumb: Panel
var scroll_up_ind: Label
var scroll_down_ind: Label
var count_label: Label
var log_label: Label

var scroll_y := 0.0
var target_scroll_y := 0.0
var max_scroll := 0.0

var _drag_active := false
var _drag_moved := false
var _drag_started_in_list := false
var _drag_start := Vector2.ZERO
var _drag_last := Vector2.ZERO

func setup(params: Dictionary) -> void:
	if params.has("select_index"):
		_saved_cur = int(params.get("select_index", 0))
	if params.has("scroll_y"):
		_saved_scroll = float(params.get("scroll_y", 0.0))
	if bool(params.get("reloaded", false)):
		var n := 0
		for m in Paths.mods:
			if m["enabled"]:
				n += 1
		status = "%d of %d enabled" % [n, Paths.mods.size()]

func _ready() -> void:
	GlobalAudio.play_menu_music()
	var bg := FunkinSprite.image(Paths.image("menuDesat"))
	var sc := maxf(vs().x / bg.frame_size().x, vs().y / bg.frame_size().y)
	bg.scale = Vector2(sc, sc)
	bg.position = (vs() - bg.get_size()) / 2.0
	bg.tint = Color("#9271FD")
	add_child(bg)

	var safe := safe_rect()
	var left_x := maxf(safe.position.x + 48.0, frame_x() + 64.0)
	var right_x := minf(safe.end.x - 48.0, frame_x() + 1280.0 - 64.0)
	var content_w := maxf(320.0, right_x - left_x)

	var title := MenuBase.make_label("MODS", 48)
	title.position = Vector2(left_x, 12)
	add_child(title)

	count_label = MenuBase.make_label("", 20, Color(0.95, 0.92, 1.0, 0.9))
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count_label.position = Vector2(right_x - 360.0, 26)
	count_label.size = Vector2(360.0, 30)
	add_child(count_label)

	var path := MenuBase.make_label("Folder: " + Paths.mods_root(), 16)
	path.position = Vector2(left_x, 66)
	path.size = Vector2(content_w, 24)
	path.clip_text = true
	path.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(path)

	var list_top := 96.0
	if OS.get_name() == "Android":
		var hint := MenuBase.make_label("Files app: sidebar > FNF Godot > mods", 14)
		hint.position = Vector2(left_x, 88)
		hint.size = Vector2(content_w, 22)
		hint.clip_text = true
		hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		add_child(hint)
		list_top = 112.0

	var footer_h := 124.0
	var footer_top := vs().y - footer_h - 10.0
	var list_h := maxf(ROW_HEIGHT * 3.0, footer_top - 12.0 - list_top)
	list_rect = Rect2(Vector2(left_x, list_top), Vector2(content_w, list_h))

	# Subtle translucent panel behind the clipped list viewport.
	list_bg = Panel.new()
	list_bg.position = list_rect.position
	list_bg.size = list_rect.size
	list_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.06, 0.04, 0.14, 0.38)
	bg_sb.border_color = Color(1.0, 1.0, 1.0, 0.14)
	bg_sb.set_border_width_all(1)
	bg_sb.set_corner_radius_all(8)
	list_bg.add_theme_stylebox_override("panel", bg_sb)
	add_child(list_bg)

	list_clip = Control.new()
	list_clip.position = list_rect.position
	list_clip.size = list_rect.size
	list_clip.clip_contents = true
	list_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(list_clip)

	list_content = Control.new()
	list_content.position = Vector2.ZERO
	list_content.size = Vector2(list_rect.size.x, list_rect.size.y)
	list_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list_clip.add_child(list_content)

	sel_bg = ColorRect.new()
	sel_bg.color = Color(1.0, 1.0, 1.0, 0.14)
	sel_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list_content.add_child(sel_bg)

	# Scrollbar on the right edge of the clipped list.
	scrollbar_track = Panel.new()
	scrollbar_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var track_sb := StyleBoxFlat.new()
	track_sb.bg_color = Color(1.0, 1.0, 1.0, 0.12)
	track_sb.set_corner_radius_all(4)
	scrollbar_track.add_theme_stylebox_override("panel", track_sb)
	list_clip.add_child(scrollbar_track)

	scrollbar_thumb = Panel.new()
	scrollbar_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var thumb_sb := StyleBoxFlat.new()
	thumb_sb.bg_color = Color(1.0, 1.0, 1.0, 0.65)
	thumb_sb.set_corner_radius_all(4)
	scrollbar_thumb.add_theme_stylebox_override("panel", thumb_sb)
	scrollbar_track.add_child(scrollbar_thumb)

	scroll_up_ind = MenuBase.make_label("▲", 14, Color(1.0, 1.0, 1.0, 0.7))
	scroll_up_ind.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	scroll_up_ind.position = Vector2(list_rect.size.x - SCROLLBAR_W - SCROLLBAR_PAD - 4.0, 2.0)
	scroll_up_ind.size = Vector2(SCROLLBAR_W + 8.0, 18.0)
	list_clip.add_child(scroll_up_ind)

	scroll_down_ind = MenuBase.make_label("▼", 14, Color(1.0, 1.0, 1.0, 0.7))
	scroll_down_ind.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	scroll_down_ind.position = Vector2(list_rect.size.x - SCROLLBAR_W - SCROLLBAR_PAD - 4.0, list_rect.size.y - 20.0)
	scroll_down_ind.size = Vector2(SCROLLBAR_W + 8.0, 18.0)
	list_clip.add_child(scroll_down_ind)

	var log_right := right_x
	if Save.use_touch():
		log_right = minf(log_right, safe.end.x - 165.0)
	log_label = MenuBase.make_label("", 15)
	log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_label.position = Vector2(left_x, footer_top)
	log_label.size = Vector2(maxf(200.0, log_right - left_x), footer_h)
	log_label.clip_text = true
	add_child(log_label)

	cur = _saved_cur
	scroll_y = _saved_scroll
	target_scroll_y = _saved_scroll
	_build()
	add_back_button()

func _build() -> void:
	for l in items:
		l.queue_free()
	items.clear()
	rows.clear()
	rows.append(["reload", ""])
	for m in Paths.mods:
		rows.append(["mod", m["id"]])
	cur = clampi(cur, 0, rows.size() - 1)
	_saved_cur = cur

	var row_w := list_rect.size.x - (SCROLLBAR_W + SCROLLBAR_PAD * 2.0 + 16.0)
	var content_h := rows.size() * ROW_HEIGHT
	list_content.size = Vector2(list_rect.size.x, maxf(list_rect.size.y, content_h))
	max_scroll = maxf(0.0, content_h - list_rect.size.y)

	for i in rows.size():
		var l := MenuBase.make_label("", 24)
		l.position = Vector2(12.0, i * ROW_HEIGHT)
		l.size = Vector2(row_w, ROW_HEIGHT)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		list_content.add_child(l)
		items.append(l)

	sel_bg.size = Vector2(row_w + 16.0, ROW_HEIGHT - 4.0)

	var track_top := 22.0
	var track_h := maxf(24.0, list_rect.size.y - 44.0)
	scrollbar_track.position = Vector2(list_rect.size.x - SCROLLBAR_W - SCROLLBAR_PAD, track_top)
	scrollbar_track.size = Vector2(SCROLLBAR_W, track_h)

	scroll_y = clampf(scroll_y, 0.0, max_scroll)
	target_scroll_y = clampf(target_scroll_y, 0.0, max_scroll)
	_ensure_cur_visible(true)
	_refresh()
	_apply_scroll()

func _row_text(i: int) -> String:
	var r: Array = rows[i]
	if r[0] == "reload":
		return "Reload Mods" + ("  — " + status if status != "" else "")
	for m in Paths.mods:
		if m["id"] == r[1]:
			var t := "%s: %s" % [m["title"], "ON" if m["enabled"] else "OFF"]
			if m["enabled"]:
				t += "  (%d files, api %s)" % [m["files"], m["api_version"]]
			return t
	return str(r[1])

func _refresh() -> void:
	var enabled_n := 0
	for m in Paths.mods:
		if m["enabled"]:
			enabled_n += 1
	count_label.text = "Mods: %d (enabled: %d)" % [Paths.mods.size(), enabled_n]

	for i in items.size():
		var l: Label = items[i]
		l.text = ("> " if i == cur else "  ") + _row_text(i)
		l.modulate.a = 1.0 if i == cur else 0.68
	sel_bg.position = Vector2(4.0, cur * ROW_HEIGHT + 2.0)

	var lines: Array = []
	if Paths.mods.is_empty():
		lines.append("No mods found. Put a mod folder (with _polymod_meta.json) in the folder above and press Reload.")
	for w in Paths.mod_log:
		lines.append("- " + str(w))
	for w in HxBridge.warnings:
		lines.append("- script: " + str(w))
	if lines.size() > 14:
		lines = lines.slice(lines.size() - 14)
	log_label.text = "\n".join(lines)

func _ensure_cur_visible(immediate := false) -> void:
	var row_top := cur * ROW_HEIGHT
	var row_bottom := row_top + ROW_HEIGHT
	var pad := 6.0
	if row_top < target_scroll_y + pad:
		target_scroll_y = clampf(row_top - pad, 0.0, max_scroll)
	elif row_bottom > target_scroll_y + list_rect.size.y - pad:
		target_scroll_y = clampf(row_bottom - list_rect.size.y + pad, 0.0, max_scroll)
	if immediate:
		scroll_y = target_scroll_y
	_saved_scroll = target_scroll_y

func _apply_scroll() -> void:
	scroll_y = clampf(scroll_y, 0.0, max_scroll)
	list_content.position.y = -scroll_y
	var overflows := max_scroll > 0.5
	scrollbar_track.visible = overflows
	scroll_up_ind.visible = overflows and scroll_y > 2.0
	scroll_down_ind.visible = overflows and scroll_y < max_scroll - 2.0
	if overflows:
		var content_h := maxf(list_rect.size.y, rows.size() * ROW_HEIGHT)
		var track_h := scrollbar_track.size.y
		var thumb_h := clampf(track_h * (list_rect.size.y / content_h), 26.0, track_h)
		var ratio := scroll_y / max_scroll
		scrollbar_thumb.position = Vector2(0.0, (track_h - thumb_h) * ratio)
		scrollbar_thumb.size = Vector2(SCROLLBAR_W, thumb_h)

func _process(delta: float) -> void:
	if not _drag_active and absf(scroll_y - target_scroll_y) > 0.25:
		scroll_y = lerpf(scroll_y, target_scroll_y, clampf(delta * 18.0, 0.0, 1.0))
		if absf(scroll_y - target_scroll_y) <= 0.5:
			scroll_y = target_scroll_y
		_apply_scroll()

func _activate() -> void:
	var r: Array = rows[cur]
	if r[0] == "reload":
		_reload()
		return
	for m in Paths.mods:
		if m["id"] == r[1]:
			Save.set_mod_enabled(m["id"], not m["enabled"])
	_reload()

func _reload() -> void:
	if input_locked:
		return
	input_locked = true
	_saved_cur = cur
	_saved_scroll = target_scroll_y
	GlobalAudio.sfx("confirmMenu", 0.5)
	Transition.switch_state("res://scripts/ui/BootState.gd", {
		"next": "res://scripts/ui/ModsState.gd",
		"next_params": {
			"reloaded": true,
			"select_index": cur,
			"scroll_y": target_scroll_y,
		},
		"force_reload": true,
	}, false)

func on_up() -> void:
	cur = wrapi(cur - 1, 0, rows.size())
	_saved_cur = cur
	GlobalAudio.sfx("scrollMenu", 0.4)
	_ensure_cur_visible()
	_refresh()

func on_down() -> void:
	cur = wrapi(cur + 1, 0, rows.size())
	_saved_cur = cur
	GlobalAudio.sfx("scrollMenu", 0.4)
	_ensure_cur_visible()
	_refresh()

func on_accept() -> void: _activate()
func on_left() -> void: _activate()
func on_right() -> void: _activate()

func on_tap(pos: Vector2) -> void:
	if not list_rect.has_point(pos):
		return
	var local_y := (pos.y - list_rect.position.y) + scroll_y
	var i := int(floor(local_y / ROW_HEIGHT))
	if i < 0 or i >= rows.size():
		return
	if i == cur:
		_activate()
	else:
		cur = i
		_saved_cur = cur
		_ensure_cur_visible()
		_refresh()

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
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and max_scroll > 0.0:
			target_scroll_y = clampf(target_scroll_y - WHEEL_STEP, 0.0, max_scroll)
			_saved_scroll = target_scroll_y
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and max_scroll > 0.0:
			target_scroll_y = clampf(target_scroll_y + WHEEL_STEP, 0.0, max_scroll)
			_saved_scroll = target_scroll_y
	elif event is InputEventScreenTouch:
		if event.index != 0:
			return
		if event.pressed:
			_drag_active = true
			_drag_moved = false
			_drag_started_in_list = list_rect.has_point(event.position)
			_drag_start = event.position
			_drag_last = event.position
		else:
			var was_drag := _drag_moved
			_drag_active = false
			_drag_moved = false
			if not was_drag:
				if _back_button_hit(event.position):
					_do_back()
				else:
					on_tap(event.position)
	elif event is InputEventScreenDrag and _drag_active and event.index == 0:
		if not _drag_moved and event.position.distance_to(_drag_start) >= DRAG_THRESHOLD:
			_drag_moved = true
		if _drag_moved and _drag_started_in_list and max_scroll > 0.0:
			var dy: float = event.position.y - _drag_last.y
			target_scroll_y = clampf(target_scroll_y - dy, 0.0, max_scroll)
			scroll_y = target_scroll_y
			_saved_scroll = target_scroll_y
			_apply_scroll()
		_drag_last = event.position

func on_back() -> void:
	input_locked = true
	GlobalAudio.sfx("cancelMenu", 0.6)
	Transition.switch_state("res://scripts/ui/OptionsState.gd")

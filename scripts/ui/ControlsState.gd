extends MenuBase
## Options -> Controls (PC only): V-Slice style keyboard rebinding.
## Rows: NOTES / UI / VOLUME groups, 3 binding slots each, plus RESET TO DEFAULTS.
## Enter / click: rebind the selected slot (press a key, Backspace: unbind, Esc: cancel).

const ROW_H := 40.0
const HEADER_H := 34.0
const TOP := 92.0
const BOTTOM := 118.0

var rows: Array[Dictionary] = []   # {"kind": header|bind|reset, "action", "label", "y", "h"}
var cur := 0
var slot := 0
var scroll := 0.0
var listening := false
var listen_armed := false   # ignore the key press that started listening

var list_root: Node2D
var sel_bg: Panel
var row_nodes: Array = []
var desc: Label
var prompt_layer: CanvasLayer
var prompt_label: Label
var message := ""

static var saved_cur := 0
static var saved_slot := 0

func _ready() -> void:
	if not Save.is_pc():
		Transition.switch_state("res://scripts/ui/OptionsState.gd", {"select": "preferences"}, false)
		return
	GlobalAudio.play_menu_music()
	var vp := vs()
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

	var title := MenuBase.make_label("CONTROLS", 40, Color.WHITE)
	title.position = Vector2(0, 18)
	title.size = Vector2(vp.x, 56)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title)
	var sub := MenuBase.make_label("Keyboard", 22, Color("#B9C3FF"))
	sub.position = Vector2(vp.x - 260, 30)
	sub.size = Vector2(220, 36)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(sub)

	_build_rows()
	cur = clampi(saved_cur, 0, rows.size() - 1)
	slot = clampi(saved_slot, 0, Save.CONTROL_SLOTS - 1)
	if rows[cur]["kind"] == "header":
		cur = _next_selectable(cur, 1)

	list_root = Node2D.new()
	add_child(list_root)
	sel_bg = Panel.new()
	sel_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list_root.add_child(sel_bg)
	_build_row_nodes()

	var foot := ColorRect.new()
	foot.color = Color(0.06, 0.06, 0.14, 0.90)
	foot.position = Vector2(0, vp.y - 78)
	foot.size = Vector2(vp.x, 78)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(foot)
	desc = MenuBase.make_label("", 21, Color("#EAEFFF"))
	desc.position = Vector2(40, vp.y - 72)
	desc.size = Vector2(vp.x - 80, 66)
	desc.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(desc)

	_build_prompt()
	_refresh()
	_ensure_visible()

func _build_rows() -> void:
	rows.clear()
	var y := 0.0
	for c in Save.CONTROL_LIST:
		if c.has("header"):
			rows.append({"kind": "header", "label": c["header"], "y": y, "h": HEADER_H})
			y += HEADER_H
		rows.append({"kind": "bind", "action": c["id"], "label": c["label"], "y": y, "h": ROW_H})
		y += ROW_H
	rows.append({"kind": "header", "label": "", "y": y, "h": 12.0})
	y += 12.0
	rows.append({"kind": "reset", "label": "RESET TO DEFAULTS", "y": y, "h": ROW_H + 6.0})

func _list_w() -> float:
	return minf(vs().x - 80.0, 900.0)

func _list_x() -> float:
	return (vs().x - _list_w()) * 0.5

func _slot_w() -> float:
	return 170.0

func _slot_x(i: int) -> float:
	var w := _list_w()
	var total := _slot_w() * Save.CONTROL_SLOTS
	return _list_x() + w - total - 20.0 + i * _slot_w()

func _build_row_nodes() -> void:
	row_nodes.clear()
	for r in rows:
		var d := {}
		if r["kind"] == "header":
			if str(r["label"]) != "":
				var h := MenuBase.make_label(str(r["label"]), 24, Color("#FFE45E"))
				h.position = Vector2(_list_x() + 16.0, 0)
				h.size = Vector2(300, HEADER_H)
				h.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				list_root.add_child(h)
				d["header"] = h
		elif r["kind"] == "bind":
			var l := MenuBase.make_label(str(r["label"]), 26, Color.WHITE)
			l.position = Vector2(_list_x() + 48.0, 0)
			l.size = Vector2(260, ROW_H)
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			list_root.add_child(l)
			d["label"] = l
			var cells: Array = []
			var boxes: Array = []
			for i in Save.CONTROL_SLOTS:
				var b := Panel.new()
				b.mouse_filter = Control.MOUSE_FILTER_IGNORE
				b.position = Vector2(_slot_x(i) + 6.0, 0)
				b.size = Vector2(_slot_w() - 12.0, ROW_H - 6.0)
				list_root.add_child(b)
				boxes.append(b)
				var c := MenuBase.make_label("", 22, Color.WHITE)
				c.position = b.position
				c.size = b.size
				c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				c.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				list_root.add_child(c)
				cells.append(c)
			d["cells"] = cells
			d["boxes"] = boxes
		else:
			var l2 := MenuBase.make_label(str(r["label"]), 28, Color.WHITE)
			l2.position = Vector2(_list_x(), 0)
			l2.size = Vector2(_list_w(), ROW_H + 6.0)
			l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l2.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			list_root.add_child(l2)
			d["label"] = l2
		row_nodes.append(d)

func _build_prompt() -> void:
	prompt_layer = CanvasLayer.new()
	prompt_layer.layer = 60
	prompt_layer.visible = false
	add_child(prompt_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.size = vs()
	prompt_layer.add_child(dim)
	prompt_label = MenuBase.make_label("", 32, Color.WHITE)
	prompt_label.size = vs()
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt_layer.add_child(prompt_label)

static func key_name(k: int) -> String:
	match k:
		KEY_NONE: return "---"
		KEY_EQUAL: return "="
		KEY_PLUS: return "+"
		KEY_MINUS: return "-"
		KEY_KP_ADD: return "Numpad +"
		KEY_KP_SUBTRACT: return "Numpad -"
		KEY_KP_MULTIPLY: return "Numpad *"
		KEY_KP_DIVIDE: return "Numpad /"
		KEY_KP_ENTER: return "Numpad Enter"
		KEY_LEFT: return "Left"
		KEY_RIGHT: return "Right"
		KEY_UP: return "Up"
		KEY_DOWN: return "Down"
		KEY_SPACE: return "Space"
		KEY_ENTER: return "Enter"
		KEY_ESCAPE: return "Escape"
		KEY_BACKSPACE: return "Backspace"
		KEY_TAB: return "Tab"
	if k >= KEY_KP_0 and k <= KEY_KP_9:
		return "Numpad %d" % (k - KEY_KP_0)
	var s := OS.get_keycode_string(k)
	return s if s != "" else "Key %d" % k

func _refresh() -> void:
	for i in rows.size():
		var r: Dictionary = rows[i]
		var d: Dictionary = row_nodes[i]
		var y: float = TOP + float(r["y"]) - scroll
		if r["kind"] == "header":
			if d.has("header"):
				(d["header"] as Label).position.y = y
		elif r["kind"] == "bind":
			var keys := Save.bound_keys(str(r["action"]))
			(d["label"] as Label).position.y = y
			(d["label"] as Label).modulate.a = 1.0 if i == cur else 0.7
			for s in Save.CONTROL_SLOTS:
				var c: Label = d["cells"][s]
				var b: Panel = d["boxes"][s]
				c.position.y = y + 3.0
				b.position.y = y + 3.0
				c.text = key_name(int(keys[s]))
				var active := i == cur and s == slot
				var sb := StyleBoxFlat.new()
				sb.bg_color = Color(0.95, 0.85, 0.30, 0.95) if active else Color(0.10, 0.11, 0.24, 0.75)
				sb.border_color = Color(1, 1, 1, 0.7) if active else Color(0.5, 0.55, 0.9, 0.3)
				sb.set_border_width_all(2 if active else 1)
				sb.set_corner_radius_all(8)
				b.add_theme_stylebox_override("panel", sb)
				c.add_theme_color_override("font_color", Color(0.08, 0.08, 0.12) if active else (Color.WHITE if i == cur else Color(0.82, 0.85, 0.96)))
				if active and listening:
					c.text = "?"
		else:
			(d["label"] as Label).position.y = y
			(d["label"] as Label).add_theme_color_override("font_color", Color("#FFE45E") if i == cur else Color(0.85, 0.85, 0.95))
	var cr: Dictionary = rows[cur]
	var sb2 := StyleBoxFlat.new()
	sb2.bg_color = Color(0.24, 0.28, 0.60, 0.55)
	sb2.set_corner_radius_all(10)
	sel_bg.add_theme_stylebox_override("panel", sb2)
	sel_bg.position = Vector2(_list_x(), TOP + float(cr["y"]) - scroll - 2.0)
	sel_bg.size = Vector2(_list_w(), float(cr["h"]))
	sel_bg.visible = cr["kind"] != "bind"
	# clip rows outside the list area
	var bottom := vs().y - BOTTOM
	for i in rows.size():
		var r2: Dictionary = rows[i]
		var y2: float = TOP + float(r2["y"]) - scroll
		var vis := y2 >= TOP - 4.0 and y2 + float(r2["h"]) <= bottom + 4.0
		for n in (row_nodes[i] as Dictionary).values():
			if n is Array:
				for m in n:
					(m as CanvasItem).visible = vis
			else:
				(n as CanvasItem).visible = vis
	if sel_bg.position.y < TOP - 4.0 or sel_bg.position.y + sel_bg.size.y > bottom + 4.0:
		sel_bg.visible = false
	if message != "":
		desc.text = message
	elif cr["kind"] == "reset":
		desc.text = "Restore every keyboard binding to the default keys.    Enter: select    Esc: back"
	else:
		desc.text = "Enter: rebind    Left/Right: slot    Up/Down: move    Esc: back"

func _next_selectable(from: int, dir: int) -> int:
	var i := from
	for _n in rows.size():
		i = posmod(i + dir, rows.size())
		if rows[i]["kind"] != "header":
			return i
	return from

func _ensure_visible() -> void:
	var r: Dictionary = rows[cur]
	var view_h := vs().y - BOTTOM - TOP
	var top: float = float(r["y"])
	if cur <= 2:
		top = 0.0
	if top < scroll:
		scroll = top
	elif top + float(r["h"]) > scroll + view_h:
		scroll = top + float(r["h"]) - view_h
	var total: float = float(rows[-1]["y"]) + float(rows[-1]["h"])
	scroll = clampf(scroll, 0.0, maxf(0.0, total - view_h))
	_refresh()

func on_up() -> void:
	if listening: return
	cur = _next_selectable(cur, -1)
	message = ""
	GlobalAudio.sfx("scrollMenu", 0.4)
	_ensure_visible()

func on_down() -> void:
	if listening: return
	cur = _next_selectable(cur, 1)
	message = ""
	GlobalAudio.sfx("scrollMenu", 0.4)
	_ensure_visible()

func on_left() -> void:
	if listening: return
	slot = posmod(slot - 1, Save.CONTROL_SLOTS)
	_refresh()

func on_right() -> void:
	if listening: return
	slot = posmod(slot + 1, Save.CONTROL_SLOTS)
	_refresh()

func on_accept() -> void:
	if listening: return
	message = ""
	if rows[cur]["kind"] == "reset":
		Save.reset_key_binds()
		GlobalAudio.sfx("confirmMenu", 0.6)
		message = "All bindings reset to defaults."
		_refresh()
		return
	_start_listening()

func _start_listening() -> void:
	listening = true
	listen_armed = false
	VolumeKeys.suspended = true
	var r: Dictionary = rows[cur]
	prompt_label.text = "Press any key to rebind\n%s (slot %d)\n\nBackspace: unbind\nEscape: cancel" % [str(r["label"]), slot + 1]
	prompt_layer.visible = true
	_refresh()

func _stop_listening() -> void:
	listening = false
	prompt_layer.visible = false
	VolumeKeys.suspended = false
	_refresh()

func on_back() -> void:
	if listening: return
	saved_cur = cur
	saved_slot = slot
	GlobalAudio.sfx("cancelMenu", 0.6)
	input_locked = true
	Transition.switch_state("res://scripts/ui/OptionsState.gd", {"select": "controls"})

func _input(event: InputEvent) -> void:
	if not listening or not (event is InputEventKey):
		return
	get_viewport().set_input_as_handled()
	if not event.pressed or event.echo:
		return
	var k: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if event.keycode == KEY_ESCAPE:
		GlobalAudio.sfx("cancelMenu", 0.5)
		_stop_listening()
		return
	var action := str(rows[cur]["action"])
	var err := ""
	if event.keycode == KEY_BACKSPACE:
		err = Save.set_bound_key(action, slot, KEY_NONE)
	else:
		err = Save.set_bound_key(action, slot, k)
	if err != "":
		message = err
		GlobalAudio.sfx("cancelMenu", 0.5)
	else:
		message = ""
		GlobalAudio.sfx("confirmMenu", 0.5)
	_stop_listening()

func on_tap(pos: Vector2) -> void:
	if listening:
		return
	for i in rows.size():
		var r: Dictionary = rows[i]
		if r["kind"] == "header":
			continue
		var y: float = TOP + float(r["y"]) - scroll
		if pos.y < y or pos.y >= y + float(r["h"]) or pos.x < _list_x() or pos.x > _list_x() + _list_w():
			continue
		if r["kind"] == "bind":
			for s in Save.CONTROL_SLOTS:
				if pos.x >= _slot_x(s) and pos.x < _slot_x(s) + _slot_w():
					slot = s
		var same := i == cur
		cur = i
		message = ""
		_ensure_visible()
		if same or r["kind"] == "reset":
			on_accept()
		return

func _exit_tree() -> void:
	VolumeKeys.suspended = false

class_name ModMenuOffer
extends Node2D
## Reusable "a mod provides a custom menu" offer banner (Main Menu and Pause menu).
## Two buttons: the mod option (left) and "Keep Vanilla" (right). Touch/mouse: tap a button.
## Keyboard/gamepad: Left/Right pick a button, Accept confirms it, Back keeps the vanilla menu.

signal accepted
signal dismissed

var message := "A mod includes a custom menu. Use it?"
var accept_label := "Use Mod Menu"
var keep_label := "Keep Vanilla"
var sel := 1  # default highlight: Keep Vanilla (accidental Accept keeps the standard menu)
var _panel: ColorRect
var _label: Label
var _buttons: Array = []  # [ColorRect, Label]
var _rects: Array = []    # Rect2 in this node's parent space
var _closed := false

func setup(msg: String, accept_text: String, keep_text := "Keep Vanilla") -> void:
	message = msg
	accept_label = accept_text
	keep_label = keep_text

func _ready() -> void:
	z_index = 90
	var vs := get_viewport_rect().size
	var w := minf(vs.x - 40.0, 760.0)
	var h := 132.0
	var x := (vs.x - w) * 0.5
	var y := vs.y - h - 18.0
	_panel = ColorRect.new()
	_panel.color = Color(0.04, 0.04, 0.1, 0.88)
	_panel.position = Vector2(x, y)
	_panel.size = Vector2(w, h)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	var border := ColorRect.new()
	border.color = Color(0.55, 0.6, 1.0, 0.9)
	border.position = Vector2(x, y)
	border.size = Vector2(w, 3)
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(border)
	_label = MenuBase.make_label(message, 24)
	_label.position = Vector2(x + 16, y + 12)
	_label.size = Vector2(w - 32, 40)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	var bw := (w - 48.0) * 0.5
	var bh := 54.0
	for i in 2:
		var b := ColorRect.new()
		b.position = Vector2(x + 16 + i * (bw + 16), y + h - bh - 14)
		b.size = Vector2(bw, bh)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(b)
		var t := MenuBase.make_label(accept_label if i == 0 else keep_label, 26)
		t.position = b.position
		t.size = b.size
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(t)
		_buttons.append([b, t])
		_rects.append(Rect2(b.position, b.size))
	var hint := MenuBase.make_label("Left/Right: choose    Accept: confirm    Back: keep vanilla", 15, Color(0.8, 0.82, 0.95))
	hint.position = Vector2(x + 16, y + 50)
	hint.size = Vector2(w - 32, 22)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not Save.use_touch():
		add_child(hint)
	_refresh()

## Runs before any _unhandled_input (the vanilla pause menu handles keys there).
func _input(event: InputEvent) -> void:
	if handle_input(event):
		get_viewport().set_input_as_handled()

func _refresh() -> void:
	for i in _buttons.size():
		var b: ColorRect = _buttons[i][0]
		var t: Label = _buttons[i][1]
		b.color = Color(0.36, 0.42, 0.95, 0.95) if i == sel else Color(0.16, 0.17, 0.28, 0.95)
		t.modulate.a = 1.0 if i == sel else 0.7

func _choose(i: int) -> void:
	if _closed:
		return
	_closed = true
	if i == 0:
		GlobalAudio.sfx("confirmMenu", 0.7)
		accepted.emit()
	else:
		GlobalAudio.sfx("cancelMenu", 0.6)
		dismissed.emit()

## Returns true when the event was consumed by the offer.
func handle_input(event: InputEvent) -> bool:
	if _closed:
		return false
	if event.is_action_pressed("menu_left") or event.is_action_pressed("menu_right") or event.is_action_pressed("menu_up") or event.is_action_pressed("menu_down"):
		sel = 1 - sel
		GlobalAudio.sfx("scrollMenu", 0.4)
		_refresh()
		return true
	if event.is_action_pressed("accept"):
		_choose(sel)
		return true
	if event.is_action_pressed("back"):
		_choose(1)
		return true
	if event is InputEventScreenTouch and event.pressed:
		for i in _rects.size():
			if (_rects[i] as Rect2).grow(6).has_point(event.position):
				sel = i
				_refresh()
				_choose(i)
				return true
		# Swallow taps on the panel so the menu underneath does not react.
		if _panel and Rect2(_panel.position, _panel.size).has_point(event.position):
			return true
	elif event is InputEventScreenTouch or event is InputEventScreenDrag:
		if _panel and Rect2(_panel.position, _panel.size).has_point(event.position):
			return true
	return false

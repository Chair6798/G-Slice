extends Node
## PC volume keys (V-Slice / Flixel): Volume Up / Down / Mute with the small sound tray popup.
## Defaults: + / = and numpad + (up), - and numpad - (down), 0 and numpad 0 (mute); rebindable in Options -> Controls.
## Steps are 10 %. Volume and mute are saved in user://save.cfg. Disabled on Android.

const STEP := 0.1
const TRAY_SCALE := 0.30
const TRAY_TIME := 1.0

## Set by the Controls menu while it waits for a key, so the pressed key is not also a volume change.
var suspended := false

var volume := 1.0
var muted := false

var _layer: CanvasLayer
var _tray: Control
var _bars: Array[TextureRect] = []
var _timer := 0.0
var _shown := false
var _y := -100.0
var _target_y := -100.0
var _alpha := 0.0
var _target_alpha := 0.0
var _tray_h := 44.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not Save.is_pc():
		set_process(false)
		set_process_input(false)
		return
	volume = Save.master_volume
	muted = Save.master_muted
	_apply()
	_build_tray()

func _build_tray() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 120
	add_child(_layer)
	_tray = Control.new()
	_tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_tray)
	var bg := TextureRect.new()
	bg.texture = load(Paths.image("soundtray/volumebox"))
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.scale = Vector2(TRAY_SCALE, TRAY_SCALE)
	_tray.add_child(bg)
	var size: Vector2 = bg.texture.get_size() * TRAY_SCALE
	_tray.size = size
	_tray_h = size.y
	var backing := _bar_rect("soundtray/bars_10")
	backing.modulate.a = 0.4
	_tray.add_child(backing)
	for i in range(1, 11):
		var b := _bar_rect("soundtray/bars_%d" % i)
		_tray.add_child(b)
		_bars.append(b)
	_y = -_tray_h - 10.0
	_target_y = _y
	_tray.position.y = _y
	_tray.visible = false
	_center()
	get_viewport().size_changed.connect(_center)

func _bar_rect(path: String) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load(Paths.image(path))
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.scale = Vector2(TRAY_SCALE, TRAY_SCALE)
	t.position = Vector2(9, 5)
	return t

func _center() -> void:
	if _tray:
		_tray.position.x = (get_viewport().get_visible_rect().size.x - _tray.size.x) * 0.5

func _apply() -> void:
	var idx := AudioServer.get_bus_index("Master")
	if idx < 0:
		return
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(idx, muted or volume <= 0.0)

func level() -> int:
	## 0..10 bars
	if muted or volume <= 0.0:
		return 0
	return clampi(int(round(volume * 10.0)), 0, 10)

func _save() -> void:
	Save.master_volume = volume
	Save.master_muted = muted
	Save.save_settings()

func _input(event: InputEvent) -> void:
	if suspended or DebugConsole.is_open:
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.is_action_pressed("volume_up"):
		change(1)
	elif event.is_action_pressed("volume_down"):
		change(-1)
	elif event.is_action_pressed("volume_mute"):
		muted = not muted
		_apply()
		_save()
		_show(0)
	else:
		return
	get_viewport().set_input_as_handled()

func change(dir: int) -> void:
	if dir > 0:
		if muted:
			muted = false
		volume = clampf(snappedf(volume + STEP, STEP), 0.0, 1.0)
	else:
		volume = clampf(snappedf(volume - STEP, STEP), 0.0, 1.0)
	_apply()
	_save()
	_show(dir)

func _show(dir: int) -> void:
	if _tray == null:
		return
	var snd := ""
	if dir > 0:
		snd = "soundtray/VolMAX" if volume >= 1.0 else "soundtray/Volup"
	elif dir < 0:
		snd = "soundtray/Voldown"
	if snd != "" and not muted:
		GlobalAudio.play_sound(Paths.sound(snd))
	var lv := level()
	for i in _bars.size():
		_bars[i].visible = i < lv
	_shown = true
	_timer = TRAY_TIME
	_target_y = 10.0
	_target_alpha = 1.0
	_tray.visible = true

func _process(delta: float) -> void:
	if _tray == null:
		return
	var silent := muted or volume <= 0.0
	if not silent:
		if _timer > 0.0:
			_timer -= delta
			if _timer <= 0.0:
				_target_y = -_tray_h - 10.0
				_target_alpha = 0.0
		elif _shown and _y <= -_tray_h:
			_shown = false
			_tray.visible = false
	elif not _tray.visible:
		# Muted: keep the tray visible (Flixel behaviour)
		_tray.visible = true
		_shown = true
		_target_y = 10.0
		_target_alpha = 1.0
	_y = lerpf(_y, _target_y, 1.0 - pow(0.768, delta * 60.0))
	_alpha = lerpf(_alpha, _target_alpha, 1.0 - pow(0.307, delta * 60.0))
	_tray.position.y = _y
	_tray.modulate.a = _alpha

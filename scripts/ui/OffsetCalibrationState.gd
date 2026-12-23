extends MenuBase
## Audio offset calibration: a sample-accurate click track (120 BPM, generated in code) plays;
## the player taps on each click. The median of (tap time - nearest click in the *mixed* audio position)
## is the delay between the engine and what the player hears + touch latency, i.e. the audio offset.

const BPM := 120.0
const BEAT_MS := 60000.0 / BPM
const MIX_RATE := 44100
const SKIP_TAPS := 4     # first taps are usually off while the player finds the beat
const NEED_TAPS := 16

var player: AudioStreamPlayer
var errors: Array = []
var taps := 0
var info: Label
var result_label: Label
var flash: ColorRect
var measured := NAN
var _last_flash_beat := -1

func _ready() -> void:
	GlobalAudio.stop_music()
	var bg := ColorRect.new(); bg.color = Color("#1b1b2a"); bg.size = vs(); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	flash = ColorRect.new(); flash.color = Color(1, 1, 1, 0); flash.size = vs(); flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)
	var title := MenuBase.make_label("AUDIO OFFSET CALIBRATION", 40)
	title.position = Vector2(safe_rect().position.x + 40, 30)
	add_child(title)
	info = MenuBase.make_label("Tap the screen (or press Space/Enter) in time with the clicks.\nThe flash is the visual beat with the CURRENT offset (%d ms)." % int(Save.audio_offset_ms), 24)
	info.position = Vector2(safe_rect().position.x + 40, 110)
	add_child(info)
	result_label = MenuBase.make_label("", 32, Color("#FDE871"))
	result_label.position = Vector2(safe_rect().position.x + 40, 260)
	add_child(result_label)
	add_back_button()
	player = AudioStreamPlayer.new()
	player.stream = _make_click_loop()
	add_child(player)
	player.play()
	_update_text()

## One looping beat: a short 1.5 kHz click with fast decay at sample 0, then silence (exactly 500 ms).
func _make_click_loop() -> AudioStreamWAV:
	var n := int(MIX_RATE * BEAT_MS / 1000.0)
	var data := PackedByteArray()
	data.resize(n * 2)
	var click_len := int(MIX_RATE * 0.025)
	for i in click_len:
		var t := float(i) / MIX_RATE
		var v := sin(TAU * 1500.0 * t) * exp(-t * 180.0) * 0.8
		data.encode_s16(i * 2, int(v * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = MIX_RATE
	w.stereo = false
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	return w

func _audio_ms() -> float:
	# Mixed position of the click loop (wraps every beat) + whole beats elapsed are not needed:
	# only the phase within the beat matters.
	return GlobalAudio.raw_position_ms(player)

func _process(_delta: float) -> void:
	# Visual beat flash using the current offset (should line up with the click you hear)
	var heard := _audio_ms() - GlobalAudio.latency_ms()
	var phase := fposmod(heard, BEAT_MS)
	flash.color.a = 0.25 * clampf(1.0 - phase / 120.0, 0.0, 1.0)

func _register_tap() -> void:
	var phase := fposmod(_audio_ms(), BEAT_MS)
	var err := phase if phase < BEAT_MS / 2.0 else phase - BEAT_MS  # signed distance to nearest click
	taps += 1
	if taps > SKIP_TAPS:
		errors.append(err)
		if errors.size() > 32:
			errors.pop_front()
	if errors.size() >= 4:
		var sorted := errors.duplicate()
		sorted.sort()
		measured = sorted[sorted.size() / 2]
	_update_text()

func _update_text() -> void:
	var txt := "Taps: %d / %d" % [mini(errors.size(), NEED_TAPS), NEED_TAPS]
	if not is_nan(measured):
		txt += "\nMeasured: %d ms   (current: %d ms)" % [int(round(measured)), int(Save.audio_offset_ms)]
	if errors.size() >= NEED_TAPS:
		txt += "\n\nDone! Press Back to save %d ms." % int(round(measured))
	result_label.text = txt

func _unhandled_input(event: InputEvent) -> void:
	if input_locked:
		return
	if event is InputEventScreenTouch and event.pressed and event.index == 0:
		if _back_button_hit(event.position):
			_do_back()
		else:
			_register_tap()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("accept") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE):
		_register_tap()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("back"):
		_do_back()

func on_back() -> void:
	input_locked = true
	if errors.size() >= NEED_TAPS and not is_nan(measured):
		Save.audio_offset_ms = clampf(round(measured), -300.0, 500.0)
		Save.save_settings()
	player.stop()
	GlobalAudio.sfx("cancelMenu", 0.6)
	Transition.switch_state("res://scripts/ui/OptionsState.gd")

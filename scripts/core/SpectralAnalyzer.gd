class_name SpectralAnalyzer
extends HxApi.Shim
## Real-time audio spectrum analyzer backed by Godot's AudioEffectSpectrumAnalyzer.
## Implements V-Slice's funkin.vis.dsp.SpectralAnalyzer API (logarithmic bands, dB normalization,
## smooth decay via maxDelta, and peak hold/decay).

const LN10 := 2.302585092994046

var _audio_source = null
var _player: AudioStreamPlayer = null
var _bus_name: String = "Music"

var _bar_count: int = 7
var minDb: float = -70.0
var maxDb: float = -20.0
var _min_freq: float = 50.0
var _max_freq: float = 22000.0
var _fft_n: int = 1024
var maxDelta: float = 0.01
var peakHold: int = 30

# Frequency band edges: Array of Vector2(f_lo, f_hi)
var _bands: Array[Vector2] = []
var _prev_values: PackedFloat32Array = PackedFloat32Array()
var _prev_peaks: PackedFloat32Array = PackedFloat32Array()
var _peak_timers: PackedInt32Array = PackedInt32Array()
var levels: Array = []


func _init(audio_source = null, bar_count: int = 7, max_delta: float = 0.01, peak_hold: int = 30) -> void:
	_bar_count = maxi(1, bar_count)
	maxDelta = maxf(0.0001, max_delta)
	peakHold = maxi(0, peak_hold)
	set_audio_source(audio_source)
	_calc_bars()


func hx_type_name() -> String:
	return "SpectralAnalyzer"


func set_audio_source(src) -> void:
	_audio_source = src
	_player = null
	_bus_name = GlobalAudio.MUSIC_BUS
	if src == null:
		return
	if src is String:
		_bus_name = src if AudioServer.get_bus_index(src) >= 0 else "Master"
		return
	if src is AudioStreamPlayer:
		_player = src
		_bus_name = String(src.bus) if String(src.bus) != "" else "Master"
		return
	if src is Object and "player" in src:
		var p = src.player
		if p is AudioStreamPlayer and is_instance_valid(p):
			_player = p
			_bus_name = String(p.bus) if String(p.bus) != "" else "Master"


func calcBars(bar_count: int, peak_hold: int = -1) -> void:
	_bar_count = maxi(1, bar_count)
	if peak_hold >= 0:
		peakHold = peak_hold
	_calc_bars()


func _calc_bars() -> void:
	_bands.clear()
	var lo := maxf(10.0, _min_freq)
	var hi := maxf(lo + 1.0, _max_freq)
	var log_lo := log(lo) / LN10
	var log_hi := log(hi) / LN10
	for i in _bar_count:
		var t0 := float(i) / float(_bar_count)
		var t1 := float(i + 1) / float(_bar_count)
		var f0 := pow(10.0, lerpf(log_lo, log_hi, t0))
		var f1 := pow(10.0, lerpf(log_lo, log_hi, t1))
		_bands.append(Vector2(f0, f1))
	_prev_values.resize(_bar_count)
	_prev_peaks.resize(_bar_count)
	_peak_timers.resize(_bar_count)
	_prev_values.fill(0.0)
	_prev_peaks.fill(0.0)
	_peak_timers.fill(0)


func get_bands() -> Array[Vector2]:
	return _bands


func get_bus_name() -> String:
	return _bus_name


func _is_source_playing() -> bool:
	if _player != null:
		if not is_instance_valid(_player):
			return false
		return _player.playing and not _player.stream_paused
	return true


func getLevels(out_levels = null) -> Array:
	var mags: Array[float] = []
	mags.resize(_bar_count)
	mags.fill(0.0)

	if _is_source_playing():
		var inst: AudioEffectSpectrumAnalyzerInstance = GlobalAudio.get_spectrum_analyzer(_bus_name)
		if inst != null:
			var bin_hz: float = maxf(20.0, AudioServer.get_mix_rate() / 2048.0)
			for i in _bar_count:
				var band: Vector2 = _bands[i]
				var q_lo: float = maxf(band.x, bin_hz)
				var q_hi: float = maxf(band.y, q_lo + bin_hz)
				var mv: Vector2 = inst.get_magnitude_for_frequency_range(
					q_lo, q_hi, AudioEffectSpectrumAnalyzerInstance.MAGNITUDE_MAX
				)
				mags[i] = maxf(mv.x, mv.y)

	return compute_levels_from_magnitudes(mags, out_levels)


## Pure DSP math helper: converts linear magnitudes per band into normalized [0..1] {value, peak} bars.
func compute_levels_from_magnitudes(mags: Array, out_levels = null) -> Array:
	var result: Array = out_levels if out_levels is Array else []
	while result.size() < _bar_count:
		result.append({"value": 0.0, "peak": 0.0})
	if result.size() > _bar_count:
		result.resize(_bar_count)

	var db_span := maxf(0.001, maxDb - minDb)
	for i in _bar_count:
		var mag := float(mags[i]) if i < mags.size() else 0.0
		var raw_val := 0.0
		if mag > 1e-9:
			var db := linear_to_db(mag)
			raw_val = clampf((db - minDb) / db_span, 0.0, 1.0)

		var prev_v := _prev_values[i]
		var val := raw_val if raw_val >= prev_v else maxf(raw_val, prev_v - maxDelta)
		_prev_values[i] = val

		var prev_p := _prev_peaks[i]
		var peak := prev_p
		if val >= prev_p:
			peak = val
			_peak_timers[i] = peakHold
		elif _peak_timers[i] > 0:
			_peak_timers[i] -= 1
			peak = prev_p
		else:
			peak = maxf(val, prev_p - maxDelta * 0.5)
		_prev_peaks[i] = peak

		var entry = result[i]
		if entry is Dictionary:
			entry["value"] = val
			entry["peak"] = peak
		else:
			result[i] = {"value": val, "peak": peak}

	levels = result
	return result


# ------------------------------------------------------------------ HScript property accessors
func hx_get_barCount() -> int: return _bar_count
func hx_set_barCount(v) -> void:
	var n := maxi(1, int(HxApi.num(v, 7)))
	if n != _bar_count:
		_bar_count = n
		_calc_bars()

func hx_get_minDb() -> float: return minDb
func hx_set_minDb(v) -> void: minDb = HxApi.num(v, -70.0)

func hx_get_maxDb() -> float: return maxDb
func hx_set_maxDb(v) -> void: maxDb = HxApi.num(v, -20.0)

func hx_get_minFreq() -> float: return _min_freq
func hx_set_minFreq(v) -> void:
	var f := maxf(1.0, HxApi.num(v, 50.0))
	if not is_equal_approx(f, _min_freq):
		_min_freq = f
		_calc_bars()

func hx_get_maxFreq() -> float: return _max_freq
func hx_set_maxFreq(v) -> void:
	var f := maxf(_min_freq + 1.0, HxApi.num(v, 22000.0))
	if not is_equal_approx(f, _max_freq):
		_max_freq = f
		_calc_bars()

func hx_get_fftN() -> int: return _fft_n
func hx_set_fftN(v) -> void:
	_fft_n = maxi(256, int(HxApi.num(v, 1024)))

func hx_get_maxDelta() -> float: return maxDelta
func hx_set_maxDelta(v) -> void: maxDelta = maxf(0.0001, HxApi.num(v, 0.01))

func hx_get_peakHold() -> int: return peakHold
func hx_set_peakHold(v) -> void: peakHold = maxi(0, int(HxApi.num(v, 30)))

func hx_get_levels() -> Array: return levels

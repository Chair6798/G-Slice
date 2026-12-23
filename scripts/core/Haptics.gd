class_name Haptics
extends RefCounted
## The single entry point for every vibration in the game (HScript HapticUtil.vibrate, the options test...).
## Applies the "Vibration" settings: off = no vibration at all; strength 10–100% scales amplitude and duration.

static var last_call := {}   # last vibration actually requested (for tests / --hapticlog)
static var log_on := OS.get_cmdline_user_args().has("--hapticlog")

## duration_s: seconds, amplitude: 0..1 (V-Slice HapticUtil values). Returns true if a vibration was sent.
static func vibrate(duration_s: float, amplitude := 1.0) -> bool:
	if not Save.haptics_enabled():
		if log_on: print("[haptics] skipped (disabled)")
		return false
	var s := clampf(Save.haptics_strength / 100.0, 0.0, 1.0)
	var amp := clampf(amplitude, 0.0, 1.0) * s
	if amp <= 0.0 or duration_s <= 0.0:
		return false
	# Duration scales 55%..100% with strength, so weak vibrations are also shorter.
	var ms := maxi(1, int(round(duration_s * 1000.0 * (0.5 + 0.5 * s))))
	last_call = {"ms": ms, "amplitude": amp, "t": Time.get_ticks_msec()}
	if log_on: print("[haptics] vibrate ms=%d amplitude=%.3f" % [ms, amp])
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(ms, amp)
	return true

## Options "Test" button: a clear 250 ms pulse at full requested amplitude (scaled by the strength setting).
static func test() -> bool:
	return vibrate(0.25, 1.0)

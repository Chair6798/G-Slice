extends CanvasLayer
## Global in-game Debug Console overlay (autoload).
## - Double-tap / double-click the top-left `>_` button (within 400 ms) to toggle.
## - Captures real Godot print/warning/error logs via OS.add_logger() (thread-safe).
## - Color-coded scrollable log viewer with filters, Copy, Clear, and top-mounted command bar
##   (Android soft-keyboard friendly).

const MAX_ENTRIES := 600
const DOUBLE_TAP_MS := 400
const CORNER_SIZE := Vector2(46, 32)
const CORNER_MARGIN := Vector2(10, 10)
const FPS_UPDATE_SEC := 0.25
var _fps_label: Label = null
var _fps_accum := 0.0

const COLOR_ERROR := "#FF5C5C"
const COLOR_WARN := "#FFD166"
const COLOR_HS := "#C792EA"
const COLOR_HS_ERR := "#FF7A59"
const COLOR_CMD := "#4FD1C5"
const COLOR_INFO := "#D8DEE9"
const COLOR_TIME := "#6C7A89"

enum Level { INFO, WARN, ERROR, HS, HS_ERR, CMD }

class _ConsoleLogger extends Logger:
	var mutex := Mutex.new()
	var pending: Array = []

	func _log_message(message: String, error: bool) -> void:
		var lines := message.split("\n")
		var now_ms := Time.get_ticks_msec()
		mutex.lock()
		for raw in lines:
			var line := raw.rstrip("\r")
			if line.strip_edges() == "":
				continue
			var lvl: int = Level.ERROR if error else _classify_line(line)
			pending.append({"t": now_ms, "lvl": lvl, "msg": line})
		mutex.unlock()

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		var lvl: int = Level.WARN if error_type == Logger.ERROR_TYPE_WARNING else Level.ERROR
		var text := rationale.strip_edges()
		var code_s := code.strip_edges()
		if text == "":
			text = code_s
		elif code_s != "" and code_s != text and code_s.length() <= 80:
			text = code_s + " — " + text
		if file != "":
			text += " (%s:%d)" % [file.get_file(), line]
		var now_ms := Time.get_ticks_msec()
		mutex.lock()
		pending.append({"t": now_ms, "lvl": lvl, "msg": text})
		mutex.unlock()

	func _classify_line(line: String) -> int:
		if line.find("[HScript]") != -1 or line.find("[hxlog]") != -1:
			if line.find("ERROR") != -1:
				return Level.HS_ERR
			return Level.HS
		if line.begins_with("[Mods]") and not line.begins_with("[Mods] root="):
			return Level.WARN
		if line.begins_with("ERROR:") or line.begins_with("SCRIPT ERROR:"):
			return Level.ERROR
		if line.begins_with("WARNING:"):
			return Level.WARN
		return Level.INFO

	func drain() -> Array:
		mutex.lock()
		if pending.is_empty():
			mutex.unlock()
			return []
		var out := pending
		pending = []
		mutex.unlock()
		return out

var is_open := false
var _keep_open_once := false

## Input gate: a plain Node kept as the LAST child of the root viewport, so it receives
## _input() before every other node. While the console is open it takes every keyboard
## event first, feeds it to the command LineEdit itself and marks it handled, so no game
## state (_input / _unhandled_input) ever sees keyboard input while the console is open.
var _input_gate: Node = null
## InputMap events removed while the console is open, so polling code
## (Input.is_action_pressed / is_action_just_pressed) cannot react to keyboard keys either.
var _suspended_action_events := {}

var _logger: _ConsoleLogger = null
var _boot_ms := 0
var _entries: Array = []   # {t: int, lvl: int, msg: String}
var _err_count := 0
var _warn_count := 0
var _filter := "ALL"       # ALL | ERR | WARN | HS | INFO
var _dirty := false

var _commands := {}        # name -> {usage, desc, auto_close, fn}
var _command_order: Array[String] = []
var _history: Array[String] = []
var _history_idx := -1

# UI nodes
var _root: Control
var _backdrop: ColorRect
var _panel: PanelContainer
var _title_label: Label
var _stats_label: Label
var _cmd_input: LineEdit
var _log_view: RichTextLabel
var _corner_btn: PanelContainer
var _corner_label: Label
var _corner_style_idle: StyleBoxFlat
var _corner_style_primed: StyleBoxFlat
var _corner_style_open: StyleBoxFlat
var _filter_buttons := {}  # tag -> Button
var _touch_buttons: Array = []  # [{btn: Control, cb: Callable}]

# Input state
var _last_corner_press_ms := -10000
var _corner_touch_idx := -1
var _corner_primed_until := 0
var _last_touch_ui_ms := -10000
var _log_drag_idx := -1
var _log_drag_last_y := 0.0

func _init() -> void:
	_boot_ms = Time.get_ticks_msec()
	_logger = _ConsoleLogger.new()
	OS.add_logger(_logger)

func _exit_tree() -> void:
	if _logger != null:
		OS.remove_logger(_logger)
		_logger = null
	if _input_gate != null and is_instance_valid(_input_gate):
		_input_gate.queue_free()
		_input_gate = null

func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_register_default_commands()
	_build_ui()
	_build_fps_overlay()
	_layout_ui()
	_install_input_gate()
	if not get_viewport().size_changed.is_connected(_layout_ui):
		get_viewport().size_changed.connect(_layout_ui)
	_append_entry(Level.INFO, "Debug Console ready. Double-tap '>_' or press ~ / Esc. Type 'help' for commands.")

# ================================================================== public API
func register_command(cmd_name: String, usage: String, desc: String, fn: Callable, auto_close := false) -> void:
	var key := cmd_name.to_lower()
	if not _commands.has(key):
		_command_order.append(key)
	_commands[key] = {
		"usage": usage,
		"desc": desc,
		"auto_close": auto_close,
		"fn": fn,
	}

func log_cmd(msg: String) -> void:
	_append_entry(Level.CMD, msg)

func log_info(msg: String) -> void:
	_append_entry(Level.INFO, msg)

func log_warn(msg: String) -> void:
	_append_entry(Level.WARN, msg)

func log_error(msg: String) -> void:
	_append_entry(Level.ERROR, msg)

func open() -> void:
	if is_open:
		return
	is_open = true
	_suspend_keyboard_actions()
	_keep_gate_on_top()
	_backdrop.visible = true
	_panel.visible = true
	_corner_btn.add_theme_stylebox_override("panel", _corner_style_open)
	# Release any held gameplay touches/keys so opening mid-song never sticks a lane
	HxShims.TouchUtilShim.reset_touches()
	HxShims.FlxKeysShim.reset_keys()
	var ps := _get_play_state()
	if ps != null and ps.hitbox != null:
		ps.hitbox.release_all()
	_drain_logger()
	_rebuild_log_view()
	# Always focus the command field (desktop and touch devices) so reopening the console
	# keeps typing / virtual-keyboard editing bound to the LineEdit.
	_focus_cmd_input()
	_focus_cmd_input.call_deferred()

func close() -> void:
	if not is_open:
		return
	is_open = false
	_restore_keyboard_actions()
	_backdrop.visible = false
	_panel.visible = false
	_log_drag_idx = -1
	_corner_btn.add_theme_stylebox_override("panel", _corner_style_idle)
	if _cmd_input.has_focus():
		_cmd_input.release_focus()
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()

func toggle() -> void:
	if is_open:
		close()
	else:
		open()

func corner_rect() -> Rect2:
	if _corner_btn == null:
		return Rect2(CORNER_MARGIN, CORNER_SIZE)
	return Rect2(_corner_btn.position, _corner_btn.size)

func is_corner_hit(pos: Vector2) -> bool:
	return corner_rect().grow(6.0).has_point(pos)

## Execute a command string programmatically (also used by input bar and tests).
## Several commands can be chained Source-style with ';' (outside quotes). The whole line is
## echoed and stored in history once; mod reloads requested in a chain run once at the end.
func run_command(raw_line: String) -> bool:
	var line := raw_line.strip_edges()
	if line == "":
		return false
	_history.append(line)
	if _history.size() > 60:
		_history.pop_front()
	_history_idx = _history.size()
	log_cmd("> " + line)
	var segs := _split_chain(line)
	if segs.is_empty():
		return false
	if segs.size() == 1 and not _is_suspending_wait(segs[0]):
		return _run_single(segs[0])
	return _run_segments(segs)

# ================================================================== wait (async chains)
const WAIT_EVENTS := ["songstart", "songend", "songdeath", "songcdstart", "songcdend", "menu"]
## Pending suspended chains: {id, kind: "timer"|"event", due_ms, event, rest: Array[String], label}
var _wait_jobs: Array = []
var _wait_next_id := 1
## True after PlayState was entered; cleared when a menu is reached ("menu" event).
var _was_in_song := false
var wait_events_fired: Array = []  # debug/test record of fired events

## Run chain segments in order. A 'wait timer|event' segment suspends the rest as a pending job.
func _run_segments(segs: Array) -> bool:
	_mods_defer_reload = true
	_mods_reload_pending = false
	var all_ok := true
	var i := 0
	while i < segs.size():
		var seg: String = segs[i]
		if _is_suspending_wait(seg):
			var job := _parse_wait_job(seg)
			if job.is_empty():
				all_ok = false
				break  # invalid wait: the rest of the chain is dropped
			job["rest"] = segs.slice(i + 1)
			_flush_deferred_mods(all_ok)
			_wait_jobs.append(job)
			log_info("wait #%d: %s (%d command(s) pending)" % [job["id"], job["label"], job["rest"].size()])
			return all_ok
		if not _run_single(seg):
			all_ok = false
		i += 1
	return _flush_deferred_mods(all_ok)

func _flush_deferred_mods(ok: bool) -> bool:
	_mods_defer_reload = false
	if _mods_reload_pending:
		_mods_reload_pending = false
		if not _mods_apply_reload("chain"):
			ok = false
	return ok

func _is_suspending_wait(seg: String) -> bool:
	var parts := _tokenize(seg)
	if parts.size() < 2 or str(parts[0]).to_lower() != "wait":
		return false
	var sub := str(parts[1]).to_lower()
	return sub == "timer" or sub == "event"

## Parse a duration: "10ms", "2.5s", "1m", plain number = seconds. Returns ms, or -1.0 if invalid.
func parse_wait_duration(text: String) -> float:
	var t := text.strip_edges().to_lower()
	var mult := 1000.0
	var num := t
	if t.ends_with("ms"):
		mult = 1.0; num = t.substr(0, t.length() - 2)
	elif t.ends_with("s"):
		mult = 1000.0; num = t.substr(0, t.length() - 1)
	elif t.ends_with("m"):
		mult = 60000.0; num = t.substr(0, t.length() - 1)
	num = num.strip_edges()
	if num == "" or not num.is_valid_float():
		return -1.0
	var v := num.to_float()
	if v < 0.0 or is_nan(v) or is_inf(v):
		return -1.0
	return v * mult

func _parse_wait_job(seg: String) -> Dictionary:
	var parts := _tokenize(seg)
	var sub := str(parts[1]).to_lower()
	if parts.size() < 3:
		log_error("wait %s: missing argument. Usage: %s" % [sub, "wait timer <10ms|2.5s|1m>" if sub == "timer" else "wait event <" + "|".join(WAIT_EVENTS) + ">"])
		return {}
	var arg := str(parts[2])
	var job := {"id": _wait_next_id}
	if sub == "timer":
		var ms := parse_wait_duration(arg)
		if ms < 0.0:
			log_error("wait timer: invalid duration '%s' (use e.g. 250ms, 0.5s, 10s, 1.5m)" % arg)
			return {}
		job["kind"] = "timer"
		job["due_ms"] = Time.get_ticks_msec() + int(round(ms))
		job["label"] = "timer %s" % arg
	else:
		var ev := arg.to_lower()
		if not WAIT_EVENTS.has(ev):
			log_error("wait event: unknown event '%s'. Events: %s" % [arg, ", ".join(WAIT_EVENTS)])
			return {}
		job["kind"] = "event"
		job["event"] = ev
		job["label"] = "event %s" % ev
	_wait_next_id += 1
	return job

func _resume_job(job: Dictionary) -> void:
	var rest: Array = job.get("rest", [])
	log_info("wait #%d done (%s)" % [job["id"], job["label"]])
	if not rest.is_empty():
		_run_segments(rest)

func _tick_wait_timers() -> void:
	if _wait_jobs.is_empty():
		return
	var now := Time.get_ticks_msec()
	var due: Array = []
	for j in _wait_jobs:
		if j["kind"] == "timer" and now >= int(j["due_ms"]):
			due.append(j)
	for j in due:
		_wait_jobs.erase(j)
	for j in due:
		_resume_job(j)

## Game event hook (songstart, songend, songdeath, songcdstart, songcdend, menu).
## Chains waiting for it resume at the end of the frame (safe to call from inside game code).
func notify_event(event_name: String) -> void:
	var ev := event_name.to_lower()
	wait_events_fired.append(ev)
	if wait_events_fired.size() > 100:
		wait_events_fired.pop_front()
	var hit: Array = []
	for j in _wait_jobs:
		if j["kind"] == "event" and j["event"] == ev:
			hit.append(j)
	for j in hit:
		_wait_jobs.erase(j)
	for j in hit:
		call_deferred("_resume_job", j)
	_fire_event_hooks(ev)

## Called by PlayState when a song is entered.
func mark_song_entered() -> void:
	_was_in_song = true

## Called by MainMenu / StoryMenu / Freeplay on entry: fires "menu" once after a song.
func mark_menu_entered() -> void:
	if _was_in_song:
		_was_in_song = false
		notify_event("menu")

func get_wait_job_count() -> int:
	return _wait_jobs.size()

# ================================================================== reg (persistent hooks)
## Registered hooks: {id, kind: "event"|"timer", event, interval_ms, next_ms, chain, label}
var _reg_hooks: Array = []
var _reg_next_id := 1
var _reg_depth := 0
const REG_MAX_DEPTH := 4

func get_reg_hook_count() -> int:
	return _reg_hooks.size()

func _reg_fire(hook: Dictionary) -> void:
	if not _reg_hooks.has(hook):
		return
	if _reg_depth >= REG_MAX_DEPTH:
		log_warn("reg #%d skipped: hook recursion limit reached" % hook["id"])
		return
	_reg_depth += 1
	var segs := _split_chain(str(hook["chain"]))
	if not segs.is_empty():
		_run_segments(segs)
	_reg_depth -= 1

func _fire_event_hooks(ev: String) -> void:
	for h in _reg_hooks.duplicate():
		if h["kind"] == "event" and h["event"] == ev:
			call_deferred("_reg_fire", h)

func _tick_reg_timers() -> void:
	if _reg_hooks.is_empty():
		return
	var now := Time.get_ticks_msec()
	for h in _reg_hooks.duplicate():
		if h["kind"] == "timer" and now >= int(h["next_ms"]):
			h["next_ms"] = now + int(h["interval_ms"])
			_reg_fire(h)

func _reg_chain_from(args: Array, start: int) -> String:
	return " ".join(args.slice(start)).strip_edges()

func _cmd_reg(args: Array) -> bool:
	var sub := str(args[0]).to_lower() if args.size() > 0 else "help"
	match sub:
		"help", "?":
			_log_reg_usage()
			return true
		"event":
			if args.size() < 3:
				log_error("reg event: usage: reg event <%s> \"<commands>\"" % "|".join(WAIT_EVENTS))
				return false
			var ev := str(args[1]).to_lower()
			if not WAIT_EVENTS.has(ev):
				log_error("reg event: unknown event '%s'. Events: %s" % [args[1], ", ".join(WAIT_EVENTS)])
				return false
			var chain := _reg_chain_from(args, 2)
			if chain == "":
				log_error("reg event: empty command chain")
				return false
			var h := {"id": _reg_next_id, "kind": "event", "event": ev, "chain": chain, "label": "event: " + ev}
			_reg_next_id += 1
			_reg_hooks.append(h)
			log_cmd("Registered #%d [%s] %s" % [h["id"], h["label"], chain])
			return true
		"timer":
			if args.size() < 3:
				log_error("reg timer: usage: reg timer <250ms|2.5s|1m> \"<commands>\"")
				return false
			var ms := parse_wait_duration(str(args[1]))
			if ms <= 0.0:
				log_error("reg timer: invalid duration '%s' (must be > 0, e.g. 500ms, 10s, 1m)" % args[1])
				return false
			var chain2 := _reg_chain_from(args, 2)
			if chain2 == "":
				log_error("reg timer: empty command chain")
				return false
			var iv := maxi(1, int(round(ms)))
			var h2 := {"id": _reg_next_id, "kind": "timer", "interval_ms": iv, "next_ms": Time.get_ticks_msec() + iv, "chain": chain2, "label": "timer: " + str(args[1])}
			_reg_next_id += 1
			_reg_hooks.append(h2)
			log_cmd("Registered #%d [%s] %s" % [h2["id"], h2["label"], chain2])
			return true
		"list", "ls":
			if _reg_hooks.is_empty():
				log_cmd("No registered hooks.")
				return true
			log_cmd("Registered hooks (%d):" % _reg_hooks.size())
			for h in _reg_hooks:
				log_cmd("  #%d [%s] %s" % [h["id"], h["label"], h["chain"]])
			return true
		"del", "remove", "rm":
			if args.size() < 2:
				log_error("reg del: usage: reg del <id|event>")
				return false
			var key := str(args[1]).to_lower().trim_prefix("#")
			if key.is_valid_int():
				var id := key.to_int()
				for h in _reg_hooks:
					if int(h["id"]) == id:
						_reg_hooks.erase(h)
						log_cmd("Removed hook #%d." % id)
						return true
				log_error("reg del: no hook with id #%d" % id)
				return false
			if WAIT_EVENTS.has(key):
				var before := _reg_hooks.size()
				_reg_hooks = _reg_hooks.filter(func(h): return not (h["kind"] == "event" and h["event"] == key))
				log_cmd("Removed %d hook(s) for event '%s'." % [before - _reg_hooks.size(), key])
				return true
			log_error("reg del: '%s' is not a hook id or event name" % args[1])
			return false
		"clear":
			var n := _reg_hooks.size()
			_reg_hooks.clear()
			log_cmd("Removed all %d registered hook(s)." % n)
			return true
	log_error("reg: unknown subcommand '%s'" % sub)
	_log_reg_usage()
	return false

func _log_reg_usage() -> void:
	log_cmd("reg event <name> \"<cmds>\" — run commands every time the event fires: " + ", ".join(WAIT_EVENTS))
	log_cmd("reg timer <t> \"<cmds>\"    — run commands repeatedly every t (250ms, 10s, 1m; must be > 0)")
	log_cmd("reg list|ls                 — show registered hooks with ids")
	log_cmd("reg del|rm <id|event>       — remove one hook (#1 or 1) or all hooks of an event")
	log_cmd("reg clear                   — remove all hooks")
	log_cmd("Quote the commands to keep ';' inside the hook: reg event songstart \"song diff 2; echo hi\"")

func _cmd_echo(args: Array) -> bool:
	log_cmd(" ".join(args))
	return true

func _cmd_wait(args: Array) -> bool:
	var sub := str(args[0]).to_lower() if args.size() > 0 else "help"
	match sub:
		"help":
			_log_wait_usage()
			return true
		"list":
			if _wait_jobs.is_empty():
				log_cmd("No pending wait chains.")
				return true
			var now := Time.get_ticks_msec()
			for j in _wait_jobs:
				var info: String = j["label"]
				if j["kind"] == "timer":
					info += " (%.2fs left)" % (maxf(0.0, int(j["due_ms"]) - now) / 1000.0)
				log_cmd("  #%d %s -> %s" % [j["id"], info, "; ".join(j["rest"]) if not j["rest"].is_empty() else "(nothing)"])
			return true
		"cancel", "clear":
			var n := _wait_jobs.size()
			_wait_jobs.clear()
			log_cmd("Cancelled %d pending wait chain(s)." % n)
			return true
		"timer", "event":
			# reached only for an invalid wait (valid ones are handled by the chain runner)
			return not _parse_wait_job(" ".join(["wait"] + args)).is_empty()
	log_error("wait: unknown subcommand '%s'" % sub)
	_log_wait_usage()
	return false

func _log_wait_usage() -> void:
	log_cmd("wait timer <t>     — pause the ';' chain: 250ms, 2.5s, 10m (plain number = seconds)")
	log_cmd("wait event <name>  — pause the chain until: " + ", ".join(WAIT_EVENTS))
	log_cmd("wait list          — show pending wait chains")
	log_cmd("wait cancel|clear  — abort all pending wait chains")
	log_cmd("Example: wait event songstart; wait timer 5s; song death")

## Split a line on ';' outside single/double quotes (backslash escapes the next char). Empty parts are dropped.
func _split_chain(line: String) -> Array[String]:
	var out: Array[String] = []
	var cur := ""
	var in_quote := ""
	var i := 0
	while i < line.length():
		var ch := line.substr(i, 1)
		if ch == "\\" and i + 1 < line.length():
			cur += ch + line.substr(i + 1, 1)
			i += 2
			continue
		if in_quote != "":
			if ch == in_quote:
				in_quote = ""
		elif ch == "\"" or ch == "'":
			in_quote = ch
		elif ch == ";":
			if cur.strip_edges() != "":
				out.append(cur.strip_edges())
			cur = ""
			i += 1
			continue
		cur += ch
		i += 1
	if cur.strip_edges() != "":
		out.append(cur.strip_edges())
	return out

func _run_single(line: String) -> bool:
	var parts := _tokenize(line)
	if parts.is_empty():
		return false
	var cmd_name: String = parts[0].to_lower()
	var args: Array = parts.slice(1)
	if not _commands.has(cmd_name):
		log_error("Unknown command '%s'. Type 'help' for a list of commands." % cmd_name)
		return false
	var entry: Dictionary = _commands[cmd_name]
	var fn: Callable = entry["fn"]
	_keep_open_once = false
	var ok: bool = bool(fn.call(args))
	if ok and bool(entry.get("auto_close", false)) and not _keep_open_once:
		close()
	return ok

func get_log_count() -> int:
	_drain_logger()
	return _entries.size()

# ================================================================== logging core
func _process(_delta: float) -> void:
	_keep_gate_on_top()
	_tick_fps(_delta)
	_tick_wait_timers()
	_tick_reg_timers()
	_drain_logger()
	if _dirty and is_open:
		_rebuild_log_view()
	if not is_open and _corner_primed_until > 0 and Time.get_ticks_msec() > _corner_primed_until:
		_corner_primed_until = 0
		_corner_btn.add_theme_stylebox_override("panel", _corner_style_idle)

func _drain_logger() -> void:
	if _logger == null:
		return
	var batch := _logger.drain()
	if batch.is_empty():
		return
	for item in batch:
		_push_entry(item)

func _append_entry(lvl: int, msg: String) -> void:
	_push_entry({"t": Time.get_ticks_msec(), "lvl": lvl, "msg": msg})

func _push_entry(item: Dictionary) -> void:
	_entries.append(item)
	var lvl: int = int(item["lvl"])
	if lvl == Level.ERROR or lvl == Level.HS_ERR:
		_err_count += 1
	elif lvl == Level.WARN:
		_warn_count += 1
	while _entries.size() > MAX_ENTRIES:
		var dropped: Dictionary = _entries.pop_front()
		var dl: int = int(dropped["lvl"])
		if dl == Level.ERROR or dl == Level.HS_ERR:
			_err_count = maxi(0, _err_count - 1)
		elif dl == Level.WARN:
			_warn_count = maxi(0, _warn_count - 1)
	_dirty = true

func _matches_filter(lvl: int) -> bool:
	match _filter:
		"ALL": return true
		"ERR": return lvl == Level.ERROR or lvl == Level.HS_ERR
		"WARN": return lvl == Level.WARN
		"HS": return lvl == Level.HS or lvl == Level.HS_ERR
		"INFO": return lvl == Level.INFO or lvl == Level.CMD
		_: return true

func _level_meta(lvl: int) -> Array:
	match lvl:
		Level.ERROR: return ["ERROR", COLOR_ERROR]
		Level.WARN: return ["WARN", COLOR_WARN]
		Level.HS: return ["HS", COLOR_HS]
		Level.HS_ERR: return ["HS-ERR", COLOR_HS_ERR]
		Level.CMD: return ["CMD", COLOR_CMD]
		_: return ["INFO", COLOR_INFO]

func _escape_bbcode(s: String) -> String:
	return s.replace("[", "[lb]")

func _format_entry_bbcode(item: Dictionary) -> String:
	var sec := maxf(0.0, float(int(item["t"]) - _boot_ms) / 1000.0)
	var mins := int(sec) / 60
	var rem := sec - mins * 60.0
	var ts := "%02d:%04.1f" % [mins, rem]
	var meta := _level_meta(int(item["lvl"]))
	var tag: String = meta[0]
	var col: String = meta[1]
	var msg := _escape_bbcode(str(item["msg"]))
	return "[color=%s][%s][/color] [b][color=%s][%s][/color][/b] [color=%s]%s[/color]" % [COLOR_TIME, ts, col, tag, col, msg]

func _rebuild_log_view() -> void:
	_dirty = false
	if _log_view == null:
		return
	var lines: PackedStringArray = PackedStringArray()
	for item in _entries:
		if _matches_filter(int(item["lvl"])):
			lines.append(_format_entry_bbcode(item))
	_log_view.clear()
	_log_view.append_text("\n".join(lines))
	if _stats_label != null:
		_stats_label.text = "E:%d  W:%d  (%d)" % [_err_count, _warn_count, _entries.size()]

func _set_filter(tag: String) -> void:
	_filter = tag
	for k in _filter_buttons:
		var b: Button = _filter_buttons[k]
		var active: bool = (k == _filter)
		b.add_theme_stylebox_override("normal", _make_btn_style(
			Color(0.20, 0.36, 0.52, 0.95) if active else Color(0.14, 0.16, 0.21, 0.90),
			Color(0.45, 0.82, 1.0, 1.0) if active else Color(0.28, 0.32, 0.40, 0.8)
		))
	_rebuild_log_view()

func _copy_logs() -> void:
	var out: PackedStringArray = PackedStringArray()
	for item in _entries:
		if _matches_filter(int(item["lvl"])):
			var meta := _level_meta(int(item["lvl"]))
			out.append("[%s] %s" % [meta[0], str(item["msg"])])
	DisplayServer.clipboard_set("\n".join(out))
	log_cmd("Copied %d log lines to clipboard." % out.size())

func _clear_logs() -> void:
	_entries.clear()
	_err_count = 0
	_warn_count = 0
	_rebuild_log_view()

# ================================================================== UI construction
func _make_btn_style(bg: Color, border: Color, radius := 5) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb

func _make_button(label_text: String, cb: Callable, bg := Color(0.14, 0.16, 0.21, 0.92), border := Color(0.30, 0.35, 0.45, 0.85), min_w := 0.0) -> Button:
	var b := Button.new()
	b.text = label_text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	b.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	var normal := _make_btn_style(bg, border)
	var hover := _make_btn_style(bg.lightened(0.12), border.lightened(0.15))
	var pressed := _make_btn_style(bg.darkened(0.12), border)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	if min_w > 0.0:
		b.custom_minimum_size = Vector2(min_w, 30)
	else:
		b.custom_minimum_size = Vector2(0, 30)
	b.pressed.connect(func():
		if Time.get_ticks_msec() - _last_touch_ui_ms < 80:
			return
		cb.call()
	)
	_touch_buttons.append({"btn": b, "cb": cb})
	return b

func _build_ui() -> void:
	_root = Control.new()
	_root.name = "DebugConsoleRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Fullscreen dimmed backdrop (blocks clicks underneath when open)
	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.0, 0.0, 0.0, 0.48)
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.visible = false
	_root.add_child(_backdrop)

	# Console panel
	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.06, 0.07, 0.10, 0.94)
	panel_sb.border_color = Color(0.26, 0.36, 0.50, 0.95)
	panel_sb.set_border_width_all(2)
	panel_sb.set_corner_radius_all(8)
	panel_sb.content_margin_left = 10
	panel_sb.content_margin_right = 10
	panel_sb.content_margin_top = 8
	panel_sb.content_margin_bottom = 8
	_panel.add_theme_stylebox_override("panel", panel_sb)
	_root.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_panel.add_child(vbox)

	# Row 1: Title + Filters + Actions
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 6)
	vbox.add_child(top_bar)

	_title_label = Label.new()
	_title_label.text = "DEBUG CONSOLE"
	_title_label.add_theme_font_size_override("font_size", 16)
	_title_label.add_theme_color_override("font_color", Color("#4FD1C5"))
	top_bar.add_child(_title_label)

	_stats_label = Label.new()
	_stats_label.text = "E:0  W:0  (0)"
	_stats_label.add_theme_font_size_override("font_size", 13)
	_stats_label.add_theme_color_override("font_color", Color("#9AA8B8"))
	top_bar.add_child(_stats_label)

	var spacer1 := Control.new()
	spacer1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(spacer1)

	for tag in ["ALL", "ERR", "WARN", "HS", "INFO"]:
		var fb := _make_button(tag, func(): _set_filter(tag), Color(0.14, 0.16, 0.21, 0.90), Color(0.28, 0.32, 0.40, 0.8), 48.0)
		_filter_buttons[tag] = fb
		top_bar.add_child(fb)

	var sep := Control.new()
	sep.custom_minimum_size = Vector2(8, 1)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(sep)

	top_bar.add_child(_make_button("Clear", _clear_logs, Color(0.16, 0.17, 0.22, 0.92), Color(0.35, 0.38, 0.48, 0.85), 56.0))
	top_bar.add_child(_make_button("Copy", _copy_logs, Color(0.16, 0.17, 0.22, 0.92), Color(0.35, 0.38, 0.48, 0.85), 54.0))
	top_bar.add_child(_make_button("X", close, Color(0.45, 0.12, 0.14, 0.95), Color(0.90, 0.35, 0.35, 0.95), 36.0))

	# Row 2: Command input bar NEAR TOP (Android soft keyboard never hides it)
	var cmd_bar := HBoxContainer.new()
	cmd_bar.add_theme_constant_override("separation", 6)
	vbox.add_child(cmd_bar)

	_cmd_input = LineEdit.new()
	_cmd_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cmd_input.custom_minimum_size = Vector2(0, 36)
	_cmd_input.placeholder_text = "Command: help | mainmenu | pause | song load <name> | song restart | song reload | song finish | song death | song diff <id>"
	_cmd_input.clear_button_enabled = true
	_cmd_input.add_theme_font_size_override("font_size", 15)
	_cmd_input.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	_cmd_input.add_theme_color_override("font_placeholder_color", Color(0.50, 0.56, 0.65))
	var input_sb := StyleBoxFlat.new()
	input_sb.bg_color = Color(0.03, 0.04, 0.06, 0.98)
	input_sb.border_color = Color(0.30, 0.55, 0.72, 0.95)
	input_sb.set_border_width_all(1)
	input_sb.set_corner_radius_all(5)
	input_sb.content_margin_left = 10
	input_sb.content_margin_right = 10
	_cmd_input.add_theme_stylebox_override("normal", input_sb)
	var input_focus := input_sb.duplicate()
	input_focus.border_color = Color("#4FD1C5")
	_cmd_input.add_theme_stylebox_override("focus", input_focus)
	_cmd_input.text_submitted.connect(_on_cmd_submitted)
	cmd_bar.add_child(_cmd_input)

	var run_btn := _make_button("Run", func(): _on_cmd_submitted(_cmd_input.text), Color(0.12, 0.34, 0.38, 0.95), Color("#4FD1C5"), 72.0)
	run_btn.custom_minimum_size = Vector2(72, 36)
	cmd_bar.add_child(run_btn)

	# Row 3: Scrollable color-coded log view
	var log_bg := PanelContainer.new()
	log_bg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_bg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var log_sb := StyleBoxFlat.new()
	log_sb.bg_color = Color(0.035, 0.04, 0.055, 0.96)
	log_sb.border_color = Color(0.18, 0.22, 0.30, 0.9)
	log_sb.set_border_width_all(1)
	log_sb.set_corner_radius_all(5)
	log_sb.content_margin_left = 8
	log_sb.content_margin_right = 8
	log_sb.content_margin_top = 6
	log_sb.content_margin_bottom = 6
	log_bg.add_theme_stylebox_override("panel", log_sb)
	vbox.add_child(log_bg)

	_log_view = RichTextLabel.new()
	_log_view.bbcode_enabled = true
	_log_view.scroll_following = true
	_log_view.selection_enabled = true
	_log_view.fit_content = false
	_log_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_view.add_theme_font_size_override("normal_font_size", 14)
	_log_view.add_theme_font_size_override("bold_font_size", 14)
	log_bg.add_child(_log_view)

	# Discreet top-left corner toggle button (always on top, opens/closes on double-tap)
	_corner_btn = PanelContainer.new()
	_corner_btn.custom_minimum_size = CORNER_SIZE
	_corner_btn.size = CORNER_SIZE
	_corner_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_corner_style_idle = _make_btn_style(Color(0.06, 0.08, 0.11, 0.42), Color(0.45, 0.85, 1.0, 0.35), 6)
	_corner_style_primed = _make_btn_style(Color(0.12, 0.22, 0.30, 0.78), Color(0.45, 0.88, 1.0, 0.90), 6)
	_corner_style_open = _make_btn_style(Color(0.12, 0.32, 0.36, 0.92), Color("#4FD1C5"), 6)
	_corner_btn.add_theme_stylebox_override("panel", _corner_style_idle)
	_root.add_child(_corner_btn)

	_corner_label = Label.new()
	_corner_label.text = ">_"
	_corner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_corner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_corner_label.add_theme_font_size_override("font_size", 14)
	_corner_label.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0, 0.85))
	_corner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_corner_btn.add_child(_corner_label)

	_set_filter("ALL")

func _safe_rect() -> Rect2:
	var vs := get_viewport().get_visible_rect().size
	var full := Rect2(Vector2.ZERO, vs)
	if MenuBase.debug_safe_inset != Vector4.ZERO:
		var d := MenuBase.debug_safe_inset
		return Rect2(full.position + Vector2(d.x, d.y), full.size - Vector2(d.x + d.z, d.y + d.w))
	var scr := Vector2(DisplayServer.screen_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if scr.x <= 0 or scr.y <= 0 or safe.size.x <= 0 or OS.get_name() != "Android":
		return full
	var k := vs / scr
	return Rect2(safe.position * k, safe.size * k).intersection(full)

func _layout_ui() -> void:
	if _corner_btn == null or _panel == null:
		return
	var safe := _safe_rect()
	_corner_btn.position = safe.position + CORNER_MARGIN
	if _fps_label != null:
		# Bottom-right corner: clear of '>_', both strumlines, the HUD and the pause button.
		_fps_label.reset_size()
		_fps_label.position = safe.position + safe.size - _fps_label.get_combined_minimum_size() - Vector2(12.0, 8.0)
	_corner_btn.size = CORNER_SIZE

	var max_w := minf(safe.size.x - 32.0, 1360.0)
	var px := safe.position.x + (safe.size.x - max_w) * 0.5
	var py := safe.position.y + CORNER_MARGIN.y + CORNER_SIZE.y + 8.0
	var ph := maxf(240.0, safe.end.y - py - 14.0)
	_panel.position = Vector2(px, py)
	_panel.size = Vector2(max_w, ph)

func _on_cmd_submitted(text: String) -> void:
	var s := text.strip_edges()
	_cmd_input.text = ""
	if s != "":
		run_command(s)


# ================================================================== keyboard isolation
class _InputGate extends Node:
	var console = null

	func _input(event: InputEvent) -> void:
		if console != null and is_instance_valid(console):
			console._gate_input(event)

func _install_input_gate() -> void:
	if _input_gate != null and is_instance_valid(_input_gate):
		return
	var gate := _InputGate.new()
	gate.name = "DebugConsoleInputGate"
	gate.console = self
	_input_gate = gate
	get_tree().root.add_child.call_deferred(gate)

func _keep_gate_on_top() -> void:
	if _input_gate == null or not is_instance_valid(_input_gate) or not _input_gate.is_inside_tree():
		return
	var root := get_tree().root
	if _input_gate.get_parent() != root:
		return
	if _input_gate.get_index() != root.get_child_count() - 1:
		root.move_child(_input_gate, -1)

func _focus_cmd_input() -> void:
	if not is_open or _cmd_input == null or not is_instance_valid(_cmd_input):
		return
	if not _cmd_input.is_visible_in_tree():
		return
	_cmd_input.grab_focus()
	if not _cmd_input.is_editing():
		_cmd_input.edit()

## Called by the input gate before any other node sees the event.
func _gate_input(event: InputEvent) -> void:
	if not is_open:
		return
	if not (event is InputEventKey):
		return
	var k := event as InputEventKey
	var vp := get_viewport()
	if k.pressed and not k.echo:
		if k.keycode == KEY_QUOTELEFT or k.physical_keycode == KEY_QUOTELEFT:
			toggle()
			vp.set_input_as_handled()
			return
		if k.keycode == KEY_ESCAPE:
			close()
			vp.set_input_as_handled()
			return
	if k.pressed and (k.keycode == KEY_UP or k.keycode == KEY_DOWN) and not _history.is_empty() \
			and _cmd_input != null and _cmd_input.has_focus():
		if k.keycode == KEY_UP:
			_history_idx = maxi(0, _history_idx - 1) if _history_idx >= 0 else _history.size() - 1
			_cmd_input.text = _history[_history_idx]
		else:
			_history_idx = mini(_history.size(), _history_idx + 1) if _history_idx >= 0 else _history.size()
			_cmd_input.text = "" if _history_idx >= _history.size() else _history[_history_idx]
		_cmd_input.caret_column = _cmd_input.text.length()
		vp.set_input_as_handled()
		return
	# Everything else goes to the command field (typing, Backspace, Delete, caret moves...)
	# and is then swallowed so the game underneath never reacts.
	if _cmd_input != null and is_instance_valid(_cmd_input) and _cmd_input.has_focus():
		_feed_key_to_cmd(k)
	vp.set_input_as_handled()

func _delete_cmd_selection() -> bool:
	if not _cmd_input.has_selection():
		return false
	var a := _cmd_input.get_selection_from_column()
	var b := _cmd_input.get_selection_to_column()
	_cmd_input.deselect()
	_cmd_input.delete_text(a, b)
	_cmd_input.caret_column = a
	return true

func _feed_key_to_cmd(k: InputEventKey) -> void:
	if not k.pressed:
		return
	var le := _cmd_input
	var ctrl := k.ctrl_pressed or k.meta_pressed
	var code := k.keycode if k.keycode != KEY_NONE else k.physical_keycode
	match code:
		KEY_ENTER, KEY_KP_ENTER:
			_on_cmd_submitted(le.text)
			return
		KEY_BACKSPACE:
			if ctrl:
				if not _delete_cmd_selection():
					var c := le.caret_column
					var start := c
					var t := le.text
					while start > 0 and t[start - 1] == " ":
						start -= 1
					while start > 0 and t[start - 1] != " ":
						start -= 1
					le.delete_text(start, c)
					le.caret_column = start
			elif not _delete_cmd_selection() and le.caret_column > 0:
				var bc := le.caret_column
				le.delete_text(bc - 1, bc)
				le.caret_column = bc - 1
			return
		KEY_DELETE:
			if not _delete_cmd_selection() and le.caret_column < le.text.length():
				le.delete_char_at_caret()
			return
		KEY_LEFT:
			if le.has_selection() and not k.shift_pressed:
				le.caret_column = le.get_selection_from_column()
				le.deselect()
			else:
				le.caret_column = maxi(0, le.caret_column - 1)
			return
		KEY_RIGHT:
			if le.has_selection() and not k.shift_pressed:
				le.caret_column = le.get_selection_to_column()
				le.deselect()
			else:
				le.caret_column = mini(le.text.length(), le.caret_column + 1)
			return
		KEY_HOME:
			le.caret_column = 0
			return
		KEY_END:
			le.caret_column = le.text.length()
			return
		KEY_UP, KEY_DOWN, KEY_TAB, KEY_ESCAPE:
			return
	if ctrl:
		if code == KEY_A:
			le.select_all()
		elif code == KEY_V:
			var clip := DisplayServer.clipboard_get()
			if clip != "":
				_delete_cmd_selection()
				le.insert_text_at_caret(clip.replace("\n", " ").replace("\r", ""))
		elif code == KEY_C or code == KEY_X:
			if le.has_selection():
				DisplayServer.clipboard_set(le.get_selected_text())
				if code == KEY_X:
					_delete_cmd_selection()
		elif code == KEY_U:
			le.text = ""
		return
	if k.unicode >= 32 and k.unicode != 127:
		_delete_cmd_selection()
		le.insert_text_at_caret(String.chr(k.unicode))

## Remove keyboard key bindings from every input action while the console is open so code
## that polls Input.is_action_*() cannot react to typing. Restored on close.
func _suspend_keyboard_actions() -> void:
	if not _suspended_action_events.is_empty():
		return
	for action in InputMap.get_actions():
		var removed: Array = []
		for ev in InputMap.action_get_events(action):
			if ev is InputEventKey:
				removed.append(ev)
		for ev in removed:
			InputMap.action_erase_event(action, ev)
		if not removed.is_empty():
			_suspended_action_events[action] = removed

func _restore_keyboard_actions() -> void:
	for action in _suspended_action_events.keys():
		if not InputMap.has_action(action):
			continue
		for ev in _suspended_action_events[action]:
			InputMap.action_add_event(action, ev)
	_suspended_action_events.clear()

# ================================================================== input & touch isolation
func _handle_corner_press() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_corner_press_ms <= DOUBLE_TAP_MS:
		_last_corner_press_ms = -10000
		_corner_primed_until = 0
		toggle()
	else:
		_last_corner_press_ms = now
		if not is_open:
			_corner_primed_until = now + DOUBLE_TAP_MS
			_corner_btn.add_theme_stylebox_override("panel", _corner_style_primed)

func _input(event: InputEvent) -> void:
	# Corner button double-tap detection (works both when open and closed)
	if event is InputEventScreenTouch:
		var pos: Vector2 = event.position
		if event.pressed:
			if is_corner_hit(pos):
				_corner_touch_idx = event.index
				_handle_corner_press()
				get_viewport().set_input_as_handled()
				return
		else:
			if event.index == _corner_touch_idx:
				_corner_touch_idx = -1
				get_viewport().set_input_as_handled()
				return
		if is_open:
			_handle_open_touch(event)
			get_viewport().set_input_as_handled()
			return
	elif event is InputEventScreenDrag:
		if event.index == _corner_touch_idx:
			get_viewport().set_input_as_handled()
			return
		if is_open:
			if event.index == _log_drag_idx and _log_view != null:
				var sb := _log_view.get_v_scroll_bar()
				if sb != null:
					var dy: float = event.position.y - _log_drag_last_y
					sb.value = clampf(sb.value - dy, sb.min_value, sb.max_value)
					_log_view.scroll_following = (sb.value >= sb.max_value - sb.page - 8.0)
				_log_drag_last_y = event.position.y
			get_viewport().set_input_as_handled()
			return
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var pos: Vector2 = event.position
		if is_corner_hit(pos):
			if event.pressed and not ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse", false):
				_handle_corner_press()
			get_viewport().set_input_as_handled()
			return
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_QUOTELEFT:
			toggle()
			get_viewport().set_input_as_handled()
			return
		if is_open:
			if event.keycode == KEY_ESCAPE:
				close()
				get_viewport().set_input_as_handled()
				return
			if _cmd_input.has_focus():
				if event.keycode == KEY_UP and not _history.is_empty():
					_history_idx = maxi(0, _history_idx - 1)
					_cmd_input.text = _history[_history_idx]
					_cmd_input.caret_column = _cmd_input.text.length()
					get_viewport().set_input_as_handled()
					return
				elif event.keycode == KEY_DOWN and not _history.is_empty():
					_history_idx = mini(_history.size(), _history_idx + 1)
					_cmd_input.text = "" if _history_idx >= _history.size() else _history[_history_idx]
					_cmd_input.caret_column = _cmd_input.text.length()
					get_viewport().set_input_as_handled()
					return

func _unhandled_input(_event: InputEvent) -> void:
	# Swallow any remaining input while console is open so nothing leaks to the game underneath.
	if is_open:
		get_viewport().set_input_as_handled()

func _handle_open_touch(event: InputEventScreenTouch) -> void:
	var pos: Vector2 = event.position
	if not event.pressed:
		if event.index == _log_drag_idx:
			_log_drag_idx = -1
		return
	for item in _touch_buttons:
		var b: Control = item["btn"]
		if b.visible and b.get_global_rect().has_point(pos):
			_last_touch_ui_ms = Time.get_ticks_msec()
			(item["cb"] as Callable).call()
			return
	if _cmd_input.get_global_rect().has_point(pos):
		_cmd_input.grab_focus()
		if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
			DisplayServer.virtual_keyboard_show(_cmd_input.text)
		return
	if _log_view.get_global_rect().has_point(pos):
		_log_drag_idx = event.index
		_log_drag_last_y = pos.y
		return

# ================================================================== command registry
func _register_default_commands() -> void:
	register_command("help", "help [command]", "Show available commands and usage.", _cmd_help, false)
	register_command("clear", "clear", "Clear console log buffer.", _cmd_clear, false)
	register_command("mainmenu", "mainmenu", "Immediately return to MainMenuState.", _cmd_mainmenu, true)
	register_command("pause", "pause", "Toggle pause menu (PlayState only).", _cmd_pause, true)
	register_command("botplay", "botplay [0|1]", "Show or toggle botplay (applies to the current song and future songs).", _cmd_botplay, false)
	register_command("fps", "fps [0|1]", "Show or toggle the in-game FPS counter (saved).", _cmd_fps, false)
	register_command("song", "song <load|restart|reload|finish|death|diff> ...", "Song control commands (load <name> [diff] [var], restart, reload, finish, death, diff [id]).", _cmd_song, true)
	register_command("mods", "mods <list|enable [id]|disable [id]|reload|refresh|re|gscripts>", "Mod control: list mods, enable/disable all or one by id (saved, applied right away), rescan mods.", _cmd_mods, false)
	register_command("wait", "wait <timer <t>|event <name>|list|cancel|clear>", "Chain waits: pause the rest of a ';' chain for a time or a game event.", _cmd_wait, false)
	register_command("reg", "reg <event <name>|timer <t>> \"<cmds>\" | list | del <id|event> | clear", "Register command chains to run on every game event or repeatedly on a timer.", _cmd_reg, false)
	register_command("echo", "echo <text>", "Print text to the console.", _cmd_echo, false)

func _tokenize(line: String) -> Array:
	var out: Array = []
	var cur := ""
	var in_quote := ""
	var esc := false
	for i in line.length():
		var ch := line.substr(i, 1)
		if esc:
			cur += ch
			esc = false
		elif ch == "\\":
			esc = true
		elif in_quote != "":
			if ch == in_quote:
				in_quote = ""
			else:
				cur += ch
		elif ch == "\"" or ch == "'":
			in_quote = ch
		elif ch == " " or ch == "\t":
			if cur != "":
				out.append(cur)
				cur = ""
		else:
			cur += ch
	if cur != "":
		out.append(cur)
	return out

func _get_play_state() -> Node:
	var cur := Transition.current
	if cur == null or not is_instance_valid(cur):
		return null
	var scr: Script = cur.get_script()
	if scr != null and scr.resource_path.ends_with("PlayState.gd"):
		return cur
	return null

func _stop_play_state_audio(ps: Node) -> void:
	if ps == null:
		return
	if ps.paused and ps.pause_menu != null and is_instance_valid(ps.pause_menu):
		if ps.pause_menu.music != null and is_instance_valid(ps.pause_menu.music):
			ps.pause_menu.music.stop()
		ps.pause_menu.queue_free()
		ps.pause_menu = null
		ps.paused = false
	if ps.inst != null and is_instance_valid(ps.inst):
		ps.inst.stop()
	for v in ps.player_voices + ps.opponent_voices:
		if v != null and is_instance_valid(v):
			v.stop()
	if ps.go_music != null and is_instance_valid(ps.go_music):
		ps.go_music.stop()
	HxShims.TouchUtilShim.reset_touches()
	HxShims.FlxKeysShim.reset_keys()

func _cmd_help(args: Array) -> bool:
	if args.size() > 0:
		var name := str(args[0]).to_lower()
		if _commands.has(name):
			var e: Dictionary = _commands[name]
			log_cmd("%s — %s" % [e["usage"], e["desc"]])
			if name == "song":
				_log_song_usage()
			if name == "mods":
				_log_mods_usage()
			if name == "wait":
				_log_wait_usage()
			if name == "reg":
				_log_reg_usage()
			return true
		log_error("help: unknown command '%s'" % name)
		return false
	log_cmd("Available commands:")
	for k in _command_order:
		var e: Dictionary = _commands[k]
		log_cmd("  %s — %s" % [e["usage"], e["desc"]])
	log_cmd("Chain commands with ';': cmd1; cmd2  (';' inside quotes is kept)")
	log_cmd("Delay the rest of a chain with 'wait timer <t>' or 'wait event <name>' (see 'help wait')")
	log_cmd("Run chains automatically with 'reg event <name> \"cmds\"' or 'reg timer <t> \"cmds\"' (see 'help reg')")
	return true

func _log_song_usage() -> void:
	log_cmd("  song load <songname> [difficulty] [variation] — Load and start song")
	log_cmd("  song restart — Fast-restart current song (PlayState)")
	log_cmd("  song reload  — Full stage/scene reload of current song (PlayState)")
	log_cmd("  song finish  — Immediately finish current song (PlayState)")
	log_cmd("  song death   — Immediately trigger Game Over (PlayState)")
	log_cmd("  song diff [id|name] — List difficulties (0+) or switch to one (PlayState)")

func _cmd_clear(_args: Array) -> bool:
	_clear_logs()
	return true

func _cmd_mainmenu(_args: Array) -> bool:
	if Transition.busy:
		log_warn("mainmenu: state transition already in progress, try again in a moment.")
		return false
	var ps := _get_play_state()
	if ps != null:
		_stop_play_state_audio(ps)
		ps.get_script().death_counter = 0
	get_tree().paused = false
	GlobalAudio.play_menu_music()
	Transition.switch_state("res://scripts/ui/MainMenuState.gd")
	log_cmd("Returning to MainMenuState.")
	return true

func _cmd_botplay(args: Array) -> bool:
	var main_scr: Script = load("res://scripts/core/Main.gd")
	var ps := _get_play_state()
	if args.is_empty():
		var on: bool = ps.botplay if ps != null else main_scr.botplay
		log_cmd("Botplay: %s" % ("ON" if on else "OFF"))
		return true
	var a := str(args[0]).to_lower()
	var val: bool
	if a in ["1", "on", "true"]:
		val = true
	elif a in ["0", "off", "false"]:
		val = false
	else:
		log_warn("Usage: botplay [0|1]")
		return false
	set_botplay(ps, val)
	log_cmd("Botplay: %s" % ("ON" if val else "OFF"))
	return true

## Session-only botplay, shared by the console and the pause menu.
func set_botplay(ps: Node, val: bool) -> void:
	load("res://scripts/core/Main.gd").botplay = val
	if ps != null:
		var was: bool = ps.botplay
		ps.botplay = val
		if was and not val:
			for i in 4:
				if ps.key_held[i]:
					ps.key_held[i] = false
					ps._release(i)
		if ps.has_method("refresh_botplay_label"):
			ps.refresh_botplay_label()

func _cmd_fps(args: Array) -> bool:
	if args.is_empty():
		log_cmd("FPS counter: %s" % ("ON" if Save.show_fps else "OFF"))
		return true
	var a := str(args[0]).to_lower()
	var val: bool
	if a in ["1", "on", "true"]:
		val = true
	elif a in ["0", "off", "false"]:
		val = false
	else:
		log_warn("Usage: fps [0|1]")
		return false
	Save.show_fps = val
	Save.save_settings()
	refresh_fps_overlay()
	log_cmd("FPS counter: %s" % ("ON" if val else "OFF"))
	return true

## Global FPS overlay (Save.show_fps), drawn next to the '>_' button on every scene.
func _build_fps_overlay() -> void:
	_fps_label = Label.new()
	_fps_label.name = "FpsLabel"
	_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps_label.custom_minimum_size = Vector2(0, CORNER_SIZE.y)
	_fps_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fps_label.add_theme_font_size_override("font_size", 16)
	_fps_label.add_theme_color_override("font_color", Color(1, 1, 1))
	_fps_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_fps_label.add_theme_constant_override("outline_size", 4)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.45)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	_fps_label.add_theme_stylebox_override("normal", sb)
	_fps_label.text = "FPS: 0"
	add_child(_fps_label)
	refresh_fps_overlay()

func refresh_fps_overlay() -> void:
	if _fps_label == null:
		return
	_fps_label.visible = Save.show_fps
	_fps_label.custom_minimum_size.x = 92.0
	_fps_accum = FPS_UPDATE_SEC
	_tick_fps(0.0)

func is_fps_overlay_visible() -> bool:
	return _fps_label != null and _fps_label.visible

func _tick_fps(delta: float) -> void:
	if _fps_label == null or not _fps_label.visible:
		return
	_fps_accum += delta
	if _fps_accum >= FPS_UPDATE_SEC:
		_fps_accum = 0.0
		var t := "FPS: %d" % int(Engine.get_frames_per_second())
		if t.length() != _fps_label.text.length():
			_fps_label.text = t
			_layout_ui()
		else:
			_fps_label.text = t

func _cmd_pause(_args: Array) -> bool:
	var ps := _get_play_state()
	if ps == null:
		log_warn("pause: only available while in PlayState.")
		return false
	if ps.game_over or ps.song_ended:
		log_warn("pause: cannot toggle pause during Game Over or song end.")
		return false
	if ps.paused:
		ps._resume()
		log_cmd("Resumed PlayState.")
		return true
	if not ps.hx_may_pause:
		log_warn("pause: pausing is currently disabled by a song script.")
		return false
	ps._pause()
	if ps.paused:
		log_cmd("Paused PlayState.")
		return true
	log_warn("pause: could not open pause menu.")
	return false

func _cmd_song(args: Array) -> bool:
	if args.is_empty():
		log_warn("song: missing subcommand.")
		_log_song_usage()
		return false
	var sub := str(args[0]).to_lower()
	match sub:
		"load":
			return _cmd_song_load(args.slice(1))
		"restart":
			return _cmd_song_restart()
		"reload":
			return _cmd_song_reload()
		"finish":
			return _cmd_song_finish()
		"death":
			return _cmd_song_death()
		"diff", "difficulty", "difficulity":
			return _cmd_song_difficulty(args.slice(1))
		_:
			log_error("song: unknown subcommand '%s'." % sub)
			_log_song_usage()
			return false

func _cmd_song_load(args: Array) -> bool:
	if args.is_empty():
		log_error("song load: missing <songname>. Usage: song load <songname> [difficulty] [variation]")
		return false
	if Transition.busy:
		log_warn("song load: state transition already in progress, try again in a moment.")
		return false
	Paths.ensure_mods_loaded()
	HxBridge.load_all()
	var query := str(args[0]).strip_edges()
	var req_diff := str(args[1]).strip_edges().to_lower() if args.size() >= 2 else ""
	var req_var := str(args[2]).strip_edges().to_lower() if args.size() >= 3 else ""

	var resolved := _resolve_song_id(query)
	if resolved == "":
		var suggestions := _suggest_songs(query)
		if suggestions.is_empty():
			log_error("song load: unknown song '%s'." % query)
		else:
			log_error("song load: unknown song '%s'. Did you mean: %s?" % [query, ", ".join(suggestions)])
		return false

	var s: Song = SongRegistry.fetch(resolved)
	if s == null:
		log_error("song load: failed to load metadata/chart for '%s'." % resolved)
		return false

	# Resolve variation
	var vari := "default"
	if req_var != "":
		var found_var := ""
		for v in s.variations:
			if str(v).to_lower() == req_var:
				found_var = str(v)
				break
		if found_var == "":
			log_error("song load: unknown variation '%s' for '%s'. Available: %s" % [req_var, resolved, ", ".join(s.variations)])
			return false
		vari = found_var

	# Resolve difficulty
	var diff := ""
	if req_diff != "":
		var search_vars: Array = [vari] if req_var != "" else s.variations
		for v in search_vars:
			for d in s.list_difficulties(str(v)):
				if str(d).to_lower() == req_diff:
					diff = str(d)
					vari = str(v)
					break
			if diff != "":
				break
		if diff == "":
			var avail: Array = []
			for v in search_vars:
				for d in s.list_difficulties(str(v)):
					if not avail.has(str(d)):
						avail.append(str(d))
			log_error("song load: unknown difficulty '%s' for '%s'. Available: %s" % [req_diff, resolved, ", ".join(avail)])
			return false
	else:
		var diffs := s.list_difficulties(vari)
		if diffs.has("normal"):
			diff = "normal"
		elif not diffs.is_empty():
			diff = str(diffs[0])
		else:
			for v in s.variations:
				var vd := s.list_difficulties(str(v))
				if not vd.is_empty():
					vari = str(v)
					diff = "normal" if vd.has("normal") else str(vd[0])
					break
			if diff == "":
				diff = "normal"

	var ps := _get_play_state()
	if ps != null:
		_stop_play_state_audio(ps)
	get_tree().paused = false
	Transition.switch_state("res://scripts/play/PlayState.gd", {
		"song": resolved,
		"difficulty": diff,
		"variation": vari,
		"story": false,
	})
	log_cmd("Loading song '%s' [%s / %s]..." % [resolved, diff, vari])
	return true

func _cmd_song_restart() -> bool:
	var ps := _get_play_state()
	if ps == null:
		log_warn("song restart: only available while in PlayState.")
		return false
	if Transition.busy:
		log_warn("song restart: state transition already in progress.")
		return false
	_stop_play_state_audio(ps)
	ps._restart()
	log_cmd("Restarting song '%s'." % ps.song_id)
	return true

func _cmd_song_reload() -> bool:
	var ps := _get_play_state()
	if ps == null:
		log_warn("song reload: only available while in PlayState.")
		return false
	if Transition.busy:
		log_warn("song reload: state transition already in progress.")
		return false
	var p: Dictionary = ps.params.duplicate()
	p.erase("hx_retry")
	p["song"] = ps.song_id
	p["difficulty"] = ps.difficulty
	p["variation"] = ps.variation
	var sid: String = ps.song_id
	if ps.song != null:
		ps.song.unload_charts()
	SongRegistry._cache.erase(sid)
	_stop_play_state_audio(ps)
	Transition.switch_state("res://scripts/play/PlayState.gd", p, false)
	log_cmd("Reloading stage & song '%s' [%s / %s] from scratch." % [sid, ps.difficulty, ps.variation])
	return true

func _cmd_song_finish() -> bool:
	var ps := _get_play_state()
	if ps == null:
		log_warn("song finish: only available while in PlayState.")
		return false
	if ps.game_over:
		log_warn("song finish: cannot finish song during Game Over.")
		return false
	if ps._end_done:
		log_warn("song finish: song is already ending.")
		return false
	if ps.paused:
		ps._resume()
	ps.song_ended = true
	ps._end_song(true)
	log_cmd("Finished song '%s'." % ps.song_id)
	return true

func _cmd_song_death() -> bool:
	var ps := _get_play_state()
	if ps == null:
		log_warn("song death: only available while in PlayState.")
		return false
	if ps.game_over:
		log_warn("song death: already in Game Over.")
		return false
	if ps._end_done:
		log_warn("song death: song has already ended.")
		return false
	if ps.paused:
		ps._resume()
	ps.health = 0.0
	ps._start_game_over()
	log_cmd("Triggered Game Over for '%s'." % ps.song_id)
	return true

const DIFF_ORDER := ["easy", "normal", "hard", "erect", "nightmare"]

## All difficulties of a song across its variations, Freeplay order (V-Slice ones first, then custom).
func _song_difficulties(s: Song) -> Array:
	var found: Array = []
	for v in s.variations:
		for d in s.list_difficulties(str(v)):
			if not found.has(str(d)):
				found.append(str(d))
	var out: Array = []
	for d in DIFF_ORDER:
		if found.has(d):
			out.append(d)
	for d in found:
		if not out.has(d):
			out.append(d)
	return out

func _log_diff_list(diffs: Array, current: String) -> void:
	for i in diffs.size():
		log_cmd("  %d: %s%s" % [i, diffs[i], "  <- current" if diffs[i] == current else ""])

func _cmd_song_difficulty(args: Array) -> bool:
	var ps := _get_play_state()
	if ps == null:
		log_warn("song diff: only works inside a song (PlayState).")
		return false
	if ps.song == null:
		log_error("song diff: no song loaded.")
		return false
	var diffs := _song_difficulties(ps.song)
	if diffs.is_empty():
		log_error("song diff: '%s' has no difficulties." % ps.song_id)
		return false
	if args.is_empty():
		log_cmd("Difficulties of '%s' (use: song diff <id>):" % ps.song_id)
		_log_diff_list(diffs, ps.difficulty)
		# listing is informational: keep console open (run_command closes only on true for auto_close)
		_keep_open_once = true
		return true
	var arg := str(args[0]).strip_edges()
	var idx := -1
	if arg.is_valid_int():
		idx = arg.to_int()
		if idx < 0 or idx >= diffs.size():
			log_error("song diff: id %d out of range (valid 0..%d)." % [idx, diffs.size() - 1])
			_log_diff_list(diffs, ps.difficulty)
			return false
	else:
		for i in diffs.size():
			if str(diffs[i]).to_lower() == arg.to_lower():
				idx = i
				break
		if idx < 0:
			log_error("song diff: unknown difficulty '%s'." % arg)
			_log_diff_list(diffs, ps.difficulty)
			return false
	if Transition.busy:
		log_warn("song diff: state transition already in progress.")
		return false
	var diff: String = diffs[idx]
	var vari: String = ps.song.variation_for_difficulty(diff, ps.variation)
	var p: Dictionary = ps.params.duplicate()
	p.erase("hx_retry")
	p["song"] = ps.song_id
	p["difficulty"] = diff
	p["variation"] = vari
	var sid: String = ps.song_id
	_stop_play_state_audio(ps)
	Transition.switch_state("res://scripts/play/PlayState.gd", p)
	log_cmd("Switching '%s' to difficulty %d: %s [%s]." % [sid, idx, diff, vari])
	return true

# ================================================================== song lookup helpers
func _resolve_song_id(query: String) -> String:
	var q := query.to_lower()
	var ids := SongRegistry.list_song_ids()
	for id in ids:
		if str(id).to_lower() == q:
			return str(id)
	var norm_q := q.replace(" ", "").replace("-", "").replace("_", "")
	for id in ids:
		var s := str(id).to_lower().replace(" ", "").replace("-", "").replace("_", "")
		if s == norm_q:
			return str(id)
	return ""

func _suggest_songs(query: String) -> Array:
	var q := query.to_lower()
	var ids := SongRegistry.list_song_ids()
	var scored: Array = []
	for id in ids:
		var s := str(id).to_lower()
		if s.find(q) != -1 or q.find(s) != -1:
			scored.append([0, str(id)])
		else:
			var d := _edit_distance(q, s)
			if d <= maxi(2, q.length() / 3):
				scored.append([d, str(id)])
	scored.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else str(a[1]) < str(b[1]))
	var out: Array = []
	for i in mini(5, scored.size()):
		out.append(scored[i][1])
	return out

func _edit_distance(a: String, b: String) -> int:
	var la := a.length()
	var lb := b.length()
	if la == 0: return lb
	if lb == 0: return la
	var prev: Array[int] = []
	prev.resize(lb + 1)
	for j in lb + 1:
		prev[j] = j
	for i in la:
		var cur: Array[int] = []
		cur.resize(lb + 1)
		cur[0] = i + 1
		var ca := a.unicode_at(i)
		for j in lb:
			var cost := 0 if ca == b.unicode_at(j) else 1
			cur[j + 1] = mini(mini(cur[j] + 1, prev[j + 1] + 1), prev[j] + cost)
		prev = cur
	return prev[lb]

# ================================================================== mods
## When true, mods are rescanned synchronously in place (headless tests); otherwise through BootState
## (progress bar, incremental loading) and back to the current menu.
var mods_reload_sync := false
## Set while a ';' chain runs: mod changes only mark a pending reload, applied once after the chain.
var _mods_defer_reload := false
var _mods_reload_pending := false
## Number of reloads actually started (for tests).
var mods_reload_count := 0

func _log_mods_usage() -> void:
	log_cmd("  mods list — List mods: id, title and ON/OFF")
	log_cmd("  mods enable [id]  — Enable all mods, or one mod by id (saved, reloads mods)")
	log_cmd("  mods disable [id] — Disable all mods, or one mod by id (saved, reloads mods)")
	log_cmd("  mods reload | refresh | re — Rescan the mods folder and clear all caches/scripts")
	log_cmd("  mods gscripts | gd — List loaded GDScript micro-mods (globals/play/songs) and load errors")

func _cmd_mods(args: Array) -> bool:
	if args.is_empty():
		_log_mods_usage()
		return true
	var sub := str(args[0]).to_lower()
	var rest := " ".join(PackedStringArray(args.slice(1))).strip_edges()
	match sub:
		"help", "?":
			_log_mods_usage()
			return true
		"list", "ls":
			return _cmd_mods_list()
		"enable", "on":
			return _cmd_mods_set(rest, true)
		"disable", "off":
			return _cmd_mods_set(rest, false)
		"reload", "refresh", "re":
			return _mods_apply_reload("reload")
		"gscripts", "gd":
			return _cmd_mods_gscripts()
	log_error("mods: unknown subcommand '%s'" % sub)
	_log_mods_usage()
	return false

func _cmd_mods_list() -> bool:
	Paths.ensure_mods_loaded()
	if Paths.mods.is_empty():
		log_cmd("No mods found in " + Paths.mods_root())
		return true
	var on := 0
	for m in Paths.mods:
		if m["enabled"]:
			on += 1
	log_cmd("Mods (%d/%d enabled) in %s:" % [on, Paths.mods.size(), Paths.mods_root()])
	for m in Paths.mods:
		var line := "  [%s] %s" % ["ON " if m["enabled"] else "OFF", m["id"]]
		if str(m["title"]) != str(m["id"]):
			line += "  — " + str(m["title"])
		if str(m.get("version", "")) != "":
			line += " v" + str(m["version"])
		log_cmd(line)
	return true

## Mod by id: exact, then case-insensitive id, then case-insensitive title. {} when not found.
func _find_mod(query: String) -> Dictionary:
	var q := query.strip_edges()
	for m in Paths.mods:
		if m["id"] == q:
			return m
	var ql := q.to_lower()
	for m in Paths.mods:
		if str(m["id"]).to_lower() == ql:
			return m
	for m in Paths.mods:
		if str(m["title"]).to_lower() == ql:
			return m
	return {}

func _cmd_mods_set(id_query: String, on: bool) -> bool:
	Paths.ensure_mods_loaded()
	var verb := "enable" if on else "disable"
	if id_query == "":
		if Paths.mods.is_empty():
			log_warn("mods %s: no mods found." % verb)
			return false
		var dis: Array = [] if on else Paths.mods.map(func(m): return str(m["id"]))
		Save.cfg.set_value("mods", "disabled", dis)
		Save.cfg.save(Save.PATH)
		for mm in Paths.mods:
			mm["enabled"] = on
		log_cmd("All %d mods %s." % [Paths.mods.size(), "enabled" if on else "disabled"])
		return _mods_apply_reload(verb)
	var m := _find_mod(id_query)
	if m.is_empty():
		log_error("mods %s: no mod with id '%s'. Use 'mods list' to see ids." % [verb, id_query])
		var sugg: Array = []
		for x in Paths.mods:
			if str(x["id"]).to_lower().contains(id_query.to_lower()):
				sugg.append(x["id"])
		if not sugg.is_empty():
			log_cmd("  Did you mean: " + ", ".join(PackedStringArray(sugg.slice(0, 5))))
		return false
	if bool(m["enabled"]) == on:
		log_cmd("Mod '%s' is already %s." % [m["id"], "ON" if on else "OFF"])
		return true
	Save.set_mod_enabled(m["id"], on)
	m["enabled"] = on
	log_cmd("Mod '%s' %s." % [m["id"], "enabled" if on else "disabled"])
	return _mods_apply_reload(verb)

func _mods_summary() -> String:
	var g := GdModLoader
	return "Mods reloaded: %d/%d enabled, %d files indexed, %d warnings. gscripts: %d globals, %d play, %d song, %d errors." % [Paths.enabled_mod_ids().size(), Paths.mods.size(), Paths._mod_files.size(), Paths.mod_log.size(), g.globals.size(), g.play_scripts.size(), g.song_script_count(), g.last_errors.size()]

func _cmd_mods_gscripts() -> bool:
	Paths.ensure_mods_loaded()
	var g := GdModLoader
	log_cmd("GDScript micro-mods: %d globals, %d play, %d song scripts, %d errors" % [g.globals.size(), g.play_scripts.size(), g.song_script_count(), g.last_errors.size()])
	for e in g.globals:
		log_cmd("  [global] %s/%s -> %s%s" % [e["mod_id"], e["script_name"], str(e["node"].name) if is_instance_valid(e["node"]) else "<freed>", ""])
	for e in g.play_scripts:
		log_cmd("  [play]   %s/%s" % [e["mod_id"], e["script_name"]])
	for k in g.song_scripts:
		for e in g.song_scripts[k]:
			log_cmd("  [song %s] %s/%s" % [k, e["mod_id"], e["script_name"]])
	for e in g.last_errors:
		log_error("  [error] %s: %s — %s" % [e["mod_id"], str(e["script_path"]).get_file(), e["error"]])
	return true

func _mods_apply_reload(_why: String) -> bool:
	if _mods_defer_reload:
		_mods_reload_pending = true
		return true
	mods_reload_count += 1
	if mods_reload_sync or Transition.current == null or not is_instance_valid(Transition.current):
		Paths.reload_mods()
		log_cmd(_mods_summary())
		return true
	if Transition.busy:
		log_warn("mods: state transition in progress; saved, run 'mods reload' in a moment.")
		return false
	var next := "res://scripts/ui/MainMenuState.gd"
	var ps := _get_play_state()
	if ps != null:
		_stop_play_state_audio(ps)
		ps.get_script().death_counter = 0
		log_cmd("Leaving the song: mods are rescanned, then back to the main menu.")
	else:
		var scr: Script = Transition.current.get_script()
		var path := scr.resource_path if scr != null else ""
		# Menus without required params can be re-entered as-is.
		if path.ends_with("MainMenuState.gd") or path.ends_with("FreeplayState.gd") or path.ends_with("StoryMenuState.gd") or path.ends_with("ModsState.gd") or path.ends_with("OptionsState.gd"):
			next = path
	get_tree().paused = false
	Transition.switch_state("res://scripts/ui/BootState.gd", {"next": next, "force_reload": true}, false)
	log_cmd("Reloading mods (rescan + caches + scripts) → %s" % next.get_file().get_basename())
	_await_mods_summary()
	return true

func _await_mods_summary() -> void:
	# Print the summary once BootState has finished the rescan.
	for i in 1800:
		await get_tree().process_frame
		if Paths.mods_loaded and not Transition.busy and Transition.current != null and Transition.current.get_script() != null and not str(Transition.current.get_script().resource_path).ends_with("BootState.gd"):
			log_cmd(_mods_summary())
			return

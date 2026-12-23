class_name CoolHUD
extends Node2D
## Native port of the CoolHUD 2 (v2.0.4) V-Slice mod (coolhud.hxc by Nebula_Zorua), see
## /workspace/coolhud2/CoolHUD_SPEC_for_Godot.md. Read-only on the game: it never changes judgements/score.
## Line 1: Accuracy + Score; line 2: MM / MA (or M), S, G, B, X (or merged B); line 3: breaks / combo / best;
## top-left: list of every combo streak of this run on its own layer (ignores the HUD beat zoom).
## Built only when the master switch (Options → CoolHUD) is on; otherwise nothing exists or runs.

const VERSION := "2.0.4"
const FONT_SIZE := 20
const LINE_H := 22.0
const SEG_GAP := 22.0
const LIST_X := 6.0
const LIST_Y := 170.0
const LIST_SIZE := 18
const LIST_H := 21.0
const LIST_MAX := 14
const PULSE_MAX := 1.4
const C_WHITE := Color(1, 1, 1)
const C_YELLOW := Color("#FFE135")
const C_OLD := Color("#DDDDDD")
const C_ERROR := Color("#FF3030")
const ERROR_PULSE_T := 0.12
const SEG_PULSE_T := 0.28
const OUTLINE := 3  # FlxText OUTLINE borderSize 1.25 (each side) at the HUD's scale

var ps  # PlayState
# settings (read at song start)
var show_hits := true
var show_combo_line := true
var show_breaks := true
var show_cur_combo := true
var show_best_combo := true
var merge_misses := false
var merge_bad_shit := false
var show_combo_list := true
var ghost_acc := false
var error_flash_on := true

var line1: Label
var line3: Label
var segs: Array = []
var list_layer: CanvasLayer
var list_root: Node2D
var list_header: Label
var list_texts: Array = []
var list_seps: Array = []
var pause_texts: Array = []
var watermark: Label

var ghost_misses := 0
var combo_list: Array = [0]
var last_combo := 0
var best_combo := 0
var breaks := 0
var last_judged := 0
var pulse := 1.0
var list_dirty := true
var cache1 := ""
var cache3 := ""
var seg_count := 0
var seg_now := [0, 0, 0, 0, 0, 0]
var seg_cache := [-1, -1, -1, -1, -1, -1]
var seg_prefix := ["", "", "", "", "", ""]
var seg_pulse_t := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var error_t := 0.0
var was_paused := false
var broken := false
var err_count := 0
var _layout_dirty := true

static func make_text(size: int, align := HORIZONTAL_ALIGNMENT_LEFT, w := 0.0) -> Label:
	var t := Label.new()
	t.add_theme_font_override("font", Paths.font())
	t.add_theme_font_size_override("font_size", size)
	t.add_theme_color_override("font_color", Color.WHITE)
	t.add_theme_color_override("font_outline_color", Color.BLACK)
	t.add_theme_constant_override("outline_size", OUTLINE)
	t.horizontal_alignment = align
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if w > 0.0:
		t.autowrap_mode = TextServer.AUTOWRAP_OFF
		t.clip_text = false
		t.size = Vector2(w, size + 4)
	return t

func _vs() -> Vector2:
	return get_viewport_rect().size

## Call after add_child (needs the viewport size).
func setup(state) -> bool:
	ps = state
	show_hits = Save.ch("c2_showHits")
	show_combo_line = Save.ch("c2_showComboLine")
	show_breaks = Save.ch("c2_showBreaks")
	show_cur_combo = Save.ch("c2_showCurCombo")
	show_best_combo = Save.ch("c2_showBestCombo")
	merge_misses = Save.ch("c2_mergeMisses")
	merge_bad_shit = Save.ch("c2_mergeBadShit")
	show_combo_list = Save.ch("c2_showComboList")
	ghost_acc = Save.ch("c2_ghostAcc")
	error_flash_on = Save.ch("c2_errorFlash")
	_setup_prefixes()
	var vs: Vector2 = _vs()
	line1 = make_text(FONT_SIZE, HORIZONTAL_ALIGNMENT_CENTER, 1000)
	line1.position.x = (vs.x - 1000) / 2.0
	add_child(line1)
	line3 = make_text(FONT_SIZE, HORIZONTAL_ALIGNMENT_CENTER, 1000)
	line3.position.x = (vs.x - 1000) / 2.0
	add_child(line3)
	for i in 6:
		var s := make_text(FONT_SIZE)
		s.visible = false
		add_child(s)
		segs.append(s)
	watermark = make_text(16)
	watermark.text = "CoolHUD 2 (v" + VERSION + ")"
	watermark.modulate.a = 0.2
	watermark.position = Vector2(10, vs.y - 26)
	add_child(watermark)
	# combo list + pause copy: own layer (no beat zoom), alpha follows the HUD
	list_layer = CanvasLayer.new()
	list_layer.layer = 1
	ps.add_child(list_layer)
	list_root = Node2D.new()
	list_layer.add_child(list_root)
	list_header = make_text(LIST_SIZE)
	list_header.text = "Combos:"
	list_header.position = Vector2(LIST_X, LIST_Y)
	list_header.visible = false
	list_root.add_child(list_header)
	for i in LIST_MAX:
		var l := make_text(LIST_SIZE)
		l.position = Vector2(LIST_X, LIST_Y + (i + 1) * LIST_H)
		l.visible = false
		l.modulate = C_OLD
		list_root.add_child(l)
		list_texts.append(l)
	for i in LIST_MAX - 1:
		var sep := ColorRect.new()
		sep.size = Vector2(120, 2)
		sep.color = Color.WHITE
		sep.modulate.a = 0.35
		sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sep.position = Vector2(LIST_X, LIST_Y + (i + 2) * LIST_H - 1)
		sep.visible = false
		list_root.add_child(sep)
		list_seps.append(sep)
	for i in 3:
		var pt := make_text(24, HORIZONTAL_ALIGNMENT_RIGHT, vs.x - 40)
		pt.position.x = 20
		pt.visible = false
		list_root.add_child(pt)
		pause_texts.append(pt)
	layout_lines()
	return true

func _exit_tree() -> void:
	if list_layer and is_instance_valid(list_layer):
		list_layer.queue_free()

func combo_line_on() -> bool:
	return show_combo_line and (show_breaks or show_cur_combo or show_best_combo)

## Under the health bar; above it if the block does not fit on screen.
func layout_lines() -> void:
	var n := 1 + (1 if show_hits else 0) + (1 if combo_line_on() else 0)
	var block := n * LINE_H
	var vs := _vs()
	var hb_y := vs.y * 0.9
	if ps.health_bar_bg:
		hb_y = ps.health_bar_bg.position.y
	var y0 := hb_y + 50.0
	if y0 + block > vs.y - 2.0:
		y0 = hb_y - 18.0 - block
	var y := y0
	line1.position.y = y
	y += LINE_H
	if show_hits:
		for s in segs: s.position.y = y
		y += LINE_H
	else:
		for s in segs: s.visible = false
	line3.position.y = y
	line3.visible = combo_line_on()

func _setup_prefixes() -> void:
	var p: Array = ["M: "] if merge_misses else ["MM: ", "MA: "]
	p += ["S: ", "G: "]
	p += ["B: "] if merge_bad_shit else ["B: ", "X: "]
	seg_count = p.size()
	for i in p.size():
		seg_prefix[i] = p[i]

func reset_stats() -> void:
	ghost_misses = 0
	combo_list = [0]
	last_combo = 0
	best_combo = 0
	breaks = 0
	last_judged = 0
	pulse = 1.0
	list_dirty = true
	cache1 = ""
	cache3 = ""
	for i in 6:
		seg_cache[i] = -1
		seg_now[i] = 0
		seg_pulse_t[i] = 0.0
		if i < segs.size(): segs[i].modulate = C_WHITE
	if error_t > 0.0:
		error_t = 0.0
		_apply_error_colors(0.0)

func _t(k: String) -> int:
	return int(ps.tallies.get(k, 0))

## Weighted accuracy: Sick 100%, Good 75%, Bad 50%, Shit 25%, MA 0% (+MM with "Ghost Miss Acc"); none yet -> 100%.
func accuracy() -> float:
	var notes := _t("sick") + _t("good") + _t("bad") + _t("shit") + _t("missed")
	if ghost_acc:
		notes += ghost_misses
	if notes <= 0:
		return 100.0
	var w := _t("sick") * 1.0 + _t("good") * 0.75 + _t("bad") * 0.5 + _t("shit") * 0.25
	return clampf(w / notes * 100.0, 0.0, 100.0)

static func fmt_acc(a: float) -> String:
	var v := int(floor(a * 100.0 + 0.5))
	var ip := v / 100
	var fp := v - ip * 100
	return str(ip) + "." + ("0" + str(fp) if fp < 10 else str(fp)) + "%"

# ------------------------------------------------------------ events (from PlayState)
func on_ghost_miss() -> void:
	if ps.botplay:
		return
	ghost_misses += 1

func on_note_miss() -> void:
	if ps.botplay:
		return
	_start_error_pulse()

func on_note_hit(judgement: String) -> void:
	if judgement == "bad" or judgement == "shit":
		_start_error_pulse()

# ------------------------------------------------------------ per frame
func _process(delta: float) -> void:
	if broken or ps == null:
		return
	# GDScript has no try/catch: guard the inputs instead, and give up quietly if they go missing
	if not is_instance_valid(ps) or ps.tallies == null:
		broken = true
		return
	if ps.score_label and ps.score_label.visible:
		ps.score_label.visible = false
	_track_combo()
	_update_line1()
	_update_line2(delta)
	_update_line3()
	_update_list(delta)
	_update_error_flash(delta)
	_update_pause()

func _track_combo() -> void:
	var judged := _t("sick") + _t("good") + _t("bad") + _t("shit") + _t("missed")
	if judged < last_judged:
		reset_stats()
	last_judged = judged
	var c: int = ps.combo
	if c < last_combo:
		combo_list[combo_list.size() - 1] = last_combo
		combo_list.append(c)
		breaks += 1
		list_dirty = true
		if c > 0: pulse = PULSE_MAX
	elif c > last_combo:
		combo_list[combo_list.size() - 1] = c
		pulse = PULSE_MAX
		list_dirty = true
	last_combo = c
	best_combo = maxi(best_combo, c)

func _update_line1() -> void:
	var s := "Accuracy: " + fmt_acc(accuracy()) + " • Score: " + str(int(ps.song_score))
	if s != cache1:
		cache1 = s
		line1.text = s

func _fill_seg_now() -> void:
	var i := 0
	var ma := _t("missed")
	if merge_misses:
		seg_now[i] = ma + ghost_misses; i += 1
	else:
		seg_now[i] = ghost_misses; i += 1
		seg_now[i] = ma; i += 1
	seg_now[i] = _t("sick"); i += 1
	seg_now[i] = _t("good"); i += 1
	if merge_bad_shit:
		seg_now[i] = _t("bad") + _t("shit")
	else:
		seg_now[i] = _t("bad"); i += 1
		seg_now[i] = _t("shit")

func _seg_color(i: int) -> Color:
	if seg_pulse_t[i] > 0.0:
		return C_WHITE.lerp(C_YELLOW, seg_pulse_t[i] / SEG_PULSE_T)
	return C_WHITE

func _update_line2(delta: float) -> void:
	if not show_hits:
		return
	_fill_seg_now()
	var changed := false
	for i in seg_count:
		var v: int = seg_now[i]
		var old: int = seg_cache[i]
		if v == old:
			continue
		changed = true
		seg_cache[i] = v
		var s: Label = segs[i]
		s.text = seg_prefix[i] + str(v)
		s.visible = true
		if old < 0 or v < old:
			seg_pulse_t[i] = 0.0
			s.modulate = C_WHITE
		elif v > old:
			seg_pulse_t[i] = SEG_PULSE_T
			s.modulate = C_YELLOW
	for i in seg_count:
		if seg_pulse_t[i] > 0.0:
			seg_pulse_t[i] = maxf(0.0, seg_pulse_t[i] - delta)
			if error_t <= 0.0:
				segs[i].modulate = _seg_color(i)
	if changed:
		for i in range(seg_count, segs.size()):
			segs[i].visible = false
		# re-centre the group (only when a text changed)
		var total := SEG_GAP * (seg_count - 1)
		for i in seg_count:
			total += segs[i].get_minimum_size().x
		var x := (_vs().x - total) / 2.0
		for i in seg_count:
			var s: Label = segs[i]
			s.size.x = 0
			s.position.x = x
			x += s.get_minimum_size().x + SEG_GAP

func _update_line3() -> void:
	if not combo_line_on():
		return
	var bits: PackedStringArray = []
	if show_breaks: bits.append("Breaks: " + str(breaks))
	if show_cur_combo: bits.append("Combo: " + str(last_combo))
	if show_best_combo: bits.append("Best: " + str(best_combo))
	var s := " • ".join(bits)
	if s != cache3:
		cache3 = s
		line3.text = s

func _update_list(delta: float) -> void:
	if not show_combo_list:
		if list_header.visible:
			list_header.visible = false
			for l in list_texts: l.visible = false
			for s in list_seps: s.visible = false
		return
	var total := combo_list.size()
	if list_dirty:
		list_dirty = false
		var shown := total
		var slot := 0
		if shown > LIST_MAX:
			shown = LIST_MAX - 1
			var t0: Label = list_texts[0]
			t0.text = "..."
			t0.modulate = Color(C_OLD.r, C_OLD.g, C_OLD.b, 0.6)
			t0.scale = Vector2.ONE
			t0.visible = true
			slot = 1
		for i in range(total - shown, total):
			var t: Label = list_texts[slot]
			t.text = str(combo_list[i])
			if i == total - 1:
				t.modulate = C_YELLOW
			else:
				t.modulate = Color(C_OLD.r, C_OLD.g, C_OLD.b, 0.85)
				t.scale = Vector2.ONE
			t.visible = true
			slot += 1
		var vis := slot
		while slot < list_texts.size():
			list_texts[slot].visible = false
			list_texts[slot].scale = Vector2.ONE
			slot += 1
		for i in list_seps.size():
			list_seps[i].visible = i < vis - 1
		list_header.visible = true
		if error_t > 0.0:
			_apply_error_colors(error_t / ERROR_PULSE_T)
	# pulse of the current combo (last visible slot), origin left-centre
	var cur_slot := (LIST_MAX - 1) if total > LIST_MAX else total - 1
	if cur_slot >= 0 and cur_slot < list_texts.size() and pulse > 1.0:
		var cur: Label = list_texts[cur_slot]
		pulse = 1.0 + (pulse - 1.0) * exp(-delta * 10.0)
		if pulse < 1.001: pulse = 1.0
		cur.pivot_offset = Vector2(0, cur.size.y * 0.5)
		cur.scale = Vector2(pulse, pulse)

# ------------------------------------------------------------ red error flash
func _start_error_pulse() -> void:
	if not error_flash_on:
		return
	error_t = ERROR_PULSE_T
	_apply_error_colors(1.0)

func _update_error_flash(delta: float) -> void:
	if error_t <= 0.0:
		return  # idle: no per-frame work
	error_t -= delta
	if error_t <= 0.0:
		error_t = 0.0
		_apply_error_colors(0.0)
	else:
		_apply_error_colors(error_t / ERROR_PULSE_T)

static func _tint(n: CanvasItem, own: Color, k: float) -> void:
	if n == null:
		return
	var a := n.modulate.a
	var c := own.lerp(C_ERROR, k) if k > 0.0 else own
	n.modulate = Color(c.r, c.g, c.b, a)

func _apply_error_colors(k: float) -> void:
	_tint(line1, C_WHITE, k)
	_tint(line3, C_WHITE, k)
	for i in segs.size():
		_tint(segs[i], _seg_color(i), k)
	_tint(list_header, C_WHITE, k)
	for s in list_seps:
		_tint(s, C_WHITE, k)
	var total := combo_list.size()
	var cur := (LIST_MAX - 1) if total > LIST_MAX else total - 1
	for i in list_texts.size():
		_tint(list_texts[i], C_YELLOW if i == cur else C_OLD, k)

# ------------------------------------------------------------ pause / game over
func _update_pause() -> void:
	var paused: bool = ps.paused and ps.pause_menu != null
	if paused and not was_paused:
		list_layer.layer = 99  # above the pause menu layer (98)
		var lines: Array = [line1.text]
		if show_hits:
			var l2 := ""
			for sg in segs:
				if sg.visible:
					l2 += ("" if l2 == "" else "  ") + sg.text
			if l2 != "": lines.append(l2)
		if combo_line_on():
			lines.append(line3.text)
		var song_y := _vs().y - 155.0
		var y := song_y - 14.0 - lines.size() * 26.0
		for i in pause_texts.size():
			var pt: Label = pause_texts[i]
			if i < lines.size():
				pt.text = lines[i]
				pt.position.y = y + i * 26.0
				pt.visible = true
			else:
				pt.visible = false
	elif not paused and was_paused:
		list_layer.layer = 1
		for pt in pause_texts: pt.visible = false
	was_paused = paused
	list_layer.visible = not ps.game_over and (paused or ps.hud.visible)
	list_root.modulate.a = 1.0 if paused else ps.hud.modulate.a

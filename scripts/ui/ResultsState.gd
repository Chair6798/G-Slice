extends MenuBase
## V-Slice-style Results Screen (funkin.ui.results.ResultState):
## Shows rank (PERFECT / EXCELLENT / GREAT / GOOD / LOSS), clear %, tallies, animated score,
## player character celebration, and results music. Works on both wide phone screens (2.22:1) and 16:9.

var _params := {}
var _rank := "GOOD"
var _clear_pct := 0.0
var _target_score := 0
var _shown_score := 0.0
var _score_label: Label
var _char: Character = null
var _rank_badge: FunkinSprite = null
var _elapsed := 0.0
var _exiting := false
var _stripe_scroll := 0.0
var _bg_node: Node2D = null

func setup(p: Dictionary) -> void:
	_params = p.duplicate(true)

static func compute_rank(tallies: Dictionary) -> Array:
	var sick := int(tallies.get("sick", 0))
	var good := int(tallies.get("good", 0))
	var bad := int(tallies.get("bad", 0))
	var shit := int(tallies.get("shit", 0))
	var missed := int(tallies.get("missed", 0))
	var total := maxi(1, sick + good + bad + shit + missed)
	var pct := clampf(float(sick + good) / float(total), 0.0, 1.0)
	var r := "LOSS"
	if missed == 0 and bad == 0 and shit == 0 and sick + good > 0:
		r = "PERFECT" if good == 0 else "EXCELLENT"
	elif pct >= 0.90:
		r = "EXCELLENT"
	elif pct >= 0.80:
		r = "GREAT"
	elif pct >= 0.60:
		r = "GOOD"
	return [r, pct]

func _rank_color(r: String) -> Color:
	match r:
		"PERFECT": return Color("#FFD700")
		"EXCELLENT": return Color("#FF5FA2")
		"GREAT": return Color("#4CD964")
		"GOOD": return Color("#5AC8FA")
		_: return Color("#FF453A")

func _rank_badge_prefix(r: String) -> String:
	match r:
		"PERFECT": return "PERFECT rank"
		"EXCELLENT": return "EXCELLENT rank"
		"GREAT": return "GREAT rank"
		"GOOD": return "GOOD rank"
		_: return "LOSS rank"

func _ready() -> void:
	var s := vs()
	var tallies: Dictionary = _params.get("tallies", {})
	var res := compute_rank(tallies)
	_rank = res[0]
	_clear_pct = res[1]
	_target_score = int(_params.get("score", 0))
	var song_name := str(_params.get("song_name", _params.get("song", "Song")))
	var diff := str(_params.get("difficulty", "normal")).to_upper()
	var max_combo := int(_params.get("max_combo", 0))
	var is_new_best := bool(_params.get("new_best", false))
	var player_char := str(_params.get("player_char", "bf"))

	# Music: try V-Slice results track for rank, fall back to menu music
	var music_key := "resultsNORMAL"
	if _rank == "PERFECT": music_key = "resultsPERFECT"
	elif _rank == "EXCELLENT": music_key = "resultsEXCELLENT"
	elif _rank == "LOSS": music_key = "resultsSHIT"
	var mp := Paths.music(music_key)
	if Paths.exists(mp):
		GlobalAudio.play_music(mp, 0.75)
	else:
		GlobalAudio.play_menu_music()

	# Vibrant V-Slice golden/amber background with diagonal scrolling stripes
	var bg := ColorRect.new()
	bg.color = Color("#F9C74F") if _rank != "LOSS" else Color("#2B2D42")
	bg.size = s
	add_child(bg)

	_bg_node = Node2D.new()
	_bg_node.draw.connect(_draw_stripes)
	add_child(_bg_node)

	# Dark angled right-side accent panel behind the character
	var right_bg := Polygon2D.new()
	var rx := s.x * 0.56
	right_bg.polygon = PackedVector2Array([Vector2(rx + 60, 0), Vector2(s.x, 0), Vector2(s.x, s.y), Vector2(rx - 40, s.y)])
	right_bg.color = Color(0.08, 0.09, 0.14, 0.90)
	add_child(right_bg)

	# Top header bar
	var top_bar := ColorRect.new()
	top_bar.color = Color(0.05, 0.05, 0.08, 0.96)
	top_bar.size = Vector2(s.x, 76)
	add_child(top_bar)

	var header := MenuBase.make_label("RESULTS", 40, Color.WHITE)
	header.position = Vector2(36, 16)
	add_child(header)

	var song_lbl := MenuBase.make_label("%s  •  %s" % [song_name.to_upper(), diff], 28, _rank_color(_rank))
	song_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	song_lbl.position = Vector2(s.x - 660, 22)
	song_lbl.size = Vector2(620, 40)
	add_child(song_lbl)

	# Left stats card
	var card_x := maxf(36.0, s.x * 0.04)
	var card_w := minf(560.0, s.x * 0.48)
	var card := ColorRect.new()
	card.color = Color(0.07, 0.08, 0.12, 0.92)
	card.position = Vector2(card_x, 104)
	card.size = Vector2(card_w, s.y - 168)
	add_child(card)

	# Rank headline + clear %
	var rank_lbl := MenuBase.make_label(_rank, 54, _rank_color(_rank))
	rank_lbl.position = Vector2(card_x + 28, 120)
	add_child(rank_lbl)

	var pct_lbl := MenuBase.make_label("%d%% CLEAR" % int(round(_clear_pct * 100.0)), 30, Color.WHITE)
	pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pct_lbl.position = Vector2(card_x + card_w - 240, 134)
	pct_lbl.size = Vector2(212, 40)
	add_child(pct_lbl)

	# Tallies rows
	var sick := int(tallies.get("sick", 0))
	var good := int(tallies.get("good", 0))
	var bad := int(tallies.get("bad", 0))
	var shit := int(tallies.get("shit", 0))
	var missed := int(tallies.get("missed", 0))
	var hit_total := sick + good + bad + shit
	var rows := [
		["Total Notes", "%d / %d" % [hit_total, hit_total + missed], Color.WHITE],
		["Max Combo", str(max_combo), Color("#FFE066")],
		["Sick", str(sick), Color("#5CE1E6")],
		["Good", str(good), Color("#6BCB77")],
		["Bad", str(bad), Color("#FFA94D")],
		["Shit", str(shit), Color("#FF6B6B")],
		["Missed", str(missed), Color("#E63946")],
	]
	var ry := 204.0
	var step_y := minf(48.0, (card.size.y - 210.0) / float(rows.size()))
	for r in rows:
		var k_lbl := MenuBase.make_label(r[0], 26, Color(0.85, 0.87, 0.92))
		k_lbl.position = Vector2(card_x + 30, ry)
		add_child(k_lbl)
		var v_lbl := MenuBase.make_label(r[1], 28, r[2])
		v_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v_lbl.position = Vector2(card_x + card_w - 220, ry)
		v_lbl.size = Vector2(190, 36)
		add_child(v_lbl)
		ry += step_y

	# Score footer inside card
	var div := ColorRect.new()
	div.color = Color(1, 1, 1, 0.18)
	div.position = Vector2(card_x + 24, card.position.y + card.size.y - 96)
	div.size = Vector2(card_w - 48, 2)
	add_child(div)

	var sc_title := MenuBase.make_label("SCORE" + ("  ★ NEW BEST!" if is_new_best else ""), 22, Color("#FFD700") if is_new_best else Color(0.75, 0.78, 0.85))
	sc_title.position = Vector2(card_x + 30, card.position.y + card.size.y - 84)
	add_child(sc_title)

	_score_label = MenuBase.make_label("0", 44, Color.WHITE)
	_score_label.position = Vector2(card_x + 30, card.position.y + card.size.y - 56)
	add_child(_score_label)

	# Right side: rank badge + animated player character
	if Paths.exists(Paths.image("freeplay/rankbadges", ".xml")):
		_rank_badge = FunkinSprite.new()
		_rank_badge.load_sparrow("freeplay/rankbadges")
		_rank_badge.add_by_prefix("badge", _rank_badge_prefix(_rank), 24, true)
		if _rank_badge.has_anim("badge"):
			_rank_badge.play("badge")
			_rank_badge.scale = Vector2(2.2, 2.2)
			_rank_badge.position = Vector2(s.x - 180, 130)
			add_child(_rank_badge)

	_char = Character.new()
	if _char.setup_character(player_char, "bf"):
		var max_h := s.y * 0.56
		var ch_h := maxf(_char.base_size.y, 100.0)
		var sc := clampf(max_h / ch_h, 0.45, 1.15)
		_char.scale *= sc
		var origin := _char.character_origin() * sc
		_char.position = Vector2(s.x * 0.77 - origin.x, s.y * 0.86 - origin.y)
		if _rank in ["PERFECT", "EXCELLENT", "GREAT"] and _char.anims.has("hey"):
			_char.play("hey", true)
		elif _rank == "LOSS" and _char.anims.has("singDOWNmiss"):
			_char.play("singDOWNmiss", true)
		else:
			_char.dance(true)
		add_child(_char)
	else:
		_char = null

	# Bottom continue hint
	var hint := MenuBase.make_label("Tap the screen or press Enter to continue", 22, Color(1, 1, 1, 0.88))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position = Vector2(0, s.y - 44)
	hint.size = Vector2(s.x, 34)
	add_child(hint)

	GlobalAudio.sfx("confirmMenu", 0.5)

func _draw_stripes() -> void:
	if _bg_node == null:
		return
	var s := vs()
	var col := Color(1, 1, 1, 0.14) if _rank != "LOSS" else Color(1, 1, 1, 0.05)
	var spacing := 90.0
	var off := fposmod(_stripe_scroll, spacing)
	var x := -s.y - spacing + off
	while x < s.x + spacing:
		var pts := PackedVector2Array([
			Vector2(x, s.y), Vector2(x + 36, s.y),
			Vector2(x + 36 + s.y * 0.45, 0), Vector2(x + s.y * 0.45, 0)
		])
		_bg_node.draw_colored_polygon(pts, col)
		x += spacing

func _process(delta: float) -> void:
	_elapsed += delta
	_stripe_scroll += delta * 28.0
	if _bg_node:
		_bg_node.queue_redraw()
	if _shown_score < float(_target_score):
		_shown_score = lerpf(_shown_score, float(_target_score), clampf(delta * 6.0, 0.0, 1.0))
		if absf(float(_target_score) - _shown_score) < 5.0:
			_shown_score = float(_target_score)
		if _score_label:
			_score_label.text = str(int(round(_shown_score)))
	if _char and _char.finished and fmod(_elapsed, 1.2) < delta:
		_char.dance(true)
	if _elapsed > 0.35 and not DebugConsole.is_open and (Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("ui_cancel")):
		_continue()

func _input(event: InputEvent) -> void:
	if _elapsed <= 0.35 or _exiting:
		return
	if event is InputEventScreenTouch and event.pressed:
		_continue()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_continue()

func _continue() -> void:
	if _exiting:
		return
	_exiting = true
	GlobalAudio.sfx("confirmMenu", 0.5)
	GlobalAudio.play_menu_music()
	if _params.get("story", false):
		Transition.switch_state("res://scripts/ui/StoryMenuState.gd")
	else:
		Transition.switch_state("res://scripts/ui/FreeplayState.gd", {
			"song": str(_params.get("song", "tutorial")),
			"difficulty": str(_params.get("difficulty", "normal")),
		})

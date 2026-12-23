extends MenuBase
## Options → CoolHUD: the master switch + the CoolHUD 2 (v2.0.4) options page
## (coolhud-optionsInjection.hxc: same names, descriptions and save keys). Touch: tap a row to select it,
## tap it again to toggle; swipe up/down scrolls (MenuBase); the description of the selected row is shown at the bottom.

const ROWS := [
	["enabled", "CoolHUD", "Master switch. Off: no CoolHUD objects at all, the vanilla score text is shown."],
	["c2_showHits", "Hits Line", "Show line 2: MM/MA (or M), S, G, B, X hit counters."],
	["c2_mergeMisses", "Merge Misses", "Show one M counter (MM + MA) instead of separate MM and MA."],
	["c2_mergeBadShit", "Merge Bad and Shit", "Show one B counter (Bad + Shit) instead of separate B and X."],
	["c2_showComboLine", "Combo Line", "Show line 3 (combo info). Turn off to hide the whole line."],
	["c2_showBreaks", "Combo Breaks", "Combo line: show how many combos were broken."],
	["c2_showCurCombo", "Current Combo", "Combo line: show the current combo."],
	["c2_showBestCombo", "Best Combo", "Combo line: show the best combo of this run."],
	["c2_showComboList", "Combo List", "Show the list of all combos of this run in the top-left corner."],
	["c2_errorFlash", "Red Error Flash", "Flash the HUD red when you miss a note (MA), or hit a Bad or Shit. Ghost taps (MM) do not trigger it."],
	["c2_ghostAcc", "Ghost Miss Acc", "If enabled, MM (ghost tap misses) also count against accuracy."],
	["classicHolds", "Classic Holds", "If enabled, holds are made transparent like in older versions."],
	["centeredNotes", "Centered Strumline", "If enabled, the player's strumline is moved to the center of the screen."],
	["tgtScroll", "MiddleScroll", "If enabled, the notes move to the vertical center of the screen."],
]
const TOP := 90.0
const SPACING := 50.0

var items: Array = []
var cur := 0
var scroll := 0.0
var list: Node2D
var desc: Label

func _ready() -> void:
	GlobalAudio.play_menu_music()
	var bg := FunkinSprite.image(Paths.image("menuDesat"))
	var sc := maxf(vs().x / bg.frame_size().x, vs().y / bg.frame_size().y)
	bg.scale = Vector2(sc, sc)
	bg.position = (vs() - bg.get_size()) / 2.0
	bg.tint = Color("#FDE871")
	add_child(bg)
	list = Node2D.new()
	add_child(list)
	for i in ROWS.size():
		var l := MenuBase.make_label("", 30)
		l.position = Vector2(80, TOP + i * SPACING)
		list.add_child(l)
		items.append(l)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.position = Vector2(0, vs().y - 70)
	shade.size = Vector2(vs().x, 70)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	desc = MenuBase.make_label("", 20)
	desc.position = Vector2(20, vs().y - 62)
	desc.size = Vector2(vs().x - 200, 60)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(desc)
	var title := MenuBase.make_label("COOLHUD 2 (v" + CoolHUD.VERSION + ")", 44)
	title.position = Vector2(80, 18)
	add_child(title)
	add_back_button()
	_refresh()

func _val(key: String) -> bool:
	return Save.coolhud if key == "enabled" else Save.ch(key)

func _refresh() -> void:
	for i in ROWS.size():
		var l: Label = items[i]
		var key: String = ROWS[i][0]
		l.text = ("> " if i == cur else "  ") + ROWS[i][1] + ": " + ("ON" if _val(key) else "OFF")
		var dim := 1.0 if (key == "enabled" or Save.coolhud) else 0.55
		l.modulate.a = (1.0 if i == cur else 0.65) * dim
	desc.text = ROWS[cur][2]
	_keep_visible()

func _max_scroll() -> float:
	return maxf(0.0, TOP + ROWS.size() * SPACING - (vs().y - 80.0))

func _keep_visible() -> void:
	var y := TOP + cur * SPACING - scroll
	if y < TOP:
		scroll -= TOP - y
	elif y > vs().y - 80.0 - SPACING:
		scroll += y - (vs().y - 80.0 - SPACING)
	scroll = clampf(scroll, 0.0, _max_scroll())
	list.position.y = -scroll

func _toggle() -> void:
	var key: String = ROWS[cur][0]
	if key == "enabled":
		Save.coolhud = not Save.coolhud
	else:
		Save.coolhud_opts[key] = not Save.ch(key)
	Save.save_settings()
	GlobalAudio.sfx("scrollMenu", 0.4)
	_refresh()

func on_up() -> void: cur = wrapi(cur - 1, 0, ROWS.size()); GlobalAudio.sfx("scrollMenu", 0.4); _refresh()
func on_down() -> void: cur = wrapi(cur + 1, 0, ROWS.size()); GlobalAudio.sfx("scrollMenu", 0.4); _refresh()
func on_left() -> void: _toggle()
func on_right() -> void: _toggle()
func on_accept() -> void: _toggle()

func on_tap(pos: Vector2) -> void:
	for i in items.size():
		var l: Label = items[i]
		if Rect2(l.position + list.position - Vector2(0, 4), Vector2(vs().x - 160, SPACING)).has_point(pos):
			if i == cur:
				_toggle()
			else:
				cur = i
				GlobalAudio.sfx("scrollMenu", 0.4)
				_refresh()
			return

func on_back() -> void:
	input_locked = true
	GlobalAudio.sfx("cancelMenu", 0.6)
	Transition.switch_state("res://scripts/ui/OptionsState.gd", {"select": "coolhud"})

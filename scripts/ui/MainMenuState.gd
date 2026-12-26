extends MenuBase
## Port (simplified) of funkin.ui.mainmenu.MainMenuState: Story Mode / Freeplay / Options.

var items := [["storymode", "res://scripts/ui/StoryMenuState.gd"], ["freeplay", "res://scripts/ui/FreeplayState.gd"], ["options", "res://scripts/ui/OptionsState.gd"]]
var sprites: Array = []
var cur := 0
var bg: FunkinSprite
var magenta: FunkinSprite
var world: Node2D
var cam_y := 0.0
static var last_selected := 0
var hx_added: Array = []          # nodes added by mod scripts (FlxG.state.add)
var _hx_state_shim = null
var _offer: ModMenuOffer = null

func get_hx_state_shim():
	if _hx_state_shim == null:
		_hx_state_shim = HxShims.MainMenuStateShim.new()
	_hx_state_shim.node = self
	return _hx_state_shim

## Mod custom Main Menu (Options: "Mod Main Menu"). Only when enabled do mod modules get
## onStateChangeEnd for this state, so mods like MCM Reboot can restyle bg / magenta and add items.
func _dispatch_mod_menu_hooks() -> void:
	if not Save.mod_main_menu:
		return
	var mods := HxBridge.get_all_modules()
	if mods.is_empty():
		return
	HxBridge.dispatch(mods, "onStateChangeEnd", {"targetState": get_hx_state_shim()})
	_sync_script_positions()

## Scripts move menu sprites through world_pos (FlxSprite.x/y); menus draw Node2D.position.
func _sync_script_positions() -> void:
	for n in [bg, magenta] + hx_added:
		if n != null and is_instance_valid(n) and n is FunkinSprite and n.has_meta("hx_shim"):
			n.position = n.world_pos

func _show_offer_if_needed() -> void:
	if _offer != null or not ModMenus.offer_main_menu():
		return
	_offer = ModMenuOffer.new()
	_offer.setup("A mod includes a custom Main Menu. Use it?", "Use Mod Menu")
	_offer.accepted.connect(_on_offer_accepted)
	_offer.dismissed.connect(_on_offer_dismissed)
	add_child(_offer)

func _on_offer_accepted() -> void:
	ModMenus.accept_main_menu()
	Transition.reload_current()

func _on_offer_dismissed() -> void:
	ModMenus.dismiss_main_menu()
	if _offer:
		_offer.queue_free()
		_offer = null


func _ready() -> void:
	DebugConsole.mark_menu_entered()
	GlobalAudio.play_menu_music()
	cur = last_selected
	world = Node2D.new()
	add_child(world)
	var bg_tex := Paths.load_menu_bg_texture(Save.menu_bg)
	bg = FunkinSprite.from_texture(bg_tex) if bg_tex != null else FunkinSprite.image(Paths.image("menuBG"))
	var mag_tex := Paths.load_menu_bg_magenta_texture(Save.menu_bg)
	var mag_tinted := false
	if mag_tex != null:
		magenta = FunkinSprite.from_texture(mag_tex)
	else:
		magenta = FunkinSprite.from_texture(bg_tex) if bg_tex != null else FunkinSprite.image(Paths.image("menuBG"))
		magenta.tint = Color("#FD719B")
		mag_tinted = true
	for b in [bg, magenta]:
		var fsz: Vector2 = b.frame_size()
		if fsz.x > 0.0 and fsz.y > 0.0:
			var s := maxf(vs().x / fsz.x, vs().y / fsz.y) * 1.18
			b.scale = Vector2(s, s)
			b.position = (vs() - b.get_size()) / 2.0
		add_child(b)
	if mag_tinted:
		var wash := ColorRect.new()
		wash.color = Color(0.99, 0.44, 0.61, 0.28)
		wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wash.size = magenta.frame_size()
		magenta.add_child(wash)
	magenta.visible = false
	move_child(world, -1)
	for i in items.size():
		var name: String = items[i][0]
		var s := FunkinSprite.new()
		s.load_sparrow("mainmenu/" + name)
		s.add_by_prefix("idle", name + " idle", 24, true)
		s.add_by_prefix("selected", name + " selected", 24, true)
		s.play("idle")
		s.centered = true
		s.position = Vector2(vs().x / 2.0, vs().y / 2.0 + (i - (items.size() - 1) / 2.0) * 160.0)
		world.add_child(s)
		sprites.append(s)
	add_back_button()
	_select(cur, false)
	# Deferred: Transition.current is set only after this state is added, and scripts check FlxG.state.
	_dispatch_mod_menu_hooks.call_deferred()
	_show_offer_if_needed()

func _select(i: int, sound := true) -> void:
	cur = wrapi(i, 0, items.size())
	last_selected = cur
	for j in sprites.size():
		sprites[j].play("selected" if j == cur else "idle")
	if sound:
		GlobalAudio.sfx("scrollMenu", 0.4)

func on_up() -> void: _select(cur - 1)
func on_down() -> void: _select(cur + 1)

func on_tap(pos: Vector2) -> void:
	for i in sprites.size():
		var s: FunkinSprite = sprites[i]
		var size := s.frame_size() * 0.9
		if Rect2(s.position - size / 2.0, size).has_point(pos):
			if i == cur:
				on_accept()
			else:
				_select(i)
			return

func on_accept() -> void:
	input_locked = true
	last_selected = cur
	GlobalAudio.sfx("confirmMenu", 0.7)
	var tw := create_tween()
	for k in 8:
		tw.tween_callback(func(): magenta.visible = Save.flashing_lights and not magenta.visible)
		tw.tween_interval(0.11)
	for j in sprites.size():
		if j != cur:
			create_tween().tween_property(sprites[j], "modulate:a", 0.0, 0.4)
	tw.tween_callback(func(): Transition.switch_state(items[cur][1]))

func on_back() -> void:
	input_locked = true
	GlobalAudio.sfx("cancelMenu", 0.6)
	Transition.switch_state("res://scripts/ui/TitleState.gd")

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

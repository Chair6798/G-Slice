extends MenuBase
## Port (simplified) of funkin.ui.title.TitleState: logo bump, GF dance, "Press Enter/Tap to begin".

var logo: FunkinSprite
var gf_dance: FunkinSprite
var title_text: FunkinSprite
var conductor := Conductor.new()
var last_beat := -1
var danced := false
var transitioning := false

func _ready() -> void:
	GlobalAudio.play_menu_music()
	conductor.set_bpm_single(102.0)
	var off := Vector2((vs().x - 1280.0) / 2.0, 0)
	var bg := ColorRect.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.color = Color.BLACK
	bg.size = vs()
	add_child(bg)
	logo = FunkinSprite.sparrow("logoBumpin", [["bump", "logo bumpin", false]])
	logo.position = Vector2(-150, -100) + off
	add_child(logo)
	gf_dance = FunkinSprite.new()
	gf_dance.load_sparrow("gfDanceTitle")
	var left := [30]
	for i in 15: left.append(i)
	var right := []
	for i in range(15, 30): right.append(i)
	gf_dance.add_by_prefix("danceLeft", "gfDance", 24, false, left)
	gf_dance.add_by_prefix("danceRight", "gfDance", 24, false, right)
	gf_dance.play("danceRight")
	gf_dance.position = Vector2(1280 * 0.4, 720 * 0.07) + off
	add_child(gf_dance)
	title_text = FunkinSprite.new()
	title_text.load_animate("title-screen-text-mobile" if Save.use_touch() else "title-screen-text")
	title_text.add_by_prefix("idle", "Idle", 24, true)
	title_text.add_by_prefix("press", "Confirm", 24, false)
	title_text.play("idle")
	title_text.position = Vector2(100, 720 * 0.8) + off
	if title_text.anims.has("idle"):
		var f: Dictionary = title_text.anims["idle"]["frames"][0]
		title_text.offset = (f["bounds"] as Rect2).position
	add_child(title_text)
	var ver := MenuBase.make_label("FNF Godot v23 (V-Slice port) - Godot " + Engine.get_version_info()["string"], 16)
	ver.position = Vector2(8, vs().y - 24)
	add_child(ver)
	var modline := MenuBase.make_label("Mods: %d  -  %s" % [Paths.mods.size(), Paths.mods_root()], 14)
	modline.position = Vector2(8, vs().y - 44)
	add_child(modline)
	Transition.flash(Color.WHITE, 1.5)

func _process(_delta: float) -> void:
	conductor.update(GlobalAudio.music_time_ms())
	if conductor.current_beat != last_beat:
		last_beat = conductor.current_beat
		logo.play("bump", true)
		danced = not danced
		gf_dance.play("danceLeft" if danced else "danceRight", true)

func on_accept() -> void:
	if transitioning:
		return
	transitioning = true
	input_locked = true
	title_text.play("press", true)
	Transition.flash(Color.WHITE, 1.0)
	GlobalAudio.sfx("confirmMenu", 0.7)
	get_tree().create_timer(1.5).timeout.connect(func(): Transition.switch_state("res://scripts/ui/MainMenuState.gd"))

func on_tap(_pos: Vector2) -> void:
	on_accept()

func on_back() -> void:
	get_tree().quit()

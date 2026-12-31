extends CanvasLayer
## State switching with a fade (V-Slice uses sticker/fade transitions; this is a simple fade).

var rect: ColorRect
var busy := false
var current: Node = null
var root_holder: Node = null
var current_script := ""
var current_params := {}

func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	rect = ColorRect.new()
	rect.color = Color(0, 0, 0, 0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(rect)

## state_script: path to a script extending Node2D; params passed to `setup(params)` before add.
func switch_state(state_script: String, params := {}, fade := true) -> void:
	if busy:
		return
	busy = true
	Paths.crumb("switch_state -> %s %s" % [state_script.get_file(), str(params.get("song", ""))])
	if fade and current != null:
		var tw := create_tween()
		tw.tween_property(rect, "color:a", 1.0, 0.25)
		await tw.finished
	if current != null:
		if HxBridge._loaded and not HxBridge.module_instances.is_empty():
			var _tgt = null
			if state_script.ends_with("PlayState.gd"): _tgt = HxBridge.globals.get("PlayState", null)
			elif state_script.ends_with("FreeplayState.gd"): _tgt = HxBridge.globals.get("FreeplayState", null)
			elif state_script.ends_with("StoryMenuState.gd"): _tgt = HxBridge.globals.get("StoryMenuState", null)
			elif state_script.ends_with("MainMenuState.gd"): _tgt = HxBridge.globals.get("MainMenuState", null)
			elif state_script.ends_with("TitleState.gd"): _tgt = HxBridge.globals.get("TitleState", null)
			elif state_script.ends_with("OptionsState.gd"): _tgt = HxBridge.globals.get("OptionsState", null)
			elif state_script.ends_with("ResultsState.gd"): _tgt = HxBridge.globals.get("ResultState", null)
			HxBridge.dispatch(HxBridge.module_instances.values(), "onStateChangeBegin", {"targetState": _tgt})
		current.queue_free()
		current = null
		await get_tree().process_frame
	var same_play_retry := (
		current_script == state_script
		and state_script.ends_with("PlayState.gd")
		and str(current_params.get("song", "")) == str(params.get("song", ""))
		and str(current_params.get("variation", "")) == str(params.get("variation", ""))
	)
	HxApi.sweep_orphan_nodes()
	Paths.clear_active_mod_priority()
	if same_play_retry:
		SparrowAtlas.next_generation()
		AnimateAtlas.next_generation()
		Paths.next_generation()
	else:
		SparrowAtlas.flush_unused()
		AnimateAtlas.flush_unused()
		Paths.flush_unused()
	# Direct launches also initialize video before entering a menu or song.
	if state_script != "res://scripts/ui/BootState.gd" and VLCStartup.pending:
		VLCStartup.ensure_loaded()
	current_script = state_script
	current_params = params
	var scr: Script = load(state_script)
	var node: Node = scr.new()
	if node.has_method("setup"):
		node.setup(params)
	root_holder.add_child(node)
	current = node
	Paths.crumb("state added: " + state_script.get_file())
	if fade:
		var tw2 := create_tween()
		tw2.tween_property(rect, "color:a", 0.0, 0.25)
		await tw2.finished
	else:
		rect.color.a = 0.0
	busy = false

## Rebuilds the current state without a fade (used when the screen size changes).
func reload_current() -> void:
	if current_script == "":
		return
	while busy:
		await get_tree().process_frame
	switch_state(current_script, current_params, false)

func flash(color := Color.WHITE, duration := 1.0) -> void:
	if not Save.flashing_lights:
		return
	var r := ColorRect.new()
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(r)
	var tw := create_tween()
	tw.tween_property(r, "color:a", 0.0, duration)
	tw.tween_callback(r.queue_free)

class_name HxApi
extends RefCounted
## Flixel / V-Slice API shims exposed to HScript (.hxc) scripts.

static var play_state: Node = null     # current PlayState (set by PlayState)
static var flxg: FlxGShim = null       # singleton FlxGShim (for PlayState signals dispatch)
static var log_on := OS.get_cmdline_user_args().has("--hxlog")
static var _tracked_nodes: Array = []  # HScript-created Nodes; orphan ones are freed on state switch

static func track_node(n: Node) -> void:
	if n != null:
		_tracked_nodes.append(n)

## Frees any HScript-created Node that is not inside the SceneTree after a state switch,
## preventing orphan FunkinSprite/HxGroupNode instances from pinning textures in VRAM forever.
static func sweep_orphan_nodes() -> void:
	if _tracked_nodes.is_empty():
		return
	var keep: Array = []
	var orphans: Array = []
	for n in _tracked_nodes:
		if n == null or not is_instance_valid(n):
			continue
		if n.is_inside_tree():
			keep.append(n)
		else:
			orphans.append(n)
	_tracked_nodes = keep
	for n in orphans:
		if is_instance_valid(n) and not n.is_inside_tree() and n.get_parent() == null:
			n.free()
	for n in orphans:
		if is_instance_valid(n) and not n.is_inside_tree():
			n.free()

static func install() -> void:
	var G := HxBridge
	G.register_global("trace", func(a = null, b = null, c = null, d = null):
		var parts: Array = []
		for x in [a, b, c, d]:
			if x != null: parts.append(HxInterp.to_str(x))
		print("[HScript] trace: ", " ".join(parts)))
	flxg = FlxGShim.new()
	G.register_global("FlxG", flxg)
	G.register_global("Paths", PathsShim.new())
	G.register_global("CharacterDataParser", CharacterDataParserShim.new())
	G.register_global("FunkinSound", FunkinSoundShim.new())
	G.register_global("FunkinMemory", FunkinMemoryShim.new())
	G.register_global("HapticUtil", HapticShim.new())
	G.register_global("PlayState", PlayStateClass.new())
	G.register_global("Conductor", ConductorClass.new())
	G.register_global("FlxTween", FlxTweenShim.new())
	G.register_global("FlxEase", FlxEaseShim.new())
	G.register_global("Std", StdShim.new())
	G.register_global("Math", MathShim.new())
	G.register_global("StringTools", StringToolsShim.new())
	G.register_global("FlxColor", FlxColorShim.new())
	G.register_global("FlxGradient", FlxGradientShim.new())
	G.register_global("Save", SaveClass.new())
	G.register_global("Constants", ConstantsShim.new())
	G.register_global("null", null)
	G.register_class("FlxTimer", func(_a): return FlxTimerShim.new())
	G.register_class("FlxSprite", func(a): return SpriteShim.make_new(a))
	G.register_class("FunkinSprite", func(a): return SpriteShim.make_new(a))
	G.register_class("FlxBackdrop", func(a): return SpriteShim.make_backdrop(a))
	G.register_class("FlxText", func(a): return TextShim.make_text(a))
	G.register_class("FunkinText", func(a): return TextShim.make_text(a))
	G.register_class("FlxCamera", func(_a): return CameraShim.new("custom"))
	G.register_class("FunkinCamera", func(a): return PanelCameraShim.make(a))
	G.register_global("FlxCameraFollowStyle", {"LOCKON": "LOCKON", "PLATFORMER": "PLATFORMER", "TOPDOWN": "TOPDOWN", "TOPDOWN_TIGHT": "TOPDOWN_TIGHT", "SCREEN_BY_SCREEN": "SCREEN_BY_SCREEN", "NO_DEAD_ZONE": "NO_DEAD_ZONE"})
	G.register_class("FunkinVideoSprite", func(a): return HxShims.FunkinVideoSpriteShim.make(a))
	G.register_class("NoteSprite", func(a): return HxShims.NoteSpriteShim.make(a))
	G.register_class("SongNoteData", func(a): return HxShims.SongNoteDataShim.make(a))
	HxShims.install()

## Pause or resume all script-owned timers, tweens, sounds, and video sprites.
static func set_scripts_paused(p: bool) -> void:
	FlxTimerShim.set_all_paused(p)
	var tw_g = HxBridge.globals.get("FlxTween")
	if tw_g is FlxTweenShim: tw_g.set_all_paused(p)
	HxShims.SoundObj.set_all_paused(p)
	HxShims.FunkinVideoSpriteShim.set_all_paused(p)

## Stop and clear all script-owned timers, tweens, sounds, and video sprites on PlayState exit/restart.
static func cleanup_playstate() -> void:
	FlxTimerShim.clear_all()
	var tw_g = HxBridge.globals.get("FlxTween")
	if tw_g is FlxTweenShim: tw_g.clear_all()
	HxShims.SoundObj.clear_all()
	HxShims.FunkinVideoSpriteShim.clear_all()
	HxShims.SongSequenceShim.clear_all()
	HxShims.TouchUtilShim.clear_targets()
	HxShims.FlxKeysShim.reset_keys()
	HxShims.MiddleNoteAlign._inst = null
	var _cdp = HxBridge.globals.get("CharacterDataParser", null)
	if _cdp is CharacterDataParserShim and _cdp._cache != null and _cdp._cache.props.get("h") is Dictionary:
		(_cdp._cache.props["h"] as Dictionary).clear()
	if flxg != null:
		flxg.signals.preUpdate.removeAll()
		flxg.signals.postUpdate.removeAll()
		if flxg.camera != null:
			flxg.camera.filters_list.clear()
		if flxg._state_shim != null:
			flxg._state_shim.node = null
			flxg._state_shim._sub = null
	var _psc = HxBridge.globals.get("PlayState", null)
	if _psc is PlayStateClass:
		_psc._shim = null
	var _cc = HxBridge.globals.get("Conductor", null)
	if _cc != null:
		if _cc._beat_hit != null: _cc._beat_hit.removeAll()
		if _cc._step_hit != null: _cc._step_hit.removeAll()

## Safe numeric conversion of a script value (null/strings/bools never crash).
static func num(v, def := 0.0) -> float:
	if v is int: return float(v)
	if v is float: return def if (is_nan(v) or is_inf(v)) else v
	if v is bool: return 1.0 if v else 0.0
	if v is String and v.is_valid_float():
		var f := float(v)
		return def if (is_nan(f) or is_inf(f)) else f
	return def

static func arg(a: Array, i: int, def := 0.0) -> float:
	return num(a[i], def) if i < a.size() else def

static func tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

static func color_from(v) -> Color:
	if v is Color: return v
	if v is int:
		var a: float = ((v >> 24) & 0xFF) / 255.0
		if a == 0.0: a = 1.0
		return Color(((v >> 16) & 0xFF) / 255.0, ((v >> 8) & 0xFF) / 255.0, (v & 0xFF) / 255.0, a)
	if v is String: return Color.html(v)
	return Color.WHITE

## ARGB color conversion preserving alpha = 0 (FlxColor.TRANSPARENT = 0x00000000, 0x00RRGGBB).
static func color_from_argb(v) -> Color:
	if v is Color: return v
	if v is int or v is float:
		var iv := int(v)
		return Color(((iv >> 16) & 0xFF) / 255.0, ((iv >> 8) & 0xFF) / 255.0, (iv & 0xFF) / 255.0, ((iv >> 24) & 0xFF) / 255.0)
	if v is String:
		var st := str(v).strip_edges()
		if st.begins_with("0x") or st.begins_with("0X"):
			var iv := st.hex_to_int()
			return Color(((iv >> 16) & 0xFF) / 255.0, ((iv >> 8) & 0xFF) / 255.0, (iv & 0xFF) / 255.0, ((iv >> 24) & 0xFF) / 255.0)
		if st.begins_with("#") and st.length() == 9:
			var iv := ("0x" + st.substr(1)).hex_to_int()
			return Color(((iv >> 16) & 0xFF) / 255.0, ((iv >> 8) & 0xFF) / 255.0, (iv & 0xFF) / 255.0, ((iv >> 24) & 0xFF) / 255.0)
		return Color.html(st)
	return Color.WHITE

## Base for shims: unknown members/calls warn instead of crashing.
class Shim extends RefCounted:
	func hx_type_name() -> String: return "Object"
	func hx_call_any(name: String, _args: Array):
		HxBridge.warn("unsupported call %s.%s()" % [hx_type_name(), name])
		return null

# ------------------------------------------------------------------ FlxG
class FlxSignalsShim extends Shim:
	var preUpdate := HxShims.SignalShim.new()
	var postUpdate := HxShims.SignalShim.new()
	var preDraw := HxShims.SignalShim.new()
	var postDraw := HxShims.SignalShim.new()
	var preStateSwitch := HxShims.SignalShim.new()
	var postStateSwitch := HxShims.SignalShim.new()
	var preStateCreate := HxShims.SignalShim.new()
	var gameResized := HxShims.SignalShim.new()
	var focusGained := HxShims.SignalShim.new()
	var focusLost := HxShims.SignalShim.new()
	func hx_type_name() -> String: return "FlxSignals"

class FlxGShim extends Shim:
	var random := RandomShim.new()
	var camera := CameraShim.new("game")
	var sound := SoundShim.new()
	var signals := FlxSignalsShim.new()
	var width := 1280
	var height := 720
	var console := HxShims.QuietShim.new("FlxG.console")
	var _keys = null
	func hx_get_keys():
		if _keys == null: _keys = HxShims.FlxKeysShim.new()
		return _keys
	var _mouse = null
	func hx_get_mouse():
		if _mouse == null: _mouse = MouseShim.new()
		return _mouse
	func hx_type_name() -> String: return "FlxG"
	func hx_get_elapsed() -> float: return HxApi.tree().root.get_process_delta_time()
	func hx_get_isMobile() -> bool: return Paths.is_mobile()
	## Desktop mode (no touch controls) must look like desktop V-Slice even if the OS reports a touchscreen,
	## otherwise mods like Vs. Vamp MiddleNote take the touch-input branch and ignore the keyboard.
	func hx_get_onMobile() -> bool: return Save.use_touch()
	var _cam_mgr = null
	func hx_get_cameras():
		if _cam_mgr == null: _cam_mgr = CameraManagerShim.new(camera)
		return _cam_mgr
	## V-Slice mobile FullScreenScaleMode widens FlxG.width to the screen's aspect (up to 20:9): the viewport
	## (stretch aspect "expand") has the same logical size, so scripts centre on the real screen.
	func hx_get_width() -> int: return int(HxApi.tree().root.get_visible_rect().size.x)
	func hx_get_height() -> int: return int(HxApi.tree().root.get_visible_rect().size.y)
	var _save = null
	func hx_get_save():
		if _save == null:
			_save = HxShims.FlxSaveShim.new()
			_save.bind("flixel", "gslice")
		return _save
	var _game_shim = null
	func hx_get_game():
		if _game_shim == null: _game_shim = FlxGameShim.new()
		return _game_shim
	var _touches = null
	func hx_get_touches():
		if _touches == null: _touches = HxShims.FlxTouchesShim.new()
		return _touches
	## FlxG.resizeGame(width, height): desktop only; on Android / mobile the OS owns the surface.
	func resizeGame(w = 0, h = 0) -> void:
		if HxShims.window_locked(): return
		var wi := int(HxApi.num(w, 0))
		var hi := int(HxApi.num(h, 0))
		if wi <= 0 or hi <= 0: return
		if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED: return
		DisplayServer.window_set_size(Vector2i(wi, hi))
	## FlxG.switchState(next): next is a state constructor lambda or a state instance.
	func switchState(next = null) -> void:
		var target = next
		if next is HxInterp.HxFunction or next is Callable:
			target = HxApi.call_any(next, [])
		var path := HxShims.state_path_of(target)
		if path == "":
			HxBridge.warn("FlxG.switchState: unsupported target state")
			return
		if path.ends_with("FreeplayState.gd"):
			GlobalAudio.play_menu_music()
		Transition.switch_state(path)
	## FlxG.resetState(): restarts the current state (pause menu "Restart").
	func resetState() -> void:
		var ps = HxApi.play_state
		if ps != null and is_instance_valid(ps) and ps.has_method("_restart"):
			ps._restart()
		else:
			Transition.reload_current()
	var _state_shim = null
	func hx_get_state():
		if Transition.current and Transition.current.has_method("get_hx_state_shim"):
			var custom = Transition.current.get_hx_state_shim()
			if custom != null: return custom
		if _state_shim == null: _state_shim = HxShims.StateShim.new()
		_state_shim.node = Transition.current if Transition.current else null
		return _state_shim

## FlxG.mouse: left button / touch state from TouchUtil (PlayState feeds it both mouse clicks and screen
## touches, like Flixel's mobile mouse emulation), so "tap to continue" scripts work on Android.
class FlxGameShim extends Shim:
	var _filters: Array = []
	func hx_type_name() -> String: return "FlxGame"
	func hx_get_filters() -> Array: return _filters
	func hx_set_filters(v) -> void: setFilters(v)
	func setFilters(v = null) -> void:
		_filters = v if v is Array else []
		var ps = HxApi.play_state
		if ps == null or not is_instance_valid(ps): return
		var cam_g = HxBridge.globals["FlxG"].camera
		if cam_g != null and cam_g.has_method("hx_set_filters"):
			cam_g.hx_set_filters(_filters)
	func hx_call_any(_n: String, _a: Array): return null

class MouseShim extends Shim:
	var visible := false
	var enabled := true
	var useSystemCursor := true
	var wheel := 0
	func hx_type_name() -> String: return "FlxMouse"
	func hx_get_justPressed() -> bool: return not HxShims.TouchUtilShim.just_pressed_touches.is_empty()
	func hx_get_justReleased() -> bool: return not HxShims.TouchUtilShim.just_released_touches.is_empty()
	func hx_get_pressed() -> bool: return not HxShims.TouchUtilShim.active_touches.is_empty()
	func hx_get_x() -> float: return HxShims.TouchUtilShim.last_pos.x
	func hx_get_y() -> float: return HxShims.TouchUtilShim.last_pos.y
	func hx_get_screenX() -> float: return HxShims.TouchUtilShim.last_pos.x
	func hx_get_screenY() -> float: return HxShims.TouchUtilShim.last_pos.y
	func hx_get_viewX() -> float: return HxShims.TouchUtilShim.last_pos.x
	func hx_get_viewY() -> float: return HxShims.TouchUtilShim.last_pos.y
	func getWorldPosition(_cam = null, _res = null): return HxShims.VecShim.local(HxShims.TouchUtilShim.last_pos.x, HxShims.TouchUtilShim.last_pos.y)
	func getScreenPosition(_cam = null, _res = null): return HxShims.VecShim.local(HxShims.TouchUtilShim.last_pos.x, HxShims.TouchUtilShim.last_pos.y)
	func getViewPosition(_cam = null, _res = null): return HxShims.VecShim.local(HxShims.TouchUtilShim.last_pos.x, HxShims.TouchUtilShim.last_pos.y)
	func overlaps(_obj = null, _cam = null) -> bool: return false
	func hx_call_any(n: String, _a: Array):
		if n in ["load", "unload", "reset"]: return null
		return false

class RandomShim extends Shim:
	func hx_type_name() -> String: return "FlxRandom"
	func hx_call_any(name: String, a: Array):
		match name:
			"int": return randi_range(int(HxApi.arg(a, 0, 0)), int(HxApi.arg(a, 1, 2147483647)))
			"float": return randf_range(HxApi.arg(a, 0, 0.0), HxApi.arg(a, 1, 1.0))
			"bool": return randf() * 100.0 < HxApi.arg(a, 0, 50.0)
			"sign": return 1 if randf() * 100.0 < HxApi.arg(a, 0, 50.0) else -1
			"getObject":
				if a.size() > 0 and a[0] is Array and a[0].size() > 0: return a[0][randi() % a[0].size()]
				return null
			"color": return 0xFF000000 | (randi() & 0xFFFFFF)
		HxBridge.warn("unsupported call FlxG.random.%s()" % name)
		return null

class CameraManagerShim extends Shim:
	var list: Array = []
	func _init(main_cam = null) -> void:
		if main_cam != null: list.append(main_cam)
	func hx_type_name() -> String: return "FlxCameraFrontEnd"
	func hx_get_list() -> Array: return list
	func add(cam = null, _default_draw = true):
		if cam != null and not list.has(cam): list.append(cam)
		_panel_changed(cam, true)
		return cam
	func insert(cam = null, idx = 0, _default_draw = true):
		if cam != null:
			list.erase(cam)
			list.insert(clampi(int(HxApi.num(idx)), 0, list.size()), cam)
		_panel_changed(cam, true)
		return cam
	func remove(cam = null, _destroy = true) -> void:
		if cam != null: list.erase(cam)
		_panel_changed(cam, false)
	func _panel_changed(cam, added: bool) -> void:
		if cam == null or not (cam is PanelCameraShim): return
		var ps = HxApi.play_state
		if ps == null or not is_instance_valid(ps): return
		if added: ps.hx_panel_camera_added(cam)
		else: ps.hx_panel_camera_removed(cam)
	func hx_call_any(_n: String, _a: Array): return null

class CameraShim extends Shim:
	var which := "game"
	func _init(w := "game") -> void: which = w
	func hx_type_name() -> String: return "FlxCamera"
	func flash(color = 0xFFFFFFFF, duration = 1.0, _on_complete = null, _force = false) -> void:
		var ps = HxApi.play_state
		if ps and ps.has_method("hx_camera_flash"): ps.hx_camera_flash(HxApi.color_from_argb(color), HxApi.num(duration, 1.0))
	func shake(intensity = 0.05, duration = 0.5, _on_complete = null, _force = true, _axes = null) -> void:
		var ps = HxApi.play_state
		if ps and ps.has_method("hx_camera_shake"): ps.hx_camera_shake(float(intensity), float(duration))
	func fade(color = 0xFF000000, duration = 1.0, fade_in = false, cb = null, _f = false) -> void:
		var ps = HxApi.play_state
		if ps and ps.has_method("hx_camera_fade"): ps.hx_camera_fade(which, HxApi.color_from_argb(color), HxApi.num(duration, 1.0), bool(fade_in), cb)
		elif cb != null:
			# Menus have no camera fade overlay: still run the callback after the fade duration.
			var tw := HxApi.tree().root.create_tween()
			tw.tween_interval(maxf(0.0001, HxApi.num(duration, 1.0)))
			tw.tween_callback(func(): HxApi.call_any(cb, []))
	## FlxCamera.target: the object the camera follows. V-Slice's PlayState follows cameraFollowPoint;
	## tweenCameraToFollowPoint sets target = null for the duration of the tween. Scripts set it back to
	## cameraFollowPoint to resume following (randy-dancing-meme SayoUtil.moveCamera).
	var _target_cleared := false
	var _target = null
	func hx_get_target():
		if which != "game" or _target_cleared:
			return null if _target_cleared else _target
		var ps = HxApi.play_state
		if ps == null or not is_instance_valid(ps):
			return null
		return _target if _target != null else ps.hx_get_camera_follow_point_shim()
	func hx_set_target(v) -> void:
		_target = v
		_target_cleared = v == null
		if which != "game":
			return
		var ps = HxApi.play_state
		if ps != null and is_instance_valid(ps):
			ps.hx_cam_follow_disabled = v == null
	func hx_get_zoom() -> float:
		var ps = HxApi.play_state
		return ps.current_camera_zoom if ps else 1.0
	## FlxG.camera.zoom is recomputed by PlayState every frame (currentCameraZoom * bop), so a direct write
	## only lasts one frame in V-Slice: ignore it.
	## With PlayState.debugUnbindCameraZoom (cutscenes) the written zoom sticks.
	func hx_set_zoom(v) -> void:
		var ps = HxApi.play_state
		if which == "game" and ps and is_instance_valid(ps) and ps.debug_unbind_zoom:
			ps.current_camera_zoom = HxApi.num(v, 1.0)
	func _layer():
		var ps = HxApi.play_state
		return ps.hx_camera_node(which) if ps and is_instance_valid(ps) else null
	func hx_get_visible() -> bool:
		var n = _layer()
		return n.visible if n else true
	func hx_set_visible(v) -> void:
		var n = _layer()
		if n: n.visible = bool(v)
	func hx_get_alpha() -> float:
		var n = _layer()
		return n.modulate.a if n and "modulate" in n else 1.0
	func hx_set_alpha(v) -> void:
		var n = _layer()
		if n and "modulate" in n: n.modulate.a = clampf(HxApi.num(v, 1.0), 0.0, 1.0)
	func hx_get_filters(): return filters_list
	## FlxCamera.filters = [new ShaderFilter(shader)]: only the rain post effect is ported.
	var filters_list: Array = []
	func hx_set_filters(v) -> void:
		filters_list = v if v is Array else []
		var ps = HxApi.play_state
		if ps and is_instance_valid(ps) and ps.has_method("hx_set_post_shader"):
			var found = null
			for f in filters_list:
				var fo = HxShims.unwrap(f)
				if fo is HxShims.ShaderShim and fo.filter_shader is HxShims.ShaderShim and fo.filter_shader.kind == "RuntimeRainShader":
					found = fo.filter_shader
			ps.hx_set_post_shader(found)
			# other runtime shaders (translated GLSL) as screen filters, camGame only
			var mats: Array = []
			for f in filters_list:
				var fo = HxShims.unwrap(f)
				if fo is HxShims.ShaderShim and fo.filter_shader is HxShims.ShaderShim and fo.filter_shader.glsl_src != "":
					var m = fo.filter_shader.screen_material()
					if m: mats.append(m)
			if which == "game" and ps.has_method("hx_set_camera_filters"):
				ps.hx_set_camera_filters(mats)
	func hx_get_x() -> float:
		var ps = HxApi.play_state
		if ps and is_instance_valid(ps):
			return ps.hud_offset_x if which == "hud" else ps.cam_offset_x
		return 0.0
	func hx_set_x(v) -> void:
		var ps = HxApi.play_state
		if ps and is_instance_valid(ps):
			if which == "hud": ps.hud_offset_x = HxApi.num(v)
			else: ps.cam_offset_x = HxApi.num(v)
	func hx_get_y() -> float:
		var ps = HxApi.play_state
		if ps and is_instance_valid(ps):
			return ps.hud_offset_y if which == "hud" else ps.cam_offset_y
		return 0.0
	func hx_set_y(v) -> void:
		var ps = HxApi.play_state
		if ps and is_instance_valid(ps):
			if which == "hud": ps.hud_offset_y = HxApi.num(v)
			else: ps.cam_offset_y = HxApi.num(v)
	func hx_get_angle() -> float:
		var ps = HxApi.play_state
		if ps and is_instance_valid(ps):
			return ps.hud_angle if which == "hud" else ps.cam_angle
		return 0.0
	func hx_set_angle(v) -> void:
		var ps = HxApi.play_state
		if ps and is_instance_valid(ps):
			if which == "hud": ps.hud_angle = HxApi.num(v)
			else: ps.cam_angle = HxApi.num(v)
	func hx_get_bgColor() -> int:
		var ps = HxApi.play_state
		return ps.cam_bg_color if ps and is_instance_valid(ps) else 0xFF000000
	func hx_set_bgColor(v) -> void:
		var ps = HxApi.play_state
		if ps and is_instance_valid(ps): ps.cam_bg_color = int(HxApi.num(v))
	func hx_get_width() -> int: return int(HxApi.tree().root.get_visible_rect().size.x)
	func hx_get_height() -> int: return int(HxApi.tree().root.get_visible_rect().size.y)
	## Camera size follows the viewport here; mods resizing the window (MCM Reboot propaganda) just write it.
	func hx_set_width(_v) -> void: pass
	func hx_set_height(_v) -> void: pass
	func hx_get_scroll(): return HxShims.VecShim.local()
	func stopFade() -> void:
		var ps = HxApi.play_state
		if ps and is_instance_valid(ps) and ps.has_method("hx_camera_stop_fade"): ps.hx_camera_stop_fade(which)
	func stopFlash() -> void:
		var ps = HxApi.play_state
		if ps and is_instance_valid(ps) and ps.has_method("hx_camera_stop_flash"): ps.hx_camera_stop_flash()
	func stopShake() -> void:
		var ps = HxApi.play_state
		if ps and is_instance_valid(ps) and ps.has_method("hx_camera_stop_shake"): ps.hx_camera_stop_shake()
	func stopTween() -> void:
		var tw_shim = HxBridge.globals.get("FlxTween", null)
		if tw_shim != null and tw_shim.has_method("cancelTweensOf"): tw_shim.cancelTweensOf(self)
	func stopFX() -> void:
		stopFade()
		stopFlash()
		stopShake()
	func follow(_t = null, _s = null, _l = null) -> void: pass
	func focusOn(_p = null) -> void: pass
	func setFilters(_f = null) -> void: pass

class SoundShim extends Shim:
	func hx_type_name() -> String: return "FlxG.sound"
	func play(path = "", volume = 1.0, looped = false, _group = null, _auto_destroy = true, cb = null):
		return HxShims.SoundObj.create(path, volume, bool(looped), true, cb)
	func load(path = "", volume = 1.0, looped = false, _group = null, _auto_destroy = false, _auto_play = false, _url = null, cb = null):
		return HxShims.SoundObj.create(path, volume, bool(looped), bool(_auto_play), cb)
	func hx_get_music():
		var ps = HxShims.ps()
		if ps != null and ps.inst != null and is_instance_valid(ps.inst):
			return HxShims.SoundObj.wrap_player(ps.inst)
		if GlobalAudio != null and GlobalAudio.music_player != null and is_instance_valid(GlobalAudio.music_player) and GlobalAudio.music_player.stream != null:
			return HxShims.SoundObj.wrap_player(GlobalAudio.music_player)
		return null
	func hx_get_volume() -> float: return 1.0
	func hx_get_muted() -> bool: return false

# ------------------------------------------------------------------ Paths / sound / memory
class PathsShim extends Shim:
	func hx_type_name() -> String: return "Paths"
	func sound(key = "", _lib = null) -> String: return Paths.sound(str(key) if _lib == null else str(_lib) + ":" + str(key))
	func soundRandom(key = "", lo = 1, hi = 1, _lib = null) -> String: return sound(str(key) + str(randi_range(int(lo), int(hi))), _lib)
	func music(key = "", _lib = null) -> String: return Paths.music(str(key))
	func image(key = "", _lib = null) -> String: return Paths.image(str(key) if _lib == null else str(_lib) + ":" + str(key))
	func json(key = "", _lib = null) -> String: return Paths.data(str(key) + ".json")
	func animateAtlas(key = "", _lib = null) -> String: return Paths.image(str(key) if _lib == null else str(_lib) + ":" + str(key), "")
	func getSparrowAtlas(key = "", _lib = null):
		return HxShims.SparrowAtlasShim.make(str(key))
	func frag(key = "", _lib = null) -> String: return "frag:" + str(key)
	func vert(key = "", _lib = null) -> String: return "vert:" + str(key)
	func videos(key = "", _lib = null) -> String: return "videos/" + str(key)
	func stripLibrary(p = "") -> String: return str(p).get_slice(":", 1) if str(p).contains(":") else str(p)
	func getLibrary(p = "") -> String: return str(p).get_slice(":", 0) if str(p).contains(":") else Paths.current_library
	func font(key = "", _lib = null) -> String: return "res://assets/fonts/" + str(key)
	func file(key = "", _lib = null) -> String: return Paths.ROOT + str(key)
	func hx_get_currentLevel() -> String: return Paths.current_library
	func setCurrentLevel(level = null) -> void: Paths.current_library = "" if level == null else str(level)
	func txt(key = "", _lib = null) -> String: return Paths.data(str(key) + ".txt")

class FunkinSoundShim extends Shim:
	func hx_type_name() -> String: return "FunkinSound"
	## playOnce(path, volume, onComplete, onLoad) -> returns FunkinSound (tracked for pause & PlayState cleanup)
	func playOnce(path = "", volume = 1.0, on_complete = null, _on_load = null, _c = null):
		if HxApi.log_on: print("[hxlog] FunkinSound.playOnce ", path, " t=", Time.get_ticks_msec())
		var so := HxShims.SoundObj.create(path, volume, false, true, null)
		so.on_complete = func():
			if on_complete != null: HxApi.call_any(on_complete, [])
			so.destroy()
		if so.player.stream == null and on_complete != null:
			# missing sound: still continue the cutscene
			HxApi.tree().create_timer(0.1).timeout.connect(so._finished)
		return so
	## load(path, volume, looped, autoDestroy, autoPlay, onComplete, onLoad)
	func load(path = "", volume = 1.0, looped = false, _auto_destroy = false, auto_play = false, on_complete = null, _on_load = null):
		return HxShims.SoundObj.create(path, volume, bool(looped), bool(auto_play), on_complete)

class FunkinMemoryShim extends Shim:
	func hx_type_name() -> String: return "FunkinMemory"
	func cacheSound(path = "") -> void: Paths.audio(str(path))
	func cacheTexture(path = "") -> void: Paths.texture(str(path))
	func hx_call_any(_name: String, _args: Array): return null  # all other caching calls are no-ops

class HapticShim extends Shim:
	func hx_type_name() -> String: return "HapticUtil"
	## vibrate(period, duration, amplitude, sharpness)
	func vibrate(_period = 0.0, duration = 0.1, amplitude = 1.0, _sharpness = 1.0) -> void:
		Haptics.vibrate(HxApi.num(duration, 0.1), HxApi.num(amplitude, 1.0))
	func vibrateByPreset(_preset = null) -> void:
		Haptics.vibrate(0.1, 0.5)
	func hx_get_hapticsAvailable() -> bool: return Save.haptics_enabled()
	func hx_call_any(_name: String, _args: Array): return null

# ------------------------------------------------------------------ PlayState / Conductor / Save
class PlayStateClass extends Shim:
	var _shim: PlayStateShim = null
	func hx_type_name() -> String: return "PlayState"
	func hx_get_instance():
		if HxApi.play_state == null or not is_instance_valid(HxApi.play_state):
			return null
		if _shim == null or _shim.ps != HxApi.play_state:
			_shim = PlayStateShim.new()
			_shim.ps = HxApi.play_state
		return _shim

class PlayStateShim extends Shim:
	var ps: Node
	var _song_shim = null
	var _cams := {}
	var _combo := HxShims.QuietShim.new("ComboPopUps")
	func hx_type_name() -> String: return "PlayState.instance"
	func _cam(w: String) -> CameraShim:
		if w == "game": return HxBridge.globals["FlxG"].camera
		if not _cams.has(w): _cams[w] = CameraShim.new(w)
		return _cams[w]
	func hx_get_currentSong():
		if _song_shim == null: _song_shim = HxShims.SongShim.make(ps.song, ps.song_id)
		return _song_shim
	func hx_get_currentStage(): return ps.stage_host.inst if ps.stage_host and ps.stage_host.inst != null else ps.stage_host
	func hx_set_currentStage(v) -> void: ps.hx_set_current_stage(v)
	func hx_get_currentVariation(): return ps.variation
	func hx_get_currentDifficulty(): return ps.difficulty
	func hx_get_currentChart():
		var m = ps.metadata
		if m == null: return null
		return HxShims.QuietShim.new("SongDifficulty").with({"song": hx_get_currentSong(),
			"characters": HxShims.QuietShim.new("SongCharacterData").with(
			{"player": m.char_player, "girlfriend": m.char_girlfriend, "opponent": m.char_opponent}),
			"songName": ps.song_id, "difficulty": ps.difficulty, "variation": ps.variation, "stage": m.stage})
	func get_currentChart(): return hx_get_currentChart()
	func hx_get_health(): return ps.health
	func hx_set_health(v) -> void: ps.health = HxApi.num(v, 1.0)
	func hx_get_songScore(): return ps.song_score
	func hx_set_songScore(v) -> void: ps.song_score = int(HxApi.num(v))
	func hx_get_isInCutscene(): return ps.hx_in_cutscene
	func hx_set_isInCutscene(v) -> void: ps.hx_in_cutscene = bool(v) if v != null else false
	func hx_get_inCutscene(): return ps.hx_in_cutscene
	func hx_set_inCutscene(v) -> void: ps.hx_in_cutscene = bool(v) if v != null else false
	func hx_get_isCutscene(): return ps.hx_in_cutscene
	func hx_set_isCutscene(v) -> void: ps.hx_in_cutscene = bool(v) if v != null else false
	func hx_get_stage(): return hx_get_currentStage()
	func hx_get_persistentUpdate() -> bool: return ps.hx_persistent_update
	func hx_set_persistentUpdate(v) -> void: ps.hx_persistent_update = bool(v)
	func hx_get_persistentDraw() -> bool: return ps.hx_persistent_draw
	func hx_set_persistentDraw(v) -> void: ps.hx_persistent_draw = bool(v)
	func hx_get_deathCounter() -> int: return ps.hx_death_counter
	func hx_set_deathCounter(v) -> void: ps.hx_death_counter = int(HxApi.num(v))
	func hx_get_camFollow(): return CamFollowShim.make(ps)
	func hx_get_scoreTxt(): return HxShims.NodeShim.of(ps.score_label) if ps.score_label else null
	func hx_get_opponentStrums():
		var os = HxShims.StrumlineShim.of_strum(ps.opponent_strumline)
		return os.hx_get_strumlineNotes() if os else HxShims.QuietShim.new("FlxTypedSpriteGroup").with({"members": [], "length": 0})
	func hx_get_strumLineNotes():
		var mems: Array = []
		for sl in [ps.opponent_strumline, ps.player_strumline]:
			if sl and "strums" in sl:
				for st in sl.strums: mems.append(SpriteShim.wrap(st))
		return HxShims.QuietShim.new("FlxTypedSpriteGroup").with({"members": mems, "length": mems.size()})
	func hx_get_notes():
		var mems: Array = []
		for n in ps.player_notes:
			if not n.has_been_hit and not n.has_missed:
				mems.append(ps._note_event(n, true))
		for n in ps.opponent_notes:
			if not n.has_been_hit and not n.has_missed:
				mems.append(ps._note_event(n, false))
		return HxShims.QuietShim.new("FlxTypedSpriteGroup").with({"members": mems, "length": mems.size()})
	func hx_get_members() -> Array:
		var out: Array = []
		for o in ps.hx_screen_objects:
			if o != null and is_instance_valid(o):
				out.append(SpriteShim.wrap(o) if o is FunkinSprite else o)
		if ps.stage != null and is_instance_valid(ps.stage):
			for o in ps.stage.world_objects:
				if o != null and is_instance_valid(o):
					out.append(SpriteShim.wrap(o) if o is FunkinSprite else o)
		return out
	func hx_set_isInCountdown(v) -> void: ps.hx_set_is_in_countdown(bool(v))
	func hx_get_isInCountdown() -> bool: return not ps.song_started and not ps.countdown_held
	func hx_set_startingSong(_v) -> void: pass
	func hx_get_startingSong() -> bool: return not ps.song_started
	func hx_get_startTimestamp() -> float: return 0.0
	func hx_set_startTimestamp(_v) -> void: pass
	func hx_get_playbackRate() -> float: return 1.0
	func hx_get_disableKeys(): return ps.hx_disable_keys
	func hx_set_disableKeys(v) -> void: ps.hx_disable_keys = bool(v)
	func hx_get_mayPauseGame(): return ps.hx_may_pause
	func hx_set_mayPauseGame(v) -> void: ps.hx_may_pause = bool(v)
	func hx_get_isMinimalMode(): return false
	func hx_get_initialized(): return ps != null and is_instance_valid(ps) and not ps._loading_song
	func hx_get_isChartingMode(): return false
	func hx_get_isPracticeMode(): return false
	func hx_get_isPlayerDying(): return ps.game_over
	func hx_get_isGamePaused(): return ps.paused
	func hx_get_isBotPlayMode(): return ps.botplay
	func hx_get_currentInstrumental() -> String:
		if ps.has_meta("hx_current_instrumental"): return str(ps.get_meta("hx_current_instrumental"))
		return ps.variation if ps.variation != "default" else ""
	func hx_set_currentInstrumental(v) -> void: ps.set_meta("hx_current_instrumental", str(v) if v != null else "")
	func hx_get_justUnpaused() -> bool: return bool(ps.get_meta("hx_just_unpaused", false))
	func hx_set_justUnpaused(v) -> void: ps.set_meta("hx_just_unpaused", bool(v))
	func hx_get_camGame(): return _cam("game")
	func hx_get_camHUD(): return _cam("hud")
	func hx_get_camCutscene(): return _cam("cutscene")
	func hx_get_cameraZoomRate(): return ps.camera_zoom_rate
	func hx_set_cameraZoomRate(v) -> void: ps.camera_zoom_rate = int(HxApi.num(v, 4))
	func hx_get_defaultCameraZoom(): return ps.stage_zoom
	func hx_set_defaultCameraZoom(v) -> void: ps.stage_zoom = HxApi.num(v, 1.0)
	func hx_get_defaultHUDCameraZoom(): return 1.0
	func hx_get_controls(): return HxShims.ControlsShim.new()
	func hx_get_currentCameraZoom(): return ps.current_camera_zoom
	## PlayState.cameraZoomTween: the FlxTween created by the last tweenCameraZoom / ZoomCamera event with a
	## duration (V-Slice keeps it so scripts can cancel it or check whether it is still running).
	func hx_get_cameraZoomTween():
		if ps == null or not is_instance_valid(ps):
			return null
		var tw: Tween = ps.zoom_tween
		if tw == null:
			return null
		if ps.hx_zoom_tween_handle == null or ps.hx_zoom_tween_handle.tw != tw:
			var h := HxApi.TweenHandle.new()
			h.tw = tw
			h.target = ps
			ps.hx_zoom_tween_handle = h
		return ps.hx_zoom_tween_handle
	func hx_set_currentCameraZoom(v) -> void: ps.current_camera_zoom = HxApi.num(v, 1.0)
	func hx_get_cameraBopMultiplier(): return ps.camera_bop_multiplier
	func hx_set_cameraBopMultiplier(v) -> void: ps.camera_bop_multiplier = HxApi.num(v, 1.0)
	func hx_get_debugUnbindCameraZoom() -> bool: return ps.debug_unbind_zoom
	func hx_set_debugUnbindCameraZoom(v) -> void: ps.debug_unbind_zoom = bool(v)
	func hx_get_cameraFollowPoint(): return HxShims.VecShim.bind(ps, "cam_follow")
	var _on_strum_incoming := HxShims.SignalShim.new()
	func hx_get_opponentStrumline(): return HxShims.StrumlineShim.of_strum(ps.opponent_strumline)
	func hx_set_opponentStrumline(_v) -> void: pass
	func hx_get_playerStrumline(): return HxShims.StrumlineShim.of_strum(ps.player_strumline)
	func hx_set_playerStrumline(_v) -> void: pass
	func hx_get_noteStyle(): return HxShims.NoteStyleRegistryShim.new().fetchEntry(ps.metadata.note_style if ps and ps.metadata else "funkin")
	func hx_get_onStrumlineNoteIncoming(): return _on_strum_incoming
	func hx_get_pauseButton(): return HxShims.NodeShim.of(ps.pause_button)
	## V-Slice mobile draws a circle behind the pause button; here the button is one sprite, so both map to it.
	func hx_get_pauseCircle(): return HxShims.NodeShim.of(ps.pause_button)
	func hx_get_healthBar(): return HealthBarShim.make(ps)
	func hx_get_healthBarBG(): return SpriteShim.wrap(ps.health_bar_bg)
	func hx_get_iconP1(): return HxShims.HealthIconShim.of_icon(ps.icon_p1)
	func hx_get_iconP2(): return HxShims.HealthIconShim.of_icon(ps.icon_p2)
	func hx_get_scoreText(): return HxShims.NodeShim.of(ps.score_label)
	func hx_get_comboPopUps(): return _combo
	var _subtitles: SubtitlesShim = null
	func hx_get_subtitles():
		if _subtitles == null:
			_subtitles = SubtitlesShim.new()
			_subtitles.ps = ps
		return _subtitles
	func hx_get_isGameOverState() -> bool: return ps.game_over
	func hx_get_conductorInUse(): return HxBridge.globals["Conductor"].hx_get_instance()
	func hx_get_songEvents() -> Array:
		var out: Array = []
		if ps.chart != null:
			for ev in ps.chart.events:
				out.append({"time": ev.time, "eventKind": ev.event_kind, "value": ev.value})
		return out
	func hx_get_vocals(): return HxShims.VocalsShim.make(ps)
	func popUpScore(rating = "sick") -> void:
		if ps.has_method("hx_pop_up_score"): ps.hx_pop_up_score(str(rating))
	func applyScore(score = 0, rating = "sick", combo_change = 0, is_combo_break = false) -> void:
		if ps.has_method("hx_apply_score"): ps.hx_apply_score(int(HxApi.num(score)), str(rating), int(HxApi.num(combo_change)), bool(is_combo_break))
	func hx_m_add(obj = null):
		var u = HxShims.unwrap(obj)
		if u is HxApi.StageHost:
			if u._stg != null and is_instance_valid(u._stg) and u._stg.get_parent() == null and ps.world != null and is_instance_valid(ps.world):
				ps.world.add_child(u._stg)
				ps.world.move_child(u._stg, 0)
			return obj
		var n := HxShims.node_of(obj)
		if n:
			n.set_meta("hx_state_member", true)
			ps.hx_add_object(n)
		return obj
	## FlxState.insert(pos, obj): on the screen cameras (camHUD / camCutscene) the member order is the draw
	## order, so the object goes to that index among the layer's objects (Tricky's intro: black block at 0
	## below the jaws transition added earlier).
	func insert(pos = 0, obj = null):
		hx_m_add(obj)
		var n := HxShims.node_of(obj)
		if n and n.get_parent() and (n.get_parent() == ps.cutscene_root or n.get_parent() == ps.hud):
			var parent: Node = n.get_parent()
			var idx := clampi(int(HxApi.num(pos)), 0, parent.get_child_count() - 1)
			if parent == ps.hud:
				# script objects on camHUD stay above the built-in HUD nodes that existed before them
				idx = clampi(idx + _hud_base(), 0, parent.get_child_count() - 1)
			parent.move_child(n, idx)
		return obj
	func _hud_base() -> int:
		var i := 0
		for c in ps.hud.get_children():
			if ps.hx_screen_objects.has(c): break
			i += 1
		return i
	func hx_m_remove(obj = null, _splice = false):
		var u = HxShims.unwrap(obj)
		if u is HxApi.StageHost:
			if u._stg != null and is_instance_valid(u._stg) and u._stg.get_parent() != null:
				u._stg.get_parent().remove_child(u._stg)
			return obj
		var n := HxShims.node_of(obj)
		if n: ps.hx_remove_object(n)
		return obj
	func refresh() -> void: pass
	func resetCamera(_reset_zoom = true, _cancel = true, _snap = true) -> void: ps.cam_pos = ps.cam_follow
	func resetCameraZoom() -> void: ps.hx_reset_camera_zoom()
	func tweenCameraToPosition(x = 0.0, y = 0.0, duration = 0.0, ease = null) -> void:
		ps.hx_tween_camera_to(Vector2(HxApi.num(x), HxApi.num(y)), HxApi.num(duration), ease)
	func tweenCameraToFollowPoint(duration = 0.0, ease = null) -> void:
		ps.hx_tween_camera_to(ps.cam_follow, HxApi.num(duration), ease)
	func tweenCameraZoom(zoom = 1.0, duration = 0.0, direct = false, ease = null) -> void:
		ps.hx_tween_camera_zoom(HxApi.num(zoom, 1.0), HxApi.num(duration), bool(direct), ease)
	func cancelCameraFollowTween() -> void: ps.hx_cancel_camera_tweens(true, false)
	func cancelCameraZoomTween() -> void: ps.hx_cancel_camera_tweens(false, true)
	func cancelAllCameraTweens() -> void: ps.hx_cancel_camera_tweens(true, true)
	func startCountdown() -> void: ps.hx_start_countdown()
	## PlayState.startSong(): the music starts now (no countdown left)
	func startSong() -> void: ps.hx_start_song_now()
	func startConversation(id = "") -> void: ps.hx_start_conversation(str(id))
	func endSong(now = false) -> void: ps.hx_end_song_now(bool(now))
	func togglePauseButton(show = null) -> void:
		if ps.pause_button: ps.pause_button.visible = (not ps.pause_button.visible) if show == null else bool(show)
	## PlayState.openSubState(sub): opens a scripted substate (mod pause menus).
	func openSubState(sub = null) -> void:
		if ps != null and is_instance_valid(ps) and ps.has_method("hx_open_substate"):
			ps.hx_open_substate(sub)
	func closeSubState() -> void:
		if ps != null and is_instance_valid(ps) and ps.has_method("hx_close_substate"):
			ps.hx_close_substate(null)
	func hx_get_subState():
		if ps != null and is_instance_valid(ps):
			return ps.hx_substate_inst
		return null
	## Mobile control nodes that only exist on V-Slice mobile builds: null here (scripts guard with try/catch).
	func hx_get_mobileControls(): return HxShims.QuietShim.new("mobileControls")
	func hx_get_virtualPad(): return HxShims.QuietShim.new("virtualPad")
	func hx_get_vpad(): return HxShims.QuietShim.new("vpad")
	func hx_get_touchPad(): return HxShims.QuietShim.new("touchPad")
	func hx_get_touchControls(): return HxShims.QuietShim.new("touchControls")
	func hx_get_hitbox(): return HxShims.NodeShim.of(ps.hitbox) if ps != null and is_instance_valid(ps) and ps.hitbox else HxShims.QuietShim.new("hitbox")
	func hx_get_noteHitbox(): return hx_get_hitbox()
	func hx_get_funkinHitbox(): return hx_get_hitbox()
	func hx_get_mobileHitbox(): return hx_get_hitbox()
	func hx_get_noteInputManager(): return HxShims.QuietShim.new("noteInputManager")
	func hx_get_paused() -> bool: return ps.paused if ps != null and is_instance_valid(ps) else false
	func hx_set_paused(_v) -> void: pass
	func hx_get_isPaused() -> bool: return hx_get_paused()
	func hx_set_isPaused(_v) -> void: pass
	func hx_set_isGamePaused(_v) -> void: pass
	func resume() -> void: pass
	func resumeGame() -> void: pass
	func resumeFromPause() -> void: pass
	func hx_call_any(name: String, _a: Array):
		HxBridge.warn("unsupported call PlayState.instance.%s()" % name)
		return null

class CamFollowShim extends Shim:
	var ps: Node = null
	static func make(p: Node) -> CamFollowShim:
		var s := CamFollowShim.new(); s.ps = p; return s
	func hx_type_name() -> String: return "FlxObject"
	func hx_get_x() -> float: return ps.cam_follow.x if ps and is_instance_valid(ps) else 0.0
	func hx_set_x(v) -> void:
		if ps and is_instance_valid(ps): ps.cam_follow.x = HxApi.num(v)
	func hx_get_y() -> float: return ps.cam_follow.y if ps and is_instance_valid(ps) else 0.0
	func hx_set_y(v) -> void:
		if ps and is_instance_valid(ps): ps.cam_follow.y = HxApi.num(v)
	func setPosition(x = 0.0, y = 0.0) -> void:
		if ps and is_instance_valid(ps): ps.cam_follow = Vector2(HxApi.num(x), HxApi.num(y))

class ConductorClass extends Shim:
	var _shim := ConductorShim.new()
	var _beat_hit = null
	var _step_hit = null
	func hx_type_name() -> String: return "Conductor"
	func hx_get_instance(): return _shim
	func hx_get_beatHit():
		if _beat_hit == null: _beat_hit = HxShims.SignalShim.new()
		return _beat_hit
	func hx_get_stepHit():
		if _step_hit == null: _step_hit = HxShims.SignalShim.new()
		return _step_hit

class ConductorShim extends Shim:
	func hx_type_name() -> String: return "Conductor.instance"
	func _c():
		var ps = HxApi.play_state
		return ps.conductor if ps and is_instance_valid(ps) else null
	func hx_get_songPosition(): return _c().song_position if _c() else 0.0
	func hx_get_currentBeat(): return _c().current_beat if _c() else 0
	func hx_get_currentStep(): return _c().current_step if _c() else 0
	func hx_get_bpm(): return _c().bpm if _c() else 100.0
	func hx_get_beatLengthMs(): return _c().beat_length_ms if _c() else 600.0
	func hx_get_stepLengthMs(): return _c().step_length_ms if _c() else 150.0
	func hx_get_currentStepTime(): return _c().current_step_time if _c() else 0.0
	func hx_get_currentBeatTime(): return _c().current_beat_time if _c() else 0.0
	## Conductor.getTimeInSteps(ms): time in ms -> step time (fractional), honouring BPM changes.
	func getTimeInSteps(ms = 0.0) -> float:
		var c = _c()
		return c.get_step_time_in_ms(HxApi.num(ms)) if c else HxApi.num(ms) / 150.0
	func hx_get_stepLength(): return _c().step_length_ms if _c() else 150.0
	func hx_get_combinedOffset(): return _c().instrumental_offset if _c() else 0.0
	func getBeatTimeInMs(beat = 0.0) -> float: return _c().get_beat_time_in_ms(HxApi.num(beat)) if _c() else HxApi.num(beat) * 600.0
	func getStepTimeInMs(step = 0.0) -> float: return _c().get_time_in_ms(HxApi.num(step)) if _c() else HxApi.num(step) * 150.0 # V-Slice: step -> ms
	func getTimeInMs(step = 0.0) -> float: return _c().get_time_in_ms(HxApi.num(step)) if _c() else HxApi.num(step) * 150.0
	func update(t = null, _apply_offsets = true) -> void:
		if t == null: return
		var ps = HxApi.play_state
		if ps != null and is_instance_valid(ps) and not ps.song_started:
			ps.song_time = HxApi.num(t)
			ps.conductor.update(ps.song_time)
			ps.last_beat = ps.conductor.current_beat

class SaveClass extends Shim:
	var _inst := SaveShim.new()
	func hx_type_name() -> String: return "Save"
	func hx_get_instance(): return _inst

class SaveShim extends Shim:
	func hx_type_name() -> String: return "Save.instance"
	func hasBeatenSong(_id = "", _diffs = null, _variation = null) -> bool:
		var v := "default" if _variation == null else str(_variation)
		var ds: Array = ["easy", "normal", "hard"] if _diffs == null else (_diffs if _diffs is Array else [str(_diffs)])
		for d in ds:
			if not Save.get_song_tallies(str(_id), str(d), v).is_empty():
				return true
		return false
	## Save.instance.modOptions: Map<String, Dynamic> kept in save.cfg [modOptions]
	var _mod_opts = null
	func hx_get_modOptions():
		if _mod_opts == null:
			_mod_opts = HxShims.SaveMapShim.new()
		return _mod_opts
	func flush() -> void:
		if _mod_opts != null: _mod_opts.save()
	func hasBeatenLevel(_id = "", _diffs = null) -> bool: return false
	func hx_call_any(_name: String, _args: Array): return null

class ConstantsShim extends Shim:
	var DEFAULT_VARIATION := "default"
	var DEFAULT_DIFFICULTY := "normal"
	var PIXEL_ART_SCALE := 6.0
	var CENSOR_EXPLETIVES := false
	var DEFAULT_CHARACTER := "bf"
	var DEFAULT_STAGE := "mainStage"
	var DEFAULT_SONG := "tutorial"
	var COUNTDOWN_VOLUME := 0.6
	var GENERIC_FADE_DURATION := 0.25
	var HEALTH_MAX := 2.0
	var HEALTH_MIN := 0.0
	var HEALTH_STARTING := 1.0
	var HEALTH_SICK_BONUS := 0.03
	var HEALTH_HOLD_BONUS_PER_SECOND := 0.12
	var HEALTH_GOOD_BONUS := 0.015
	var HEALTH_BAD_BONUS := 0.0
	var HEALTH_SHIT_BONUS := -0.02
	var HEALTH_MISS_PENALTY := -0.08
	var HEALTH_GHOST_MISS_PENALTY := -0.04
	var SCORE_MISS_PENALTY := -10
	var MS_PER_SEC := 1000
	var SCORE_GHOST_MISS_PENALTY := -10
	var JUDGEMENT_SICK_COMBO_BREAK := false
	var JUDGEMENT_GOOD_COMBO_BREAK := false
	var JUDGEMENT_BAD_COMBO_BREAK := true
	var JUDGEMENT_SHIT_COMBO_BREAK := true
	func hx_type_name() -> String: return "Constants"

# ------------------------------------------------------------------ tweens / timers
class FlxEaseShim extends Shim:
	func hx_type_name() -> String: return "FlxEase"
	func hx_get_any(name: String): return name
	func hx_call_any(name: String, args: Array):
		# FlxEase.quadOut(t) used as a function
		return HxApi.ease_value(name, float(args[0]) if args.size() > 0 else 0.0)

## FlxEase.xxx used as a value: we pass the ease name around as a string.
static func ease_value(name: String, t: float) -> float:
	var trans := Tween.TRANS_LINEAR
	var ease := Tween.EASE_IN
	var base := name
	for suffix in ["InOut", "OutIn", "In", "Out"]:
		if name.ends_with(suffix):
			base = name.substr(0, name.length() - suffix.length())
			ease = {"In": Tween.EASE_IN, "Out": Tween.EASE_OUT, "InOut": Tween.EASE_IN_OUT, "OutIn": Tween.EASE_OUT_IN}[suffix]
			break
	match base:
		"quad": trans = Tween.TRANS_QUAD
		"cube": trans = Tween.TRANS_CUBIC
		"quart": trans = Tween.TRANS_QUART
		"quint": trans = Tween.TRANS_QUINT
		"sine": trans = Tween.TRANS_SINE
		"expo": trans = Tween.TRANS_EXPO
		"circ": trans = Tween.TRANS_CIRC
		"back": trans = Tween.TRANS_BACK
		"elastic": trans = Tween.TRANS_ELASTIC
		"bounce": trans = Tween.TRANS_BOUNCE
		"smoothStep", "smootherStep": trans = Tween.TRANS_SINE; ease = Tween.EASE_IN_OUT
	return Tween.interpolate_value(0.0, 1.0, clampf(t, 0.0, 1.0), 1.0, trans, ease)

class FlxTweenShim extends Shim:
	var active: Array = []
	func hx_type_name() -> String: return "FlxTween"
	## FlxTween.tween(object, {prop: value}, duration, {ease, onComplete, startDelay})
	func tween(obj = null, values = null, duration = 1.0, options = null):
		var ps = HxApi.play_state
		var node: Node = ps if ps and is_instance_valid(ps) else HxApi.tree().root
		var opts: Dictionary = options if options is Dictionary else {}
		var ease_fn = opts.get("ease", null)
		var tw := node.create_tween()
		if HxApi.num(opts.get("startDelay", 0.0)) > 0.0:
			tw.tween_interval(HxApi.num(opts["startDelay"]))
		var starts := {}
		var vals: Dictionary = values if values is Dictionary else {}
		for k in vals.keys():
			starts[k] = HxApi.read_any(obj, str(k))
		var handle := TweenHandle.new()
		handle.tw = tw
		handle.target = obj
		var tw_type := int(HxApi.num(opts.get("type", 8), 8))
		var dur := maxf(0.0001, HxApi.num(duration, 1.0))
		var step_fn := func(t: float):
			var e := t
			if ease_fn is String: e = HxApi.ease_value(ease_fn, t)
			elif ease_fn != null: e = float(HxApi.call_any(ease_fn, [t]))
			for k in vals.keys():
				var a = starts[k]
				var b = vals[k]
				if (a is int or a is float) and (b is int or b is float):
					HxApi.write_any(obj, str(k), lerpf(float(a), float(b), e))
			if opts.get("onUpdate", null) != null:
				HxApi.call_any(opts["onUpdate"], [handle])
		if tw_type == 4: # FlxTweenType.PINGPONG
			tw.set_loops()
			tw.tween_method(step_fn, 0.0, 1.0, dur)
			tw.tween_method(step_fn, 1.0, 0.0, dur)
		elif tw_type == 2: # FlxTweenType.LOOPING
			tw.set_loops()
			tw.tween_method(step_fn, 0.0, 1.0, dur)
		else:
			tw.tween_method(step_fn, 0.0, 1.0, dur)
			var cb = opts.get("onComplete", null)
			if cb != null:
				tw.tween_callback(func(): HxApi.call_any(cb, [handle]))
		active.append(handle)
		return handle
	func num(from = 0.0, to = 1.0, duration = 1.0, options = null, update = null):
		var ps = HxApi.play_state
		var node: Node = ps if ps and is_instance_valid(ps) else HxApi.tree().root
		var tw := node.create_tween()
		var opts: Dictionary = options if options is Dictionary else {}
		var ease_fn = opts.get("ease", null)
		if HxApi.num(opts.get("startDelay", 0.0)) > 0.0:
			tw.tween_interval(HxApi.num(opts["startDelay"]))
		var f0 := HxApi.num(from)
		var f1 := HxApi.num(to, 1.0)
		tw.tween_method(func(t: float):
			var e := HxApi.ease_value(ease_fn, t) if ease_fn is String else t
			if update != null: HxApi.call_any(update, [lerpf(f0, f1, e)]),
			0.0, 1.0, maxf(0.0001, HxApi.num(duration, 1.0)))
		var h := TweenHandle.new()
		h.tw = tw
		var cb = opts.get("onComplete", null)
		if cb != null:
			tw.tween_callback(func(): HxApi.call_any(cb, [h]))
		return h
	## FlxTween.angle(sprite, fromAngle, toAngle, duration, options)
	func angle(obj = null, from = 0.0, to = 0.0, duration = 1.0, options = null):
		HxApi.write_any(obj, "angle", HxApi.num(from))
		return tween(obj, {"angle": HxApi.num(to)}, duration, options)
	## FlxTween.color(sprite, duration, fromColor, toColor, options)
	func color(obj = null, duration = 1.0, from = 0xFFFFFFFF, to = 0xFFFFFFFF, options = null):
		var c0 := HxApi.color_from(from)
		var c1 := HxApi.color_from(to)
		var h = num(0.0, 1.0, duration, options, func(t):
			var c := c0.lerp(c1, float(t))
			HxApi.write_any(obj, "color", 0xFF000000 | (c.r8 << 16) | (c.g8 << 8) | c.b8))
		h.target = obj
		active.append(h)
		return h
	## FlxTween.quadPath(object, points, duration, useDuration, options): quadratic bezier through the points
	func quadPath(obj = null, points = null, duration = 1.0, _use_duration = true, options = null):
		var pts: Array = []
		if points is Array:
			for p in points:
				pts.append(Vector2(HxApi.num(HxApi.read_any(p, "x")), HxApi.num(HxApi.read_any(p, "y"))))
		if pts.size() < 2:
			return tween(obj, {}, duration, options)
		var h = num(0.0, 1.0, duration, options, func(t):
			var tt := float(t)
			var p: Vector2
			if pts.size() == 2:
				p = pts[0].lerp(pts[1], tt)
			else:
				var a: Vector2 = pts[0]
				var b: Vector2 = pts[1]
				var c: Vector2 = pts[pts.size() - 1]
				p = a.lerp(b, tt).lerp(b.lerp(c, tt), tt)
			HxApi.write_any(obj, "x", p.x)
			HxApi.write_any(obj, "y", p.y))
		h.target = obj
		active.append(h)
		return h
	func linearMotion(obj = null, fx = 0.0, fy = 0.0, tx = 0.0, ty = 0.0, duration = 1.0, _use_duration = true, options = null):
		HxApi.write_any(obj, "x", HxApi.num(fx))
		HxApi.write_any(obj, "y", HxApi.num(fy))
		return tween(obj, {"x": HxApi.num(tx), "y": HxApi.num(ty)}, duration, options)
	func globalManager(): return self
	func set_all_paused(p: bool) -> void:
		for h in active:
			if h.tw and h.tw.is_valid():
				if p: h.tw.pause()
				else: h.tw.play()
	func clear_all() -> void:
		for h in active:
			if h.tw and h.tw.is_valid(): h.tw.kill()
		active.clear()
	func cancelTweensOfAll() -> void: clear_all()
	func cancelTweensOf(obj = null, _fields = null) -> void:
		for h in active:
			if h.target == obj and h.tw and h.tw.is_valid():
				h.tw.kill()
		active = active.filter(func(h): return h.tw and h.tw.is_valid())

class TweenHandle extends Shim:
	var tw: Tween
	var target
	func hx_type_name() -> String: return "FlxTween"
	func cancel() -> void:
		if tw and tw.is_valid(): tw.kill()
	func hx_get_finished() -> bool: return tw == null or not tw.is_valid() or not tw.is_running()
	var _active := true
	func hx_get_active() -> bool: return _active and tw != null and tw.is_valid()
	func hx_set_active(v) -> void:
		_active = bool(v)
		if tw and tw.is_valid():
			if _active: tw.play()
			else: tw.pause()

class FlxTimerShim extends Shim:
	static var active_timers: Array = []
	static func set_all_paused(p: bool) -> void:
		for t in active_timers:
			if t.tw and t.tw.is_valid():
				if p: t.tw.pause()
				else: t.tw.play()
	static func clear_all() -> void:
		for t in active_timers:
			if t.tw and t.tw.is_valid(): t.tw.kill()
			t._done = true
		active_timers.clear()
	var tw: Tween
	var time := 1.0
	var loops := 1
	var loops_done := 0
	var cb = null
	var _done := false
	func hx_type_name() -> String: return "FlxTimer"
	func start(t = 1.0, callback = null, n_loops = 1):
		var dt := HxApi.num(t, 1.0)
		if is_nan(dt) or is_inf(dt): dt = 1.0
		time = maxf(0.0001, dt)
		cb = callback
		loops = int(HxApi.num(n_loops, 1))
		loops_done = 0
		_done = false
		if not active_timers.has(self): active_timers.append(self)
		_run()
		return self
	func _run() -> void:
		if tw and tw.is_valid(): tw.kill()
		var ps = HxApi.play_state
		var node: Node = ps if ps and is_instance_valid(ps) else HxApi.tree().root
		tw = node.create_tween()
		tw.set_loops(loops if loops > 0 else 0)
		tw.tween_interval(time)
		tw.tween_callback(func():
			loops_done += 1
			if loops > 0 and loops_done >= loops: _done = true
			if cb != null: HxApi.call_any(cb, [self]))
	## FlxTimer.reset(newTime = -1): restart with the same callback
	func hx_m_reset(t = -1.0) -> void:
		if HxApi.num(t, -1.0) >= 0.0: time = maxf(0.0001, HxApi.num(t))
		loops_done = 0
		_done = false
		_run()
	func cancel() -> void:
		if tw and tw.is_valid(): tw.kill()
		_done = true
	func destroy() -> void: cancel()
	func hx_get_finished() -> bool: return _done
	func hx_get_active() -> bool: return not _done and tw != null and tw.is_valid()
	func hx_set_active(v) -> void:
		if tw and tw.is_valid():
			if bool(v): tw.play()
			else: tw.pause()
	func hx_get_loopsLeft() -> int: return maxi(0, loops - loops_done)
	func hx_get_elapsedLoops() -> int: return loops_done
	func hx_get_time() -> float: return time
	func hx_get_timeLeft() -> float: return time
	func hx_get_progress() -> float: return 0.0

static func call_any(fn, args: Array):
	if fn is HxInterp.HxFunction: return fn.call_v(args)
	if fn is Callable: return fn.callv(args)
	if fn is HxInterp.HxBound and fn.obj is Object: return HxBridge.call_native(fn.obj, fn.name, args, "?", 0)
	return null

static func read_any(obj, name: String):
	if name.contains(".") and not (obj is Dictionary and obj.has(name)):
		# FlxTween field paths ("scale.x")
		var dot := name.find(".")
		return read_any(read_any(obj, name.substr(0, dot)), name.substr(dot + 1))
	if obj is Dictionary: return obj.get(name)
	if obj is HxInterp.HxInstance:
		if obj.fields.has(name) or obj.host == null: return obj.fields.get(name)
		return read_any(obj.host, name)
	if obj is Object and HxBridge.has_member(obj, name): return HxBridge.get_native_member(obj, name)
	return null

static func write_any(obj, name: String, v) -> void:
	if name.contains(".") and not (obj is Dictionary and obj.has(name)):
		var dot := name.find(".")
		var sub = read_any(obj, name.substr(0, dot))
		if sub != null: write_any(sub, name.substr(dot + 1), v)
		return
	if obj is Dictionary: obj[name] = v
	elif obj is HxInterp.HxInstance:
		if obj.fields.has(name) or obj.host == null: obj.fields[name] = v
		else: write_any(obj.host, name, v)
	elif obj is Object: HxBridge.set_native_member(obj, name, v)

# ------------------------------------------------------------------ Std / Math / StringTools / FlxColor
class StdShim extends Shim:
	func hx_type_name() -> String: return "Std"
	const SPRITE_LIKE := ["FlxSprite", "FlxObject", "FlxBasic", "FunkinSprite"]
	const STATE_LIKE := ["PlayState", "PlayState.instance", "OptionsState", "MainMenuState", "StoryMenuState", "FreeplayState", "TitleState", "ResultState", "CharSelectSubState", "LatencyState", "ModsState", "CreditsState"]
	## Std.isOfType(value, Class): compares the value's (script or shim) class chain with the class name.
	static func is_of_type(v, t) -> bool:
		if v == null or t == null:
			return false
		var tn := ""
		if t is HxInterp.HxClassRef: tn = str(t.cls.get("name", ""))
		elif t is Shim: tn = t.hx_type_name()
		elif t is String: tn = t
		if tn == "":
			return false
		match tn:
			"String": return v is String
			"Int": return v is int
			"Float": return v is float or v is int
			"Bool": return v is bool
			"Array": return v is Array
		var names: Array = []
		if v is HxInterp.HxInstance:
			var c: Dictionary = v.cls
			while not c.is_empty():
				names.append(str(c.get("name", "")))
				var ex := str(c.get("extends", ""))
				if ex == "": break
				names.append(ex)
				var sc = c.get("parent_cls", null)
				c = sc if sc is Dictionary else {}
			if v.host is Shim: names.append(v.host.hx_type_name())
		elif v is Shim:
			names.append(v.hx_type_name())
		elif v is Object:
			names.append(v.get_class())
		if names.has(tn):
			return true
		if tn == "PlayState" and names.has("PlayState.instance"):
			return true
		if (tn == "MusicBeatState" or tn == "FlxState"):
			for n in names:
				if STATE_LIKE.has(n):
					return true
		if SPRITE_LIKE.has(tn):
			for n in names:
				if n in ["FlxSprite", "FunkinSprite", "FlxAtlasSprite", "FlxText", "FunkinText", "BaseCharacter", "Bopper", "StageProp", "FlxBackdrop"]:
					return true
		return false
	func hx_call_any(name: String, a: Array):
		var v = a[0] if a.size() > 0 else null
		match name:
			"int": return int(v) if (v is int or v is float) else 0
			"parseInt": return int(str(v)) if str(v).is_valid_int() else null
			"parseFloat": return float(str(v)) if str(v).is_valid_float() else NAN
			"string": return HxInterp.to_str(v)
			"random": return randi() % maxi(1, int(HxApi.num(v, 1)))
			"isOfType": return StdShim.is_of_type(v, a[1] if a.size() > 1 else null)
			"downcast": return v if StdShim.is_of_type(v, a[1] if a.size() > 1 else null) else null
		HxBridge.warn("unsupported call Std.%s()" % name)
		return null

class MathShim extends Shim:
	func hx_type_name() -> String: return "Math"
	func hx_get_PI() -> float: return PI
	func hx_get_POSITIVE_INFINITY() -> float: return INF
	func hx_get_NEGATIVE_INFINITY() -> float: return -INF
	func hx_get_NaN() -> float: return NAN
	func hx_call_any(name: String, a: Array):
		var x := HxApi.arg(a, 0)
		var y := HxApi.arg(a, 1)
		match name:
			"floor": return int(floorf(x))
			"ceil": return int(ceilf(x))
			"round": return int(floorf(x + 0.5))
			"ffloor": return floorf(x)
			"fceil": return ceilf(x)
			"fround": return floorf(x + 0.5)
			"abs": return absi(a[0]) if a.size() > 0 and a[0] is int else absf(x)
			"min": return (a[0] if x <= y else a[1]) if a.size() > 1 else x
			"max": return (a[0] if x >= y else a[1]) if a.size() > 1 else x
			"sqrt": return sqrt(x)
			"pow": return pow(x, y)
			"sin": return sin(x)
			"cos": return cos(x)
			"tan": return tan(x)
			"atan2": return atan2(x, y)
			"exp": return exp(x)
			"log": return log(x)
			"random": return randf()
			"isNaN": return is_nan(x)
			"isFinite": return is_finite(x)
		HxBridge.warn("unsupported call Math.%s()" % name)
		return null

class StringToolsShim extends Shim:
	func hx_type_name() -> String: return "StringTools"
	func hx_call_any(name: String, args: Array):
		if args.size() > 0 and args[0] is String:
			return HxBuiltins.string_method(HxInterp.new("StringTools"), args[0], name, args.slice(1), 0)
		return null

class FlxColorShim extends Shim:
	var WHITE := 0xFFFFFFFF
	var BLACK := 0xFF000000
	var RED := 0xFFFF0000
	var GREEN := 0xFF008000
	var BLUE := 0xFF0000FF
	var YELLOW := 0xFFFFFF00
	var TRANSPARENT := 0
	var GRAY := 0xFF808080
	func hx_type_name() -> String: return "FlxColor"
	func fromRGB(r = 0, g = 0, b = 0, a = 255) -> int: return ((int(a) & 0xFF) << 24) | ((int(r) & 0xFF) << 16) | ((int(g) & 0xFF) << 8) | (int(b) & 0xFF)
	func fromString(s = "") -> int:
		var c := HxApi.color_from_argb(str(s))
		return fromRGB(int(c.r8), int(c.g8), int(c.b8), int(c.a8))
	func interpolate(c1 = 0xFFFFFFFF, c2 = 0xFF000000, factor = 0.5) -> int:
		var a := HxApi.color_from_argb(c1)
		var b := HxApi.color_from_argb(c2)
		var c := a.lerp(b, clampf(HxApi.num(factor, 0.5), 0.0, 1.0))
		return fromRGB(int(c.r8), int(c.g8), int(c.b8), int(c.a8))

class FlxGradientShim extends Shim:
	func hx_type_name() -> String: return "FlxGradient"
	static func _sample_colors(colors: Array, t: float, interpolate: bool) -> Color:
		var n := colors.size()
		if n == 0: return Color.TRANSPARENT
		if n == 1: return HxApi.color_from_argb(colors[0])
		var tc := clampf(t, 0.0, 1.0)
		var scaled := tc * float(n - 1)
		var i0 := clampi(int(floorf(scaled)), 0, n - 1)
		var i1 := mini(i0 + 1, n - 1)
		var c0 := HxApi.color_from_argb(colors[i0])
		if not interpolate or i0 == i1:
			return c0
		return c0.lerp(HxApi.color_from_argb(colors[i1]), scaled - float(i0))
	static func _build_image(width: int, height: int, colors: Array, chunk_size := 1, rotation := 90.0, interpolate := true) -> Image:
		var w := maxi(1, width)
		var h := maxi(1, height)
		var chunk := maxi(1, chunk_size)
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		if colors.is_empty():
			return img
		var rad := deg_to_rad(rotation)
		var dx := cos(rad)
		var dy := sin(rad)
		var cx := float(w - 1) * 0.5
		var cy := float(h - 1) * 0.5
		var half_proj := absf(dx) * cx + absf(dy) * cy
		if half_proj < 0.0001:
			half_proj = 0.5
		var inv_span := 1.0 / (2.0 * half_proj)
		var bytes := PackedByteArray()
		bytes.resize(w * h * 4)
		for y in h:
			var qy := float(int(y / chunk) * chunk) - cy
			var row := y * w * 4
			for x in w:
				var qx := float(int(x / chunk) * chunk) - cx
				var t := ((qx * dx + qy * dy) + half_proj) * inv_span
				var col := _sample_colors(colors, t, interpolate)
				var bi := row + x * 4
				bytes[bi] = clampi(int(roundf(col.r * 255.0)), 0, 255)
				bytes[bi + 1] = clampi(int(roundf(col.g * 255.0)), 0, 255)
				bytes[bi + 2] = clampi(int(roundf(col.b * 255.0)), 0, 255)
				bytes[bi + 3] = clampi(int(roundf(col.a * 255.0)), 0, 255)
		return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, bytes)
	func createGradientArray(width, height, colors, chunkSize = 1, rotation = 90, interpolate = true) -> Array:
		var cols: Array = colors if colors is Array else []
		var h := maxi(1, int(HxApi.num(height, 1)))
		var chunk := maxi(1, int(HxApi.num(chunkSize, 1)))
		var out: Array = []
		out.resize(h)
		for y in h:
			var qy := float(int(y / chunk) * chunk)
			var t := qy / float(maxi(1, h - 1))
			var c := _sample_colors(cols, t, bool(interpolate))
			out[y] = (int(roundf(c.a * 255.0)) << 24) | (int(roundf(c.r * 255.0)) << 16) | (int(roundf(c.g * 255.0)) << 8) | int(roundf(c.b * 255.0))
		return out
	func createGradientBitmapData(width, height, colors, chunkSize = 1, rotation = 90, interpolate = true):
		var cols: Array = colors if colors is Array else []
		var img := _build_image(int(HxApi.num(width, 1)), int(HxApi.num(height, 1)), cols, int(HxApi.num(chunkSize, 1)), HxApi.num(rotation, 90.0), bool(interpolate))
		return ImageTexture.create_from_image(img)
	func createGradientFlxSprite(width, height, colors, chunkSize = 1, rotation = 90, interpolate = true):
		var w := maxi(1, int(HxApi.num(width, 1)))
		var h := maxi(1, int(HxApi.num(height, 1)))
		var cols: Array = colors if colors is Array else []
		var img := _build_image(w, h, cols, int(HxApi.num(chunkSize, 1)), HxApi.num(rotation, 90.0), bool(interpolate))
		var tex := ImageTexture.create_from_image(img)
		var s := FunkinSprite.new()
		HxApi.track_node(s)
		s.static_frame = {"name": "gradient", "cmds": [[tex, Rect2(Vector2.ZERO, Vector2(w, h)), Transform2D.IDENTITY, Color.WHITE]], "size": Vector2(w, h)}
		s.flx_graphic_size = Vector2(w, h)
		s.queue_redraw()
		return SpriteShim.wrap(s)
	func overlayGradientOnFlxSprite(dest, width, height, colors, destX = 0, destY = 0, chunkSize = 1, rotation = 90, interpolate = true):
		if not (dest is SpriteShim) or not dest._ok():
			return dest
		var w := maxi(1, int(HxApi.num(width, 1)))
		var h := maxi(1, int(HxApi.num(height, 1)))
		var dx := int(HxApi.num(destX, 0))
		var dy := int(HxApi.num(destY, 0))
		var cols: Array = colors if colors is Array else []
		var grad_img := _build_image(w, h, cols, int(HxApi.num(chunkSize, 1)), HxApi.num(rotation, 90.0), bool(interpolate))
		var spr: FunkinSprite = dest.spr
		var f := spr.current_frame()
		var base_img: Image = null
		if not f.is_empty() and not f.get("cmds", []).is_empty() and f["cmds"][0][0] is Texture2D:
			var old_tex: Texture2D = f["cmds"][0][0]
			var oi := old_tex.get_image()
			if oi != null:
				base_img = oi.duplicate()
				if base_img.is_compressed(): base_img.decompress()
				if base_img.get_format() != Image.FORMAT_RGBA8: base_img.convert(Image.FORMAT_RGBA8)
		if base_img == null:
			base_img = Image.create(maxi(w + maxi(0, dx), 1), maxi(h + maxi(0, dy), 1), false, Image.FORMAT_RGBA8)
		base_img.blend_rect(grad_img, Rect2i(0, 0, w, h), Vector2i(dx, dy))
		var out_tex := ImageTexture.create_from_image(base_img)
		var out_sz := Vector2(base_img.get_width(), base_img.get_height())
		spr.static_frame = {"name": "gradient_overlay", "cmds": [[out_tex, Rect2(Vector2.ZERO, out_sz), Transform2D.IDENTITY, Color.WHITE]], "size": out_sz}
		spr.cur_anim = {}
		spr.flx_graphic_size = out_sz
		spr.queue_redraw()
		return dest

# ------------------------------------------------------------------ sprites / characters
class SpriteShim extends Shim:
	var spr: FunkinSprite
	var animation: AnimShim
	var atlas_mode := false          # FlxAtlasSprite-like (playAnimation by label / symbol)
	var _atlas_fps := 0.0
	var shader_obj = null
	var cam_list: Array = []
	var extra := {}
	var _vecs := {}
	const QUIET_PROPS := ["pixelPerfectRender", "pixelPerfectPosition", "moves", "immovable", "blend", "solid",
		"cameraCustomZoom", "useFramePixels", "debugBoundingBoxColor", "ignoreDrawDebug", "allowCollisions",
		"health", "ID", "frames", "graphic", "drag", "maxVelocity", "angularVelocity", "elasticity"]
	static func wrap(s) -> SpriteShim:
		if s == null or not is_instance_valid(s):
			return null
		if s.has_meta("hx_shim"):
			return s.get_meta("hx_shim")
		var sh: SpriteShim = CharacterShim.new() if s is Character else SpriteShim.new()
		sh.spr = s
		sh.animation = AnimShim.new()
		sh.animation.owner = sh
		s.set_meta("hx_shim", sh)
		return sh
	func _detach() -> void:
		if animation != null:
			animation.owner = null
			animation._cur.owner = null
			animation.onFinish = null
			animation.onFrameChange = null
			animation._finish_cb = null
			animation._cb_frame = null
		shader_obj = null
		cam_list.clear()
		extra.clear()
		_vecs.clear()
		spr = null
	static func make_new(args: Array) -> SpriteShim:
		var s := FunkinSprite.new()
		HxApi.track_node(s)
		# Flixel sprites scale around their centre before updateHitbox() (initial scale 1).
		s.script_hitbox = true
		s.script_hitbox_scale = Vector2.ONE
		var sh := SpriteShim.wrap(s)
		sh.hx_super_new(args)
		return sh
	## new FlxBackdrop(graphic, repeatAxes = XY, spacingX = 0, spacingY = 0)
	static func make_backdrop(args: Array) -> SpriteShim:
		var b = load("res://scripts/graphics/BackdropSprite.gd").new()
		HxApi.track_node(b)
		var axes := int(HxApi.arg(args, 1, 0x11))
		b.repeat_x = (axes & 0x01) != 0
		b.repeat_y = (axes & 0x10) != 0
		b.spacing = Vector2(HxApi.arg(args, 2), HxApi.arg(args, 3))
		if args.size() > 0 and args[0] is String and str(args[0]) != "":
			b.load_image(str(args[0]))
		return SpriteShim.wrap(b)
	## FlxSprite.blend (openfl BlendMode: 0 ADD, 9 MULTIPLY, 10 NORMAL, 12 SCREEN, 14 SUBTRACT, or names)
	func _ok() -> bool:
		return spr != null and is_instance_valid(spr) and not spr.is_queued_for_deletion()
	var _blend = null
	func hx_get_blend(): return _blend
	func hx_set_blend(v) -> void:
		_blend = v
		if _ok(): HxShims.apply_blend(spr, v)
	func hx_type_name() -> String: return "FlxSprite"
	func clone():
		if not _ok(): return null
		var ns := FunkinSprite.new()
		HxApi.track_node(ns)
		ns.world_pos = spr.world_pos
		ns.position = spr.position
		ns.scale = spr.scale
		ns.flip_x = spr.flip_x
		ns.flip_y = spr.flip_y
		ns.scroll_factor = spr.scroll_factor
		ns.z_index = spr.z_index
		ns.flx_graphic_size = spr.flx_graphic_size
		ns.flx_hb_scale = spr.flx_hb_scale
		ns.script_hitbox = spr.script_hitbox
		ns.script_hitbox_scale = spr.script_hitbox_scale
		if spr._sparrow != null: ns._sparrow = spr._sparrow
		ns.anims = spr.anims.duplicate()
		if spr._animate != null: ns._animate = spr._animate
		if not spr.static_frame.is_empty(): ns.static_frame = spr.static_frame.duplicate()
		return SpriteShim.wrap(ns)
	## LevelProp.propData (story menu props built by LevelProp.build).
	func hx_get_propData():
		if _ok() and spr.has_meta("hx_prop_data"): return spr.get_meta("hx_prop_data")
		return null
	func hx_set_propData(v) -> void:
		if _ok(): spr.set_meta("hx_prop_data", v)

	func hx_get_clipRect(): return spr.clip_obj if _ok() else null
	func hx_set_clipRect(v) -> void:
		if not _ok(): return
		spr.clip_obj = v
		spr.queue_redraw()
	## new FlxSprite(x, y, ?graphic) / FunkinSprite(x, y, ?atlas, ?settings) / FlxAtlasSprite(x, y, path)
	func hx_super_new(args: Array) -> void:
		spr.world_pos = Vector2(HxApi.arg(args, 0), HxApi.arg(args, 1))
		if args.size() > 2 and args[2] is String and str(args[2]) != "":
			var p := str(args[2])
			var settings = args[3] if args.size() >= 4 and args[3] is Dictionary else null
			var is_atlas := atlas_mode or settings != null or Paths.exists(p + "/Animation.json") \
				or (not p.begins_with("res://") and Paths.exists(Paths.image(p, "") + "/Animation.json"))
			if is_atlas:
				loadTextureAtlas(p, null, settings)
			else:
				spr.load_image(p)
	func hx_bind_script(inst) -> void:
		if _ok() and spr is HxSpriteNode: spr.hx_inst = inst
	func _vec(prop: String) -> HxShims.VecShim:
		if not _ok(): return HxShims.VecShim.local()
		if not _vecs.has(prop):
			_vecs[prop] = HxShims.VecShim.bind(spr, prop)
		return _vecs[prop]
	## Strumline receptors are laid out by Strumline._layout(); scripts (Vs. Vamp MiddleNote) move them via .x.
	func _strum_lane() -> int:
		if not _ok(): return -1
		var p := spr.get_parent()
		if p is Strumline:
			return (p.strums as Array).find(spr)
		return -1
	func hx_get_x() -> float:
		if _strum_lane() >= 0: return spr.position.x
		return spr.world_pos.x if _ok() else 0.0
	func hx_set_x(v) -> void:
		var i := _strum_lane()
		if i >= 0:
			var line: Strumline = spr.get_parent()
			var nv := HxApi.num(v)
			line.script_lane_dx[i] = float(line.script_lane_dx[i]) + (nv - spr.position.x)
			spr.position.x = nv
			line.covers[i].position.x = line.lane_center(i).x
			return
		if _ok(): spr.world_pos.x = HxApi.num(v)
	func hx_get_y() -> float: return spr.world_pos.y if _ok() else 0.0
	func hx_set_y(v) -> void:
		if _ok(): spr.world_pos.y = HxApi.num(v)
	## Bopper.danceEvery of stage props (0 stops the beat dance, e.g. Accelerant's climbing soldiers)
	func hx_get_danceEvery() -> float: return float(spr.get_meta("danceEvery", 0.0)) if _ok() else 0.0
	func hx_set_danceEvery(v) -> void:
		if not _ok(): return
		spr.set_meta("danceEvery", HxApi.num(v))
		var st = spr.get_parent()
		if HxApi.num(v) > 0 and st is Stage and not st.boppers.has(spr):
			st.boppers.append(spr)
	func hx_get_alpha() -> float: return spr.modulate.a if _ok() else 0.0
	func hx_set_alpha(v) -> void:
		if _ok(): spr.modulate.a = clampf(HxApi.num(v, 1.0), 0.0, 1.0)
	func hx_get_visible() -> bool: return _ok() and spr.visible
	func hx_set_visible(v) -> void:
		if _ok(): spr.visible = bool(v)
	func hx_get_angle() -> float: return spr.rotation_degrees if _ok() else 0.0
	func hx_set_angle(v) -> void:
		if _ok(): spr.rotation_degrees = HxApi.num(v)
	func hx_get_zIndex() -> int:
		if not _ok(): return 0
		# Stage.add() after the stage was sorted may raise the draw z (see StageHost.hx_m_add); report the script's value.
		if spr.has_meta("hx_zindex"): return int(spr.get_meta("hx_zindex"))
		return spr.z_index
	func hx_set_zIndex(v) -> void:
		if not _ok(): return
		if spr.has_meta("hx_zindex"): spr.remove_meta("hx_zindex")
		spr.z_index = clampi(int(HxApi.num(v)), -4096, 4096)
	func hx_get_flipX() -> bool: return spr.flip_x if _ok() else false
	func hx_set_flipX(v) -> void:
		if _ok(): spr.flip_x = bool(v)
	func hx_get_flipY() -> bool: return spr.flip_y if _ok() else false
	func hx_set_flipY(v) -> void:
		if not _ok(): return
		spr.flip_y = bool(v)
		spr.queue_redraw()
		if spr._cg_draw != null and is_instance_valid(spr._cg_draw):
			spr._cg_draw.queue_redraw()
	func hx_get_color() -> int:
		if not _ok(): return 0xFFFFFFFF
		var c: Color = spr.self_modulate
		return 0xFF000000 | (c.r8 << 16) | (c.g8 << 8) | c.b8
	func hx_set_color(v) -> void:
		if not _ok(): return
		var c := HxApi.color_from(v)
		spr.self_modulate = Color(c.r, c.g, c.b, spr.self_modulate.a)
	func hx_get_scale(): return _vec("scale")
	func hx_get_scrollFactor(): return _vec("scroll_factor")
	func hx_get_offset(): return _vec("offset")
	func hx_get_velocity(): return _vec("velocity")
	func hx_get_acceleration(): return _vec("acceleration")
	func hx_get_origin():
		if not _vecs.has("origin"): _vecs["origin"] = HxShims.VecShim.local()
		return _vecs["origin"]
	func hx_get_width() -> float: return spr.get_size().x if _ok() else 0.0
	func hx_set_width(_v) -> void: pass
	func hx_get_height() -> float: return spr.get_size().y if _ok() else 0.0
	func hx_set_height(_v) -> void: pass
	func hx_get_frameWidth() -> int: return int(spr.frame_size().x) if _ok() else 0
	func hx_get_frameHeight() -> int: return int(spr.frame_size().y) if _ok() else 0
	func hx_get_name() -> String: return str(spr.name) if _ok() else ""
	func hx_set_name(v) -> void:
		if _ok(): spr.name = str(v)
	func hx_get_shader(): return shader_obj
	func hx_set_shader(v) -> void:
		shader_obj = v
		if not _ok(): return
		var s = HxShims.unwrap(v)
		if s is HxShims.ShaderShim and s.kind == "DropShadowShader" and spr.is_composite_atlas():
			var sm: ShaderMaterial = s.screen_material()
			if sm != null:
				spr.set_canvas_group_material(sm)
				return
		spr.set_canvas_group_material(null)
		spr.material = s.material if s is HxShims.ShaderShim and s.kind != "RuntimeRainShader" else null
		if s is HxShims.ShaderShim and s.kind == "DropShadowShader":
			s._ds_update(spr)
		if s is HxShims.ShaderShim and s.glsl_src != "" and s.material:
			var f := spr.current_frame()
			if not f.is_empty() and not f["cmds"].is_empty() and f["cmds"][0][0] is Texture2D:
				s.material.set_shader_parameter("_ofl_size", Vector2((f["cmds"][0][0] as Texture2D).get_size()))
	func hx_get_antialiasing() -> bool: return _ok() and spr.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST
	func hx_set_antialiasing(v) -> void:
		if _ok(): spr.texture_filter = CanvasItem.TEXTURE_FILTER_PARENT_NODE if bool(v) else CanvasItem.TEXTURE_FILTER_NEAREST
	func hx_get_active() -> bool: return _ok() and spr.is_processing()
	func hx_set_active(v) -> void:
		if _ok(): spr.set_process(bool(v))
	func hx_get_alive() -> bool: return _ok() and not spr.get_meta("hx_dead", false)
	func hx_set_alive(v) -> void:
		if _ok(): spr.set_meta("hx_dead", not bool(v))
	func hx_get_exists() -> bool: return _ok() and spr.visible
	func hx_set_exists(v) -> void:
		if _ok(): spr.visible = bool(v)
	func hx_get_idleSuffix() -> String: return str(spr.get_meta("idleSuffix", "")) if _ok() else ""
	func hx_set_idleSuffix(v) -> void:
		if _ok(): spr.set_meta("idleSuffix", str(v) if v != null else "")
	func hx_get_cameras(): return cam_list
	func hx_get_camera(): return cam_list[0] if cam_list.size() > 0 else null
	func hx_set_cameras(v) -> void:
		cam_list = v if v is Array else []
		if not _ok(): return
		var which := "game"
		if cam_list.size() > 0 and cam_list[0] is CameraShim:
			which = cam_list[0].which
		spr.set_meta("hx_cam", which)
		var p = HxApi.play_state
		if p and is_instance_valid(p) and spr.is_inside_tree():
			p.hx_place_object(spr)
	func hx_set_camera(v) -> void: hx_set_cameras([v])
	func hx_get_pixels(): return null
	func hx_get_frame(): return spr.current_frame() if _ok() else {}
	func hx_get_library():
		if not _ok():
			return HxShims.QuietShim.new("AnimateLibrary")
		var ats: Array = []
		if spr is Character and not (spr as Character)._atlases.is_empty():
			ats = (spr as Character)._atlases
		elif spr._animate != null:
			ats = [spr._animate]
		if ats.is_empty():
			return HxShims.QuietShim.new("AnimateLibrary")
		var lib := AnimateLibraryShim.new()
		lib.owner_spr = spr
		lib.atlas = spr._animate if spr._animate != null else ats[0]
		lib.atlases = ats
		return lib
	func hx_get_scrollX() -> float: return spr.tile_scroll.x if _ok() else 0.0
	func hx_set_scrollX(v) -> void:
		if not _ok(): return
		spr.tile_scroll.x = HxApi.num(v)
		spr.queue_redraw()
	func hx_get_scrollY() -> float: return spr.tile_scroll.y if _ok() else 0.0
	func hx_set_scrollY(v) -> void:
		if not _ok(): return
		spr.tile_scroll.y = HxApi.num(v)
		spr.queue_redraw()
	func loadGraphic(path = "", _a = null, _w = null, _h = null):
		if _ok(): spr.load_image(str(path))
		return self
	func loadTexture(path = ""):
		if _ok(): spr.load_image(Paths.image(str(path)))
		return self
	## sprite.frames = Paths.getSparrowAtlas(key) (our getSparrowAtlas returns the key)
	var _frames_key = null
	func hx_get_frames(): return _frames_key
	func hx_set_frames(v) -> void:
		if v is HxShims.SparrowAtlasShim:
			v = v.key
		if v is String and str(v) != "":
			_frames_key = v
			loadSparrow(v)
	func loadSparrow(path = "", lib = null):
		if not _ok(): return self
		var p := str(path)
		if lib is String and str(lib) != "" and not p.contains(":"): p = str(lib) + ":" + p
		spr.load_sparrow(p)
		# FlxSprite shows frame 0 of a freshly assigned atlas until an animation plays
		if spr._sparrow != null and not spr._sparrow.frames.is_empty() and spr.static_frame.is_empty():
			spr.static_frame = spr._sparrow.frames[0]
		return self
	var _use_render_texture := false
	func hx_get_useRenderTexture() -> bool: return _use_render_texture
	func hx_set_useRenderTexture(v) -> void: _use_render_texture = bool(v)
	func hx_get_applyStageMatrix() -> bool: return _ok() and (spr.apply_stage_matrix or spr.stage_matrix != Transform2D.IDENTITY)
	func hx_set_applyStageMatrix(v) -> void:
		if not _ok(): return
		spr.set_apply_stage_matrix(bool(v))
	func getDefaultSymbol() -> String:
		return spr._animate.main_name if _ok() and spr._animate != null else ""
	func _get_atlases() -> Array:
		if not _ok(): return []
		if spr is Character and not (spr as Character)._atlases.is_empty():
			return (spr as Character)._atlases
		return [spr._animate] if spr._animate != null else []
	func getFramesWithKeyword(keyword = "") -> Array:
		if not _ok(): return []
		var kw := str(keyword)
		var out: Array = []
		var atlases := _get_atlases()
		for i in atlases.size():
			var at: AnimateAtlas = atlases[i]
			if at == null: continue
			if at.get_frames_with_keyword(kw).is_empty(): continue
			at = spr.ensure_unique_atlas(at)
			for fr in at.get_frames_with_keyword(kw):
				var fs := AnimateFrameShim.new()
				fs.frame_dict = fr
				fs.atlas = at
				fs.owner_spr = spr
				out.append(fs)
		return out
	func getSymbolElements(symbol_name = "") -> Array:
		if not _ok() or symbol_name == null: return []
		var sn := str(symbol_name)
		var out: Array = []
		var ats := _get_atlases()
		for i in ats.size():
			var at: AnimateAtlas = ats[i]
			if at == null: continue
			if not at.symbols.has(sn) and sn != at.main_name:
				continue
			at = spr.ensure_unique_atlas(at)
			var layers: Array = at.symbols[sn] if at.symbols.has(sn) else at.main_layers
			for layer in layers:
				for fr in layer.get("FR", []):
					for el in fr.get("E", []):
						if el is Dictionary:
							var es := AnimateElementShim.new()
							es.el_dict = el
							es.owner_spr = spr
							out.append(es)
		return out
	func replaceSymbolGraphic(symbol_name = "", graphic = null, keep_size = false) -> void:
		if not _ok() or symbol_name == null or graphic == null: return
		var tex: Texture2D = null
		if graphic is Texture2D:
			tex = graphic
		elif graphic is String:
			var p := str(graphic)
			if p != "":
				tex = Paths.texture(p if p.begins_with("res://") else Paths.image(p))
		elif graphic is SpriteShim and graphic._ok():
			var sf: Dictionary = graphic.spr.static_frame
			if sf.has("cmds") and not (sf["cmds"] as Array).is_empty() and sf["cmds"][0][0] is Texture2D:
				tex = sf["cmds"][0][0]
		elif graphic is Object and "tex" in graphic and graphic.tex is Texture2D:
			tex = graphic.tex
		if tex == null: return
		var sn := str(symbol_name)
		var changed := false
		var ats := _get_atlases()
		for i in ats.size():
			var at: AnimateAtlas = ats[i]
			if at == null: continue
			if not at.symbols.has(sn) and sn != at.main_name:
				continue
			at = spr.ensure_unique_atlas(at)
			if at.replace_symbol_graphic(sn, tex, bool(keep_size)):
				changed = true
		if changed:
			spr.mark_atlas_dirty()
	## loadTextureAtlas(path, ?library, ?settings)
	func loadTextureAtlas(path = "", lib = null, settings = null):
		atlas_mode = true
		if not _ok(): return self
		var previous_atlas: AnimateAtlas = spr._animate
		var p := str(path)
		if p.begins_with("res://"):
			spr._animate = AnimateAtlas.get_atlas(p)
		else:
			if lib is String and str(lib) != "" and not p.contains(":"): p = str(lib) + ":" + p
			spr.load_animate(p)
		spr.flx_label_shift = true
		var fps := spr._animate.framerate if spr._animate != null and spr._animate.framerate > 0.0 else 24.0
		if settings is Dictionary:
			if settings.has("FrameRate") and HxApi.num(settings["FrameRate"], 0.0) > 0.0:
				fps = HxApi.num(settings["FrameRate"], fps)
			if settings.has("Antialiasing"):
				hx_set_antialiasing(settings["Antialiasing"])
			if settings.has("ScrollFactor") and settings["ScrollFactor"] != null:
				var sf = settings["ScrollFactor"]
				spr.scroll_factor = Vector2(HxApi.num(HxApi.read_any(sf, "x"), 1.0), HxApi.num(HxApi.read_any(sf, "y"), 1.0))
			if settings.has("applyStageMatrix"):
				spr.set_apply_stage_matrix(bool(settings["applyStageMatrix"]))
		_atlas_fps = fps
		# Reloading an atlas replaces the frames cached by the previously loaded atlas
		# (HAZIER RIVER Nene replaces its A-Bot atlas with a custom speaker).
		if spr._animate != null and previous_atlas != null and previous_atlas != spr._animate and not (spr is Character) \
			and not spr._anim_sources.is_empty():
			if spr.apply_stage_matrix:
				spr.stage_matrix = spr._animate.stage_matrix
			spr.rebuild_atlas_anims()
			if spr.cur_anim_name == "" and spr.anims.has("") and not spr.cur_anim.is_empty():
				spr.anims[""]["fps"] = fps
				spr.play("", true)
				spr.finished = true
		# like FlxAnimate: the main timeline is shown (frame 0) until an animation is played
		if spr._animate != null and not spr.anims.has(""):
			spr.add_animate_anim("", "", fps, false, [], false)
			if spr.anims.has(""):
				spr.play("", true)
				spr.finished = true
		return self
	func makeGraphic(w = 1, h = 1, color = 0xFFFFFFFF, _u = false, _k = null):
		if not _ok(): return self
		var col := HxApi.color_from_argb(color)
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.fill(col)
		spr.static_frame = {"cmds": [[ImageTexture.create_from_image(img), Rect2(0, 0, 1, 1), Transform2D.IDENTITY, Color.WHITE]], "size": Vector2.ONE}
		spr.scale = Vector2(HxApi.num(w, 1), HxApi.num(h, 1))
		spr.flx_graphic_size = spr.scale.abs().max(Vector2(0.0001, 0.0001))
		spr.flx_hb_scale = Vector2.ONE
		spr.set_meta("hx_transparent_hitbox", col.a <= 0.01)
		spr.queue_redraw()
		return self
	func makeSolidColor(w = 1, h = 1, color = 0xFFFFFFFF): return makeGraphic(w, h, color)
	func setPosition(x = 0.0, y = 0.0) -> void:
		if _ok(): spr.world_pos = Vector2(HxApi.num(x), HxApi.num(y))
	func setGraphicSize(w = 0, h = 0) -> void:
		if not _ok(): return
		var sz := spr.frame_size()
		var fw := HxApi.num(w)
		var fh := HxApi.num(h)
		if sz.x > 0 and fw > 0: spr.scale.x = fw / sz.x
		if sz.y > 0 and fh > 0: spr.scale.y = fh / sz.y
		elif fw > 0: spr.scale.y = spr.scale.x
		if fw <= 0 and fh > 0: spr.scale.x = spr.scale.y
	func updateHitbox() -> void:
		if not _ok(): return
		if spr.flx_graphic_size != Vector2.ZERO:
			spr.flx_hb_scale = spr.scale / spr.flx_graphic_size
		elif spr._animate != null:
			# FlxAnimate.updateHitbox(): offset = frame centre * (1 - scale).
			# Atlas drawing already applies (origin - offset) * (1 - scale), so this
			# cancels the centre-pivot shift and anchors the scaled top-left at x/y.
			var fsz: Vector2 = spr.frame_size()
			spr.offset = -0.5 * (fsz * spr.scale.abs() - fsz)
		else:
			spr.offset = Vector2.ZERO
		spr.script_hitbox = true
		spr.script_hitbox_scale = spr.scale.abs()
		centerOrigin()
		spr.queue_redraw()
	func centerOffsets(adjust_position = false) -> void:
		if not _ok(): return
		if bool(adjust_position):
			spr.world_pos += (spr.frame_size() - spr.get_size()) * 0.5
		spr.offset = Vector2.ZERO
		spr.queue_redraw()
	func centerOrigin() -> void:
		if not _ok(): return
		var fsz := spr.frame_size()
		var orig = hx_get_origin()
		orig.hx_set_x(fsz.x * 0.5)
		orig.hx_set_y(fsz.y * 0.5)
	func screenCenter(axes = null):
		if not _ok(): return self
		var s := spr.get_size()
		var vr := HxApi.tree().root.get_visible_rect().size
		var do_x := true
		var do_y := true
		if axes != null:
			if axes is int:
				do_x = (axes & 0x01) != 0
				do_y = (axes & 0x10) != 0
			else:
				var ax := str(axes).to_upper()
				do_x = ax.contains("X")
				do_y = ax.contains("Y")
		if do_x: spr.world_pos.x = (vr.x - s.x) / 2.0
		if do_y: spr.world_pos.y = (vr.y - s.y) / 2.0
		return self
	func getMidpoint(_p = null):
		if not _ok(): return HxShims.VecShim.local()
		return HxShims.VecShim.local(spr.world_pos.x + spr.get_size().x / 2.0, spr.world_pos.y + spr.get_size().y / 2.0)
	func getGraphicMidpoint(_p = null): return getMidpoint()
	func isOnScreen(_c = null) -> bool: return _ok()
	func update(elapsed = 0.0) -> void:
		if not _ok(): return
		var dt := HxApi.num(elapsed)
		spr.advance(dt)
		spr.apply_motion(dt)
	func hx_m_kill() -> void:
		if not _ok(): return
		spr.visible = false
		spr.set_meta("hx_dead", true)
	func revive() -> void:
		if not _ok(): return
		spr.visible = true
		spr.set_meta("hx_dead", false)
	func reset(x = 0.0, y = 0.0) -> void:
		revive()
		setPosition(x, y)
	var shouldBop := true
	var danceEvery := 1.0
	func setAnimationOffsets(name = "", x = 0.0, y = 0.0) -> void:
		if not _ok(): return
		var n := str(name)
		if spr.anims.has(n):
			spr.anims[n]["offsets"] = Vector2(HxApi.num(x), HxApi.num(y))
	func destroy() -> void:
		if is_instance_valid(spr):
			var ps = HxApi.play_state
			if ps != null and is_instance_valid(ps):
				ps.hx_screen_objects.erase(spr)
				if ps.stage != null: ps.stage.world_objects.erase(spr)
			spr.queue_free()
	## FlxAtlasSprite / FunkinSprite animation API
	func playAnimation(name = "", restart = false, _ignore_other = false, loop = false, start_frame = 0) -> void:
		if not _ok(): return
		var n := str(name)
		if not spr.anims.has(n) and spr._animate != null:
			var fps := _atlas_fps if _atlas_fps > 0.0 else (spr._animate.framerate if spr._animate.framerate > 0.0 else 24.0)
			var fr: Array = spr._animate.build_frames(n, [], false, spr.apply_stage_matrix)
			var pref_sym := false
			if fr.is_empty():
				fr = spr._animate.build_frames(n, [], true, spr.apply_stage_matrix)
				pref_sym = true
			if not fr.is_empty():
				spr.add_frames_anim(n, fr, fps, bool(loop))
				spr._anim_sources[n] = {"prefix": n, "indices": [], "prefer_symbol": pref_sym}
		if spr.anims.has(n):
			spr.anims[n]["loop"] = bool(loop) or spr.anims[n]["loop"]
			spr.play(n, bool(restart), int(HxApi.num(start_frame)))
			if spr.finished and not spr.anims[n]["loop"]:
				spr.call_deferred("emit_signal", "animation_finished", n)
		else:
			HxBridge.warn("playAnimation: '%s' has no animation '%s'" % [str(spr.name), n])
			spr.finished = true
			var _mk := "hx_missing_fin_" + n
			if not spr.get_meta(_mk, false):
				spr.set_meta(_mk, true)
				spr.call_deferred("emit_signal", "animation_finished", n)
	func hasAnimation(name = "") -> bool:
		if not _ok(): return false
		if spr.anims.has(str(name)): return true
		return spr._animate != null and not spr._animate.build_frames(str(name), [], false).is_empty()
	func isAnimationFinished() -> bool: return (not _ok()) or spr.finished
	func getCurrentAnimation() -> String: return spr.cur_anim_name if _ok() else ""
	func hx_get_anim(): return animation
	func hx_set_any(name: String, v) -> void:
		extra[name] = v
		if not QUIET_PROPS.has(name):
			HxBridge.warn("unsupported property %s.%s (stored only)" % [hx_type_name(), name])
	func hx_get_any(name: String):
		if extra.has(name): return extra[name]
		if name == "isDestroyed" or name == "destroyed":
			return spr == null or not is_instance_valid(spr) or spr.is_queued_for_deletion()
		HxBridge.warn("unknown property %s.%s" % [hx_type_name(), name])
		return null

class AnimShim extends Shim:
	var owner: SpriteShim
	var onFinish: HxShims.SignalShim = null
	var onFrameChange: HxShims.SignalShim = null
	var _cur := CurAnimShim.new()
	func _ok() -> bool: return owner != null and owner._ok()
	func hx_type_name() -> String: return "FlxAnimationController"
	func play(name = "", force = false, _reversed = false, frame = 0) -> void:
		if not _ok(): return
		var s: FunkinSprite = owner.spr
		var n := str(name)
		if HxApi.log_on: print("[hxlog] ", s.name, ".animation.play ", n)
		if s is Character:
			(s as Character)._script_play_seq += 1
			if n.begins_with("sing"):
				(s as Character).hold_timer = 0.0
		# flixel-animate: anim.play("") restarts the main timeline even with Force=false (keeps synced atlases like oogasHouse lamp + lampLight in lockstep)
		var eff_force := bool(force) or (owner.atlas_mode and n == "")
		if s.anims.has(n):
			s.play(n, eff_force, int(HxApi.num(frame)))
			if s.finished and not s.anims[n]["loop"]:
				s.call_deferred("emit_signal", "animation_finished", n)
		elif owner.atlas_mode:
			owner.playAnimation(n, eff_force, false, false, frame)
		else:
			HxBridge.warn("animation.play: '%s' has no animation '%s'" % [str(s.name), n])
			s.finished = true
			var _mk := "hx_missing_fin_" + n
			if not s.get_meta(_mk, false):
				s.set_meta(_mk, true)
				s.call_deferred("emit_signal", "animation_finished", n)
	func hx_get_name(): return owner.spr.cur_anim_name if _ok() and owner.spr.cur_anim_name != "" else null
	func hx_get_finished() -> bool: return (not _ok()) or owner.spr.finished
	func hx_get_isPlaying() -> bool: return _ok() and not owner.spr.finished and not owner.spr.anim_paused and owner.spr.cur_anim_name != ""
	func hx_get_paused() -> bool: return (not _ok()) or owner.spr.anim_paused
	func hx_set_paused(v) -> void:
		if _ok(): owner.spr.anim_paused = bool(v)
	func hx_get_frameIndex() -> int: return owner.spr.frame_index if _ok() else 0
	func hx_get_curFrame() -> int: return owner.spr.frame_index if _ok() else 0
	func hx_set_curFrame(v) -> void:
		if not _ok(): return
		_cur.owner = owner
		_cur.hx_set_curFrame(v)
	func hx_get_timeScale() -> float: return owner.spr.anim_speed if _ok() else 1.0
	func hx_set_timeScale(v) -> void:
		if _ok(): owner.spr.anim_speed = HxApi.num(v, 1.0)
	func hx_get_curAnim():
		if not _ok() or owner.spr.cur_anim_name == "": return null
		_cur.owner = owner
		return _cur
	func hx_get_onFinish():
		if onFinish == null:
			onFinish = HxShims.SignalShim.new()
			if _ok(): owner.spr.animation_finished.connect(func(n: String): onFinish.dispatch([n]))
		return onFinish
	var _finish_cb = null
	var _finish_connected := false
	func hx_get_finishCallback(): return _finish_cb
	func hx_set_finishCallback(v) -> void:
		_finish_cb = v
		if not _finish_connected and _ok():
			_finish_connected = true
			owner.spr.animation_finished.connect(func(n: String): if _finish_cb != null: HxApi.call_any(_finish_cb, [n]))
	var _cb_frame = null
	var _frame_connected := false
	func hx_get_callback(): return _cb_frame
	func hx_set_callback(v) -> void:
		_cb_frame = v
		if not _frame_connected and _ok():
			_frame_connected = true
			owner.spr.frame_changed.connect(func(n: String, f: int): if _cb_frame != null: HxApi.call_any(_cb_frame, [n, f, f]))
	func hx_get_onFrameChange():
		if onFrameChange == null:
			onFrameChange = HxShims.SignalShim.new()
			if _ok(): owner.spr.frame_changed.connect(func(n: String, f: int): onFrameChange.dispatch([n, f, f]))
		return onFrameChange
	func hx_get_hasAnimateAtlas() -> bool:
		if not _ok(): return false
		if owner.spr._animate != null: return true
		if owner.spr is Character and not (owner.spr as Character)._atlases.is_empty(): return true
		return false
	func exists(name = "") -> bool: return _ok() and owner.spr.anims.has(str(name))
	func getByName(name = ""):
		if not _ok() or not owner.spr.anims.has(str(name)): return null
		var c := CurAnimShim.new()
		c.owner = owner
		c.anim_name = str(name)
		return c
	func getNameList() -> Array: return owner.spr.anims.keys() if _ok() else []
	func stop() -> void:
		if _ok(): owner.spr.stop_anim()
	func finish() -> void:
		if not _ok(): return
		var s := owner.spr
		if not s.cur_anim.is_empty():
			var nf: int = s.cur_anim["frames"].size() - 1
			var changed := nf != s.frame_index
			s.frame_index = nf
			s.finished = true
			s.queue_redraw()
			if changed:
				s.frame_changed.emit(s.cur_anim_name, nf)
	func pause() -> void:
		if _ok(): owner.spr.anim_paused = true
	func resume() -> void:
		if _ok(): owner.spr.anim_paused = false
	func addByPrefix(name = "", prefix = "", fps = 24, loop = true, _fx = false, _fy = false) -> void:
		if _ok(): owner.spr.add_by_prefix(str(name), str(prefix), HxApi.num(fps, 24), bool(loop))
	## flixel-animate: anim.addByFrameLabel / addBySymbol / getDefaultTimeline / addByTimeline
	func getDefaultTimeline():
		if not _ok() or owner.spr._animate == null: return null
		var tl := TimelineShim.new()
		tl.layers_src = owner.spr._animate.main_layers
		tl.owner_spr = owner.spr
		return tl
	func addByTimeline(name = "", timeline = null, fps = 24, loop = false, _fx = false, _fy = false) -> void:
		if not _ok() or owner.spr._animate == null: return
		var prefix := ""
		var pref_sym := false
		if timeline is TimelineShim and timeline.symbol_name != "":
			prefix = timeline.symbol_name
			pref_sym = true
		owner.spr.add_animate_anim(str(name), prefix, HxApi.num(fps, 24), bool(loop), [], pref_sym)
	func addByFrameLabel(name = "", label = "", fps = 24, loop = false, _fx = false, _fy = false) -> void:
		if not _ok(): return
		var at = owner.spr._animate
		if at == null:
			addByPrefix(name, label, fps, loop)
			return
		owner.spr.add_animate_anim(str(name), str(label), HxApi.num(fps, 24), bool(loop), [], false)
	func addBySymbol(name = "", symbol = "", fps = 24, loop = false, _fx = false, _fy = false) -> void:
		if not _ok(): return
		var at = owner.spr._animate
		if at == null:
			addByPrefix(name, symbol, fps, loop)
			return
		owner.spr.add_animate_anim(str(name), str(symbol), HxApi.num(fps, 24), bool(loop), [], true)
	func addByFrameLabelIndices(name = "", label = "", indices = null, fps = 24, loop = false, _fx = false, _fy = false) -> void:
		if not _ok(): return
		var at = owner.spr._animate
		if at == null: return
		owner.spr.add_animate_anim(str(name), str(label), HxApi.num(fps, 24), bool(loop), indices if indices is Array else [], false)
	## flixel-animate: addBySymbolIndices(name, symbolName, indices, ?frameRate, ?looped = true, ?flipX, ?flipY)
	func addBySymbolIndices(name = "", symbol = "", indices = null, fps = null, loop = null, _fx = false, _fy = false) -> void:
		if not _ok(): return
		var at = owner.spr._animate
		if at == null: return
		# Compatibility with scripts written for the previously supported reversed argument order
		# (QT Rewired SawBladeSprite). An array can never be a symbol name.
		if symbol is Array and not (indices is Array):
			var legacy_indices = symbol
			symbol = indices
			indices = legacy_indices
			if loop == null: loop = false
		var default_fps: float = at.framerate if at.framerate > 0.0 else 24.0
		owner.spr.add_animate_anim(str(name), str(symbol), HxApi.num(fps, default_fps), true if loop == null else bool(loop), indices if indices is Array else [], true)
	func addByIndices(name = "", prefix = "", indices = null, _post = "", fps = 24, loop = true, _fx = false, _fy = false) -> void:
		if _ok(): owner.spr.add_by_prefix(str(name), str(prefix), HxApi.num(fps, 24), bool(loop), indices if indices is Array else [])
	func add(name = "", frames = null, fps = 24, loop = true, _fx = false, _fy = false) -> void:
		if not _ok(): return
		# add by frame numbers of a grid/packer sheet: use the sparrow frame list order
		var sp = owner.spr._sparrow
		if sp == null or not (frames is Array): return
		var out: Array = []
		for i in frames:
			var k := int(HxApi.num(i))
			if k >= 0 and k < sp.frames.size(): out.append(sp.frames[k])
		owner.spr.add_frames_anim(str(name), out, HxApi.num(fps, 24), bool(loop))

class CurAnimShim extends Shim:
	var owner: SpriteShim
	var anim_name := ""
	func _ok() -> bool: return owner != null and owner._ok()
	func hx_type_name() -> String: return "FlxAnimation"
	func _n() -> String: return anim_name if anim_name != "" else (owner.spr.cur_anim_name if _ok() else "")
	func hx_get_name() -> String: return _n()
	func hx_get_curFrame() -> int: return owner.spr.frame_index if _ok() and _n() == owner.spr.cur_anim_name else 0
	func hx_set_curFrame(v) -> void:
		if not _ok(): return
		var s := owner.spr
		if s.cur_anim.is_empty(): return
		var nf := clampi(int(HxApi.num(v)), 0, s.cur_anim["frames"].size() - 1)
		var old_frame := s.frame_index
		s.frame_time = 0.0
		if nf != old_frame:
			s.frame_index = nf
			s.queue_redraw()
			s.frame_changed.emit(s.cur_anim_name, nf)
	func hx_get_numFrames() -> int: return owner.spr.anims.get(_n(), {"frames": []})["frames"].size() if _ok() else 0
	func hx_get_finished() -> bool: return (not _ok()) or owner.spr.finished
	func hx_get_frameRate() -> float: return owner.spr.anims.get(_n(), {"fps": 24.0})["fps"] if _ok() else 24.0
	func hx_set_frameRate(v) -> void:
		if _ok() and owner.spr.anims.has(_n()): owner.spr.anims[_n()]["fps"] = HxApi.num(v, 24)
	func hx_get_looped() -> bool: return owner.spr.anims.get(_n(), {"loop": false})["loop"] if _ok() else false
	func hx_set_looped(v) -> void:
		if _ok() and owner.spr.anims.has(_n()): owner.spr.anims[_n()]["loop"] = bool(v)
	func hx_get_paused() -> bool: return (not _ok()) or owner.spr.anim_paused
	func hx_set_paused(v) -> void:
		if _ok(): owner.spr.anim_paused = bool(v)
	func hx_get_reversed() -> bool: return false
	func stop() -> void:
		if _ok(): owner.spr.stop_anim()
	func pause() -> void:
		if _ok(): owner.spr.anim_paused = true
	func resume() -> void:
		if _ok(): owner.spr.anim_paused = false

class CharacterShim extends SpriteShim:
	var ignoreExclusionPref: Array = []
	func hx_type_name() -> String: return "BaseCharacter"
	func ch() -> Character: return spr as Character
	func playAnimation(name = "", restart = false, ignore_other = false, _reversed = false, sf = 0) -> void:
		if is_instance_valid(spr): ch().play_script_animation(str(name), bool(restart), bool(ignore_other), true, int(HxApi.num(sf)))
	func hasAnimation(name = "") -> bool: return is_instance_valid(spr) and ch().anims.has(str(name))
	func getCurrentAnimation(): return ch().cur_anim_name if is_instance_valid(spr) else ""
	func isAnimationFinished() -> bool: return (not is_instance_valid(spr)) or ch().finished
	func dance(force = false) -> void: ch().dance(bool(force))
	func hx_m_reset(_x = null, _y = null) -> void: ch().dance(true)
	func hx_get_characterId() -> String: return ch().char_id
	## Bopper.hasDanced (left/right dance toggle) for character scripts that override dance()
	func hx_get_hasDanced() -> bool: return ch()._danced
	func hx_set_hasDanced(v) -> void: ch()._danced = bool(v)
	func hx_get_canPlayOtherAnims() -> bool: return ch().can_play_other_anims and (not ch().anim_locked or ch().finished)
	func hx_set_canPlayOtherAnims(v) -> void:
		ch().can_play_other_anims = bool(v)
		if bool(v):
			ch().anim_locked = false
	func hx_get_idleSuffix() -> String: return ch().idle_suffix
	func hx_set_idleSuffix(v) -> void: ch().idle_suffix = str(v) if v != null else ""
	func hx_get_shouldAlternate(): return ch().should_alternate
	func hx_set_shouldAlternate(v) -> void: ch().should_alternate = v
	func applyAnimationOffsets(_name = null) -> void:
		if is_instance_valid(spr): spr.queue_redraw()
	func resetCharacter(_reset_camera = false) -> void:
		if is_instance_valid(spr): ch().reset_character()
	func hx_get_characterName() -> String: return str(ch().data.get("name", ch().char_id))
	func hx_get_characterType() -> String: return {"bf": "CharacterType.BF", "dad": "CharacterType.DAD", "gf": "CharacterType.GF"}.get(ch().char_type, "CharacterType.OTHER")
	func hx_get_cameraFocusPoint(): return HxShims.VecShim.bind(ch(), "camera_focus_point")
	func hx_get_holdTimer() -> float: return ch().hold_timer
	func hx_set_holdTimer(v) -> void: ch().hold_timer = HxApi.num(v)
	func hx_get_danceEvery() -> float: return ch().dance_every
	func hx_set_danceEvery(v) -> void: ch().dance_every = HxApi.num(v)
	func hx_get_isPlayer() -> bool: return ch().is_player
	func hx_get_debug() -> bool: return false
	func hx_get_globalOffsets() -> Array: return [ch().global_offsets.x, ch().global_offsets.y]
	func hx_get_superClass(): return self
	func hx_get_currentStage():
		var p = HxApi.play_state
		return (p.stage_host.inst if p.stage_host and p.stage_host.inst != null else p.stage_host) if p and is_instance_valid(p) else null
	func hx_get_originalPosition(): return HxShims.VecShim.bind(ch(), "original_position")
	func hx_get__data() -> Dictionary:
		if not is_instance_valid(spr) or ch().data.is_empty(): return {"animations": [], "cameraOffsets": [0.0, 0.0], "offsets": [0.0, 0.0]}
		var d: Dictionary = ch().data
		var anims: Array = []
		for a in d.get("animations", []):
			var off = a.get("offsets", Vector2.ZERO)
			var off_arr: Array = [off.x, off.y] if off is Vector2 else (off if off is Array else [0.0, 0.0])
			anims.append({
				"name": str(a.get("name", "")),
				"prefix": str(a.get("prefix", "")),
				"assetPath": str(a.get("assetPath", "")),
				"offsets": off_arr,
				"looped": bool(a.get("looped", false)),
				"frameRate": float(a.get("frameRate", 24.0)),
				"frameIndices": a.get("frameIndices", []),
				"flipX": bool(a.get("flipX", false)),
				"flipY": bool(a.get("flipY", false)),
				"animType": str(a.get("animType", "framelabel")),
			})
		var co = d.get("cameraOffsets", Vector2.ZERO)
		var go = d.get("offsets", Vector2.ZERO)
		return {
			"id": str(d.get("id", ch().char_id)),
			"name": str(d.get("name", "")),
			"renderType": str(d.get("renderType", "")),
			"assetPath": str(d.get("assetPath", "")),
			"scale": float(d.get("scale", 1.0)),
			"singTime": float(d.get("singTime", 8.0)),
			"danceEvery": float(d.get("danceEvery", 1.0)),
			"cameraOffsets": [co.x, co.y] if co is Vector2 else [0.0, 0.0],
			"offsets": [go.x, go.y] if go is Vector2 else [0.0, 0.0],
			"animations": anims,
		}
	func hx_get_characterOrigin(): return HxShims.VecShim.local(ch().world_pos.x + ch().character_origin().x, ch().world_pos.y + ch().character_origin().y)
	func hx_get_feetPosition(): return hx_get_characterOrigin()
	func getDeathCameraOffsets() -> Array: return [0, 0]
	func resetCameraFocusPoint() -> void: ch().reset_camera_focus_point()
	func onAnimationFinished(_n = "") -> void: pass
	func onAnimationFrame(_n = "", _f = 0, _i = 0) -> void: pass
	## BaseCharacter.destroy() on one of the playing characters (ChangeCharacter events): hidden now, freed when
	## Stage.addCharacter puts the replacement in (PlayState keeps using the reference until then).
	func destroy() -> void:
		# A character cached by a persistent module (randy-dancing-meme SayoCharacter.cache) is freed with the
		# previous PlayState; PREDELETE detaches the shim (spr = null). With no girlfriend (gf = null) a plain
		# `spr in [bf, gf, dad]` test was true for that null, and `spr.visible = false` raised a script error.
		if spr == null or not is_instance_valid(spr):
			return
		var ps = HxApi.play_state
		if ps != null and is_instance_valid(ps) and spr in [ps.bf, ps.gf, ps.dad]:
			spr.visible = false
			spr.set_meta("hx_destroyed", true)
			return
		if is_instance_valid(spr): spr.queue_free()
	func set_characterType(t = null) -> void:
		var ty = {"CharacterType.BF": "bf", "CharacterType.DAD": "dad", "CharacterType.GF": "gf"}.get(str(t), "other")
		ch().set_type(ty, ch().char_type == "other")
	func hx_set_characterType(t) -> void: set_characterType(t)
	func initHealthIcon(is_opponent = false) -> void:
		var ps = HxApi.play_state
		if ps != null and is_instance_valid(ps):
			var icon = ps.icon_p2 if bool(is_opponent) else ps.icon_p1
			if icon:
				var hi: Dictionary = ch().data.get("healthIcon", {})
				icon.setup(str(hi.get("id", ch().char_id)), not bool(is_opponent), bool(hi.get("isPixel", false)))
	func onCreate(_e = null) -> void: pass
	func onUpdate(_e = null) -> void: pass
	## BaseCharacter.onNoteHit (reached via super.onNoteHit): play the default sing animation RIGHT NOW so any
	## custom playAnimation(...) called by the mod script AFTER super.onNoteHit(e) wins and is never overwritten.
	func onNoteHit(e = null) -> void:
		if not (e is Dictionary):
			return
		e["__sing_" + ch().char_type] = true
		if e.get("eventCanceled", false) or e.get("shouldPropagate", true) == false or e.get("__no_anim", false):
			return
		var note = e.get("note", null)
		if not (note is Dictionary):
			return
		var must_hit := bool(note.get("mustHitNote", false))
		if (ch().char_type == "bf" and must_hit) or (ch().char_type == "dad" and not must_hit):
			var dir := int(note.get("direction", 0)) % 4
			var kind := str(note.get("kind", ""))
			ch().play_sing_animation(dir, false, "alt" if kind == "alt" else "")
			e["__sang_" + ch().char_type] = true
	func playSingAnimation(dir = 0, miss = false, suffix = "") -> void:
		ch().play_sing_animation(int(HxApi.num(dir)) % 4, bool(miss), str(suffix) if suffix != null else "")
	## default for AnimateAtlasCharacter.getAtlasSettings (overridden by scripts)
	func getAtlasSettings(): return {}
	## base ScriptedClass callbacks reached through super.onX(event)
	func hx_call_any(name: String, _a: Array):
		if name.begins_with("on"): return null
		HxBridge.warn("unsupported call %s.%s()" % [hx_type_name(), name])
		return null

## A character as scripts see it: its script instance (fields like `abot`, overridden methods) or the plain shim.
static func char_obj(c):
	if c == null or not is_instance_valid(c): return null
	if c is Character and c.hx_script != null: return c.hx_script
	return SpriteShim.wrap(c)

## Host object standing in for funkin.play.stage.Stage inside stage scripts.
class StageHost extends Shim:
	var _stg: Stage
	var inst = null
	var _built := false
	var _building := false
	func hx_type_name() -> String: return "Stage"
	func hx_bind_script(i) -> void: inst = i
	## Stage.onCreate -> buildStage (the script override adds its own objects after super.buildStage()).
	func onCreate(_e = null) -> void:
		if _built: return
		_built = true
		if inst != null and inst.has_method_hx("buildStage"):
			# V-Slice builds the stage before PlayState.initCharacters: getBoyfriend()/getDad()/getGirlfriend()
			# are null inside buildStage (Accelerant set gf.zIndex = 1 there, hiding Tricky behind the floor).
			_building = true
			inst.call_hx("buildStage")
			_building = false
		# V-Slice PlayState.initCharacters then calls Stage.addCharacter for GF, BF, DAD: a stage script that
		# overrides it (Sky Reborn's theShiftManifest attaches a DropShadowShader rim light there) runs now.
		_sorted = true
		if inst != null and inst.has_method_hx("addCharacter"):
			for pair in [["gf", "CharacterType.GF"], ["bf", "CharacterType.BF"], ["dad", "CharacterType.DAD"]]:
				var c = _stg.get_character(pair[0])
				if c != null and is_instance_valid(c):
					inst.call_hx("addCharacter", [HxApi.char_obj(c), pair[1]])
	var _created := false
	var _group_shim = null
	func buildStage() -> void:
		if _stg != null and is_instance_valid(_stg) and not _stg._built:
			_stg.build(_stg.stage_id)
	func resetStage() -> void:
		if _stg != null and is_instance_valid(_stg):
			_stg.reset_stage()
	func revive() -> void:
		if _stg != null and is_instance_valid(_stg):
			_stg.visible = true
	func hx_get_group():
		if _group_shim == null:
			_group_shim = StageGroupShim.new()
			_group_shim._stg = _stg
		return _group_shim
	func hx_get__data(): return _stg.data if _stg != null and is_instance_valid(_stg) else {}
	## Stage.addCharacter for extra characters (CharacterType.OTHER, e.g. from CharacterDataParser.fetchCharacter):
	## added to the _stg and dancing on the beat; they do not sing (prototype).
	func addCharacter(c = null, t = null) -> void:
		var n := HxShims.node_of(c)
		if not (n is Character):
			return
		var ty: String = {"CharacterType.BF": "bf", "CharacterType.DAD": "dad", "CharacterType.GF": "gf"}.get(str(t), "")
		if ty == "" and (n as Character).char_type in ["bf", "dad", "gf"] and t == null:
			ty = (n as Character).char_type
		if ty != "" and _stg.get_character(ty) == n:
			return   # already in that slot (initial characters passed through a script's addCharacter override)
		var ps = HxApi.play_state
		if ty != "" and ps != null and is_instance_valid(ps) and ps.has_method("replace_character"):
			ps.replace_character(ty, n)
		else:
			_stg.add_extra_character(n)
			if n.hx_script != null and ps != null and is_instance_valid(ps):
				if not ps.hx_scripts.has(n.hx_script):
					ps.hx_scripts.append(n.hx_script)
				if not n.hx_created:
					n.hx_created = true
					HxBridge.dispatch([n.hx_script], "onCreate", {})
	func hx_get_namedProps() -> Dictionary:
		var out := {}
		for k in _stg.props.keys():
			out[k] = SpriteShim.wrap(_stg.props[k])
		return out
	func hx_get_boppers() -> Array:
		var out: Array = []
		for b in _stg.boppers:
			if b != null and is_instance_valid(b):
				out.append(SpriteShim.wrap(b))
		return out
	func getNamedProp(name = ""):
		var p = _stg.props.get(str(name))
		if p == null:
			HxBridge.warn("getNamedProp('%s'): no such prop" % str(name))
		return SpriteShim.wrap(p)
	func getBoyfriend(_pop = false): return null if _building else HxApi.char_obj(_stg.get_character("bf"))
	func getGirlfriend(_pop = false): return null if _building else HxApi.char_obj(_stg.get_character("gf"))
	func hx_get_characters() -> Array:
		var out: Array = []
		for k in ["gf", "dad", "bf"]:
			var c = _stg.get_character(k)
			if c != null and is_instance_valid(c): out.append(HxApi.char_obj(c))
		for c in _stg.extra_characters:
			if c != null and is_instance_valid(c): out.append(HxApi.char_obj(c))
		return out
	func getDad(_pop = false): return null if _building else HxApi.char_obj(_stg.get_character("dad"))
	func getPlayer(_pop = false): return null if _building else HxApi.char_obj(_stg.get_character("bf"))
	func getOpponent(_pop = false): return null if _building else HxApi.char_obj(_stg.get_character("dad"))
	func getCharacter(id = ""):
		for c in _stg.characters.values():
			if c.char_id == str(id): return HxApi.char_obj(c)
		return null
	func getGirlfriendPosition(): return HxShims.VecShim.local(_stg.data["characters"].get("gf", {}).get("position", Vector2.ZERO).x, _stg.data["characters"].get("gf", {}).get("position", Vector2.ZERO).y)
	func getBoyfriendPosition(): return HxShims.VecShim.local(_stg.data["characters"].get("bf", {}).get("position", Vector2.ZERO).x, _stg.data["characters"].get("bf", {}).get("position", Vector2.ZERO).y)
	func getDadPosition(): return HxShims.VecShim.local(_stg.data["characters"].get("dad", {}).get("position", Vector2.ZERO).x, _stg.data["characters"].get("dad", {}).get("position", Vector2.ZERO).y)
	## Set once the stage's initial zIndex sort (Stage.onCreate / initCharacters -> refresh) is done.
	var _sorted := false
	var _initial_create_done := false
	var _creating_initial := false
	var _initial_lifted: Array = []

	## V-Slice runs the whole stage onCreate before PlayState.initCharacters(), which ends with
	## currentStage.refresh(). Our stage (and its characters) already exists at that point, so apply
	## that initial sort to objects the stage script added now that its onCreate has finished.
	## Objects added by other scripts earlier (song/modules run first here) keep their existing order.
	func finish_initial_create() -> void:
		_creating_initial = false
		_sorted = true
		if _stg != null and is_instance_valid(_stg):
			for o in _initial_lifted:
				if o == null or not is_instance_valid(o) or o.get_parent() != _stg:
					continue
				var ci := o as CanvasItem
				if ci.has_meta("hx_zindex"):
					ci.z_index = int(ci.get_meta("hx_zindex"))
					ci.remove_meta("hx_zindex")
		_initial_lifted.clear()
	func hx_m_add(obj = null):
		var n := HxShims.node_of(obj)
		if n and n.get_parent() == null:
			_stg.add_child(n)
			_stg.world_objects.append(n)
			if _sorted and n is CanvasItem:
				# Flixel draws a group in member order: add() appends, so an object added after the last
				# refresh() is drawn above every existing stage member until the next refresh(), whatever its
				# zIndex (Sky Reborn theShift spawns candy FlxSprites with zIndex 0 over pinkWorld zIndex 20).
				# Godot sorts by z_index every frame, so lift the draw z to the current top; equal z keeps
				# tree order, and the object is the last child.
				var ci := n as CanvasItem
				var top := ci.z_index
				for c in _stg.get_children():
					if c != n and c is CanvasItem:
						top = maxi(top, (c as CanvasItem).z_index)
				if ci.z_index < top:
					if not ci.has_meta("hx_zindex"):
						ci.set_meta("hx_zindex", ci.z_index)
					ci.z_index = top
				if _creating_initial and (n as CanvasItem).has_meta("hx_zindex"):
					_initial_lifted.append(n)
		return obj
	func insert(_pos = 0, obj = null): return hx_m_add(obj)
	func hx_m_remove(obj = null, _splice = false):
		var n := HxShims.node_of(obj)
		if n and n.get_parent() == _stg:
			_stg.remove_child(n)
			_stg.world_objects.erase(n)
		return obj
	func hx_get_members() -> Array:
		var out: Array = []
		for o in _stg.world_objects:
			out.append(SpriteShim.wrap(o) if o is FunkinSprite else o)
		return out
	## Stage.refresh(): re-sort every stage member by its zIndex (stable), undoing the draw-order lift of
	## objects added since the previous refresh.
	func refresh() -> void:
		_sorted = true
		if _stg == null or not is_instance_valid(_stg): return
		var kids := _stg.get_children()
		var keyed: Array = []
		for i in kids.size():
			var c: Node = kids[i]
			if c is CanvasItem and (c as CanvasItem).has_meta("hx_zindex"):
				(c as CanvasItem).z_index = int((c as CanvasItem).get_meta("hx_zindex"))
				(c as CanvasItem).remove_meta("hx_zindex")
			var z: int = (c as CanvasItem).z_index if c is CanvasItem else 0
			keyed.append([z, i, c])
		keyed.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
		for j in keyed.size():
			_stg.move_child(keyed[j][2], j)
	func pause() -> void: pass
	func resume() -> void: pass
	func hx_m_kill() -> void:
		if _stg != null and is_instance_valid(_stg):
			_stg.visible = false
	func destroy() -> void:
		if _stg != null and is_instance_valid(_stg):
			_stg.queue_free()
	func fetchAssetPaths(): return []
	func scriptCall(fname = "", args = null):
		if inst != null and inst.has_method_hx(str(fname)):
			return inst.call_hx(str(fname), args if args is Array else [])
		return null
	func hx_get_id() -> String: return str(_stg.data.get("id", "")) if _stg != null and is_instance_valid(_stg) else ""
	func hx_get_stageName() -> String: return str(_stg.data.get("name", "")) if _stg != null and is_instance_valid(_stg) else ""
	func hx_get_camZoom() -> float: return float(_stg.data.get("cameraZoom", 1.0)) if _stg != null and is_instance_valid(_stg) else 1.0
	func hx_set_camZoom(v) -> void:
		if _stg != null and is_instance_valid(_stg):
			var z := HxApi.num(v, 1.0)
			_stg.data["cameraZoom"] = z
			var ps = HxApi.play_state
			if ps != null and is_instance_valid(ps) and ps.stage == _stg:
				ps.stage_zoom = z
	func hx_get_cameraZoom() -> float: return hx_get_camZoom()
	func hx_set_cameraZoom(v) -> void: hx_set_camZoom(v)
	func hx_get_directory() -> String: return str(_stg.data.get("directory", "")) if _stg != null and is_instance_valid(_stg) else ""
	## base ScriptedClass callbacks reached through super.onX(event)
	func hx_call_any(name: String, _a: Array):
		if name.begins_with("on"): return null
		HxBridge.warn("unsupported call Stage.%s()" % name)
		return null

class StageGroupShim extends Shim:
	var _stg: Stage = null
	func hx_type_name() -> String: return "FlxTypedGroup"
	func hx_get_members() -> Array:
		var out: Array = []
		if _stg == null or not is_instance_valid(_stg): return out
		for o in _stg.world_objects:
			if o != null and is_instance_valid(o):
				out.append(SpriteShim.wrap(o) if o is FunkinSprite else o)
		return out
	func hx_get_length() -> int: return hx_get_members().size()
	func hx_iterator() -> Array: return hx_get_members()
	func hx_m_add(obj = null):
		var n := HxShims.node_of(obj)
		if n and _stg != null and is_instance_valid(_stg):
			if n.get_parent() == null: _stg.add_child(n)
			if not _stg.world_objects.has(n): _stg.world_objects.append(n)
		return obj
	func hx_m_remove(obj = null, _splice = false):
		var n := HxShims.node_of(obj)
		if n and _stg != null and is_instance_valid(_stg):
			if n.get_parent() == _stg: _stg.remove_child(n)
			_stg.world_objects.erase(n)
		return obj
	func clear() -> void:
		if _stg == null or not is_instance_valid(_stg): return
		for o in _stg.world_objects.duplicate():
			if o != null and is_instance_valid(o) and o.get_parent() == _stg:
				_stg.remove_child(o)
		_stg.world_objects.clear()
	func hx_call_any(_n: String, _a: Array): return null

## funkin.data.character.CharacterDataParser: fetchCharacter(id) builds a new character (for Stage.addCharacter).
class CharacterDataParserShim extends Shim:
	func hx_type_name() -> String: return "CharacterDataParser"
	func fetchCharacter(id = "", _debug = false):
		var c := Character.new()
		if not c.setup_character(str(id), "other"):
			HxBridge.warn("CharacterDataParser.fetchCharacter('%s'): no such character" % str(id))
			c.free()
			return null
		HxApi.track_node(c)
		# CharacterDataParser.fetchCharacter: CREATE right after building, before Stage.addCharacter places it.
		c.hx_dispatch_create()
		return HxApi.char_obj(c)
	func fetchCharacterData(id = ""): return CharacterData.fetch(str(id))
	func parseCharacterData(id = ""): return CharacterData.fetch(str(id))
	var _cache := HxShims.QuietShim.new("Map").with({"h": {}})
	func hx_get_characterCache(): return _cache
	func listCharacterIds() -> Array: return []

## Host object for funkin.play.song.Song scripts.
## funkin.modding.module.Module (Polymod prototype: modules live only for the duration of a song).
class ModuleHost extends Shim:
	var id := ""
	var active := true
	var priority := 1000
	var state_filter := ""
	func hx_type_name() -> String: return "Module"
	func hx_get_moduleId() -> String: return id
	func _extract_state(params) -> void:
		if not (params is Dictionary): return
		if params.has("priority") and params["priority"] != null:
			priority = int(params["priority"])
		if params.has("state") and params["state"] != null:
			var st = params["state"]
			if st is HxInterp.HxClassRef: state_filter = str(st.cls.get("name", ""))
			elif st is Shim: state_filter = st.hx_type_name()
			elif st is String: state_filter = st
	func matches_state(state_name: String) -> bool:
		if state_filter == "" or state_name == "": return true
		return state_filter == state_name
	func hx_super_new(a: Array) -> void:
		if a.size() > 0: id = str(a[0])
		if a.size() > 1 and a[1] != null:
			if a[1] is int or a[1] is float: priority = int(a[1])
			elif a[1] is Dictionary: _extract_state(a[1])
		if a.size() > 2 and a[2] is Dictionary: _extract_state(a[2])
	func toString() -> String: return "Module(" + id + ")"

class SongHost extends Shim:
	var id := ""
	func hx_type_name() -> String: return "Song"
	func hx_get_id() -> String: return id
	func listAltInstrumentalIds(_d = "", _v = ""): return []

## Animate-atlas library & symbol shims (spr.library.getSymbol(...).timeline.getLayer(...).visible & onSymbolCreate).
class AnimateLibraryShim extends Shim:
	var owner_spr: FunkinSprite
	var atlas: AnimateAtlas
	var atlases: Array = []
	func hx_type_name() -> String: return "AnimateLibrary"
	func hx_get_frameRate() -> float:
		var al := _all_atlases()
		if not al.is_empty() and al[0] != null and "frame_rate" in al[0]: return float(al[0].frame_rate)
		return 24.0
	func _all_atlases() -> Array:
		if not atlases.is_empty(): return atlases
		return [atlas] if atlas != null else []
	func getSymbol(name = ""):
		var sn := str(name)
		for at in _all_atlases():
			var a: AnimateAtlas = at
			if a == null: continue
			var layers = null
			var sym_key := ""
			if a.symbols.has(sn):
				layers = a.symbols[sn]
				sym_key = sn
			elif sn == "" or sn == a.main_name:
				layers = a.main_layers
			if layers != null:
				if owner_spr != null and is_instance_valid(owner_spr):
					a = owner_spr.ensure_unique_atlas(a)
					layers = a.symbols[sn] if sym_key != "" else a.main_layers
				var sym := SymbolShim.new()
				sym.name = sn
				sym.timeline = TimelineShim.new()
				sym.timeline.layers_src = layers
				sym.timeline.owner_spr = owner_spr
				sym.timeline.atlas = a
				sym.timeline.symbol_name = sym_key
				return sym
		return null
	func hasSymbol(name = "") -> bool:
		var sn := str(name)
		for at in _all_atlases():
			var a: AnimateAtlas = at
			if a != null and (a.symbols.has(sn) or sn == a.main_name):
				return true
		return false

## Script-built flixel-animate timelines and cached render textures.
## X-PANSION's Nene replaces her speaker's wavelength symbols with cached frames driven by audio.
class AnimateMatrixShim extends Shim:
	var a := 1.0
	var b := 0.0
	var c := 0.0
	var d := 1.0
	var tx := 0.0
	var ty := 0.0
	func hx_type_name() -> String: return "FlxMatrix"
	static func from_args(args: Array) -> AnimateMatrixShim:
		var m := AnimateMatrixShim.new()
		m.a = HxApi.num(HxApi.arg(args, 0, 1.0))
		m.b = HxApi.num(HxApi.arg(args, 1, 0.0))
		m.c = HxApi.num(HxApi.arg(args, 2, 0.0))
		m.d = HxApi.num(HxApi.arg(args, 3, 1.0))
		m.tx = HxApi.num(HxApi.arg(args, 4, 0.0))
		m.ty = HxApi.num(HxApi.arg(args, 5, 0.0))
		return m
	func to_transform() -> Transform2D:
		return Transform2D(Vector2(a, b), Vector2(c, d), Vector2(tx, ty))
	func identity() -> void:
		a = 1.0; b = 0.0; c = 0.0; d = 1.0; tx = 0.0; ty = 0.0
	func translate(x = 0.0, y = 0.0) -> void:
		tx += HxApi.num(x)
		ty += HxApi.num(y)
	func scale(x = 1.0, y = 1.0) -> void:
		a *= HxApi.num(x); c *= HxApi.num(x); tx *= HxApi.num(x)
		b *= HxApi.num(y); d *= HxApi.num(y); ty *= HxApi.num(y)
	func concat(m = null) -> void:
		if m is AnimateMatrixShim:
			var t: Transform2D = m.to_transform() * to_transform()
			a = t.x.x; b = t.x.y; c = t.y.x; d = t.y.y; tx = t.origin.x; ty = t.origin.y

class AnimateCaptureCamera extends Shim:
	var cmds: Array = []
	func hx_type_name() -> String: return "FlxCamera"

class AnimateCapturedFrame extends Shim:
	var cmds: Array = []
	func hx_type_name() -> String: return "FlxFrame"

class AnimateNewTimeline extends Shim:
	var layers: Array = []
	var parent = null
	var name := ""
	var frameCount := 0
	var currentFrame := 0
	var _bounds = null
	func hx_type_name() -> String: return "Timeline"
	func hx_get_layers(): return layers
	func draw(camera = null, matrix = null, _transform = null, _blend = null, _aa = null, _shader = null) -> void:
		if camera is AnimateCaptureCamera:
			var t := Transform2D.IDENTITY
			if matrix is AnimateMatrixShim: t = matrix.to_transform()
			var atlas := AnimateAtlas.new()
			atlas.render_timeline(compile(), currentFrame, t, Color.WHITE, camera.cmds)
	func compile() -> Array:
		var out: Array = []
		for layer in layers:
			if not (layer is AnimateNewLayer): continue
			var l: Dictionary = {"LN": layer.name, "FR": [], "__hidden": not bool(layer.visible)}
			# Index the frames exactly as flixel-animate's frameIndices does.
			for fi in layer.frameIndices.size():
				var k := int(layer.frameIndices[fi])
				if k < 0 or k >= layer.frames.size(): continue
				var fr = layer.frames[k]
				var els: Array = []
				for el in fr.elements:
					if el is AnimateNewInstance:
						els.append({"__animate_instance": el})
				var built: Array = l["FR"]
				if not built.is_empty() and built[-1].get("__source") == fr and int(built[-1]["I"]) + int(built[-1]["DU"]) == fi:
					built[-1]["DU"] = int(built[-1]["DU"]) + 1
				else:
					built.append({"I": fi, "DU": 1, "E": els, "__source": fr})
			out.append(l)
		return out

class AnimateNewLayer extends Shim:
	var frames: Array = []
	var frameIndices: Array = []
	var visible := true
	var name := ""
	func hx_type_name() -> String: return "Layer"

class AnimateNewFrame extends Shim:
	var elements: Array = []
	var duration := 1
	var index := 0
	var name := ""
	func hx_type_name() -> String: return "Frame"
	func hx_m_add(el = null) -> void:
		if el != null and not elements.has(el): elements.append(el)

class AnimateNewInstance extends Shim:
	var owners: Array = [] # WeakRef to sprites using this element
	var _frame = null
	var _visible := true
	var _matrix = null
	func hx_type_name() -> String: return "AtlasInstance"
	func hx_get_frame(): return _frame
	func hx_set_frame(v) -> void:
		if _frame != v:
			_frame = v
			refresh()
	func hx_get_visible() -> bool: return _visible
	func hx_set_visible(v) -> void:
		if _visible != bool(v):
			_visible = bool(v)
			refresh()
	func hx_get_matrix(): return _matrix
	func hx_set_matrix(v) -> void:
		_matrix = v
		refresh()

	func bind_owner(spr: FunkinSprite) -> void:
		for w in owners:
			if w.get_ref() == spr: return
		owners.append(weakref(spr))

	func resolve(xform: Transform2D, color: Color) -> Array:
		var out: Array = []
		if not _visible or not (_frame is AnimateCapturedFrame):
			return out
		var local := Transform2D.IDENTITY
		if _matrix is AnimateMatrixShim: local = _matrix.to_transform()
		var t: Transform2D = xform * local
		for src in _frame.cmds:
			if src[0] is String:
				out.append(_transform_nested(src, t, color))
			else:
				out.append([src[0], src[1], t * (src[2] as Transform2D), color * (src[3] as Color)])
		return out

	func _transform_nested(src: Array, t: Transform2D, color: Color):
		if src[0] == "__clip__":
			return ["__clip__", _transform_list(src[1], t, Color.WHITE), _transform_list(src[2], t, color)]
		if src[0] == "__blend__":
			return ["__blend__", src[1], _transform_list(src[2], t, color)]
		if src.size() >= 4 and src[2] is Transform2D:
			var copy: Array = src.duplicate()
			copy[2] = t * (src[2] as Transform2D)
			copy[3] = color * (src[3] as Color)
			return copy
		return src

	func _transform_list(list: Array, t: Transform2D, color: Color) -> Array:
		var out: Array = []
		for src in list:
			if src[0] is String:
				out.append(_transform_nested(src, t, color))
			else:
				out.append([src[0], src[1], t * (src[2] as Transform2D), color * (src[3] as Color)])
		return out

	func refresh() -> void:
		for w in owners:
			var spr = w.get_ref()
			if spr != null:
				spr.queue_redraw()
				if spr._cg_draw != null and is_instance_valid(spr._cg_draw):
					spr._cg_draw.queue_redraw()

class AnimateRenderTexture extends Shim:
	var width := 1
	var height := 1
	var graphic = null
	var _bitmaps := {}
	var _currentBitmap = null
	var _camera := AnimateCaptureCamera.new()
	func hx_type_name() -> String: return "RenderTexture"
	func init(w = 1, h = 1) -> void:
		width = int(HxApi.num(w, 1))
		height = int(HxApi.num(h, 1))
		_camera.cmds = []
	func drawToCamera(callback = null) -> void:
		HxApi.call_any(callback, [_camera, AnimateMatrixShim.new()])
	func render() -> void:
		var captured := AnimateCapturedFrame.new()
		captured.cmds = _camera.cmds.duplicate()
		var bitmap := {"__texture": {"dispose": dispose}, "dispose": dispose}
		_currentBitmap = bitmap
		graphic = {"bitmap": bitmap, "imageFrame": {"frame": captured}}
	func dispose() -> void:
		pass
	func destroy() -> void:
		graphic = null
		_camera.cmds = []

class IntToolsShim extends Shim:
	func hx_type_name() -> String: return "IntTools"
	func clamp(value = 0, minimum = 0, maximum = 0) -> int:
		var v := int(HxApi.num(value))
		var lo := int(HxApi.num(minimum))
		var hi := int(HxApi.num(maximum))
		return lo if v < lo else (hi if v > hi else v)

class SymbolShim extends Shim:
	var name := ""
	var timeline: TimelineShim
	var _replacement_timeline = null
	func hx_type_name() -> String: return "SymbolItem"
	func hx_get_timeline():
		return _replacement_timeline if _replacement_timeline != null else timeline
	func hx_set_timeline(v) -> void:
		var layers = null
		var length := 0
		if v is AnimateNewTimeline:
			layers = v.compile()
			length = int(v.frameCount)
		elif v is TimelineShim:
			layers = v.layers_src
			length = AnimateAtlas.timeline_length(v.layers_src)
		else:
			HxBridge.warn("cannot set 'SymbolItem.timeline' to this value")
			return
		var at: AnimateAtlas = timeline.atlas if timeline != null else null
		if at == null: return
		var spr := timeline.owner_spr
		if timeline.symbol_name != "":
			at.symbols[timeline.symbol_name] = layers
			at.symbol_lengths[timeline.symbol_name] = length
		else:
			at.main_layers = layers
		_replacement_timeline = v
		if v is AnimateNewTimeline and spr != null and is_instance_valid(spr):
			for l in layers:
				for fr in l.get("FR", []):
					for el in fr.get("E", []):
						if el.has("__animate_instance"):
							el["__animate_instance"].bind_owner(spr)
		if spr != null and is_instance_valid(spr):
			spr.mark_atlas_dirty()

class TimelineShim extends Shim:
	var layers_src: Array = []
	var owner_spr: FunkinSprite = null
	var atlas: AnimateAtlas = null
	var symbol_name := ""
	var _cur_frame := 0
	var _bounds_obj = null
	func hx_type_name() -> String: return "Timeline"
	func hx_get_parent(): return null
	func hx_get_name() -> String: return symbol_name
	func hx_get_frameCount() -> int: return AnimateAtlas.timeline_length(layers_src)
	func hx_get_currentFrame() -> int: return _cur_frame
	func hx_set_currentFrame(v) -> void: _cur_frame = int(HxApi.num(v))
	func draw(camera = null, matrix = null, _transform = null, _blend = null, _aa = null, _shader = null) -> void:
		if camera is AnimateCaptureCamera and atlas != null:
			var t := Transform2D.IDENTITY
			if matrix is AnimateMatrixShim: t = matrix.to_transform()
			atlas.render_timeline(layers_src, _cur_frame, t, Color.WHITE, camera.cmds)
	func hx_get__bounds():
		if _bounds_obj == null: _bounds_obj = HxShims.QuietShim.new("FlxRect").with({"x": 0.0, "y": 0.0, "width": 1.0, "height": 1.0})
		return _bounds_obj
	func getWholeBounds(_m = null, r = null, _matrix = null, _filters = null):
		var rect = r if r != null else hx_get__bounds()
		var bounds := Rect2()
		var first := true
		if atlas != null:
			for i in AnimateAtlas.timeline_length(layers_src):
				var cm: Array = []
				atlas.render_timeline(layers_src, i, Transform2D.IDENTITY, Color.WHITE, cm)
				if cm.is_empty(): continue
				var b := AnimateAtlas.cmds_bounds(cm)
				if b.size.x <= 0.0 and b.size.y <= 0.0: continue
				bounds = b if first else bounds.merge(b)
				first = false
		HxApi.write_any(rect, "x", bounds.position.x)
		HxApi.write_any(rect, "y", bounds.position.y)
		HxApi.write_any(rect, "width", bounds.size.x)
		HxApi.write_any(rect, "height", bounds.size.y)
		return rect
	func _wrap_layer(l: Dictionary) -> LayerShim:
		var ls := LayerShim.new()
		ls.layer = l
		ls.owner_spr = owner_spr
		ls.atlas = atlas
		return ls
	func forEachLayer(fn = null) -> void:
		for l in layers_src:
			HxApi.call_any(fn, [_wrap_layer(l)])
	func hx_get_layers():
		var out: Array = []
		for l in layers_src:
			out.append(_wrap_layer(l))
		return out
	func getLayer(name_or_idx = ""):
		if name_or_idx is int or name_or_idx is float:
			var idx := int(name_or_idx)
			if idx >= 0 and idx < layers_src.size():
				return _wrap_layer(layers_src[idx])
			return null
		var sn := str(name_or_idx)
		for l in layers_src:
			if str(l.get("LN", "")) == sn:
				return _wrap_layer(l)
		return null
	func getLayerByName(name = ""):
		return getLayer(str(name))

class LayerShim extends Shim:
	var layer: Dictionary
	var owner_spr: FunkinSprite = null
	var atlas: AnimateAtlas = null
	func hx_type_name() -> String: return "Layer"
	func hx_get_name() -> String: return str(layer.get("LN", ""))
	func hx_get_visible() -> bool: return not layer.get("__hidden", false)
	func hx_set_visible(v) -> void:
		var hid := not bool(v)
		if bool(layer.get("__hidden", false)) == hid:
			return
		layer["__hidden"] = hid
		if owner_spr != null and is_instance_valid(owner_spr):
			owner_spr.mark_atlas_dirty()
	func _wrap_frame(fr: Dictionary) -> AnimateFrameShim:
		var fs := AnimateFrameShim.new()
		fs.frame_dict = fr
		fs.atlas = atlas
		fs.owner_spr = owner_spr
		return fs
	func hx_get_frames() -> Array:
		var out: Array = []
		for fr in layer.get("FR", []):
			out.append(_wrap_frame(fr))
		return out
	func getFrame(idx = 0):
		var frs: Array = layer.get("FR", [])
		var i := int(HxApi.num(idx))
		return _wrap_frame(frs[i]) if i >= 0 and i < frs.size() else null
	func forEachFrame(fn = null) -> void:
		for fr in layer.get("FR", []):
			HxApi.call_any(fn, [_wrap_frame(fr)])

class AnimateElementShim extends Shim:
	var el_dict: Dictionary
	var owner_spr: FunkinSprite = null
	func hx_type_name() -> String:
		if el_dict.has("SI"): return "SymbolElement"
		if el_dict.has("ASI"): return "AtlasElement"
		return "Element"
	func hx_get_name() -> String:
		if el_dict.has("SI"): return str((el_dict["SI"] as Dictionary).get("SN", ""))
		if el_dict.has("ASI"): return str((el_dict["ASI"] as Dictionary).get("N", ""))
		return ""
	func hx_get_visible() -> bool: return not el_dict.get("__hidden", false)
	func hx_set_visible(v) -> void:
		var hid := not bool(v)
		if bool(el_dict.get("__hidden", false)) == hid:
			return
		el_dict["__hidden"] = hid
		if owner_spr != null and is_instance_valid(owner_spr):
			owner_spr.mark_atlas_dirty()
	func hx_get_matrix() -> ElementMatrixShim:
		var ms := ElementMatrixShim.new()
		ms.el_dict = el_dict
		ms.owner_spr = owner_spr
		return ms

class ElementMatrixShim extends Shim:
	var el_dict: Dictionary
	var owner_spr: FunkinSprite = null
	func hx_type_name() -> String: return "FlxMatrix"
	func _inner() -> Dictionary:
		if el_dict.has("ASI") and el_dict["ASI"] is Dictionary:
			return el_dict["ASI"]
		if el_dict.has("SI") and el_dict["SI"] is Dictionary:
			return el_dict["SI"]
		return el_dict
	func _get_comp(mx_idx: int, m3d_idx: int, m3d_key: String, def_val: float) -> float:
		var d := _inner()
		if d.has("MX") and d["MX"] is Array and (d["MX"] as Array).size() > mx_idx:
			return float(d["MX"][mx_idx])
		if d.has("M3D"):
			var m = d["M3D"]
			if m is Array and m.size() > m3d_idx:
				return float(m[m3d_idx])
			if m is Dictionary:
				return float(m.get(m3d_key, def_val))
		return def_val
	func _set_comp(mx_idx: int, m3d_idx: int, m3d_key: String, v) -> void:
		var fv := HxApi.num(v)
		var d := _inner()
		if d.has("MX") and d["MX"] is Array and (d["MX"] as Array).size() > mx_idx:
			d["MX"][mx_idx] = fv
		elif d.has("M3D"):
			var m = d["M3D"]
			if m is Array and m.size() > m3d_idx:
				m[m3d_idx] = fv
			elif m is Dictionary:
				m[m3d_key] = fv
			else:
				d["MX"] = [1.0, 0.0, 0.0, 1.0, 0.0, 0.0]
				d["MX"][mx_idx] = fv
		else:
			d["MX"] = [1.0, 0.0, 0.0, 1.0, 0.0, 0.0]
			d["MX"][mx_idx] = fv
		if owner_spr != null and is_instance_valid(owner_spr):
			owner_spr.mark_atlas_dirty()
	func hx_get_a() -> float: return _get_comp(0, 0, "m00", 1.0)
	func hx_set_a(v) -> void: _set_comp(0, 0, "m00", v)
	func hx_get_b() -> float: return _get_comp(1, 1, "m01", 0.0)
	func hx_set_b(v) -> void: _set_comp(1, 1, "m01", v)
	func hx_get_c() -> float: return _get_comp(2, 4, "m10", 0.0)
	func hx_set_c(v) -> void: _set_comp(2, 4, "m10", v)
	func hx_get_d() -> float: return _get_comp(3, 5, "m11", 1.0)
	func hx_set_d(v) -> void: _set_comp(3, 5, "m11", v)
	func hx_get_tx() -> float: return _get_comp(4, 12, "m30", 0.0)
	func hx_set_tx(v) -> void: _set_comp(4, 12, "m30", v)
	func hx_get_ty() -> float: return _get_comp(5, 13, "m31", 0.0)
	func hx_set_ty(v) -> void: _set_comp(5, 13, "m31", v)
	func translate(dx = 0.0, dy = 0.0) -> void:
		hx_set_tx(hx_get_tx() + HxApi.num(dx))
		hx_set_ty(hx_get_ty() + HxApi.num(dy))
	func identity() -> void:
		setTo(1.0, 0.0, 0.0, 1.0, 0.0, 0.0)
	func setTo(a = 1.0, b = 0.0, c = 0.0, d = 1.0, tx = 0.0, ty = 0.0) -> void:
		hx_set_a(a); hx_set_b(b); hx_set_c(c); hx_set_d(d); hx_set_tx(tx); hx_set_ty(ty)

class FlxSpriteElementShim extends Shim:
	var sprite_obj = null
	var spr: FunkinSprite = null
	var active := true
	var visible := true
	func hx_type_name() -> String: return "FlxSpriteElement"
	static func make(args: Array) -> FlxSpriteElementShim:
		var e := FlxSpriteElementShim.new()
		if args.size() > 0:
			e.sprite_obj = args[0]
			var n := HxShims.node_of(args[0])
			if n is FunkinSprite:
				e.spr = n as FunkinSprite
		return e
	func hx_get_sprite(): return sprite_obj

class AnimateElementsShim extends Shim:
	var frame_dict: Dictionary
	var atlas: AnimateAtlas = null
	var owner_spr: FunkinSprite = null
	func hx_type_name() -> String: return "Array"
	func _e_arr() -> Array:
		if not frame_dict.has("E"):
			frame_dict["E"] = []
		return frame_dict["E"] as Array
	func _f_arr() -> Array:
		if not frame_dict.has("__flx_els"):
			return []
		return frame_dict["__flx_els"] as Array
	func _wrap_native(d: Dictionary) -> AnimateElementShim:
		var es := AnimateElementShim.new()
		es.el_dict = d
		es.owner_spr = owner_spr
		return es
	func _wrap_flx(s: FunkinSprite) -> FlxSpriteElementShim:
		var fe := FlxSpriteElementShim.new()
		fe.spr = s
		fe.sprite_obj = SpriteShim.wrap(s)
		return fe
	func hx_get_length() -> int:
		return _e_arr().size() + _f_arr().size()
	func hx_m_get(k):
		var idx := int(HxApi.num(k, -1))
		var ea := _e_arr()
		if idx >= 0 and idx < ea.size():
			return _wrap_native(ea[idx]) if ea[idx] is Dictionary else ea[idx]
		var fi := idx - ea.size()
		var fa := _f_arr()
		if fi >= 0 and fi < fa.size():
			return _wrap_flx(fa[fi])
		return null
	func hx_iterator() -> Array:
		var out: Array = []
		for d in _e_arr():
			out.append(_wrap_native(d) if d is Dictionary else d)
		for s in _f_arr():
			out.append(_wrap_flx(s))
		return out
	func splice(pos = 0, cnt = 0) -> Array:
		var ea := _e_arr()
		var has_f := frame_dict.has("__flx_els")
		var fa: Array = frame_dict["__flx_els"] as Array if has_f else []
		var total := ea.size() + fa.size()
		var p := int(HxApi.num(pos))
		if p < 0: p = maxi(0, total + p)
		p = clampi(p, 0, total)
		var n := maxi(0, int(HxApi.num(cnt)))
		var removed: Array = []
		for _k in n:
			if p < ea.size():
				var d = ea[p]
				removed.append(_wrap_native(d) if d is Dictionary else d)
				ea.remove_at(p)
			elif has_f and (p - ea.size()) < fa.size():
				var fi := p - ea.size()
				removed.append(_wrap_flx(fa[fi]))
				fa.remove_at(fi)
			else:
				break
		if not removed.is_empty() and owner_spr != null and is_instance_valid(owner_spr):
			owner_spr.mark_atlas_dirty()
		return removed
	func remove(el = null) -> bool:
		if el is AnimateElementShim:
			var ea := _e_arr()
			var idx := ea.find((el as AnimateElementShim).el_dict)
			if idx >= 0:
				ea.remove_at(idx)
				if owner_spr != null and is_instance_valid(owner_spr): owner_spr.mark_atlas_dirty()
				return true
		elif el is FlxSpriteElementShim and frame_dict.has("__flx_els"):
			var fa: Array = frame_dict["__flx_els"] as Array
			var idx2 := fa.find((el as FlxSpriteElementShim).spr)
			if idx2 >= 0:
				fa.remove_at(idx2)
				if owner_spr != null and is_instance_valid(owner_spr): owner_spr.mark_atlas_dirty()
				return true
		return false

class AnimateFrameShim extends Shim:
	var frame_dict: Dictionary
	var atlas: AnimateAtlas
	var owner_spr: FunkinSprite
	func hx_type_name() -> String: return "AnimateFrame"
	func hx_get_elements() -> AnimateElementsShim:
		var els := AnimateElementsShim.new()
		els.frame_dict = frame_dict
		els.atlas = atlas
		els.owner_spr = owner_spr
		return els
	func forEachElement(fn = null) -> void:
		for el in hx_get_elements().hx_iterator():
			HxApi.call_any(fn, [el])
	func hx_m_remove(el = null) -> bool:
		return hx_get_elements().remove(el)
	func hx_m_add(el = null) -> void:
		var target_spr: FunkinSprite = null
		if el is FlxSpriteElementShim:
			target_spr = (el as FlxSpriteElementShim).spr
		else:
			var n := HxShims.node_of(el)
			if n is FunkinSprite:
				target_spr = n as FunkinSprite
		if target_spr == null or atlas == null:
			return
		atlas.attach_sprite_to_frame(frame_dict, target_spr)
		if owner_spr != null and is_instance_valid(owner_spr):
			if not owner_spr._attached_elements.has(target_spr):
				owner_spr._attached_elements.append(target_spr)
			var pair := [atlas, target_spr]
			if not owner_spr._injected_atlases.has(pair):
				owner_spr._injected_atlases.append(pair)
			owner_spr.mark_atlas_dirty()

## Runs a character script's getAtlasSettings().onSymbolCreate over every symbol of an atlas.
static func apply_atlas_settings(settings, atlas: AnimateAtlas) -> void:
	if not (settings is Dictionary) or atlas == null:
		return
	var cb = settings.get("onSymbolCreate", null)
	if cb == null:
		return
	if atlas.has_meta("hx_settings_applied"):
		return
	atlas.set_meta("hx_settings_applied", true)
	var all := {atlas.main_name: atlas.main_layers}
	for k in atlas.symbols.keys():
		all[k] = atlas.symbols[k]
	for k in all.keys():
		var sym := SymbolShim.new()
		sym.name = str(k)
		sym.timeline = TimelineShim.new()
		sym.timeline.layers_src = all[k]
		sym.timeline.atlas = atlas
		call_any(cb, [sym])

# ------------------------------------------------------------------ Subtitles (PlayState.subtitles)
class SubtitlesShim extends Shim:
	var ps: Node
	var cam_list: Array = []
	func hx_type_name() -> String: return "FlxSubtitles"
	func _sub() -> SongSubtitles:
		return ps.song_subtitles if (ps != null and is_instance_valid(ps) and "song_subtitles" in ps) else null
	func hx_get_visible() -> bool:
		var sb := _sub()
		return sb.get_script_visible() if sb else false
	func hx_set_visible(v) -> void:
		var sb := _sub()
		if sb: sb.set_script_visible(bool(v))
	func hx_get_alpha() -> float:
		var sb := _sub()
		return sb.modulate.a if sb else 1.0
	func hx_set_alpha(v) -> void:
		var sb := _sub()
		if sb: sb.modulate.a = clampf(HxApi.num(v, 1.0), 0.0, 1.0)
	func hx_get_zIndex() -> int:
		var sb := _sub()
		return sb.z_index if sb else 920
	func hx_set_zIndex(v) -> void:
		var sb := _sub()
		if sb: sb.z_index = int(HxApi.num(v, 920))
	func hx_get_x() -> float:
		var sb := _sub()
		return sb.position.x if sb else 0.0
	func hx_set_x(v) -> void:
		var sb := _sub()
		if sb: sb.position.x = HxApi.num(v)
	func hx_get_y() -> float:
		var sb := _sub()
		return sb.position.y if sb else 0.0
	func hx_set_y(v) -> void:
		var sb := _sub()
		if sb: sb.position.y = HxApi.num(v)
	func hx_get_cameras(): return cam_list
	func hx_set_cameras(v) -> void:
		cam_list = v if v is Array else []
		var sb := _sub()
		if sb == null: return
		var which := "hud"
		if cam_list.size() > 0 and cam_list[0] is CameraShim:
			which = cam_list[0].which
		# Kept on PlayState's own subtitles layer (always above camHUD/camCutscene); only remember the camera.
		sb.set_meta("hx_cam", which)
	func assignSubtitles(path_str = "", sound = null) -> void:
		var sb := _sub()
		if sb: sb.assign_subtitles(str(path_str), sound)
	func hx_get_assignedSound():
		var sb := _sub()
		return sb.assigned_sound if sb else null
	func hx_set_assignedSound(v) -> void:
		var sb := _sub()
		if sb: sb.set_assigned_sound(v)
	func setText(lines = null, clear_old = true) -> void:
		var sb := _sub()
		if sb: sb.set_text(lines, clear_old)
	func clear() -> void:
		var sb := _sub()
		if sb: sb.release_override()
	func hx_get_exists() -> bool: return _sub() != null
	func hx_get_alive() -> bool: return _sub() != null
	func hx_get_active() -> bool: return _sub() != null
	func kill() -> void:
		var sb := _sub()
		if sb: sb.set_script_visible(false)
	func revive() -> void:
		var sb := _sub()
		if sb: sb.set_script_visible(true)
	func hx_get_any(_n: String): return null
	func hx_call_any(_n: String, _args: Array): return null

# ------------------------------------------------------------------ FlxText
## new FlxText(x, y, fieldWidth, text, size, embeddedFont)
class TextShim extends SpriteShim:
	var t: HxTextSprite
	var _border_style := "NONE"
	var _border_color := Color.BLACK
	var _border_size := 1.0
	var _letter_spacing := 0.0
	static func make_text(args: Array) -> TextShim:
		var s := HxTextSprite.new()
		HxApi.track_node(s)
		var sh := TextShim.new()
		sh.spr = s
		sh.t = s
		sh.animation = AnimShim.new()
		sh.animation.owner = sh
		s.set_meta("hx_shim", sh)
		s.world_pos = Vector2(HxApi.arg(args, 0), HxApi.arg(args, 1))
		sh.hx_set_fieldWidth(HxApi.arg(args, 2))
		sh.hx_set_text(args[3] if args.size() > 3 and args[3] != null else "")
		sh.hx_set_size(HxApi.arg(args, 4, 8))
		return sh
	func hx_type_name() -> String: return "FlxText"
	func hx_get_text() -> String: return t.label.text if _ok() else ""
	func hx_set_text(v) -> void:
		if _ok(): t.label.text = HxInterp.to_str(v) if v != null else ""
	func hx_get_size() -> int: return t.label.get_theme_font_size("font_size") if _ok() else 8
	func hx_set_size(v) -> void:
		if _ok(): t.label.add_theme_font_size_override("font_size", maxi(1, int(HxApi.num(v, 8))))
	func hx_get_letterSpacing() -> float: return _letter_spacing
	func hx_set_letterSpacing(v) -> void: _letter_spacing = HxApi.num(v, 0.0)
	func hx_get_fieldWidth() -> float: return t.label.custom_minimum_size.x if _ok() else 0.0
	func hx_set_fieldWidth(v) -> void:
		if not _ok(): return
		var w := HxApi.num(v)
		t.label.custom_minimum_size.x = maxf(0.0, w)
		t.label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if w > 0 else TextServer.AUTOWRAP_OFF
		if w > 0: t.label.size.x = w
	func hx_get_wordWrap() -> bool: return (t.label.autowrap_mode != TextServer.AUTOWRAP_OFF) if _ok() else false
	func hx_set_wordWrap(v) -> void:
		if _ok() and not bool(v): t.label.autowrap_mode = TextServer.AUTOWRAP_OFF
	func hx_get_autoSize() -> bool: return (t.label.custom_minimum_size.x <= 0) if _ok() else true
	func hx_set_autoSize(_v) -> void: pass
	func hx_set_color(v) -> void:
		if not _ok(): return
		var c := HxApi.color_from(v)
		t.label.add_theme_color_override("font_color", c)
	func hx_get_color() -> int:
		if not _ok(): return 0xFFFFFFFF
		var c: Color = t.label.get_theme_color("font_color")
		return 0xFF000000 | (c.r8 << 16) | (c.g8 << 8) | c.b8
	func hx_get_font() -> String: return ""
	func hx_set_font(v) -> void:
		if _ok(): t.set_font_path(str(v))
	func hx_get_alignment() -> String:
		if not _ok(): return "left"
		return ["left", "center", "right", "justify"][t.label.horizontal_alignment] if t.label.horizontal_alignment < 4 else "left"
	func hx_set_alignment(v) -> void:
		if not _ok(): return
		var a := str(v).to_lower()
		if a.contains("center"): t.label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		elif a.contains("right"): t.label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		elif a.contains("justify") or a.contains("fill"): t.label.horizontal_alignment = HORIZONTAL_ALIGNMENT_FILL
		else: t.label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	func hx_get_borderSize() -> float: return _border_size
	func hx_set_borderSize(v) -> void:
		_border_size = HxApi.num(v, 1.0)
		_apply_border()
	func hx_get_borderColor() -> int: return 0xFF000000
	func hx_set_borderColor(v) -> void:
		_border_color = HxApi.color_from(v)
		_apply_border()
	func hx_get_borderStyle(): return _border_style
	func hx_set_borderStyle(v) -> void:
		_border_style = str(v).get_slice(".", str(v).get_slice_count(".") - 1).to_upper()
		_apply_border()
	func _apply_border() -> void:
		if not _ok(): return
		var on := _border_style != "NONE" and _border_style != "" and _border_style != "NULL"
		t.label.add_theme_constant_override("outline_size", int(_border_size * 2.0) if on else 0)
		t.label.add_theme_color_override("font_outline_color", _border_color)
		if _border_style == "SHADOW":
			t.label.add_theme_constant_override("outline_size", 0)
			t.label.add_theme_color_override("font_shadow_color", _border_color)
			t.label.add_theme_constant_override("shadow_offset_x", int(_border_size))
			t.label.add_theme_constant_override("shadow_offset_y", int(_border_size))
	## setFormat(font, size, color, alignment, borderStyle, borderColor, embedded)
	func setFormat(font = null, size = 8, color = 0xFFFFFFFF, alignment = null, border_style = null, border_color = 0, _e = true):
		if font != null: hx_set_font(font)
		hx_set_size(size)
		hx_set_color(color)
		if alignment != null: hx_set_alignment(alignment)
		if border_style != null:
			_border_color = HxApi.color_from(border_color if border_color != null else 0xFF000000)
			hx_set_borderStyle(border_style)
		return self
	func setBorderStyle(style = null, color = 0, size = 1.0, _q = 1.0):
		_border_color = HxApi.color_from(color)
		_border_size = HxApi.num(size, 1.0)
		hx_set_borderStyle(style)
		return self
	func updateHitbox() -> void:
		if not _ok(): return
		var fsz := spr.frame_size()
		spr.offset = -0.5 * (fsz * spr.scale.abs() - fsz)
		centerOrigin()
		t._sync_label_pivot()
	func centerOffsets(adjust_position = false) -> void:
		if not _ok(): return
		var fsz := spr.frame_size()
		spr.offset = (fsz - spr.get_size()) * 0.5
		if bool(adjust_position):
			spr.world_pos += spr.offset
		t._sync_label_pivot()
	func applyMarkup(text = "", _rules = null):
		hx_set_text(text)
		return self
	func hx_get_textField(): return self


# ------------------------------------------------------------------ note kinds
## Host of a scripted NoteKind: new NoteKind(noteKind, description, ?noteStyleId, ?params, ?noanim, ?suffix)
class NoteKindHost extends Shim:
	var inst = null
	var noteKind := ""
	var description := ""
	var noteStyleId = null
	var params: Array = []
	var noanim := false
	var suffix := ""
	var scoreable := true
	func hx_type_name() -> String: return "NoteKind"
	func hx_super_new(a: Array) -> void:
		noteKind = str(a[0]) if a.size() > 0 and a[0] != null else ""
		description = str(a[1]) if a.size() > 1 and a[1] != null else ""
		noteStyleId = a[2] if a.size() > 2 else null
		params = a[3] if a.size() > 3 and a[3] is Array else []
		noanim = bool(a[4]) if a.size() > 4 and a[4] != null else false
		suffix = str(a[5]) if a.size() > 5 and a[5] != null else ""
	func toString() -> String: return noteKind
	func hx_call_any(_n: String, _a: Array): return null


## PlayState.healthBar (FlxBar): the fill drawn inside healthBarBG.
class HealthBarShim extends Shim:
	var ps
	var _scale: HxShims.VecShim
	static func make(p) -> HealthBarShim:
		if p.has_meta("hx_hb"):
			return p.get_meta("hx_hb")
		var h := HealthBarShim.new()
		h.ps = p
		p.set_meta("hx_hb", h)
		return h
	func hx_type_name() -> String: return "FlxBar"
	func _bg() -> FunkinSprite: return ps.health_bar_bg
	func hx_get_x() -> float: return _bg().position.x + 4.0
	func hx_set_x(v) -> void: _bg().position.x = HxApi.num(v) - 4.0
	func hx_get_y() -> float: return _bg().position.y + 4.0
	func hx_set_y(v) -> void: _bg().position.y = HxApi.num(v) - 4.0
	func hx_get_width() -> float: return (_bg().frame_size().x - 8.0) * ps.hb_fill_scale.x
	func hx_get_height() -> float: return (_bg().frame_size().y - 8.0) * ps.hb_fill_scale.y
	func hx_get_visible() -> bool: return ps.health_bar_fill.visible
	func hx_set_visible(v) -> void: ps.health_bar_fill.visible = bool(v)
	func hx_get_alpha() -> float: return ps.health_bar_fill.modulate.a
	func hx_set_alpha(v) -> void: ps.health_bar_fill.modulate.a = HxApi.num(v, 1.0)
	func hx_get_zIndex() -> int: return ps.health_bar_fill.z_index
	func hx_set_zIndex(v) -> void: ps.health_bar_fill.z_index = int(HxApi.num(v))
	func hx_get_scale():
		if _scale == null:
			_scale = HxShims.VecShim.bind(ps, "hb_fill_scale")
		return _scale
	func createFilledBar(left = 0xFFFF0000, right = 0xFF66FF33, _show_border = false, _border = 0) -> void:
		ps.hb_colors = [HxApi.color_from(left), HxApi.color_from(right)]
		ps.health_bar_fill.queue_redraw()
	func updateBar() -> void: ps.health_bar_fill.queue_redraw()
	func hx_get_any(_k: String): return null
	func hx_set_any(_k: String, _v) -> void: pass
	func hx_call_any(_k: String, _a: Array): return null


## funkin.graphics.FunkinCamera used as an extra game camera (X-Pansion CameraPanel):
## a rectangle on screen (x/y/width/height) that redraws the stage with its own scroll and zoom.
class PanelCameraShim extends CameraShim:
	var px := 0.0
	var py := 0.0
	var pw := 0.0
	var ph := 0.0
	var pzoom := 1.0
	var pscroll := Vector2.ZERO
	var follow_target = null
	var pvisible := true
	var palpha := 1.0
	var pbg := 0xFF000000
	var cam_id := ""
	static func make(a: Array) -> PanelCameraShim:
		var c := PanelCameraShim.new("panel")
		c.cam_id = str(a[0]) if a.size() > 0 and a[0] != null else ""
		c.px = HxApi.arg(a, 1)
		c.py = HxApi.arg(a, 2)
		var z := HxApi.arg(a, 5, 0.0)
		if z == 0.0: z = 1.0
		c.pzoom = z
		var vs: Vector2 = HxApi.tree().root.get_visible_rect().size
		var w := HxApi.arg(a, 3, 0.0)
		var h := HxApi.arg(a, 4, 0.0)
		if w <= 0.0: w = ceilf(vs.x / z)
		if h <= 0.0: h = ceilf(vs.y / z)
		c.pw = w
		c.ph = h
		return c
	func hx_type_name() -> String: return "FunkinCamera"
	func hx_get_x() -> float: return px
	func hx_set_x(v) -> void: px = HxApi.num(v)
	func hx_get_y() -> float: return py
	func hx_set_y(v) -> void: py = HxApi.num(v)
	func hx_get_width() -> int: return int(pw)
	func hx_set_width(v) -> void: pw = HxApi.num(v, pw)
	func hx_get_height() -> int: return int(ph)
	func hx_set_height(v) -> void: ph = HxApi.num(v, ph)
	func hx_get_zoom() -> float: return pzoom
	func hx_set_zoom(v) -> void: pzoom = HxApi.num(v, 1.0)
	func hx_get_visible() -> bool: return pvisible
	func hx_set_visible(v) -> void: pvisible = bool(v)
	func hx_get_alpha() -> float: return palpha
	func hx_set_alpha(v) -> void: palpha = clampf(HxApi.num(v, 1.0), 0.0, 1.0)
	func hx_get_bgColor() -> int: return pbg
	func hx_set_bgColor(v) -> void: pbg = int(HxApi.num(v))
	var style: String = "LOCKON"
	var followLerp := 1.0
	var followActive := true
	var deadzone = null
	var targetOffset = HxShims.VecShim.local(0.0, 0.0)
	var _scroll_target := Vector2.ZERO
	var pangle := 0.0

	func hx_get_angle() -> float: return pangle
	func hx_set_angle(v) -> void: pangle = HxApi.num(v)
	func hx_get_scroll(): return HxShims.VecShim.bind(self, "pscroll")
	func hx_set_scroll(v) -> void:
		if v != null:
			pscroll = Vector2(HxApi.num(HxApi.read_any(v, "x")), HxApi.num(HxApi.read_any(v, "y")))

	func hx_get_viewWidth() -> float: return pw / (pzoom if pzoom != 0.0 else 1.0)
	func hx_get_viewHeight() -> float: return ph / (pzoom if pzoom != 0.0 else 1.0)

	static func _n(obj, name: String) -> float:
		if obj == null: return 0.0
		if typeof(obj) == TYPE_OBJECT and not is_instance_valid(obj): return 0.0
		return HxApi.num(HxApi.read_any(obj, name))

	func _screen_size() -> Vector2:
		var ws := Vector2(pw, ph)
		if pzoom != 0.0:
			return ws / pzoom
		return ws

	func follow(target = null, follow_style = null, lerp = 1.0) -> void:
		follow_target = target
		style = "LOCKON" if follow_style == null else str(follow_style).get_slice(".", 1 if str(follow_style).contains(".") else 0)
		followLerp = HxApi.num(lerp, 1.0)
		deadzone = null
		match style:
			"PLATFORMER":
				var w := pw / 8.0
				var h := ph / 3.0
				deadzone = HxShims.FlxRectClass.make((pw - w) / 2.0, (ph - h) / 2.0 - h * 0.25, w, h)
			"TOPDOWN":
				var helper := maxf(pw, ph) / 4.0
				deadzone = HxShims.FlxRectClass.make((pw - helper) / 2.0, (ph - helper) / 2.0, helper, helper)
			"TOPDOWN_TIGHT":
				var helper := maxf(pw, ph) / 4.0 / 2.0
				deadzone = HxShims.FlxRectClass.make((pw - helper) / 2.0, (ph - helper) / 2.0, helper, helper)
			"SCREEN_BY_SCREEN":
				deadzone = HxShims.FlxRectClass.make(0.0, 0.0, pw, ph)
			"NO_DEAD_ZONE":
				deadzone = null
			_:
				style = "LOCKON"
				var w := _n(target, "width")
				var h := _n(target, "height")
				deadzone = HxShims.FlxRectClass.make((pw - w) / 2.0, (ph - h) / 2.0 - h * 0.25, w, h)

	func hx_get_target(): return follow_target
	func hx_set_target(v) -> void:
		if follow_target == null and v != null and deadzone == null and style == "LOCKON":
			follow(v, style, followLerp)
		else:
			follow_target = v

	func _update_follow_target() -> bool:
		var t = follow_target
		if t == null: return false
		if typeof(t) == TYPE_OBJECT and not is_instance_valid(t): return false
		var tw := _n(t, "width")
		var th := _n(t, "height")
		var p := Vector2(_n(t, "x"), _n(t, "y")) + Vector2(_n(targetOffset, "x"), _n(targetOffset, "y"))
		if style == "LOCKON":
			# Centre this camera's own view on the target (Flixel LOCKON).
			_scroll_target = p + Vector2(tw * 0.5, th * 0.75) - Vector2(pw, ph) * 0.5
		elif deadzone == null:
			_scroll_target = p + Vector2(tw, th) * 0.5 - Vector2(pw, ph) * 0.5
		elif style == "SCREEN_BY_SCREEN":
			var view := _screen_size()
			var margin := (Vector2(pw, ph) - view) * 0.5
			var left := pscroll + margin
			var right := left + view
			if p.x >= right.x:
				_scroll_target.x += view.x
			elif p.x + tw < left.x:
				_scroll_target.x -= view.x
			if p.y >= right.y:
				_scroll_target.y += view.y
			elif p.y + th < left.y:
				_scroll_target.y -= view.y
		else:
			var dz := Vector2(_n(deadzone, "x"), _n(deadzone, "y"))
			var ds := Vector2(_n(deadzone, "width"), _n(deadzone, "height"))
			for axis in 2:
				var low: float = p[axis] - dz[axis]
				if _scroll_target[axis] > low:
					_scroll_target[axis] = low
				var high: float = p[axis] + (tw if axis == 0 else th) - dz[axis] - ds[axis]
				if _scroll_target[axis] < high:
					_scroll_target[axis] = high
		return true

	func update_follow(delta: float) -> void:
		if follow_target == null or not followActive:
			return
		if not _update_follow_target():
			return
		if followLerp >= 1.0:
			pscroll = _scroll_target
		elif followLerp > 0.0:
			var adjusted := 1.0 - pow(1.0 - followLerp, delta * 60.0)
			pscroll += (_scroll_target - pscroll) * adjusted

	func snapToTarget() -> void:
		if _update_follow_target():
			pscroll = _scroll_target

	func focusOn(point = null) -> void:
		if point != null:
			pscroll = Vector2(_n(point, "x"), _n(point, "y")) - Vector2(pw, ph) * 0.5
			_scroll_target = pscroll

	func setPosition(nx = 0.0, ny = 0.0) -> void:
		px = HxApi.num(nx)
		py = HxApi.num(ny)

	func setSize(nw = 0.0, nh = 0.0) -> void:
		pw = HxApi.num(nw, pw)
		ph = HxApi.num(nh, ph)

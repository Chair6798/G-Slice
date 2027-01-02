class_name HxShims
extends RefCounted
## Round 8 shims: script-class hosts (FunkinSprite/FlxTypedSpriteGroup/FlxRuntimeShader subclasses),
## FlxPoint vectors, sounds, sequences, shaders and the V-Slice helper classes used by weeks 3-7 / weekend 1.

const Shim := HxApi.Shim

static func install() -> void:
	var G := HxBridge
	G.register_global("FlxPoint", FlxPointClass.new())
	G.register_global("FlxAngle", FlxAngleShim.new())
	G.register_global("FlxMath", FlxMathShim.new())
	G.register_global("MathUtil", MathUtilShim.new())
	G.register_global("FlxSort", FlxSortShim.new())
	G.register_global("PlayStatePlaylist", PlaylistShim.new())
	G.register_global("Preferences", PreferencesShim.new())
	G.register_global("GameOverSubState", GameOverShim.new())
	G.register_global("PauseSubState", PauseShim.new())
	G.register_global("VideoCutscene", VideoCutsceneShim.new())
	G.register_global("Countdown", CountdownShim.new())
	G.register_global("RetroCameraFade", RetroCameraFadeShim.new())
	G.register_global("FlxFlicker", FlxFlickerShim.new())
	G.register_global("FlxTweenUtil", QuietShim.new("FlxTweenUtil"))
	G.register_global("FunkinSprite", FunkinSpriteStatics.new())
	for sn in ["ScriptedFunkinSprite", "ScriptedFlxAtlasSprite", "ScriptedFlxSpriteGroup", "ScriptedBopper", "ScriptedStageProp", "ScriptedFlxSprite", "ScriptedFunkinAnimate", "ScriptedFlxRuntimeShader"]:
		G.register_global(sn, ScriptedInitShim.new(sn))
	var strum := QuietShim.new("Strumline")
	strum.props = {"KEY_COUNT": 4, "STRUMLINE_SIZE": 104, "NOTE_SPACING": 112, "INITIAL_OFFSET": -0.275 * 104, "STRUMLINE_Y_OFFSET": 24}
	G.register_global("Strumline", strum)
	for type_name in ["String", "Int", "Float", "Bool", "Array", "FlxSprite", "StageProp", "BaseCharacter", "Bopper", "FlxAtlasSprite", "FlxSpriteElement", "MusicBeatState", "FreeplayState", "StoryMenuState", "MainMenuState", "TitleState", "OptionsState", "PreferencesMenu", "OptionsMenu", "ResultState", "CreditsState", "StickerSubState", "MusicBeatSubState", "CharSelectSubState", "LatencyState"]:
		G.register_global(type_name, QuietShim.new(type_name))  # class names used as values (recycle / Std.isOfType)  # class used as a value (group.recycle(FlxSprite, ...))
	G.register_global("PageName", {"Options": "options", "Preferences": "preferences", "Controls": "controls", "Colors": "colors", "Latency": "latency", "OPTIONS": "options", "PREFERENCES": "preferences", "CONTROLS": "controls", "COLORS": "colors", "LATENCY": "latency"})
	G.register_global("FlxTimer", FlxTimerStatics.new())
	G.register_global("WiggleEffectType", EnumShim.new("WiggleEffectType", ["DREAMY", "WAVY", "HEAT_WAVE_HORIZONTAL", "HEAT_WAVE_VERTICAL", "FLAG"]))
	G.register_global("FlxTextAlign", EnumShim.new("FlxTextAlign", ["LEFT", "CENTER", "RIGHT", "JUSTIFY"]))
	G.register_global("FlxTextBorderStyle", EnumShim.new("FlxTextBorderStyle", ["NONE", "SHADOW", "OUTLINE", "OUTLINE_FAST"]))
	G.register_class("FlxTweenManager", func(_a): return TweenManagerShim.new())
	G.register_class("FlxTimerManager", func(_a): return QuietShim.new("FlxTimerManager"))
	G.register_global("CutsceneType", EnumShim.new("CutsceneType", ["STARTING", "MIDSONG", "ENDING"]))
	G.register_global("CharacterType", EnumShim.new("CharacterType", ["BF", "DAD", "GF", "OTHER"]))
	G.register_global("BlendMode", QuietShim.new("BlendMode").with({"ADD": 0, "ALPHA": 1, "DARKEN": 2, "DIFFERENCE": 3, "ERASE": 4, "HARDLIGHT": 5, "INVERT": 6, "LAYER": 7, "LIGHTEN": 8, "MULTIPLY": 9, "NORMAL": 10, "OVERLAY": 11, "SCREEN": 12, "SHADER": 13, "SUBTRACT": 14}))
	G.register_global("Assets", AssetsShim.new())
	G.register_global("ControlsHandler", QuietShim.new("ControlsHandler"))
	G.register_global("FullScreenScaleMode", FullScreenScaleModeShim.new())
	G.register_class("Conductor", func(_a): return CustomConductorShim.new())
	G.register_global("IntervalShake", IntervalShakeShim.new())
	G.register_global("TouchUtil", TouchUtilShim.new())
	G.register_global("SwipeUtil", QuietShim.new("SwipeUtil").with({"swipeLeft": false, "swipeRight": false, "swipeUp": false, "swipeDown": false}))
	G.register_global("GRhythmUtil", GRhythmUtilShim.new())
	G.register_global("Scoring", ScoringShim.new())
	G.register_global("FlxKey", FlxKeyShim.new())
	G.register_global("InputUtil", InputUtilShim.new())
	G.register_global("PolymodHandler", PolymodHandlerShim.new())
	G.register_global("FlxAnimationUtil", FlxAnimationUtilShim.new())
	var app_win := LimeWindowShim.new()
	G.register_global("Application", QuietShim.new("Application").with({"current": QuietShim.new("ApplicationInstance").with({"window": app_win})}))
	G.register_global("PlayerSettings", PlayerSettingsShim.new())
	G.register_global("ReflectUtil", ReflectUtilShim.new())
	G.register_global("Reflect", ReflectUtilShim.new())
	G.register_global("Json", JsonShim.new())
	G.register_global("NoteStyleRegistry", NoteStyleRegistryShim.new())
	var credits := QuietShim.new("CreditsDataHandler")
	credits.props = {"CREDITS_DATA": QuietShim.new("CreditsData").with({"entries": []})}
	G.register_global("CreditsDataHandler", credits)
	G.register_global("ModuleHandler", ModuleHandlerShim.new())
	# lime / openfl window helpers (MCM Reboot window title / icon / resize events)
	G.register_global("Image", LimeImageClass.new())
	G.register_global("System", SystemShim.new())
	for st in ["ScriptedMusicBeatSubState", "ScriptedFlxSubState", "ScriptedMusicBeatState", "ScriptedFlxState"]:
		var stn: String = st
		G.register_global(stn, ScriptedInitShim.new(stn))
	for sc in ["FreeplayState", "OptionsState", "MainMenuState", "StoryMenuState", "TitleState"]:
		var scn: String = sc
		G.register_class(scn, func(_a): return StateCtorShim.new(scn))
	G.register_global("ModStore", ModStoreShim.new())
	G.register_class("FlxSave", func(_a): return FlxSaveShim.new())
	var tallies := QuietShim.new("Tallies").with({"totalNotes": 0, "totalNotesHit": 0, "sick": 0, "good": 0, "bad": 0, "shit": 0, "missed": 0, "combo": 0, "maxCombo": 0, "score": 0})
	G.register_global("Highscore", QuietShim.new("Highscore").with({"tallies": tallies, "talliesLevel": tallies}))
	G.register_global("FlxRect", FlxRectClass.new())
	G.register_class("FlxRect", func(a): return FlxRectClass.make(HxApi.arg(a, 0), HxApi.arg(a, 1), HxApi.arg(a, 2), HxApi.arg(a, 3)))
	G.register_global("NeneState", QuietShim.new("NeneState").with({"DEFAULT": 0, "PRE_RAISE": 1, "RAISE": 2, "READY": 3, "LOWER": 4, "HAIR_BLOWING": 5, "HAIR_BLOWING_RAISE": 6, "HAIR_BLOWING_LOWER": 7}))
	G.register_global("FlxBarFillDirection", QuietShim.new("FlxBarFillDirection").with({"LEFT_TO_RIGHT": 0, "RIGHT_TO_LEFT": 1, "TOP_TO_BOTTOM": 2, "BOTTOM_TO_TOP": 3, "HORIZONTAL_INSIDE_OUT": 4, "HORIZONTAL_OUTSIDE_IN": 5, "VERTICAL_INSIDE_OUT": 6, "VERTICAL_OUTSIDE_IN": 7}))
	G.register_global("DataAssets", DataAssetsShim.new())
	G.register_global("LevelRegistry", LevelRegistryShim.new())
	G.register_global("LevelProp", LevelPropStatics.new())
	G.register_global("PlayerRegistry", PlayerRegistryShim.new())
	G.register_global("SortUtil", SortUtilShim.new())
	G.register_global("LoadingState", LoadingStateShim.new())
	G.register_global("FunkinAction", FunkinActionShim.new())
	G.register_class("List", func(_a): return HxListShim.new())
	G.register_class("FlxObject", func(a): return FlxObjectShim.make(a))
	G.register_class("FlxBar", func(a): return FlxBarShim.make_bar(a))
	G.register_class("FunkinTypeText", func(a): return TypeTextShim.make_type_text(a))
	G.register_class("FlxTypeText", func(a): return TypeTextShim.make_type_text(a))
	G.register_class("IntervalShake", func(_a): return IntervalShakeShim.new())
	G.register_class("PreferencesMenu", func(_a): return PreferencesMenuShim.new(null))
	G.register_class("Timeline", func(a):
		var t := HxApi.AnimateNewTimeline.new()
		if a.size() > 1: t.parent = a[1]
		if a.size() > 2 and a[2] != null: t.name = str(a[2])
		t._bounds = HxShims.FlxRectClass.make(0, 0, 0, 0)
		return t)
	G.register_class("Layer", func(_a): return HxApi.AnimateNewLayer.new())
	G.register_class("Frame", func(_a): return HxApi.AnimateNewFrame.new())
	G.register_class("AtlasInstance", func(_a): return HxApi.AnimateNewInstance.new())
	G.register_class("FlxMatrix", func(a): return HxApi.AnimateMatrixShim.from_args(a))
	G.register_class("RenderTexture", func(a):
		var rt := HxApi.AnimateRenderTexture.new()
		rt.init(HxApi.arg(a, 0, 1), HxApi.arg(a, 1, 1))
		return rt)
	G.register_global("IntTools", HxApi.IntToolsShim.new())
	G.register_global("SongRegistry", SongRegistryShim.new())
	G.register_global("StageRegistry", StageRegistryShim.new())
	G.register_class("FlxPoint", func(a): return VecShim.local(HxApi.arg(a, 0), HxApi.arg(a, 1)))
	G.register_class("Sequence", func(a): return SequenceShim.create(a[0] if a.size() > 0 else [], a[1] if a.size() > 1 else true))
	G.register_class("SongSequence", func(a): return SongSequenceShim.create(a[0] if a.size() > 0 else [], a[1] if a.size() > 1 else 1.0, a[2] if a.size() > 2 else true))
	G.register_class("FlxTiledSprite", func(a): return HxShims.make_tiled(a))
	G.register_class("WiggleEffectRuntime", func(a): return ShaderShim.wiggle(a))
	G.register_class("FlxTypedSpriteGroup", func(a): return HxShims.make_host("FlxTypedSpriteGroup", a))
	G.register_class("FlxSpriteGroup", func(a): return HxShims.make_host("FlxTypedSpriteGroup", a))
	G.register_class("FlxGroup", func(a): return HxShims.make_host("FlxGroup", a))
	G.register_class("FlxTypedGroup", func(a): return HxShims.make_host("FlxTypedGroup", a))
	G.register_global("FlxTweenType", QuietShim.new("FlxTweenType").with({"PERSIST": 1, "LOOPING": 2, "PINGPONG": 4, "ONESHOT": 8, "BACKWARD": 16}))
	G.register_class("FlxAtlasSprite", func(a): return HxShims.make_host("FlxAtlasSprite", a))
	G.register_class("Bopper", func(a): return HxShims.make_host("Bopper", a))
	G.register_class("FlxSpriteElement", func(a): return HxApi.FlxSpriteElementShim.make(a))
	G.register_class("FlxRuntimeShader", func(a):
		var rs := ShaderShim.stub("FlxRuntimeShader")
		rs.hx_super_new(a)
		return rs)
	for stub in ["OverlayBlend", "RuntimeRainShader", "DropShadowShader", "BlurFilter", "DropShadowFilter", "Grayscale", "AdjustColorShader", "BlendModeEffect"]:
		var nm: String = stub
		G.register_class(nm, func(_a): return ShaderShim.stub(nm))
	G.register_class("ShaderFilter", func(a):
		var f := ShaderShim.stub("ShaderFilter")
		f.filter_shader = HxShims.unwrap(a[0]) if a.size() > 0 else null
		return f)
	G.register_class("ABotVis", func(a): return ABotVisShim.create(a[0] if a.size() > 0 else null, bool(a[1]) if a.size() > 1 else false))
	G.register_class("SpectralAnalyzer", func(a): return SpectralAnalyzer.new(a[0] if a.size() > 0 else null, int(HxApi.arg(a, 1, 7)), HxApi.arg(a, 2, 0.01), int(HxApi.arg(a, 3, 30))))
	for stub in ["FunkTrail", "FlxTrail"]:
		var nm2: String = stub
		G.register_class(nm2, func(_a): return QuietShim.new(nm2))

# ------------------------------------------------------------------ helpers
static func unwrap(o):
	if o is HxInterp.HxInstance and o.host != null:
		return o.host
	return o

static func node_of(o) -> Node:
	o = unwrap(o)
	if o is HxApi.SpriteShim:
		return o.spr
	if o is GroupShim:
		return o.node
	if o is Node:
		return o
	return null

static func ps() -> Node:
	var p = HxApi.play_state
	return p if p != null and is_instance_valid(p) else null

static func owner_node() -> Node:
	var p := ps()
	return p if p else HxApi.tree().root

## Native host for a script class, chosen from the native base class at the root of its chain.
static func make_host(base: String, args: Array) -> Object:
	match base:
		"FunkinSprite", "FlxSprite", "FlxAtlasSprite", "FlxAnimate", "FunkinAnimate", "Bopper":
			var n := HxSpriteNode.new()
			HxApi.track_node(n)
			n.script_hitbox = true
			n.script_hitbox_scale = Vector2.ONE
			var sh: HxApi.SpriteShim = HxApi.SpriteShim.wrap(n)
			sh.atlas_mode = base != "FunkinSprite" and base != "FlxSprite" and base != "Bopper"
			if base == "Bopper":
				if args.size() > 0: sh.danceEvery = HxApi.num(args[0], 1.0)
			else:
				sh.hx_super_new(args)
			return sh
		"FlxTypedSpriteGroup", "FlxSpriteGroup", "FlxTypedGroup", "FlxGroup":
			var g := GroupShim.new()
			g.hx_super_new(args)
			return g
		"FlxRuntimeShader", "FlxShader", "FlxGraphicsShader":
			return ShaderShim.new()
		"MusicBeatSubState", "ScriptedMusicBeatSubState", "FlxSubState", "ScriptedFlxSubState", "PauseSubState":
			return SubStateHost.new()
		"Strumline":
			return QuietShim.new(base).with({"onNoteIncoming": SignalShim.new(), "strumlineNotes": GroupShim.new(), "notes": GroupShim.new(), "holdNotes": GroupShim.new()})
	return QuietShim.new(base)

static func make_tiled(a: Array):
	var n := HxSpriteNode.new()
	HxApi.track_node(n)
	var sh: HxApi.SpriteShim = HxApi.SpriteShim.wrap(n)
	n.load_image(str(a[0]) if a.size() > 0 else "")
	n.tile_size = Vector2(HxApi.arg(a, 1, 1280), HxApi.arg(a, 2, 720))
	return sh

# ------------------------------------------------------------------ vectors (FlxPoint / scale / scrollFactor / offset / velocity)
class VecShim extends Shim:
	var node: Object = null
	var prop := ""
	var lx := 0.0
	var ly := 0.0
	static func bind(n: Object, p: String) -> VecShim:
		var v := VecShim.new()
		v.node = n
		v.prop = p
		return v
	static func local(x := 0.0, y := 0.0) -> VecShim:
		var v := VecShim.new()
		v.lx = x
		v.ly = y
		return v
	func hx_type_name() -> String: return "FlxPoint"
	func _v() -> Vector2:
		if node != null and is_instance_valid(node): return node.get(prop)
		return Vector2(lx, ly)
	func _w(v: Vector2) -> void:
		if node != null and is_instance_valid(node):
			node.set(prop, v)
		else:
			lx = v.x
			ly = v.y
	func hx_get_x() -> float: return _v().x
	func hx_set_x(v) -> void:
		var c := _v()
		c.x = HxApi.num(v)
		_w(c)
	func hx_get_y() -> float: return _v().y
	func hx_set_y(v) -> void:
		var c := _v()
		c.y = HxApi.num(v)
		_w(c)
	func hx_m_set(x = null, y = null):
		var fx := HxApi.num(x, 0.0)
		_w(Vector2(fx, HxApi.num(y, fx) if y != null else fx))
		return self
	func hx_m_add(x = 0.0, y = 0.0):
		_w(_v() + Vector2(HxApi.num(x), HxApi.num(y)))
		return self
	func subtract(x = 0.0, y = 0.0):
		_w(_v() - Vector2(HxApi.num(x), HxApi.num(y)))
		return self
	func scale(k = 1.0, k2 = null):
		var a := HxApi.num(k, 1.0)
		_w(_v() * Vector2(a, HxApi.num(k2, a) if k2 != null else a))
		return self
	func copyFrom(p = null):
		if p != null: _w(Vector2(HxApi.num(HxApi.read_any(p, "x")), HxApi.num(HxApi.read_any(p, "y"))))
		return self
	func clone(): return VecShim.local(_v().x, _v().y)
	func setPosition(x = 0.0, y = 0.0): return hx_m_set(x, y)
	func put() -> void: pass
	func putWeak() -> void: pass
	func hx_get_length() -> float: return _v().length()
	func toString() -> String: return "(x: %s | y: %s)" % [_v().x, _v().y]

class FlxPointClass extends Shim:
	func hx_type_name() -> String: return "FlxPoint"
	func hx_m_get(x = 0.0, y = 0.0): return VecShim.local(HxApi.num(x), HxApi.num(y))
	func weak(x = 0.0, y = 0.0): return VecShim.local(HxApi.num(x), HxApi.num(y))

# ------------------------------------------------------------------ groups (FlxTypedSpriteGroup)
class GroupShim extends Shim:
	var node: HxGroupNode
	var members: Array = []
	var max_size := 0
	var gx := 0.0
	var gy := 0.0
	func _init() -> void:
		node = HxGroupNode.new()
		HxApi.track_node(node)
		node.shim = self
	func hx_type_name() -> String: return "FlxTypedSpriteGroup"
	func hx_bind_script(inst) -> void: node.hx_inst = inst
	func hx_super_new(args: Array) -> void:
		gx = HxApi.arg(args, 0)
		gy = HxApi.arg(args, 1)
		max_size = int(HxApi.arg(args, 2))
	func hx_get_group(): return self
	func hx_get_members(): return members
	func hx_get_length() -> int: return members.size()
	func hx_get_x() -> float: return gx
	func hx_set_x(v) -> void:
		var nx := HxApi.num(v)
		var dx := nx - gx
		gx = nx
		if dx != 0.0:
			for m in members:
				var n := HxShims.node_of(m)
				if n is FunkinSprite and n.get_parent() == node:
					n.world_pos.x += dx
					n.position.x = n.world_pos.x
	func hx_get_y() -> float: return gy
	func hx_set_y(v) -> void:
		var ny := HxApi.num(v)
		var dy := ny - gy
		gy = ny
		if dy != 0.0:
			for m in members:
				var n := HxShims.node_of(m)
				if n is FunkinSprite and n.get_parent() == node:
					n.world_pos.y += dy
					n.position.y = n.world_pos.y
	var _cam_list: Array = []
	func hx_get_cameras() -> Array: return _cam_list
	func hx_set_cameras(v) -> void:
		_cam_list = v if v is Array else ([v] if v != null else [])
		for m in members:
			if m is HxApi.SpriteShim: m.hx_set_cameras(_cam_list)
			elif m is GroupShim: m.hx_set_cameras(_cam_list)
		var which := "game"
		if _cam_list.size() > 0 and _cam_list[0] is HxApi.CameraShim:
			which = _cam_list[0].which
		node.set_meta("hx_cam", which)
		var p = HxApi.play_state
		if p and is_instance_valid(p) and node.is_inside_tree():
			p.hx_place_object(node)
	func hx_get_zIndex() -> int:
		# Stage.add() after the stage was sorted may raise the draw z (see HxApi.StageHost.hx_m_add).
		if node.has_meta("hx_zindex"): return int(node.get_meta("hx_zindex"))
		return node.z_index
	func hx_set_zIndex(v) -> void:
		if node.has_meta("hx_zindex"): node.remove_meta("hx_zindex")
		node.z_index = clampi(int(HxApi.num(v)), -4096, 4096)
	func hx_get_visible() -> bool: return node.visible
	func hx_set_visible(v) -> void: node.visible = bool(v)
	func hx_get_alpha() -> float: return node.modulate.a
	func hx_set_alpha(v) -> void: node.modulate.a = HxApi.num(v, 1.0)
	func hx_get_alive() -> bool: return node.visible
	func hx_get_exists() -> bool: return node.visible
	func hx_m_add(obj = null):
		if obj == null: return obj
		if not members.has(obj):
			members.append(obj)
		var n := HxShims.node_of(obj)
		if n:
			# A Flixel sprite can sit in several groups at once. A group that is not on screen (used only
			# to tween colour / alpha over stage props and characters) must not pull them off the stage.
			if n.get_parent() != node and n.get_parent() != null and not node.is_inside_tree():
				return obj
			if n.get_parent() != node:
				if n.get_parent(): n.get_parent().remove_child(n)
				node.add_child(n)
				if n is FunkinSprite and (gx != 0.0 or gy != 0.0):
					n.world_pos += Vector2(gx, gy)
					n.position = n.world_pos
			n.visible = true
		return obj
	var _color := 0xFFFFFFFF
	func hx_get_color() -> int: return _color
	## FlxSpriteGroup.color is applied to every member.
	func hx_set_color(v) -> void:
		_color = int(HxApi.num(v)) if not (v is Color) else 0xFFFFFFFF
		var c := HxApi.color_from(v)
		for m in members:
			var n := HxShims.node_of(m)
			if n is CanvasItem:
				var a: float = n.self_modulate.a
				n.self_modulate = Color(c.r, c.g, c.b, a)
	func insert(_pos = 0, obj = null): return hx_m_add(obj)
	func hx_m_remove(obj = null, _splice = false):
		members.erase(obj)
		var n := HxShims.node_of(obj)
		if n and n.get_parent() == node: node.remove_child(n)
		return obj
	func clear() -> void:
		for m in members:
			var n := HxShims.node_of(m)
			if n and n.get_parent() == node:
				node.remove_child(n)
				n.queue_free()
		members.clear()
	## FlxTypedGroup.recycle / forEachAlive look at `exists`/`alive` (kill), not visibility: a member that is
	## invisible for a moment (FlxFlicker) is still alive and must not be recycled mid-animation.
	func _alive(m) -> bool:
		var n := HxShims.node_of(m)
		return n != null and not n.get_meta("hx_dead", false)
	func recycle(_cls = null, factory = null, _force = false, revive = true):
		for m in members:
			if not _alive(m):
				if revive:
					if m is HxInterp.HxInstance: m.call_hx("revive") if m.has_method_hx("revive") else HxShims.unwrap(m).revive()
					elif m is Object and m.has_method("revive"): m.revive()
				return m
		var obj = null
		if factory != null:
			obj = HxApi.call_any(factory, [])
		if obj != null:
			hx_m_add(obj)
		return obj
	func forEach(fn = null, _rec = false) -> void:
		for m in members.duplicate(): HxApi.call_any(fn, [m])
	func forEachAlive(fn = null, _rec = false) -> void:
		for m in members.duplicate():
			if _alive(m): HxApi.call_any(fn, [m])
	func forEachExists(fn = null, _rec = false) -> void: forEachAlive(fn)
	func countLiving() -> int:
		var c := 0
		for m in members:
			if _alive(m): c += 1
		return c
	func getFirstAlive():
		for m in members:
			if _alive(m): return m
		return null
	func sort(_fn = null, _order = -1) -> void: pass
	func update(_elapsed = 0.0) -> void: pass
	func hx_m_kill() -> void:
		node.visible = false
		node.set_meta("hx_dead", true)
	func revive() -> void:
		node.visible = true
		node.set_meta("hx_dead", false)
	var _shader = null
	func hx_get_shader(): return _shader
	func hx_set_shader(v) -> void:
		_shader = v
		for m in members:
			if m is HxApi.SpriteShim:
				m.hx_set_shader(v)
	func destroy() -> void: clear()
	func reset(_x = 0.0, _y = 0.0) -> void: pass

class GroupScaleVec extends VecShim:
	var group: WeakRef
	func _v() -> Vector2:
		var g = group.get_ref() if group != null else null
		return g._vis_scale if g != null else Vector2.ONE
	func _w(v: Vector2) -> void:
		var g = group.get_ref() if group != null else null
		if g != null:
			g.set_vis_scale(v)

# ------------------------------------------------------------------ ABotVis (funkin.audio.visualize.ABotVis)
class ABotVisShim extends GroupShim:
	const BAR_COUNT := 7
	const POS_X_NORMAL := [0.0, 59.0, 56.0, 66.0, 54.0, 52.0, 51.0]
	const POS_Y_NORMAL := [0.0, -8.0, -3.5, -0.4, 0.5, 4.7, 7.0]
	const POS_X_PIXEL := [0.0, 42.0, 48.0, 54.0, 60.0, 36.0, 42.0]
	const POS_Y_PIXEL := [0.0, -12.0, -6.0, 0.0, 0.0, 6.0, 12.0]

	var snd = null
	var analyzer: SpectralAnalyzer = null
	var analyzer_levels_cache: Array = []
	var volumes: Array = []
	var is_pixel := false

	func hx_type_name() -> String: return "ABotVis"

	static func create(sound_obj = null, pixel: bool = false) -> ABotVisShim:
		var v := ABotVisShim.new()
		v.snd = sound_obj
		v.is_pixel = pixel
		v._build_bars()
		return v

	func _build_bars() -> void:
		var atlas_path := "characters/abotPixel/aBotVizPixel" if is_pixel else "characters/abot/aBotViz"
		var vis_scale := 6.0 if is_pixel else 1.0
		var px: Array = POS_X_PIXEL if is_pixel else POS_X_NORMAL
		var py: Array = POS_Y_PIXEL if is_pixel else POS_Y_NORMAL
		var sum_x := 0.0
		var sum_y := 0.0
		for i in BAR_COUNT:
			volumes.append(0.0)
			sum_x += float(px[i])
			sum_y += float(py[i])
			var n := HxSpriteNode.new()
			HxApi.track_node(n)
			n.name = "viz%d" % (i + 1)
			n.world_pos = Vector2(sum_x, sum_y)
			n.position = n.world_pos
			n.load_sparrow(atlas_path)
			n.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if is_pixel else CanvasItem.TEXTURE_FILTER_LINEAR
			n.scale = Vector2(vis_scale, vis_scale)
			n.add_by_prefix("VIZ", "viz%d0" % (i + 1), 0.0, false)
			n.play("VIZ", true, 1)
			var sh: HxApi.SpriteShim = HxApi.SpriteShim.wrap(n)
			hx_m_add(sh)
			n.visible = false

	var _vis_scale := Vector2.ONE
	var _vis_scale_vec = null
	## FlxTypedSpriteGroup.scale copies the group's scale to every member sprite.
	func hx_get_scale():
		if _vis_scale_vec == null:
			_vis_scale_vec = HxShims.GroupScaleVec.new()
			_vis_scale_vec.group = weakref(self)
		return _vis_scale_vec
	func hx_set_scale(v) -> void:
		hx_get_scale().copyFrom(v)
	func set_vis_scale(v: Vector2) -> void:
		_vis_scale = v
		for m in members:
			var n := HxShims.node_of(m)
			if n is FunkinSprite:
				# The bars are Flixel sprites too: scale around each bar's centre.
				n.script_hitbox = true
				n.scale = v
				n.queue_redraw()

	func hx_get_snd(): return snd
	func hx_set_snd(v) -> void:
		snd = v
		if analyzer != null:
			analyzer.set_audio_source(v)

	func hx_get_analyzer(): return analyzer
	func hx_set_analyzer(v) -> void: analyzer = v if v is SpectralAnalyzer else null
	func hx_get_volumes() -> Array: return volumes

	func initAnalyzer() -> void:
		if snd == null:
			var flxg = HxApi.flxg
			if flxg != null:
				snd = flxg.sound.hx_get_music()
		if snd == null:
			return
		analyzer = SpectralAnalyzer.new(snd, BAR_COUNT, 0.1, 40)
		analyzer.minDb = -65.0
		analyzer.maxDb = -25.0
		analyzer.hx_set_maxFreq(22000.0)
		analyzer.hx_set_minFreq(10.0)
		analyzer.hx_set_fftN(1024)

	func dumpSound() -> void:
		snd = null
		analyzer = null
		for m in members:
			var n := HxShims.node_of(m)
			if n != null:
				n.visible = false

	func update(_elapsed = 0.0) -> void:
		drawFFT()

	func draw() -> void:
		drawFFT()

	func _on_process(_delta: float) -> void:
		drawFFT()

	func drawFFT() -> void:
		if analyzer != null:
			analyzer_levels_cache = analyzer.getLevels(analyzer_levels_cache)
		else:
			analyzer_levels_cache = _default_levels()
		var muted := false
		if HxApi.flxg != null:
			var sd = HxApi.flxg.sound
			muted = sd.hx_get_muted() or sd.hx_get_volume() <= 0.0
		var count := mini(members.size(), analyzer_levels_cache.size())
		for i in count:
			var entry = analyzer_levels_cache[i]
			var level_val: float = float(entry["value"]) if entry is Dictionary else 0.0
			if i < volumes.size():
				volumes[i] = level_val
			var anim_frame: int = 0 if muted else int(round(level_val * 6.0))
			var n := HxShims.node_of(members[i])
			if n is FunkinSprite:
				var spr := n as FunkinSprite
				spr.visible = anim_frame > 0
				if anim_frame > 0:
					anim_frame = clampi(anim_frame - 1, 0, 5)
					anim_frame = absi(anim_frame - 5) # V-Slice atlas frame 0 = tallest, frame 5 = shortest
					if spr.frame_index != anim_frame:
						spr.frame_index = anim_frame
						spr.queue_redraw()

	static func _default_levels() -> Array:
		var res: Array = []
		for i in BAR_COUNT:
			res.append({"value": 0.0, "peak": 0.0})
		return res

# ------------------------------------------------------------------ shaders
static var _shader_cache := {}
const SHADER_SRC := {
	"building": """shader_type canvas_item;
uniform float alphaShit = 0.0;
varying vec4 vmod;
void vertex() { vmod = COLOR; }
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (c.a > 0.0) { c.a = max(c.a - alphaShit, 0.0); }
	COLOR = c * vmod;
}""",
	# funkin.graphics.shaders.AdjustColorShader (Flash "Adjust Color"): hue / saturation matrices, contrast, brightness
	"AdjustColorShader": """shader_type canvas_item;
uniform mat3 hueMatrix = mat3(1.0);
uniform mat3 saturationMatrix = mat3(1.0);
uniform float brightness = 0.0;
uniform float contrast = 1.0;
varying vec4 vmod;
void vertex() { vmod = COLOR; }
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec3 col = c.rgb;
	vec3 bh = hueMatrix * (brightness + col);
	vec3 cc = (bh - 0.25) * contrast + 0.25;
	vec3 s = saturationMatrix * cc;
	COLOR = vec4(clamp(s, 0.0, 1.0), c.a) * vmod;
}""",
	"RuntimeRainShader": """shader_type canvas_item;
// Port of funkin.assets preload/shaders/rain.frag (RuntimeRainShader) as a full-screen camera filter.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float uScale = 1.0;
uniform float uIntensity = 0.5;
uniform float uTime = 1.0;
uniform vec3 uRainColor = vec3(0.4, 0.5, 0.8);
uniform vec4 uCameraBounds = vec4(0.0, 0.0, 1280.0, 720.0);

float rand(vec2 a) {
	return fract(sin(dot(mod(a, vec2(1000.0)).xy, vec2(12.9898, 78.233))) * 43758.5453);
}

float ease(float t) {
	return t * t * (3.0 - 2.0 * t);
}

float rainDist(vec2 p, float scale, float intensity) {
	// scale everything
	p *= 0.1;
	// sheer
	p.x += p.y * 0.1;
	// scroll
	p.y -= uTime * 500.0 / scale;
	// expand Y
	p.y *= 0.03;
	float ix = floor(p.x);
	// shift Y
	p.y += mod(ix, 2.0) * 0.5 + (rand(vec2(ix)) - 0.5) * 0.3;
	float iy = floor(p.y);
	vec2 index = vec2(ix, iy);
	// mod
	p -= index;
	// shift X
	p.x += (rand(index.yx) * 2.0 - 1.0) * 0.35;
	// distance
	vec2 a = abs(p - 0.5);
	float res = max(a.x * 0.8, a.y * 0.5) - 0.1;
	// decimate
	bool empty = rand(index) < mix(1.0, 0.1, intensity);
	return empty ? 1.0 : res;
}

vec2 worldToScreen(vec2 worldCoord) {
	vec2 scale = uCameraBounds.zw - uCameraBounds.xy;
	return (worldCoord - uCameraBounds.xy) / scale;
}

void fragment() {
	vec2 screenCoord = SCREEN_UV;
	vec2 wpos = screenCoord * (uCameraBounds.zw - uCameraBounds.xy) + uCameraBounds.xy;
	float intensity = uIntensity;
	vec3 add = vec3(0.0);
	float rainSum = 0.0;
	float scales[4] = float[4](1.0, 1.8, 2.6, 4.8);
	for (int i = 0; i < 4; i++) {
		float sc = scales[i];
		float r = rainDist(wpos * sc / uScale + 500.0 * float(i), sc, intensity);
		if (r < 0.0) {
			float v = (1.0 - exp(r * 5.0)) / sc * 2.0;
			wpos.x += v * 10.0 * uScale;
			wpos.y -= v * 2.0 * uScale;
			add += vec3(0.1, 0.15, 0.2) * v;
			rainSum += (1.0 - rainSum) * 0.75;
		}
	}
	vec3 color = texture(screen_tex, worldToScreen(wpos)).rgb;
	color += add;
	color = mix(color, uRainColor, 0.1 * rainSum);
	COLOR = vec4(color, 1.0);
}
""",
	"wiggle": """shader_type canvas_item;
uniform float uTime = 0.0;
uniform float uSpeed = 1.0;
uniform float uFrequency = 1.0;
uniform float uWaveAmplitude = 0.0;
uniform int effectType = 0;
varying vec4 vmod;
void vertex() { vmod = COLOR; }
void fragment() {
	vec2 pt = UV;
	float x = 0.0;
	float y = 0.0;
	if (effectType == 0) { x = sin(pt.y * uFrequency + uTime * uSpeed) * uWaveAmplitude; }
	else if (effectType == 1) { y = sin(pt.x * uFrequency + uTime * uSpeed) * uWaveAmplitude; }
	else if (effectType == 2) { x = sin(pt.x * uFrequency + uTime * uSpeed) * uWaveAmplitude; }
	else if (effectType == 3) { y = sin(pt.y * uFrequency + uTime * uSpeed) * uWaveAmplitude; }
	else { y = sin(pt.y * uFrequency + 10.0 * pt.x + uTime * uSpeed) * uWaveAmplitude; x = sin(pt.x * uFrequency + 5.0 * pt.y + uTime * uSpeed) * uWaveAmplitude; }
	COLOR = texture(TEXTURE, pt + vec2(x, y)) * vmod;
}""",
}

static var _blend_shaders := {}
static var _mul_blend_shader: Shader = null

## Whether an OpenFL BlendMode requires a behind-parent BackBufferCopy (hint_screen_texture).
static func blend_needs_backbuffer(raw) -> bool:
	var key := str(raw).to_lower().strip_edges()
	return key in ["12", "screen", "11", "overlay", "5", "hardlight", "2", "darken", "8", "lighten", "3", "difference"]

## OpenFL BlendMode (string names or integer enum 0..14) -> CanvasItemMaterial or blend ShaderMaterial.
static func blend_material(raw) -> Material:
	var key := str(raw).to_lower().strip_edges()
	match key:
		"", "null", "normal", "10", "layer", "7", "alpha", "1", "shader", "13":
			return null
		"0", "add":
			var m := CanvasItemMaterial.new(); m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD; return m
		"14", "subtract":
			var m := CanvasItemMaterial.new(); m.blend_mode = CanvasItemMaterial.BLEND_MODE_SUB; return m
		"9", "multiply":
			if _mul_blend_shader == null:
				_mul_blend_shader = Shader.new()
				_mul_blend_shader.code = "shader_type canvas_item;\nrender_mode blend_mul;\nvoid fragment(){ vec4 t = COLOR; COLOR = vec4(mix(vec3(1.0), t.rgb, t.a), 1.0); }"
			var sm_mul := ShaderMaterial.new()
			sm_mul.shader = _mul_blend_shader
			return sm_mul
	var mode_id := ""
	var expr := ""
	match key:
		"12", "screen":
			mode_id = "screen"
			expr = "vec3(1.0) - (vec3(1.0) - dst) * (vec3(1.0) - src.rgb)"
		"11", "overlay":
			mode_id = "overlay"
			expr = "mix(2.0 * dst * src.rgb, vec3(1.0) - 2.0 * (vec3(1.0) - dst) * (vec3(1.0) - src.rgb), step(vec3(0.5), dst))"
		"5", "hardlight":
			mode_id = "hardlight"
			expr = "mix(2.0 * dst * src.rgb, vec3(1.0) - 2.0 * (vec3(1.0) - dst) * (vec3(1.0) - src.rgb), step(vec3(0.5), src.rgb))"
		"2", "darken":
			mode_id = "darken"
			expr = "min(dst, src.rgb)"
		"8", "lighten":
			mode_id = "lighten"
			expr = "max(dst, src.rgb)"
		"3", "difference":
			mode_id = "difference"
			expr = "abs(dst - src.rgb)"
		_:
			return null
	if not _blend_shaders.has(mode_id):
		var sh := Shader.new()
		# In Godot 4 canvas_item fragment shaders, COLOR is already texture(TEXTURE, UV) * modulate.
		sh.code = "shader_type canvas_item;
uniform sampler2D _scr : hint_screen_texture, filter_linear;
void fragment() {
	vec4 src = COLOR;
	vec3 dst = texture(_scr, SCREEN_UV).rgb;
	vec3 out_rgb = " + expr + ";
	COLOR = vec4(out_rgb, src.a);
}
"
		_blend_shaders[mode_id] = sh
	var sm := ShaderMaterial.new()
	sm.shader = _blend_shaders[mode_id]
	return sm

## Apply an OpenFL BlendMode to a CanvasItem, adding a behind-parent BackBufferCopy whenever the blend
## uses a hint_screen_texture shader so multiple screen-reading sprites and post filters each sample
## the up-to-date framebuffer instead of a stale copy from the first screen-reading sprite.
static func apply_blend(node: CanvasItem, raw) -> void:
	if node == null or not is_instance_valid(node):
		return
	var mat := blend_material(raw)
	node.material = mat
	var bb := node.get_node_or_null("_hx_blend_bbc") as BackBufferCopy
	if mat is ShaderMaterial and blend_needs_backbuffer(raw):
		if bb == null:
			bb = BackBufferCopy.new()
			bb.name = "_hx_blend_bbc"
			bb.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
			bb.show_behind_parent = true
			node.add_child(bb)
	elif bb != null:
		bb.queue_free()

static func shader_material(kind: String) -> ShaderMaterial:
	if not SHADER_SRC.has(kind):
		return null
	if not _shader_cache.has(kind):
		var sh := Shader.new()
		sh.code = SHADER_SRC[kind]
		_shader_cache[kind] = sh
	var m := ShaderMaterial.new()
	m.shader = _shader_cache[kind]
	return m

class ShaderShim extends Shim:
	var material: ShaderMaterial = null
	var kind := ""
	var params := {}
	var time := 0.0
	static func stub(n: String) -> ShaderShim:
		var s := ShaderShim.new()
		s.kind = n
		if n == "RuntimeRainShader":
			s.material = HxShims.shader_material(n)
		if n == "AdjustColorShader":
			s.material = HxShims.shader_material(n)
			s.hx_set_hue(0.0); s.hx_set_saturation(0.0); s.hx_set_brightness(0.0); s.hx_set_contrast(0.0)
		if n == "DropShadowShader":
			s._ds_init()
		return s
	# ---- funkin.graphics.shaders.DropShadowShader: the vanilla GLSL (assets/preload/shaders_builtin) goes
	# through the same runtime translator (GlslPort) as mod shaders; the Haxe property setters are ported here.
	const DS_SRC := "res://assets/preload/shaders_builtin/DropShadowShader.frag"
	var _ds := {"color": 0, "angle": 0.0, "angleOffset": 0.0, "distance": 15.0, "strength": 1.0, "threshold": 0.1,
		"useAltMask": false, "maskThreshold": 0.0, "baseHue": 0.0, "baseSaturation": 0.0, "baseBrightness": 0.0, "baseContrast": 0.0}
	var _ds_sprite = null
	func _ds_init() -> void:
		glsl_src = FileAccess.get_file_as_string(DS_SRC) if FileAccess.file_exists(DS_SRC) else ""
		if glsl_src == "":
			return
		var sh := GlslPort.port(glsl_src, false)
		if sh == null:
			glsl_src = ""
			return
		material = ShaderMaterial.new()
		material.shader = sh
		for k in ["angle", "distance", "strength", "threshold", "useAltMask", "maskThreshold", "baseHue", "baseSaturation", "baseBrightness", "baseContrast"]:
			_ds_set(k, _ds[k])
		_p("uFrameBounds", Vector4(0, 0, 1, 1))
		_p("uClampEdge", false)
	func _ds_set(k: String, v) -> void:
		_ds[k] = v
		if material == null: return
		match k:
			"color":
				var c := HxApi.color_from(v)
				_p("dropColor", Vector3(c.r, c.g, c.b))
			"angle", "angleOffset":
				var a := deg_to_rad(HxApi.num(_ds["angle"]) + HxApi.num(_ds["angleOffset"]))
				_p("angCos", cos(a)); _p("angSin", sin(a))
			"distance": _p("dist", HxApi.num(v))
			"strength": _p("str", HxApi.num(v))
			"threshold": _p("thr", HxApi.num(v))
			"maskThreshold": _p("thr2", HxApi.num(v))
			"useAltMask": _p("useMask", bool(v))
			"baseHue":
				var h := deg_to_rad(HxApi.num(v)); var c2 := cos(h); var sn := sin(h)
				var wR := 0.299; var wG := 0.587; var wB := 0.114
				_p("hueMatrix", _glsl_mat3([wR + (1 - wR) * c2 - wR * sn, wG - wG * c2 - wG * sn, wB - wB * c2 + (1 - wB) * sn,
					wR - wR * c2 + 0.143 * sn, wG + (1 - wG) * c2 + 0.140 * sn, wB - wB * c2 - 0.283 * sn,
					wR - wR * c2 - (1 - wR) * sn, wG - wG * c2 + wG * sn, wB + (1 - wB) * c2 + wB * sn]))
			"baseSaturation":
				var sv := HxApi.num(v)
				if sv > 0: sv *= 3.0
				sv = 1.0 + sv / 100.0
				var inv := 1.0 - sv
				_p("saturationMatrix", _glsl_mat3([0.2126 * inv + sv, 0.7152 * inv, 0.0722 * inv, 0.2126 * inv, 0.7152 * inv + sv, 0.0722 * inv, 0.2126 * inv, 0.7152 * inv, 0.0722 * inv + sv]))
			"baseBrightness": _p("brightness", HxApi.num(v) / 255.0)
			"baseContrast":
				var cv := 1.0 + HxApi.num(v) / 100.0
				if cv > 1.0:
					cv = (((0.00852259 * pow(2.718281828459045, 4.76454 * (cv - 1.0))) * 1.01) - 0.0086078159) * 10.0 + 1.0
				_p("contrast", cv)
	func _p(n: String, v) -> void:
		params[n] = v
		if material: material.set_shader_parameter(n, v)
		if _screen_mat: _screen_mat.set_shader_parameter(n, v)
	## A Haxe Array<Float> assigned to a GLSL mat3 fills it column by column.
	static func _glsl_mat3(a: Array) -> Basis:
		return Basis(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8]))
	func _ds_get(k: String): return _ds.get(k)
	func hx_set_color(v) -> void: if kind == "DropShadowShader": _ds_set("color", v)
	func hx_get_color(): return _ds["color"]
	func hx_set_angle(v) -> void: if kind == "DropShadowShader": _ds_set("angle", HxApi.num(v))
	func hx_get_angle(): return _ds["angle"]
	func hx_set_angleOffset(v) -> void: _ds_set("angleOffset", HxApi.num(v))
	func hx_get_angleOffset(): return _ds["angleOffset"]
	func hx_set_distance(v) -> void: _ds_set("distance", HxApi.num(v))
	func hx_get_distance(): return _ds["distance"]
	func hx_set_strength(v) -> void: _ds_set("strength", HxApi.num(v))
	func hx_get_strength(): return _ds["strength"]
	func hx_set_threshold(v) -> void: _ds_set("threshold", HxApi.num(v))
	func hx_get_threshold(): return _ds["threshold"]
	func hx_set_useAltMask(v) -> void: _ds_set("useAltMask", bool(v))
	func hx_get_useAltMask(): return _ds["useAltMask"]
	func hx_set_maskThreshold(v) -> void: _ds_set("maskThreshold", HxApi.num(v))
	func hx_get_maskThreshold(): return _ds["maskThreshold"]
	func hx_set_baseHue(v) -> void: _ds_set("baseHue", HxApi.num(v))
	func hx_get_baseHue(): return _ds["baseHue"]
	func hx_set_baseSaturation(v) -> void: _ds_set("baseSaturation", HxApi.num(v))
	func hx_get_baseSaturation(): return _ds["baseSaturation"]
	func hx_set_baseBrightness(v) -> void: _ds_set("baseBrightness", HxApi.num(v))
	func hx_get_baseBrightness(): return _ds["baseBrightness"]
	func hx_set_baseContrast(v) -> void: _ds_set("baseContrast", HxApi.num(v))
	func hx_get_baseContrast(): return _ds["baseContrast"]
	func setAdjustColor(b = 0.0, h = 0.0, c = 0.0, sat = 0.0) -> void:
		_ds_set("baseBrightness", HxApi.num(b)); _ds_set("baseHue", HxApi.num(h))
		_ds_set("baseContrast", HxApi.num(c)); _ds_set("baseSaturation", HxApi.num(sat))
	func loadAltMask(path = "") -> void:
		var t := Paths.texture(str(path))
		if t: _p("altMask", t)
	func hx_set_altMaskImage(v) -> void:
		if v is Texture2D: _p("altMask", v)
	## attachedSprite: frame bounds (uv rect of the current frame in its texture) follow the sprite's frames.
	func hx_get_attachedSprite(): return _ds_sprite
	func hx_set_attachedSprite(v) -> void:
		var prev := HxShims.node_of(_ds_sprite)
		if prev is FunkinSprite and (prev as FunkinSprite).frame_changed.is_connected(_ds_frame):
			(prev as FunkinSprite).frame_changed.disconnect(_ds_frame)
		_ds_sprite = v
		var n := HxShims.node_of(v)
		if n is FunkinSprite:
			var fs := n as FunkinSprite
			if not fs.frame_changed.is_connected(_ds_frame):
				fs.frame_changed.connect(_ds_frame)
			_ds_update(fs)
	func _ds_frame(_n = "", _f = 0) -> void:
		var n := HxShims.node_of(_ds_sprite)
		if n is FunkinSprite: _ds_update(n)
	func _ds_apply_frame(f: Dictionary) -> void:
		var b := Vector4(0, 0, 1, 1)
		var cmds = f.get("cmds", null)
		if cmds is Array and cmds.size() == 1 and cmds[0] is Array and cmds[0].size() >= 2 and cmds[0][0] is Texture2D:
			var ts: Vector2 = (cmds[0][0] as Texture2D).get_size()
			var r: Rect2 = cmds[0][1]
			if ts.x > 0 and ts.y > 0:
				b = Vector4(r.position.x / ts.x, r.position.y / ts.y, r.end.x / ts.x, r.end.y / ts.y)
		params["uFrameBounds"] = b
		if material: material.set_shader_parameter("uFrameBounds", b)
		if _screen_mat: _screen_mat.set_shader_parameter("uFrameBounds", Vector4(0, 0, 1, 1))
	func _ds_update(fs: FunkinSprite) -> void:
		_ds_apply_frame(fs.current_frame())
	func onAttachedFrame(_n = "", _a = 0, _b = 0) -> void: _ds_frame()
	func updateFrameInfo(f = null) -> void:
		if f is Dictionary and not f.is_empty():
			_ds_apply_frame(f)
			return
		_ds_frame()
	var filter_shader = null             # ShaderFilter(shader)
	# RuntimeRainShader members -> uniforms
	func hx_set_intensity(v) -> void: if kind == "RuntimeRainShader" and material: material.set_shader_parameter("uIntensity", HxApi.num(v))
	func hx_set_scale(v) -> void: if kind == "RuntimeRainShader" and material: material.set_shader_parameter("uScale", HxApi.num(v, 1.0))
	func hx_set_time(v) -> void:
		time = HxApi.num(v)
		if kind == "RuntimeRainShader" and material: material.set_shader_parameter("uTime", time)
	func hx_get_time(): return time
	func hx_set_rainColor(v) -> void:
		if kind == "RuntimeRainShader" and material:
			var c := HxApi.color_from(v)
			material.set_shader_parameter("uRainColor", Vector3(c.r, c.g, c.b))
	## RuntimePostEffectShader.updateViewInfo(w, h, camera): world-space bounds of the camera view
	func updateViewInfo(_w = 0, _h = 0, _cam = null) -> void:
		var ps = HxApi.play_state
		if kind != "RuntimeRainShader" or material == null or ps == null or not is_instance_valid(ps): return
		var vs: Vector2 = ps.get_viewport_rect().size
		var z: float = ps.world.scale.x
		var p: Vector2 = ps.world.position
		var tl := (Vector2.ZERO - p) / z
		var br := (vs - p) / z
		material.set_shader_parameter("uCameraBounds", Vector4(tl.x, tl.y, br.x, br.y))
	# AdjustColorShader members (same formulas as funkin.graphics.shaders.AdjustColorShader)
	var _adj := {"hue": 0.0, "saturation": 0.0, "brightness": 0.0, "contrast": 0.0}
	func hx_get_hue(): return _adj["hue"]
	func hx_get_saturation(): return _adj["saturation"]
	func hx_get_brightness(): return _adj["brightness"]
	func hx_get_contrast(): return _adj["contrast"]
	func hx_set_hue(v) -> void:
		var val := HxApi.num(v); _adj["hue"] = val
		if material == null: return
		var h := deg_to_rad(val)
		var c := cos(h); var sn := sin(h)
		var wR := 0.299; var wG := 0.587; var wB := 0.114
		# GLSL mat3 is column-major, the Haxe array is row-major
		var rows := [
			[wR + (1 - wR) * c - wR * sn, wG - wG * c - wG * sn, wB - wB * c + (1 - wB) * sn],
			[wR - wR * c + 0.143 * sn, wG + (1 - wG) * c + 0.140 * sn, wB - wB * c - 0.283 * sn],
			[wR - wR * c - (1 - wR) * sn, wG - wG * c + wG * sn, wB + (1 - wB) * c + wB * sn]]
		material.set_shader_parameter("hueMatrix", _mat3(rows))
	func hx_set_saturation(v) -> void:
		var val := HxApi.num(v); _adj["saturation"] = val
		if material == null: return
		if val > 0.0: val *= 3.0
		var sa := 1.0 + val / 100.0
		var lr := 0.2126; var lg := 0.7152; var lb := 0.0722
		var inv := 1.0 - sa
		var rows := [[lr * inv + sa, lg * inv, lb * inv], [lr * inv, lg * inv + sa, lb * inv], [lr * inv, lg * inv, lb * inv + sa]]
		material.set_shader_parameter("saturationMatrix", _mat3(rows))
	func hx_set_brightness(v) -> void:
		var val := HxApi.num(v); _adj["brightness"] = val
		if material: material.set_shader_parameter("brightness", val / 255.0)
	func hx_set_contrast(v) -> void:
		var val := HxApi.num(v); _adj["contrast"] = val
		if material == null: return
		val = 1.0 + val / 100.0
		if val > 1.0:
			val = (((0.00852259 * exp(4.76454 * (val - 1.0))) * 1.01) - 0.0086078159) * 10.0 + 1.0
		material.set_shader_parameter("contrast", val)
	static func _mat3(rows: Array) -> Basis:
		# Basis column i = (rows[0][i], rows[1][i], rows[2][i]) so that M * v matches the row-major Haxe matrix
		return Basis(Vector3(rows[0][0], rows[1][0], rows[2][0]), Vector3(rows[0][1], rows[1][1], rows[2][1]), Vector3(rows[0][2], rows[1][2], rows[2][2]))
	static func wiggle(a: Array) -> ShaderShim:
		var s := ShaderShim.new()
		s.kind = "wiggle"
		s.material = HxShims.shader_material("wiggle")
		s.setFloat("uSpeed", HxApi.arg(a, 0, 1.0))
		s.setFloat("uFrequency", HxApi.arg(a, 1, 1.0))
		s.setFloat("uWaveAmplitude", HxApi.arg(a, 2, 0.0))
		var et = a[3] if a.size() > 3 else "WiggleEffectType.DREAMY"
		var idx := ["DREAMY", "WAVY", "HEAT_WAVE_HORIZONTAL", "HEAT_WAVE_VERTICAL", "FLAG"].find(str(et).get_slice(".", 1))
		if s.material: s.material.set_shader_parameter("effectType", maxi(0, idx))
		return s
	func hx_type_name() -> String: return "FlxRuntimeShader(%s)" % kind
	## FlxRuntimeShader(fragmentSource): Paths.frag('x') gives "frag:x" -> native port of that shader if we have one.
	func hx_super_new(args: Array) -> void:
		var src := str(args[0]) if args.size() > 0 and args[0] != null else ""
		if src.begins_with("frag:"):
			kind = src.substr(5)
			material = HxShims.shader_material(kind)
			if material == null:
				# no hand-made port: translate the mod's GLSL (shaders/<kind>.frag)
				for c in [Paths.ROOT + "preload/shaders/" + kind + ".frag", Paths.ROOT + "shared/shaders/" + kind + ".frag"]:
					if Paths.exists(c):
						glsl_src = Paths.read_text(c)
						break
		elif src.contains("void main"):
			glsl_src = src
			kind = "glsl"
		if glsl_src != "":
			var sh := GlslPort.port(glsl_src, false)
			if sh:
				material = ShaderMaterial.new()
				material.shader = sh
				_apply_params(material)
	var glsl_src := ""
	var _screen_mat: ShaderMaterial = null
	## Camera-filter version (samples the screen) of a translated shader, or null.
	func screen_material() -> ShaderMaterial:
		if glsl_src == "":
			return null
		if _screen_mat == null:
			var sh := GlslPort.port(glsl_src, true)
			if sh == null:
				return null
			_screen_mat = ShaderMaterial.new()
			_screen_mat.shader = sh
			_apply_params(_screen_mat)
			if kind == "DropShadowShader":
				_screen_mat.set_shader_parameter("uFrameBounds", Vector4(0, 0, 1, 1))
				_screen_mat.set_shader_parameter("uClampEdge", true)
		return _screen_mat
	func _apply_params(m: ShaderMaterial) -> void:
		for k in params.keys():
			_set_param(m, k, params[k])
	static func _set_param(m: ShaderMaterial, k: String, v) -> void:
		if m == null: return
		if v is Array:
			var a: Array = v
			if a.size() == 2: v = Vector2(HxApi.num(a[0]), HxApi.num(a[1]))
			elif a.size() == 3: v = Vector3(HxApi.num(a[0]), HxApi.num(a[1]), HxApi.num(a[2]))
			elif a.size() == 4: v = Vector4(HxApi.num(a[0]), HxApi.num(a[1]), HxApi.num(a[2]), HxApi.num(a[3]))
			elif a.size() == 9: v = _glsl_mat3(a)
			elif a.size() == 16:
				v = Projection(
					Vector4(HxApi.num(a[0]), HxApi.num(a[1]), HxApi.num(a[2]), HxApi.num(a[3])),
					Vector4(HxApi.num(a[4]), HxApi.num(a[5]), HxApi.num(a[6]), HxApi.num(a[7])),
					Vector4(HxApi.num(a[8]), HxApi.num(a[9]), HxApi.num(a[10]), HxApi.num(a[11])),
					Vector4(HxApi.num(a[12]), HxApi.num(a[13]), HxApi.num(a[14]), HxApi.num(a[15])))
			elif a.size() == 1: v = HxApi.num(a[0])
		m.set_shader_parameter(k, v)
	func setFloat(n = "", v = 0.0) -> void:
		params[str(n)] = HxApi.num(v)
		if material: material.set_shader_parameter(str(n), HxApi.num(v))
		if _screen_mat: _screen_mat.set_shader_parameter(str(n), HxApi.num(v))
	func getFloat(n = ""): return params.get(str(n), 0.0)
	func setInt(n = "", v = 0) -> void:
		if glsl_src != "":
			params[str(n)] = int(HxApi.num(v))
			_set_param(material, str(n), int(HxApi.num(v))); _set_param(_screen_mat, str(n), int(HxApi.num(v)))
		else:
			setFloat(n, v)
	func setBool(n = "", v = false) -> void:
		params[str(n)] = bool(v)
		if glsl_src != "": _set_param(material, str(n), bool(v)); _set_param(_screen_mat, str(n), bool(v))
	func getBool(n = ""): return params.get(str(n), false)
	func setFloatArray(n = "", v = null) -> void:
		params[str(n)] = v
		if glsl_src != "": _set_param(material, str(n), v); _set_param(_screen_mat, str(n), v)
	func getInt(n = "") -> int: return int(HxApi.num(params.get(str(n), 0)))
	func setIntArray(n = "", v = null) -> void: setFloatArray(n, v)
	func setBoolArray(n = "", v = null) -> void: setFloatArray(n, v)
	func setSampler2D(n = "", v = null) -> void:
		if v is Texture2D: _p(str(n), v)
	func setBitmapData(n = "", v = null) -> void:
		if v is Texture2D: _p(str(n), v)
	## WiggleEffectRuntime.update(elapsed)
	func update(elapsed = 0.0) -> void:
		if kind == "RuntimeRainShader" and material:
			time += HxApi.num(elapsed)
			material.set_shader_parameter("uTime", time)
		if kind == "wiggle":
			time += HxApi.num(elapsed)
			setFloat("uTime", time)
	func hx_get_any(n: String):
		if not params.has(n) and material == null:
			params[n] = QuietShim.new(kind + "." + n)   # e.g. OverlayBlend.funnyShit.input (effect not emulated)
		return params.get(n, null)
	func hx_set_any(n: String, v) -> void: params[n] = v
	func hx_call_any(_n: String, _a: Array): return null

# ------------------------------------------------------------------ sound objects (FunkinSound / FlxSound)
class SoundObj extends Shim:
	static var active_sounds: Array = []
	static func set_all_paused(p: bool) -> void:
		for s in active_sounds:
			if s.player and is_instance_valid(s.player) and (s.player.playing or s.player.stream_paused):
				s.player.stream_paused = p
	static func clear_all() -> void:
		for s in active_sounds:
			if s.player and is_instance_valid(s.player):
				s.player.stop()
				s.player.queue_free()
		active_sounds.clear()
	var player: AudioStreamPlayer
	var on_complete = null
	var _last_ms := 0.0
	var _last_time_ms := 0.0
	var base_volume := 1.0
	static func wrap_player(p: AudioStreamPlayer) -> SoundObj:
		var s := SoundObj.new()
		s.player = p
		s.base_volume = db_to_linear(p.volume_db) if p != null and is_instance_valid(p) else 1.0
		return s
	func hx_get__channel():
		return QuietShim.new("SoundChannel").with({"__audioSource": self})
	static func create(path, volume = 1.0, looped = false, auto_play = false, on_complete_cb = null) -> SoundObj:
		var s := SoundObj.new()
		s.player = AudioStreamPlayer.new()
		s.player.bus = "Master"
		var st = Paths.audio(str(path)) if path != null else null
		if st:
			if looped and "loop" in st:
				st = st.duplicate()
				st.loop = true
			s.player.stream = st
		elif path != null and str(path) != "":
			HxBridge.warn("FunkinSound: missing sound %s" % str(path))
		s.base_volume = HxApi.num(volume, 1.0)
		s.player.volume_db = linear_to_db(maxf(0.0001, s.base_volume))
		s.on_complete = on_complete_cb
		s.player.finished.connect(s._finished)
		HxShims.owner_node().add_child(s.player)
		active_sounds.append(s)
		if auto_play:
			s.player.play()
		return s
	func _finished() -> void:
		_last_ms = player.stream.get_length() * 1000.0 if player.stream else 0.0
		_last_time_ms = _last_ms
		if on_complete != null:
			HxApi.call_any(on_complete, [])
	func hx_type_name() -> String: return "FunkinSound"
	func play(force = false, start_time = 0.0, _end = null):
		if player == null or not is_instance_valid(player): return self
		if force or not player.playing:
			var st_ms := maxf(0.0, HxApi.num(start_time))
			_last_time_ms = st_ms
			player.play(st_ms / 1000.0)
		return self
	func stop() -> void:
		if player and is_instance_valid(player):
			_last_ms = 0.0
			_last_time_ms = 0.0
			player.stop()
	func pause() -> void:
		if player and is_instance_valid(player): player.stream_paused = true
	func resume() -> void:
		if player and is_instance_valid(player): player.stream_paused = false
	func hx_get_time() -> float:
		if player and is_instance_valid(player) and player.playing:
			if player.stream_paused:
				return _last_time_ms
			var pos_s: float = player.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
			var ms: float = maxf(0.0, pos_s * 1000.0)
			if ms < _last_time_ms - 500.0:
				_last_time_ms = ms
			elif ms > _last_time_ms:
				_last_time_ms = ms
			return _last_time_ms
		return _last_ms
	func hx_set_time(v) -> void:
		var ms := maxf(0.0, HxApi.num(v))
		_last_time_ms = ms
		if player and is_instance_valid(player) and player.playing: player.seek(ms / 1000.0)
	func hx_get_playing() -> bool: return player != null and is_instance_valid(player) and player.playing
	func hx_get_isPlaying() -> bool: return hx_get_playing()
	func hx_get_length() -> float: return player.stream.get_length() * 1000.0 if player and is_instance_valid(player) and player.stream else 0.0
	func _mark_script_volume() -> void:
		if player and is_instance_valid(player):
			var ps = HxApi.play_state
			if ps and is_instance_valid(ps) and ps.has_method("mark_script_vocal_volume"):
				ps.mark_script_vocal_volume(player)

	func hx_get_volume() -> float: return base_volume
	func hx_set_volume(v) -> void:
		base_volume = HxApi.num(v, 1.0)
		if player and is_instance_valid(player):
			_mark_script_volume()
			player.volume_db = linear_to_db(maxf(0.0001, base_volume))
	func hx_get_pitch() -> float: return player.pitch_scale if player and is_instance_valid(player) else 1.0
	func hx_set_pitch(v) -> void:
		if player and is_instance_valid(player): player.pitch_scale = clampf(HxApi.num(v, 1.0), 0.1, 4.0)
	func hx_get_onComplete(): return on_complete
	func hx_set_onComplete(v) -> void: on_complete = v
	func fadeOut(duration = 1.0, to = 0.0, cb = null) -> void:
		if player and is_instance_valid(player):
			_mark_script_volume()
			var tw := player.create_tween()
			tw.tween_property(player, "volume_db", linear_to_db(maxf(0.0001, HxApi.num(to))), maxf(0.01, HxApi.num(duration, 1.0)))
			if cb != null: tw.tween_callback(func(): HxApi.call_any(cb, [null]))
	func fadeIn(duration = 1.0, from = 0.0, to = 1.0, _cb = null) -> void:
		if player and is_instance_valid(player):
			_mark_script_volume()
			player.volume_db = linear_to_db(maxf(0.0001, HxApi.num(from)))
			player.create_tween().tween_property(player, "volume_db", linear_to_db(maxf(0.0001, HxApi.num(to, 1.0))), maxf(0.01, HxApi.num(duration, 1.0)))
	func destroy() -> void:
		active_sounds.erase(self)
		if player and is_instance_valid(player):
			player.stop()
			player.queue_free()
	func hx_m_kill() -> void: stop()
	func hx_call_any(_n: String, _a: Array): return null

# ------------------------------------------------------------------ timers / sequences / flicker
class FlxTimerStatics extends Shim:
	func hx_type_name() -> String: return "FlxTimer"
	var _gm = null
	func hx_get_globalManager():
		if _gm == null:
			_gm = QuietShim.new("FlxTimerManager").with({"clear": func(): HxApi.FlxTimerShim.clear_all()})
		return _gm
	func wait(time = 1.0, cb = null):
		var t := HxApi.FlxTimerShim.new()
		return t.start(time, func(_t): HxApi.call_any(cb, []), 1)
	func loop(time = 1.0, cb = null, loops = 0):
		var t := HxApi.FlxTimerShim.new()
		var n := [0]
		return t.start(time, func(_t):
			n[0] += 1
			HxApi.call_any(cb, [n[0]]), loops)

class SequenceShim extends Shim:
	var tw: Tween
	var _running := true
	var _completed := false
	static func create(data, start := true) -> SequenceShim:
		var s := SequenceShim.new()
		var entries: Array = data if data is Array else []
		entries = entries.duplicate()
		entries.sort_custom(func(a, b): return HxApi.num(HxApi.read_any(a, "time")) < HxApi.num(HxApi.read_any(b, "time")))
		s.tw = HxShims.owner_node().create_tween()
		var t := 0.0
		for e in entries:
			var at := HxApi.num(HxApi.read_any(e, "time"))
			if at > t:
				s.tw.tween_interval(at - t)
				t = at
			var cb = HxApi.read_any(e, "callback")
			s.tw.tween_callback(func(): HxApi.call_any(cb, []))
		if entries.is_empty():
			s.tw.tween_interval(0.0)
		s.tw.tween_callback(func():
			s._completed = true
			s._running = false)
		if not start:
			s.tw.pause()
			s._running = false
		return s
	func hx_type_name() -> String: return "Sequence"
	func hx_get_running() -> bool: return _running
	func hx_get_completed() -> bool: return _completed
	func hx_set_running(v) -> void:
		_running = bool(v)
		if tw and tw.is_valid():
			if _running: tw.play()
			else: tw.pause()
	func destroy() -> void:
		if tw and tw.is_valid(): tw.kill()

## funkin.util.SongSequence: fires {time (seconds), callback} entries against Conductor.song_position (ms).
class SongSequenceShim extends Shim:
	static var active: Array = []
	static var ran_before_song := false
	var _entries: Array = []
	var _next_idx := 0
	var _running := true
	var _completed := false
	var _destroyed := false
	var _start_time := 0.0
	static func create(data, mult = 1.0, start = true) -> SongSequenceShim:
		var s := SongSequenceShim.new()
		var raw: Array = data if data is Array else []
		var indexed: Array = []
		# V-Slice: SongSequence(events, mult = 1, start = true). Older callers may pass a bool as the second argument.
		var factor := 1.0
		if mult is bool:
			start = mult
		elif mult != null:
			factor = maxf(0.0, HxApi.num(mult, 1.0))
		for i in raw.size():
			var e = raw[i]
			indexed.append({"time": HxApi.num(HxApi.read_any(e, "time")) * factor, "idx": i, "cb": HxApi.read_any(e, "callback")})
		indexed.sort_custom(func(a, b):
			if a["time"] == b["time"]: return a["idx"] < b["idx"]
			return a["time"] < b["time"])
		s._entries = indexed
		s._running = bool(start) if start != null else true
		s._completed = indexed.is_empty()
		active.append(s)
		return s
	static func tick(song_pos_ms: float) -> void:
		if active.is_empty(): return
		for s in active.duplicate():
			if s._destroyed or not s._running or s._completed:
				continue
			while s._next_idx < s._entries.size():
				var e: Dictionary = s._entries[s._next_idx]
				if song_pos_ms < float(e["time"]) * 1000.0 + s._start_time:
					break
				s._next_idx += 1
				if float(e["time"]) * 1000.0 + s._start_time < 0.0:
					ran_before_song = true
				HxApi.call_any(e["cb"], [])
				if s._destroyed or not s._running:
					break
			if not s._destroyed and s._next_idx >= s._entries.size():
				s._completed = true
				s._running = false
	static func clear_all() -> void:
		for s in active.duplicate():
			s._destroyed = true
			s._running = false
		active.clear()
		ran_before_song = false
	func hx_type_name() -> String: return "SongSequence"
	func hx_get_running() -> bool: return _running and not _completed
	func hx_set_running(v) -> void:
		if _destroyed or _completed: return
		var value := bool(v)
		if value != _running:
			var ps = HxApi.play_state
			if ps and is_instance_valid(ps):
				_start_time = ps.conductor.song_position - _start_time
			_running = value
	func hx_get_completed() -> bool: return _completed
	## SongSequence.startTime is an offset in milliseconds added to every event time.
	## Setting it must not discard events with negative times (countdown events).
	func hx_get_startTime() -> float: return _start_time
	func hx_set_startTime(v) -> void:
		_start_time = HxApi.num(v)
	func hx_get_currentTime() -> float:
		var ps = HxApi.play_state
		return (ps.conductor.song_position / 1000.0) if ps and is_instance_valid(ps) else 0.0
	func reset() -> void:
		if _destroyed: return
		_next_idx = 0
		_completed = _entries.is_empty()
		_running = true
	func destroy() -> void:
		_destroyed = true
		_running = false
		active.erase(self)

class FlxFlickerShim extends Shim:
	func hx_type_name() -> String: return "FlxFlicker"
	## flicker(object, duration, interval, endVisibility, forceRestart, completionCallback, progressCallback)
	func flicker(obj = null, duration = 1.0, interval = 0.04, end_visibility = true, _force = true, on_complete = null, _progress = null):
		var n := HxShims.node_of(obj)
		var h := TweenHandleQuiet.new()
		if n == null:
			return h
		var tw := HxShims.owner_node().create_tween()
		var iv := maxf(0.01, HxApi.num(interval, 0.04))
		var count := maxi(1, int(HxApi.num(duration, 1.0) / iv))
		for i in count:
			tw.tween_callback(func(): if is_instance_valid(n): n.visible = not n.visible)
			tw.tween_interval(iv)
		tw.tween_callback(func():
			if is_instance_valid(n): n.visible = bool(end_visibility)
			if on_complete != null: HxApi.call_any(on_complete, [h]))
		h.tw = tw
		return h
	func isFlickering(_obj = null) -> bool: return false
	func stopFlickering(_obj = null) -> void: pass

class TweenHandleQuiet extends Shim:
	var tw: Tween
	func hx_type_name() -> String: return "FlxFlicker"
	func stop() -> void:
		if tw and tw.is_valid(): tw.kill()
	func hx_call_any(_n: String, _a: Array): return null

# ------------------------------------------------------------------ static helper classes
class FlxAngleShim extends Shim:
	func hx_type_name() -> String: return "FlxAngle"
	func asRadians(d = 0.0) -> float: return deg_to_rad(HxApi.num(d))
	func asDegrees(r = 0.0) -> float: return rad_to_deg(HxApi.num(r))
	func hx_get_TO_RAD() -> float: return PI / 180.0
	func hx_get_TO_DEG() -> float: return 180.0 / PI

class FlxMathShim extends Shim:
	func hx_type_name() -> String: return "FlxMath"
	func lerp(a = 0.0, b = 0.0, t = 0.0) -> float: return lerpf(HxApi.num(a), HxApi.num(b), HxApi.num(t))
	func bound(v = 0.0, lo = null, hi = null) -> float:
		var x := HxApi.num(v)
		if lo != null: x = maxf(x, HxApi.num(lo))
		if hi != null: x = minf(x, HxApi.num(hi))
		return x
	func remapToRange(v = 0.0, s1 = 0.0, e1 = 1.0, s2 = 0.0, e2 = 1.0) -> float:
		return remap(HxApi.num(v), HxApi.num(s1), HxApi.num(e1), HxApi.num(s2), HxApi.num(e2))
	func roundDecimal(v = 0.0, p = 0) -> float:
		var m := pow(10.0, HxApi.num(p))
		return round(HxApi.num(v) * m) / m
	func inBounds(v = 0.0, lo = 0.0, hi = 0.0) -> bool: return HxApi.num(v) >= HxApi.num(lo) and HxApi.num(v) <= HxApi.num(hi)
	func hx_get_MAX_VALUE_FLOAT() -> float: return 1.79e308
	func hx_get_MIN_VALUE_FLOAT() -> float: return 5e-324
	func hx_get_MAX_VALUE_INT() -> int: return 2147483647
	func hx_get_MIN_VALUE_INT() -> int: return -2147483648

class MathUtilShim extends Shim:
	func hx_type_name() -> String: return "MathUtil"
	func smoothLerpPrecision(base = 0.0, target = 0.0, elapsed = 0.0, duration = 1.0, precision = 0.01) -> float:
		var d := maxf(0.0001, HxApi.num(duration, 1.0))
		return lerpf(HxApi.num(target), HxApi.num(base), pow(HxApi.num(precision, 0.01), HxApi.num(elapsed) / d))
	func smoothLerpDecay(base = 0.0, target = 0.0, elapsed = 0.0, half_life = 1.0) -> float:
		return lerpf(HxApi.num(target), HxApi.num(base), exp(-HxApi.num(elapsed) * HxApi.num(half_life, 1.0)))
	func coolLerp(base = 0.0, target = 0.0, ratio = 0.0) -> float:
		return HxApi.num(base) + HxApi.num(ratio) * HxApi.tree().root.get_process_delta_time() * 60.0 * (HxApi.num(target) - HxApi.num(base))
	func lerp(a = 0.0, b = 0.0, t = 0.0) -> float: return lerpf(HxApi.num(a), HxApi.num(b), HxApi.num(t))

class FlxSortShim extends Shim:
	var ASCENDING := -1
	var DESCENDING := 1
	func hx_type_name() -> String: return "FlxSort"
	func byValues(order = -1, a = 0.0, b = 0.0) -> int:
		var x := HxApi.num(a)
		var y := HxApi.num(b)
		if x < y: return int(order)
		if x > y: return -int(order)
		return 0

class PlaylistShim extends Shim:
	## PlayStatePlaylist statics written by menus / mod scripts (StoryMenuState.selectLevel, X-PANSION bonus week).
	## `full` keeps the playlist as it was assigned; scripts shift() the current song off playlistSongIds.
	static var stored := {}
	static var full: Array = []
	func hx_type_name() -> String: return "PlayStatePlaylist"
	func hx_set_playlistSongIds(v) -> void:
		var a: Array = (v as Array).duplicate() if v is Array else []
		stored["playlistSongIds"] = a
		full = a.duplicate()
	func hx_set_isStoryMode(v) -> void: stored["isStoryMode"] = bool(v)
	func hx_set_campaignId(v) -> void: stored["campaignId"] = str(v) if v != null else ""
	func hx_set_campaignTitle(v) -> void: stored["campaignTitle"] = str(v) if v != null else ""
	func hx_set_campaignDifficulty(v) -> void: stored["campaignDifficulty"] = str(v) if v != null else "normal"
	func hx_set_campaignScore(v) -> void: stored["campaignScore"] = int(HxApi.num(v))
	func hx_get_isStoryMode() -> bool:
		var p := HxShims.ps()
		return p != null and bool(p.params.get("story", false))
	func hx_get_campaignId() -> String:
		var p := HxShims.ps()
		return str(p.params.get("level_id", "")) if p else ""
	func hx_get_campaignScore() -> int:
		var p := HxShims.ps()
		return int(p.params.get("campaign_score", 0)) if p else 0
	func hx_get_campaignDifficulty() -> String:
		var p := HxShims.ps()
		return p.difficulty if p else "normal"
	func hx_get_playlistSongIds() -> Array:
		var p := HxShims.ps()
		if p: return p.params.get("playlist", [])
		if stored.has("playlistSongIds"): return stored["playlistSongIds"]
		return []
	func hx_get_campaignTitle() -> String:
		return str(stored.get("campaignTitle", ""))

class PreferencesShim extends Shim:
	func hx_type_name() -> String: return "Preferences"
	func hx_get_naughtyness() -> bool: return true
	func hx_get_flashingLights() -> bool: return true
	func hx_get_zoomCamera() -> bool: return true
	func hx_get_downscroll() -> bool: return bool(Save.downscroll) if "downscroll" in Save else false
	func hx_get_controlsScheme() -> String: return str(Save.controls_scheme)
	func hx_get_framerate() -> int: return 60
	func hx_get_strumlineBackgroundOpacity() -> float: return 0.0
	func hx_get_subtitles() -> bool: return bool(Save.subtitles) if "subtitles" in Save else true
	func hx_get_any(n: String):
		HxBridge.warn("unknown preference Preferences.%s" % n)
		return null

class GameOverShim extends Shim:
	var musicSuffix := ""
	var blueBallSuffix := ""
	var animationSuffix := ""
	var blueballed := false
	var _inst = null
	func hx_type_name() -> String: return "GameOverSubState"
	func reset_state() -> void:
		musicSuffix = ""
		blueBallSuffix = ""
		animationSuffix = ""
		blueballed = false
		_inst = null
	func hx_get_instance():
		var p := HxShims.ps()
		if p == null or not p.game_over: return null
		if _inst == null:
			_inst = QuietShim.new("GameOverSubState.instance").with({
				"cameraFollowPoint": VecShim.bind(p, "cam_follow"),
				"mustNotExit": false,
				"isEnding": false,
				"controls": ControlsShim.new(),
			})
		return _inst
	func playBlueBalledSFX() -> void: pass

class PauseShim extends Shim:
	var musicSuffix := ""
	func hx_type_name() -> String: return "PauseSubState"

class VideoCutsceneShim extends Shim:
	var onVideoStarted := SignalShim.new()
	var onVideoEnded := SignalShim.new()
	var onVideoPaused := SignalShim.new()
	var onVideoResumed := SignalShim.new()
	var onVideoRestarted := SignalShim.new()
	var _layer: Node = null
	func hx_type_name() -> String: return "VideoCutscene"
	static func _is_callable(v) -> bool:
		return v is HxInterp.HxFunction or v is Callable or v is HxInterp.HxBound
	## VideoCutscene.play(path, cutsceneTypeOrCallback, onFinishCallback): fullscreen libVLC video on top of the game.
	## Supports both V-Slice CutsceneType (STARTING/MIDSONG/ENDING) and mod callback functions as 2nd or 3rd arg.
	func play(path = "", cutscene_type = "CutsceneType.STARTING", on_finish = null) -> void:
		var p := HxShims.ps()
		var cb = null
		if _is_callable(cutscene_type):
			cb = cutscene_type
			cutscene_type = "CutsceneType.STARTING"
		elif _is_callable(on_finish):
			cb = on_finish
		var ending := str(cutscene_type).ends_with("ENDING")
		var midsong := str(cutscene_type).ends_with("MIDSONG")
		var host: Node = p if p != null else HxShims.owner_node()
		if host == null:
			return
		var lay = load("res://scripts/play/VideoPlayerLayer.gd").new()
		lay.path = str(path)
		_layer = lay
		if p != null and p.has_method("hx_video_begin"):
			p.hx_video_begin(midsong)
		lay.started.connect(func(): onVideoStarted.dispatch([]))
		lay.finished.connect(func(_skipped):
			_layer = null
			onVideoEnded.dispatch([])
			if p != null and is_instance_valid(p) and p.has_method("hx_video_end"):
				p.hx_video_end(midsong)
			if cb != null:
				HxApi.call_any(cb, [])
				return
			if p == null or not is_instance_valid(p): return
			if ending: p.hx_end_song_now()
			elif not midsong: p.hx_start_countdown())
		host.add_child(lay)
	func isPlaying() -> bool: return _layer != null and is_instance_valid(_layer)
	func finishVideo(_t = 0.5) -> void:
		if isPlaying(): _layer._finish(true)
	func showVideo() -> void: if isPlaying(): _layer.visible = true
	func hideVideo() -> void: if isPlaying(): _layer.visible = false
	func pauseVideo() -> void: pass
	func resumeVideo() -> void: pass
	func hx_call_any(_n: String, _a: Array): return null

class SignalShim extends Shim:
	var cbs: Array = []
	var once_cbs: Array = []
	func hx_type_name() -> String: return "FlxSignal"
	func hx_m_add(fn = null, once = false) -> void:
		if fn == null: return
		if bool(once):
			addOnce(fn)
			return
		if not cbs.has(fn): cbs.append(fn)
	func addOnce(fn = null) -> void:
		if fn != null:
			if not cbs.has(fn): cbs.append(fn)
			if not once_cbs.has(fn): once_cbs.append(fn)
	func hx_m_remove(fn = null) -> void:
		cbs.erase(fn)
		once_cbs.erase(fn)
	func removeAll() -> void:
		cbs.clear()
		once_cbs.clear()
	func has(fn = null) -> bool: return cbs.has(fn)
	func dispatch(args = []) -> void:
		if cbs.is_empty(): return
		var a: Array = args if args is Array else [args]
		for c in cbs.duplicate():
			if once_cbs.has(c):
				once_cbs.erase(c)
				cbs.erase(c)
			HxApi.call_any(c, a)

class CountdownShim extends Shim:
	func hx_type_name() -> String: return "Countdown"
	func performCountdown(_a = null) -> void:
		var p := HxShims.ps()
		if p: p.hx_start_countdown()
	func pauseCountdown() -> void: pass
	func resumeCountdown() -> void: pass
	func stopCountdown() -> void: pass
	func skipCountdown() -> void:
		var p := HxShims.ps()
		if p: p.hx_skip_countdown()
	func hx_call_any(_n: String, _a: Array): return null

## RetroCameraFade.fadeWhite / fadeBlack / fadeToBlack(camera, steps, time): stepped full-screen fades.
class RetroCameraFadeShim extends Shim:
	func hx_type_name() -> String: return "RetroCameraFade"
	func _fade(cam, color: Color, from_a: float, to_a: float, steps, time) -> void:
		var p := HxShims.ps()
		if p == null: return
		var which: String = cam.which if cam is HxApi.CameraShim else "game"
		var r: ColorRect = p.hx_overlay(which)
		r.color = Color(color.r, color.g, color.b, from_a)
		var n := maxi(1, int(HxApi.num(steps, 8)))
		var dt := maxf(0.01, HxApi.num(time, 1.0)) / n
		var tw := p.create_tween()
		for i in range(1, n + 1):
			var a := lerpf(from_a, to_a, float(i) / n)
			tw.tween_interval(dt)
			tw.tween_callback(func(): if is_instance_valid(r): r.color.a = a)
	func fadeWhite(cam = null, steps = 8, time = 1.0) -> void: _fade(cam, Color.WHITE, 0.0, 1.0, steps, time)
	func fadeToBlack(cam = null, steps = 8, time = 1.0) -> void: _fade(cam, Color.BLACK, 0.0, 1.0, steps, time)
	func fadeBlack(cam = null, steps = 8, time = 1.0) -> void: _fade(cam, Color.BLACK, 1.0, 0.0, steps, time)
	func fadeFromWhite(cam = null, steps = 8, time = 1.0) -> void: _fade(cam, Color.WHITE, 1.0, 0.0, steps, time)

class FunkinSpriteStatics extends Shim:
	func hx_type_name() -> String: return "FunkinSprite"
	func createSparrow(x = 0.0, y = 0.0, path = ""):
		var sh: HxApi.SpriteShim = HxApi.SpriteShim.make_new([x, y])
		sh.loadSparrow(path)
		return sh
	func createTextureAtlas(x = 0.0, y = 0.0, path = "", lib_or_settings = null, settings = null):
		var sh: HxApi.SpriteShim = HxApi.SpriteShim.make_new([x, y])
		sh.atlas_mode = true
		if lib_or_settings is String:
			sh.loadTextureAtlas(path, lib_or_settings, settings)
		elif lib_or_settings is Dictionary:
			sh.loadTextureAtlas(path, null, lib_or_settings)
		else:
			sh.loadTextureAtlas(path, null, settings)
		return sh
	func create(x = 0.0, y = 0.0, path = ""):
		var sh: HxApi.SpriteShim = HxApi.SpriteShim.make_new([x, y])
		if str(path) != "": sh.loadTexture(path)
		return sh

class AssetsShim extends Shim:
	func hx_type_name() -> String: return "Assets"
	func getText(p = "") -> String:
		var s := str(p)
		if s.begins_with("frag:"): return s
		return Paths.read_text(s)
	func exists(p = "", _t = null) -> bool: return Paths.exists(str(p))
	func getBitmapData(_p = "", _c = true): return null

## haxe.Json: parse / stringify (anonymous objects are Dictionaries in the bridge).
class JsonShim extends Shim:
	func hx_type_name() -> String: return "Json"
	func parse(text = ""):
		var j = JSON.new()
		if j.parse(str(text)) != OK:
			HxBridge.warn("Json.parse: " + j.get_error_message())
			return null
		return j.data
	func stringify(v = null, _replacer = null, space = null) -> String:
		return JSON.stringify(v, str(space) if space != null else "")

## funkin.util.ReflectUtil / Reflect: the members mods use (class names of states, anonymous fields).
class ReflectUtilShim extends Shim:
	func hx_type_name() -> String: return "ReflectUtil"
	func getClassNameOf(o = null) -> String:
		if o == null: return ""
		if o is HxApi.Shim and o.has_method("hx_class_path"): return o.hx_class_path()
		if o is HxApi.Shim: return str(o.hx_type_name())
		if o is Object and o.get_script(): return (o.get_script() as Script).resource_path.get_file().get_basename()
		return type_string(typeof(o))
	func getClassName(o = null) -> String: return getClassNameOf(o)
	func getAnonymousField(o = null, f = ""): return field(o, f)
	func setAnonymousField(o = null, f = "", v = null) -> void: setField(o, f, v)
	func hasAnonymousField(o = null, f = "") -> bool: return hasField(o, f)
	func getAnonymousFieldsOf(o = null) -> Array: return fields(o)
	func field(o = null, f = ""):
		if o is Dictionary: return o.get(str(f), null)
		if o is Object: return HxBridge.get_native_member(o, str(f)) if HxBridge.has_member(o, str(f)) else null
		return null
	func getProperty(o = null, f = ""): return field(o, f)
	func setField(o = null, f = "", v = null) -> void:
		if o is Dictionary: o[str(f)] = v
		elif o is Object: HxBridge.set_native_member(o, str(f), v)
	func setProperty(o = null, f = "", v = null) -> void: setField(o, f, v)
	func hasField(o = null, f = "") -> bool:
		if o is Dictionary: return o.has(str(f))
		if o is Object: return HxBridge.has_member(o, str(f))
		return false
	func fields(o = null) -> Array:
		return o.keys() if o is Dictionary else []
	func isObject(o = null) -> bool: return o is Dictionary or o is Object
	func hx_call_any(_n: String, _a: Array): return null

## FlxG.state: the current state, named like its V-Slice class (ReflectUtil.getClassNameOf(FlxG.state)).
class StateShim extends Shim:
	const NAMES := {"TitleState": "funkin.ui.title.TitleState", "MainMenuState": "funkin.ui.mainmenu.MainMenuState",
		"FreeplayState": "funkin.ui.freeplay.FreeplayState", "StoryMenuState": "funkin.ui.story.StoryMenuState",
		"OptionsState": "funkin.ui.options.OptionsState", "PlayState": "funkin.play.PlayState",
		"CharSelectState": "funkin.ui.charSelect.CharSelectSubState", "ModsState": "funkin.ui.options.ModsState",
		"CoolHUDOptionsState": "funkin.ui.options.OptionsState", "OffsetCalibrationState": "funkin.LatencyState"}
	var node: Node = null
	var _sub = null
	func set_substate(s) -> void: _sub = s
	func hx_type_name() -> String: return hx_class_path().get_slice(".", hx_class_path().get_slice_count(".") - 1)
	func hx_class_path() -> String:
		var n := "FlxState"
		if node and is_instance_valid(node) and node.get_script():
			n = (node.get_script() as Script).resource_path.get_file().get_basename()
		return NAMES.get(n, n)
	func hx_get_subState(): return _sub
	func hx_get_optionsCodex():
		if node and is_instance_valid(node) and node.has_method("get_hx_codex"):
			return node.get_hx_codex()
		return null
	func hx_get_members() -> Array: return []
	func hx_get_any(_k: String): return null
	func hx_set_any(_k: String, _v) -> void: pass
	func hx_call_any(_n: String, _a: Array): return null

## flixel.util.FlxSave: shared save slots (keyed by path/name) for mod options, persisted under user://hx_saves/.
class SaveDataShim extends Shim:
	var _d: Dictionary = {}
	func _init(d: Dictionary = {}) -> void: _d = d
	func hx_type_name() -> String: return "Object"
	func hx_get_any(k: String): return _d.get(k, null)
	func hx_set_any(k: String, v) -> void: _d[k] = v
	func hx_m_get(k = ""): return _d.get(str(k), null)
	func hx_m_set(k = "", v = null) -> void: _d[str(k)] = v
	func hx_m_remove(k = "") -> bool:
		var had := _d.has(str(k))
		_d.erase(str(k))
		return had
	func exists(k = "") -> bool: return _d.has(str(k))
	func keys() -> Array: return _d.keys()
	func clear() -> void: _d.clear()
	func erase(k = "") -> void: _d.erase(str(k))

class FlxSaveShim extends Shim:
	const SAVE_DIR := "user://hx_saves"
	static var _slots := {}
	var _key := ""
	var _data := {}
	var _data_shim: SaveDataShim = null
	func hx_type_name() -> String: return "FlxSave"
	func hx_get_data():
		if _data_shim == null or _data_shim._d != _data:
			_data_shim = SaveDataShim.new(_data)
		return _data_shim
	func hx_set_data(v) -> void:
		if v is SaveDataShim:
			_data = v._d
			_data_shim = v
			if _key != "": _slots[_key] = _data
		elif v is Dictionary:
			_data = v
			_data_shim = SaveDataShim.new(_data)
			if _key != "": _slots[_key] = _data
	static func _slot_file(key: String) -> String:
		var safe := ""
		for i in key.length():
			var ch := key[i]
			if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-":
				safe += ch
			else:
				safe += "_"
		if safe == "": safe = "default"
		return SAVE_DIR + "/" + safe + ".json"
	static func _load_disk(key: String) -> Dictionary:
		var p := _slot_file(key)
		if not FileAccess.file_exists(p): return {}
		var f := FileAccess.open(p, FileAccess.READ)
		if f == null: return {}
		var parsed = JSON.parse_string(f.get_as_text())
		return parsed if parsed is Dictionary else {}
	static func _save_disk(key: String, data: Dictionary) -> void:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE_DIR))
		var f := FileAccess.open(_slot_file(key), FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(data))
	func bind(name = "flixel", path = "") -> bool:
		_key = str(path) + "/" + str(name)
		if not _slots.has(_key): _slots[_key] = _load_disk(_key)
		_data = _slots[_key]
		return true
	func flush(_min_size = 0) -> bool:
		if _key != "":
			_slots[_key] = _data
			_save_disk(_key, _data)
		return true
	func mergeData(source = null, overwrite = false, _min_size = 0) -> bool:
		if source is Dictionary:
			for k in source.keys():
				if bool(overwrite) or not _data.has(k):
					_data[k] = source[k]
		return true
	func mergeDataFrom(name = "", path = "", overwrite = false, _erase = true, _min_size = 0) -> bool:
		var k := str(path) + "/" + str(name)
		if _slots.has(k): return mergeData(_slots[k], overwrite)
		return false
	func erase() -> bool:
		_data.clear()
		if _key != "": _save_disk(_key, _data)
		return true
	func close(_min_size = 0) -> bool:
		flush()
		return true
	func isBound() -> bool: return _key != ""
	func isEmpty() -> bool: return _data.is_empty()
	func destroy() -> void: pass

## funkin.modding.ModStore: key-value store shared across mod scripts.
class ModStoreShim extends Shim:
	static var _stores := {}
	func hx_type_name() -> String: return "ModStore"
	func hx_get_stores() -> Dictionary: return _stores
	func register(id = "", val = null) -> void: _stores[str(id)] = val
	func hx_m_get(id = ""): return _stores.get(str(id), null)
	func get_val(id = ""): return _stores.get(str(id), null)
	func hx_call_any(n: String, a: Array):
		if n == "get": return _stores.get(str(a[0]) if a.size() > 0 else "", null)
		return null

## funkin.data.notestyle.NoteStyleRegistry.instance.fetchEntry(id) -> the note style (id / name / fallback only).
class NoteStyleRegistryShim extends Shim:
	func hx_type_name() -> String: return "NoteStyleRegistry"
	func hx_get_instance(): return self
	func fetchEntry(id = ""):
		var sid := str(id)
		if not Paths.exists(Paths.data("notestyles/" + sid + ".json")):
			return null
		var ns := NoteStyle.fetch(sid)
		return QuietShim.new("NoteStyle").with({"id": sid, "_id": sid, "name": ns.data.get("name", sid) if ns and ns.data is Dictionary else sid,
			"getID": func(): return sid, "isHoldNotePixel": func(): return false})
	func hasEntry(id = "") -> bool: return Paths.exists(Paths.data("notestyles/" + str(id) + ".json"))
	func listEntryIds() -> Array: return []
	func fetchDefault(): return fetchEntry("funkin")
	func hx_call_any(_n: String, _a: Array): return null

class FullScreenScaleModeShim extends Shim:
	func hx_type_name() -> String: return "FullScreenScaleMode"
	func hx_get_gameNotchSize(): return VecShim.local(0, 0)
	func hx_get_gameCutoutSize(): return VecShim.local(0, 0)
	func hx_get_cutoutSize(): return VecShim.local(0, 0)
	func hx_get_wideScale():
		var vs: Vector2 = HxApi.tree().root.get_visible_rect().size
		return VecShim.local(vs.x / 1280.0, vs.y / 720.0)

class CustomConductorShim extends Shim:
	var c := Conductor.new()
	var _on_beat: SignalShim = null
	var _on_step: SignalShim = null
	var _prev_beat := -999999
	var _prev_step := -999999
	func hx_type_name() -> String: return "Conductor"
	func mapTimeChanges(tc = null) -> void:
		if not (tc is Array): return
		var list: Array = []
		for item in tc:
			if item is SongTimeChange:
				list.append(item)
			elif item is Dictionary:
				var stc := SongTimeChange.new()
				stc.time_stamp = HxApi.num(item.get("t", item.get("timeStamp", 0.0)))
				stc.bpm = HxApi.num(item.get("bpm", 100.0), 100.0)
				list.append(stc)
		if not list.is_empty():
			c.map_time_changes(list)
	func update(time_ms = 0.0, _apply_offsets = true) -> void:
		c.update(HxApi.num(time_ms))
		if c.current_beat != _prev_beat:
			var first := _prev_beat == -999999
			_prev_beat = c.current_beat
			if not first and _on_beat != null: _on_beat.dispatch([])
		if c.current_step != _prev_step:
			var first_s := _prev_step == -999999
			_prev_step = c.current_step
			if not first_s and _on_step != null: _on_step.dispatch([])
	func hx_get_onBeatHit():
		if _on_beat == null: _on_beat = SignalShim.new()
		return _on_beat
	func hx_get_onStepHit():
		if _on_step == null: _on_step = SignalShim.new()
		return _on_step
	func hx_get_songPosition() -> float: return c.song_position
	func hx_get_currentBeat() -> int: return c.current_beat
	func hx_get_currentStep() -> int: return c.current_step
	func hx_get_bpm() -> float: return c.bpm
	func hx_get_beatLengthMs() -> float: return c.beat_length_ms
	func hx_get_stepLengthMs() -> float: return c.step_length_ms
	func hx_get_stepLength() -> float: return c.step_length_ms
	func hx_get_combinedOffset() -> float: return c.instrumental_offset
	func getBeatTimeInMs(beat = 0.0) -> float: return c.get_beat_time_in_ms(HxApi.num(beat))
	func getStepTimeInMs(step = 0.0) -> float: return c.get_time_in_ms(HxApi.num(step)) # V-Slice: step -> ms
	func getTimeInMs(step = 0.0) -> float: return c.get_time_in_ms(HxApi.num(step))

class StageRegistryShim extends Shim:
	func hx_type_name() -> String: return "StageRegistry"
	func hx_get_instance(): return self
	static func list_all_stage_ids() -> Array:
		var seen := {}
		var base_dir := "res://assets/preload/data/stages"
		var da := DirAccess.open(base_dir)
		if da != null:
			da.list_dir_begin()
			var fn := da.get_next()
			while fn != "":
				if not da.current_is_dir() and fn.ends_with(".json"):
					seen[fn.get_basename()] = true
				fn = da.get_next()
			da.list_dir_end()
		for p in Paths.mod_files_under(base_dir + "/"):
			var s := str(p)
			if s.ends_with(".json"):
				seen[s.get_file().get_basename()] = true
		var out: Array = seen.keys()
		out.sort()
		return out
	func listEntryIds() -> Array: return list_all_stage_ids()
	func fetchEntryVersion(id = "") -> String:
		if id == null or str(id) == "": return "1.0.0"
		var j = Paths.json(Paths.data("stages/" + str(id) + ".json"))
		if j is Dictionary and j.has("version"):
			return str(j["version"])
		return "1.0.0"
	func parseEntryDataWithMigration(id = "", _version = null):
		if id == null or str(id) == "": return null
		var sid := str(id)
		var d := StageData.fetch(sid)
		if not d.is_empty():
			Stage.precache(sid)
		return d if not d.is_empty() else null
	func fetchEntry(id = ""):
		if id == null or str(id) == "": return null
		var sid := str(id)
		var d := StageData.fetch(sid)
		if d.is_empty():
			return null
		Stage.precache(sid)
		var stg := Stage.new()
		stg.stage_id = sid
		stg.data = d
		var host := HxApi.StageHost.new()
		host._stg = stg
		var inst = HxBridge.create("stage", sid, host)
		return inst if inst != null else host
	func hx_call_any(_n: String, _a: Array): return null

class SongRegistryShim extends Shim:
	func hx_type_name() -> String: return "SongRegistry"
	func hx_get_instance(): return self
	func fetchEntry(id = ""):
		var s := SongRegistry.fetch(str(id))
		return SongShim.make(s, str(id)) if s else null
	func parseMusicData(id = ""):
		var key := str(id)
		for p in [Paths.ROOT + "preload/music/" + key + "/" + key + "-metadata.json",
				Paths.ROOT + "shared/music/" + key + "/" + key + "-metadata.json",
				Paths.ROOT + "preload/data/music/" + key + ".json"]:
			if Paths.exists(p):
				var j = Paths.read_json(p)
				if j is Dictionary: return j
		return {"timeChanges": [{"t": 0, "bpm": 100}]}
	func hx_call_any(_n: String, _a: Array): return null

class EnumShim extends Shim:
	var ename := ""
	var values: Array = []
	func _init(n := "", v: Array = []) -> void:
		ename = n
		values = v
	func hx_type_name() -> String: return ename
	func hx_get_any(n: String): return ename + "." + n

## Accepts any call / property silently (features we intentionally do not emulate, e.g. phone cutouts).
## ScriptedFunkinSprite.init('ClassName', x, y, ...): instantiates the mod's script class (class Foo extends FunkinSprite).
class ScriptedInitShim extends Shim:
	var tname := ""
	func _init(n := "") -> void: tname = n
	func hx_type_name() -> String: return tname
	func init(cls_name = "", a = null, b = null, c = null, d = null):
		var args: Array = []
		for v in [a, b, c, d]:
			if v != null: args.append(v)
		return HxBridge.construct(str(cls_name), args, tname, 0)

## PlayState.instance.controls (Controls): the bits mod scripts poll.
class ControlsShim extends Shim:
	func hx_type_name() -> String: return "Controls"
	## V-Slice CUTSCENE_ADVANCE defaults: Enter / Z (desktop). Touch taps are folded in as well so a
	## tap advances custom dialogues even when the script was compiled without FEATURE_TOUCH_CONTROLS.
	func hx_get_CUTSCENE_ADVANCE() -> bool:
		if InputMap.has_action("accept") and Input.is_action_just_pressed("accept"):
			return true
		if HxShims.FlxKeysShim.just_pressed_keys.has(KEY_Z):
			return true
		return TouchUtilShim.cutscene_touch_advance()
	func hx_get_ACCEPT() -> bool: return InputMap.has_action("accept") and Input.is_action_just_pressed("accept")
	func hx_get_ACCEPT_P() -> bool: return hx_get_ACCEPT()
	func hx_get_BACK() -> bool: return InputMap.has_action("back") and Input.is_action_just_pressed("back")
	func hx_get_BACK_P() -> bool: return hx_get_BACK()
	func hx_get_PAUSE() -> bool: return false
	func getDialogueNameFromToken(_t = "", _s = false) -> String: return "ENTER"
	func hx_get_any(n: String):
		return false

class QuietShim extends Shim:
	var tname := ""
	func hx_iterator() -> Array:
		var m = props.get("members", null)
		return m if m is Array else []
	var props := {}
	func _init(n := "Object") -> void: tname = n
	func hx_type_name() -> String: return tname
	func hx_get_any(n: String): return props.get(n, null)
	func hx_set_any(n: String, v) -> void: props[n] = v
	func hx_call_any(n: String, a: Array):
		var v = props.get(n, null)
		if v is Callable and (v as Callable).is_valid():
			var c := v as Callable
			return c.callv(a.slice(0, mini(a.size(), c.get_argument_count())))
		return null
	func with(p: Dictionary) -> QuietShim:
		props = p
		return self

# ------------------------------------------------------------------ song (PlayState.instance.currentSong)
class SongShim extends Shim:
	var song: Song
	var id := ""
	static func make(s: Song, sid: String) -> SongShim:
		var o := SongShim.new()
		o.song = s
		o.id = sid
		return o
	func hx_type_name() -> String: return "Song"
	func hx_get_id() -> String: return id
	func hx_get_songName() -> String:
		var m = song.get_metadata("default") if song else null
		return m.song_name if m else id
	## getDifficulty(diffId, variation): chart notes of one difficulty (used for the 'picospeaker' chart).
	func getDifficulty(diff = null, variation = null, _strict = false):
		if song == null: return null
		var v := str(variation) if variation != null else "default"
		var chart = song.get_chart(v)
		if chart == null and v != "default": chart = song.get_chart("default")
		if chart == null: return null
		var d := str(diff) if diff != null else "normal"
		if not chart.notes.has(d): return null
		var notes: Array = []
		for n in chart.notes[d]:
			notes.append({"time": n.time, "data": n.data, "length": n.length, "kind": n.kind})
		var md = song.get_metadata(v)
		return {"notes": notes, "difficulty": d, "variation": v, "songName": md.song_name if md else song.get_song_name()}
	func listDifficulties(_v = null, _a = null, _b = null) -> Array: return []
	func hx_call_any(_n: String, _a: Array): return null

## Generic CanvasItem wrapper for HUD nodes exposed to scripts (strumlines, pause button).
class NodeShim extends Shim:
	var n: CanvasItem
	static func of(node) -> NodeShim:
		if node == null: return null
		var s := NodeShim.new()
		s.n = node
		return s
	func hx_type_name() -> String: return "FlxSprite"
	func hx_get_x() -> float: return n.position.x if n is Node2D else 0.0
	func hx_set_x(v) -> void: if n is Node2D: n.position.x = HxApi.num(v)
	func hx_get_y() -> float: return n.position.y if n is Node2D else 0.0
	func hx_set_y(v) -> void: if n is Node2D: n.position.y = HxApi.num(v)
	func hx_get_alpha() -> float: return n.modulate.a
	func hx_set_alpha(v) -> void: n.modulate.a = HxApi.num(v, 1.0)
	func hx_get_visible() -> bool: return n.visible
	func hx_set_visible(v) -> void: n.visible = bool(v)
	func configure(data = null) -> void:
		if is_instance_valid(n) and n.has_method("configure"): n.configure(data)
	func hx_get_width() -> float: return 100.0
	func hx_get_height() -> float: return 100.0
	func hx_get_zIndex() -> int: return n.z_index
	func hx_set_zIndex(v) -> void: n.z_index = int(HxApi.num(v))
	func hx_get_any(_k: String): return null
	func hx_set_any(_k: String, _v) -> void: pass
	func hx_call_any(_k: String, _a: Array): return null


## Save.instance.modOptions (Map): get/set/exists/remove, persisted in save.cfg.
class SaveMapShim extends Shim:
	var d := {}
	func _init() -> void:
		if Save and Save.cfg:
			d = Save.cfg.get_value("modOptions", "values", {})
	func hx_type_name() -> String: return "Map"
	func exists(k = "") -> bool: return d.has(str(k))
	func hx_m_get(k = ""): return d.get(str(k), null)
	func hx_m_set(k = "", v = null) -> void:
		d[str(k)] = v
		save()
	func hx_m_remove(k = "") -> bool:
		var had := d.has(str(k))
		d.erase(str(k))
		save()
		return had
	func keys() -> Array: return d.keys()
	func save() -> void:
		if Save and Save.cfg:
			Save.cfg.set_value("modOptions", "values", d)
			Save.cfg.save(Save.PATH)

## new FlxTweenManager(): our tweens already run on the scene clock, so it forwards to FlxTween and update() is a no-op.
class TweenManagerShim extends Shim:
	func hx_type_name() -> String: return "FlxTweenManager"
	func update(_e = 0.0) -> void: pass
	func clear() -> void: pass
	func destroy() -> void: pass
	func hx_call_any(name: String, args: Array):
		return HxBridge.call_native(HxBridge.globals["FlxTween"], name, args, "FlxTweenManager", 0)


## PlayState.playerStrumline / opponentStrumline: position, zIndex, visibility; the note groups are exposed as
## empty FlxTypedGroups (our notes are drawn in batch, not as sprites).
class HealthIconShim extends NodeShim:
	static func of_icon(node) -> NodeShim:
		if node == null: return null
		var s := HealthIconShim.new()
		s.n = node
		return s
	func hx_type_name() -> String: return "HealthIcon"
	func hx_get_characterId() -> String: return str(n.get("char_id")) if n != null else ""
	func hx_set_characterId(v) -> void: if n is HealthIcon: (n as HealthIcon).char_id = str(v)
	func hx_get_autoUpdate() -> bool: return (n as HealthIcon).auto_update if n is HealthIcon else true
	func hx_set_autoUpdate(v) -> void: if n is HealthIcon: (n as HealthIcon).auto_update = bool(v)
	func hx_get_width() -> float: return 150.0 * absf(n.scale.x) if n != null else 150.0
	func hx_get_height() -> float: return 150.0 * absf(n.scale.y) if n != null else 150.0
	# HealthIcon.gd draws centered on Node2D.position, while Flixel HealthIcon uses top-left x/y.
	func hx_get_x() -> float: return (n.position.x - hx_get_width() * 0.5) if n is Node2D else 0.0
	func hx_set_x(v) -> void:
		if n is Node2D: n.position.x = HxApi.num(v) + hx_get_width() * 0.5
	func hx_get_y() -> float: return (n.position.y - hx_get_height() * 0.5) if n is Node2D else 0.0
	func hx_set_y(v) -> void:
		if n is Node2D: n.position.y = HxApi.num(v) + hx_get_height() * 0.5
	func playAnimation(anim = "idle") -> void:
		if n is HealthIcon: (n as HealthIcon).play_animation(str(anim))
	func loadCharacter(id = "") -> void:
		if not (n is HealthIcon): return
		var hi := n as HealthIcon
		var cid := str(id) if id != null and str(id) != "" else hi.char_id
		hi.setup(cid, hi.is_player, hi.is_pixel, hi.icon_scale, hi.flip_x, hi.icon_offset, hi.should_bop)

class StrumlineShim extends NodeShim:
	var _on_incoming = null
	static func of_strum(node) -> StrumlineShim:
		if node == null: return null
		if node.has_meta("hx_strum_shim"): return node.get_meta("hx_strum_shim")
		var s := StrumlineShim.new()
		s.n = node
		node.set_meta("hx_strum_shim", s)
		return s
	func hx_type_name() -> String: return "Strumline"
	func hx_get_width() -> float: return float(n.get_width()) if n and n.has_method("get_width") else 4.0 * 112.0
	func hx_get_height() -> float: return float(n.get_height()) if n and n.has_method("get_height") else 104.0
	func hx_get_scrollSpeed() -> float:
		var ps = HxApi.play_state
		return float(ps.scroll_speed) if ps and is_instance_valid(ps) else 2.0
	func hx_get_isDownscroll() -> bool: return bool(n.get("downscroll"))
	func hx_get_showNotesplash() -> bool: return true
	func hx_get_strumlineNotes():
		var mems: Array = []
		if n and "strums" in n:
			for st in n.strums:
				mems.append(HxApi.SpriteShim.wrap(st))
		return QuietShim.new("FlxTypedSpriteGroup").with({"members": mems, "length": mems.size()})
	func hx_get_onNoteIncoming():
		if _on_incoming == null: _on_incoming = SignalShim.new()
		return _on_incoming
	var _bg := QuietShim.new("StrumlineBackground").with({"visible": false, "alpha": 0.0})
	func hx_get_background(): return _bg
	func hx_get_members() -> Array: return hx_get_strumlineNotes().props["members"]
	func getByIndex(idx = 0):
		var mems: Array = hx_get_members()
		var i := int(HxApi.num(idx))
		return mems[i] if i >= 0 and i < mems.size() else null
	var _hold_src: Array = []
	var _hold_list: Array = []
	var _hold_src_size := -1

	## V-Slice only exposes hold trails that have entered the render window and have not finished.
	## Returning every hold of the whole chart made scripts that iterate this group slower every step.
	func hx_get_holdNotes():
		var mems: Array = []
		var ps = HxApi.play_state
		if ps and is_instance_valid(ps) and n:
			var is_p := bool(n.get("is_player"))
			var src: Array = ps.player_notes if is_p else ps.opponent_notes
			if _hold_src_size != src.size() or not is_same(_hold_src, src):
				_hold_src = src
				_hold_src_size = src.size()
				_hold_list = []
				for item in src:
					if item.length > 0.0:
						_hold_list.append(item)
			var pos: float = ps.conductor.song_position
			var distance := 2400.0
			if n is Strumline and n.is_inside_tree():
				distance = (n as Strumline).render_distance_ms()
			for sn: SongNoteData in _hold_list:
				if sn.has_missed:
					continue
				if sn.time > pos + distance:
					continue
				var end_time := sn.time + sn.length
				if sn.has_been_hit:
					if sn.hold_done or sn.hold_dropped or pos >= end_time:
						continue
				elif pos >= end_time + 300.0:
					continue
				mems.append(ps._note_event(sn, is_p))
		return QuietShim.new("FlxTypedSpriteGroup").with({"members": mems, "length": mems.size()})
	func hx_get_notes():
		var mems: Array = []
		var ps = HxApi.play_state
		if ps and is_instance_valid(ps) and n:
			var is_p := bool(n.get("is_player"))
			var src: Array = ps.player_notes if is_p else ps.opponent_notes
			for sn in src:
				if not sn.has_been_hit and not sn.has_missed:
					mems.append(ps._note_event(sn, is_p))
		return QuietShim.new("FlxTypedSpriteGroup").with({"members": mems, "length": mems.size()})
	func hx_get_noteHoldCovers(): return QuietShim.new("FlxTypedSpriteGroup").with({"members": [], "length": 0})
	func hx_get_noteSplashes(): return QuietShim.new("FlxTypedSpriteGroup").with({"members": [], "length": 0})
	func hx_get_noteStyle():
		var ps = HxApi.play_state
		var ns = ps.note_style if ps and is_instance_valid(ps) else null
		return QuietShim.new("NoteStyle").with({"id": ns.id if ns else "funkin", "isHoldNoteCoverEnabled": func(): return true, "getHoldCoverOffsets": func(): return [0, 0]})
	func getXPos(dir = 0) -> float:
		var d := int(HxApi.num(dir)) % 4
		if n and n.has_method("lane_center"):
			return float(n.lane_center(d).x - Strumline.STRUMLINE_SIZE * float(n.get("strum_scale")) * 0.5)
		return float(d) * 112.0
	func hitNote(note = null, _rem = true) -> void:
		var raw = note.get("__raw", null) if note is Dictionary else null
		if raw is SongNoteData:
			var sn: SongNoteData = raw
			sn.has_been_hit = true
			sn.has_missed = false
			var dir: int = sn.get_direction()
			if n and n.has_method("play_confirm"): n.play_confirm(dir)
			if sn.length > 0:
				sn.hold_remaining = sn.length
				if n and n.has_method("play_cover"): n.play_cover(dir)
			var ps = HxApi.play_state
			if ps and is_instance_valid(ps) and ps.has_method("_set_player_vocals"):
				ps._set_player_vocals(true)
	func playNoteSplash(dir = 0) -> void:
		if n and n.has_method("play_splash"): n.play_splash(int(HxApi.num(dir)) % 4)
	func constructNoteHoldCover(): return null
	func hx_get_isPlayer() -> bool: return bool(n.get("is_player"))

## funkin.effects.IntervalShake.shake(object, duration, interval, startIntensity, endIntensity, ...)
class IntervalShakeShim extends Shim:
	func hx_type_name() -> String: return "IntervalShake"
	func start(obj = null, duration = 1.0, interval = 0.04, start_i = 0.0, end_i = 0.0, ease = null, done = null, prog = null):
		return shake(obj, duration, interval, start_i, end_i, ease, done, prog)
	func stop() -> void: pass
	func shake(obj = null, duration = 1.0, interval = 0.04, start_i = 0.0, end_i = 0.0, _ease = null, done = null, _prog = null):
		var node := HxShims.node_of(obj)
		if node == null:
			var o = HxShims.unwrap(obj)
			if o is NodeShim: node = o.n
			elif o is HxApi.StageHost: node = o._stg
		if not (node is Node2D) or not is_instance_valid(node):
			return null
		var n2: Node2D = node
		if n2.has_meta("hx_shaking"):
			return null
		n2.set_meta("hx_shaking", true)
		var base := n2.position
		var dur := maxf(HxApi.num(duration, 1.0), 0.01)
		var step := maxf(HxApi.num(interval, 0.04), 0.016)
		var si := HxApi.num(start_i)
		var ei := HxApi.num(end_i)
		var w := 1280.0
		var tw := n2.create_tween()
		var t := 0.0
		while t < dur:
			var k := t / dur
			var amp := lerpf(si, ei, k) * w
			tw.tween_callback(func(): if is_instance_valid(n2): n2.position = base + Vector2(randf_range(-amp, amp), randf_range(-amp, amp)))
			tw.tween_interval(step)
			t += step
		tw.tween_callback(func():
			if is_instance_valid(n2):
				n2.position = base
				n2.remove_meta("hx_shaking")
			if done != null: HxApi.call_any(done, [null]))
		return null


## funkin.modding.module.ModuleHandler: getModule(id) finds a running module instance (modules live in PlayState).
class ModuleHandlerShim extends Shim:
	func hx_type_name() -> String: return "ModuleHandler"
	func getModule(id = ""):
		var m = HxBridge.get_module(str(id))
		if m != null: return m
		var ps = HxApi.play_state
		if ps != null and is_instance_valid(ps):
			for inst in ps.hx_scripts:
				if inst is HxInterp.HxInstance and inst.super_args.size() > 0 and str(inst.super_args[0]) == str(id):
					return inst
		return null
	func callEvent(_e = null) -> void: pass
	func hx_call_any(_n: String, _a: Array): return null


# ------------------------------------------------------------------ Round 16 shims (TouchUtil, MiddleNote, VivaciousIntro, Freeplay capsules)
class TouchUtilShim extends Shim:
	static var active_touches := {}        # finger_id -> Vector2
	static var just_pressed_touches := {}  # finger_id -> Vector2
	static var just_released_touches := {} # finger_id -> Vector2
	static var last_pos := Vector2.ZERO
	static var _target_rects := {}         # instance_id -> [Rect2, frame_id, WeakRef]
	static func _node_screen_rect(n: Node) -> Rect2:
		if n is FunkinSprite:
			var fs: FunkinSprite = n
			var xf: Transform2D = fs.get_global_transform_with_canvas()
			var fsz: Vector2 = fs.frame_size()
			if fsz == Vector2.ZERO: fsz = Vector2(40.0, 40.0)
			var origin := -fsz * 0.5 if fs.centered else Vector2.ZERO
			if fs.has_meta("hx_story_script"):
				origin -= fs.offset + fs.get_anim_offsets()
			var p0: Vector2 = xf * origin
			var p1: Vector2 = xf * (origin + fsz)
			var r := Rect2(p0, p1 - p0).abs()
			if r.size.x < 40.0: r = r.grow_individual((40.0 - r.size.x) * 0.5, 0, (40.0 - r.size.x) * 0.5, 0)
			if r.size.y < 40.0: r = r.grow_individual(0, (40.0 - r.size.y) * 0.5, 0, (40.0 - r.size.y) * 0.5)
			if fs.get_meta("hx_transparent_hitbox", false) and str(fs.get_meta("hx_cam", "game")) == "game":
				r = r.grow(48.0)
			return r
		if n is Control:
			return (n as Control).get_global_rect()
		if n is Node2D:
			return Rect2((n as Node2D).global_position - Vector2(40, 40), Vector2(80, 80))
		return Rect2()
	static func _register_target(n: Node, r: Rect2) -> void:
		if not (n is FunkinSprite) or not n.visible:
			return
		var ps = HxApi.play_state
		var cam := str(n.get_meta("hx_cam", "game"))
		if (cam == "hud" or cam == "game") and (ps == null or not is_instance_valid(ps) or n != ps.pause_button):
			_target_rects[n.get_instance_id()] = [r, Engine.get_process_frames(), weakref(n), cam]
	static func hits_script_target(pos: Vector2) -> bool:
		var cur_f := Engine.get_process_frames()
		for id in _target_rects.keys():
			var entry: Array = _target_rects[id]
			var cam: String = str(entry[3]) if entry.size() > 3 else "hud"
			# World-space hitboxes (e.g. Expurgation GF dodge) only block note lanes while actively polled.
			if cam == "game" and cur_f - int(entry[1]) > 6:
				_target_rects.erase(id)
				continue
			var wr: WeakRef = entry[2] if entry.size() > 2 else null
			var obj = wr.get_ref() if wr != null else null
			if obj != null and is_instance_valid(obj) and obj is Node and (obj as Node).is_inside_tree():
				if obj is CanvasItem and not (obj as CanvasItem).visible:
					_target_rects.erase(id)
					continue
				var live_r := _node_screen_rect(obj)
				entry[0] = live_r
				if live_r.has_point(pos):
					return true
			else:
				if cur_f - int(entry[1]) > 30:
					_target_rects.erase(id)
					continue
				if (entry[0] as Rect2).has_point(pos):
					return true
		return false
	static func clear_targets() -> void:
		_target_rects.clear()
		reset_touches()
	static func reset_touches() -> void:
		active_touches.clear()
		just_pressed_touches.clear()
		just_released_touches.clear()
	static func notify_touch(pressed: bool, pos: Vector2, index := 0) -> void:
		last_pos = pos
		if pressed:
			if not active_touches.has(index):
				just_pressed_touches[index] = pos
			active_touches[index] = pos
		else:
			if active_touches.has(index):
				active_touches.erase(index)
				just_released_touches[index] = pos
	static func notify_drag(pos: Vector2, index := 0) -> void:
		last_pos = pos
		if active_touches.has(index):
			active_touches[index] = pos
		if just_pressed_touches.has(index):
			just_pressed_touches[index] = pos
	static func end_frame() -> void:
		just_pressed_touches.clear()
		just_released_touches.clear()
	func hx_type_name() -> String: return "TouchUtil"
	func hx_get_justPressed() -> bool: return not just_pressed_touches.is_empty()
	## A tap this frame that is not on the mobile pause button (counts as advancing a cutscene).
	static func cutscene_touch_advance() -> bool:
		if just_pressed_touches.is_empty():
			return false
		var ps = HxApi.play_state
		var pb = null
		if ps != null and is_instance_valid(ps):
			pb = ps.pause_button
		if pb == null or not is_instance_valid(pb) or not pb.visible or not pb.is_visible_in_tree():
			return true
		var r := _node_screen_rect(pb).grow(20.0)
		for pos in just_pressed_touches.values():
			if not r.has_point(pos):
				return true
		return false
	func hx_get_justReleased() -> bool: return not just_released_touches.is_empty()
	func hx_get_pressed() -> bool: return not active_touches.is_empty()
	func hx_get_touch():
		if not just_pressed_touches.is_empty():
			var p: Vector2 = just_pressed_touches.values().back()
			return VecShim.local(p.x, p.y)
		if not active_touches.is_empty():
			var p: Vector2 = active_touches.values().back()
			return VecShim.local(p.x, p.y)
		if not just_released_touches.is_empty():
			var p: Vector2 = just_released_touches.values().back()
			return VecShim.local(p.x, p.y)
		return null
	func overlaps(obj = null, cam = null) -> bool:
		return overlapsComplex(obj, cam)
	func overlapsComplex(obj = null, _cam = null) -> bool:
		if obj is Array:
			for item in obj:
				if overlapsComplex(item, _cam):
					return true
			return false
		var n := HxShims.node_of(obj)
		if n == null or not is_instance_valid(n): return false
		var r := _node_screen_rect(n)
		_register_target(n, r)
		if not just_pressed_touches.is_empty():
			for p in just_pressed_touches.values():
				if r.has_point(p):
					return true
			return false
		if not active_touches.is_empty():
			for p in active_touches.values():
				if r.has_point(p):
					return true
			return false
		if not just_released_touches.is_empty():
			for p in just_released_touches.values():
				if r.has_point(p):
					return true
			return false
		return false
	## TouchUtil.pressAction: true on the release frame while the touch is over the object.
	func pressAction(obj = null, cam = null, _prec = false) -> bool:
		if obj is Array:
			var hit := false
			for item in obj:
				if pressAction(item, cam, _prec):
					hit = true
			return hit
		var n := HxShims.node_of(obj)
		if n != null and is_instance_valid(n):
			_register_target(n, _node_screen_rect(n))
		if just_released_touches.is_empty():
			return false
		if obj == null:
			return true
		if n == null or not is_instance_valid(n): return false
		var r := _node_screen_rect(n)
		for p in just_released_touches.values():
			if r.has_point(p):
				return true
		return false
	func hx_call_any(_n: String, _a: Array): return false

class GRhythmUtilShim extends Shim:
	func hx_type_name() -> String: return "GRhythmUtil"
	func getNoteY(time = 0.0, scroll_speed = 2.0, is_downscroll = false, conductor = null) -> float:
		var song_pos := 0.0
		if conductor != null and conductor.has_method("hx_get_songPosition"):
			song_pos = float(conductor.hx_get_songPosition())
		elif HxApi.play_state != null and is_instance_valid(HxApi.play_state):
			song_pos = float(HxApi.play_state.conductor.song_position)
		var dy := (HxApi.num(time) - song_pos) * 0.45 * HxApi.num(scroll_speed, 2.0)
		return -dy if bool(is_downscroll) else dy
	func processWindow(note = null) -> void:
		if note == null: return
		var nd = HxApi.read_any(note, "noteData")
		var nt := HxApi.num(HxApi.read_any(nd, "time")) if nd != null else 0.0
		var song_pos := float(HxApi.play_state.conductor.song_position) if HxApi.play_state and is_instance_valid(HxApi.play_state) else 0.0
		var diff := song_pos - nt
		HxApi.write_any(note, "mayHit", absf(diff) <= 160.0)
		HxApi.write_any(note, "hasMissed", diff > 160.0)

class ScoringShim extends Shim:
	var PBOT1_MAX_SCORE := 500
	var PBOT1_SCORING_OFFSET := 54.99
	var PBOT1_SCORING_SLOPE := 0.080
	var PBOT1_MIN_SCORE := 9.0
	var PBOT1_MISS_SCORE := -100
	var PBOT1_PERFECT_THRESHOLD := 5.0
	var PBOT1_MISS_THRESHOLD := 160.0
	var PBOT1_SICK_THRESHOLD := 45.0
	var PBOT1_GOOD_THRESHOLD := 90.0
	var PBOT1_BAD_THRESHOLD := 135.0
	var PBOT1_SHIT_THRESHOLD := 160.0
	func hx_type_name() -> String: return "Scoring"
	func scoreNote(diff = 0.0, _system = "PBOT1") -> int:
		var ps = HxApi.play_state
		if ps != null and is_instance_valid(ps) and ps.has_method("score_note_pbot1"):
			return ps.score_note_pbot1(HxApi.num(diff))
		var ad := absf(HxApi.num(diff))
		if ad <= 45.0: return 500
		if ad <= 90.0: return 350
		if ad <= 135.0: return 200
		return 100
	func judgeNote(diff = 0.0, _system = "PBOT1") -> String:
		var ad := absf(HxApi.num(diff))
		if ad <= 45.0: return "sick"
		if ad <= 90.0: return "good"
		if ad <= 135.0: return "bad"
		return "shit"
	func getMissScore() -> int: return -10

class FlxKeyShim extends Shim:
	var NONE := -1
	var SPACE := 32
	func hx_type_name() -> String: return "FlxKey"
	func fromString(s = "") -> int:
		var u := str(s).to_upper()
		if u == "SPACE": return 32
		if u == "NONE" or u == "": return -1
		return u.unicode_at(0) if u.length() > 0 else -1

class FlxKeysSubShim extends Shim:
	var mode := "pressed"
	func _init(m := "pressed") -> void: mode = m
	func hx_type_name() -> String: return "FlxKeyList"
	func hx_get_any(name: String) -> bool:
		return FlxKeysShim._check_single(name, mode)

class FlxKeysShim extends Shim:
	static var active_keys := {}
	static var just_pressed_keys := {}
	static var just_released_keys := {}
	var justPressed := FlxKeysSubShim.new("justPressed")
	var pressed := FlxKeysSubShim.new("pressed")
	var justReleased := FlxKeysSubShim.new("justReleased")
	func hx_type_name() -> String: return "FlxKeyboard"
	static func notify_key(keycode: int, is_down: bool) -> void:
		if keycode <= 0: return
		if is_down:
			if not active_keys.has(keycode):
				just_pressed_keys[keycode] = true
			active_keys[keycode] = true
		else:
			active_keys.erase(keycode)
			just_released_keys[keycode] = true
	static func end_frame() -> void:
		just_pressed_keys.clear()
		just_released_keys.clear()
	static func reset_keys() -> void:
		active_keys.clear()
		just_pressed_keys.clear()
		just_released_keys.clear()
	static func flixel_to_godot_key(code) -> int:
		if code == null: return 0
		if code is String:
			var u := (code as String).strip_edges().to_upper()
			if u == "" or u == "NONE": return 0
			if u == "ANY": return -2
			match u:
				"SPACE": return KEY_SPACE
				"ENTER", "RETURN": return KEY_ENTER
				"ESCAPE", "ESC": return KEY_ESCAPE
				"TAB": return KEY_TAB
				"BACKSPACE": return KEY_BACKSPACE
				"SHIFT": return KEY_SHIFT
				"CONTROL", "CTRL": return KEY_CTRL
				"ALT": return KEY_ALT
				"LEFT": return KEY_LEFT
				"UP": return KEY_UP
				"RIGHT": return KEY_RIGHT
				"DOWN": return KEY_DOWN
				"ZERO": return KEY_0
				"ONE": return KEY_1
				"TWO": return KEY_2
				"THREE": return KEY_3
				"FOUR": return KEY_4
				"FIVE": return KEY_5
				"SIX": return KEY_6
				"SEVEN": return KEY_7
				"EIGHT": return KEY_8
				"NINE": return KEY_9
			if u.length() == 1:
				var ch := u.unicode_at(0)
				if ch >= 65 and ch <= 90: return KEY_A + (ch - 65)
				if ch >= 48 and ch <= 57: return KEY_0 + (ch - 48)
			if u.begins_with("F") and u.substr(1).is_valid_int():
				var fn := int(u.substr(1))
				if fn >= 1 and fn <= 12: return KEY_F1 + (fn - 1)
			return 0
		if code is int or code is float:
			var c := int(code)
			if c <= 0: return 0
			if c == 32: return KEY_SPACE
			if c >= 65 and c <= 90: return KEY_A + (c - 65)
			if c >= 48 and c <= 57: return KEY_0 + (c - 48)
			if c >= 96 and c <= 105: return KEY_KP_0 + (c - 96)
			if c >= 112 and c <= 123: return KEY_F1 + (c - 112)
			match c:
				8: return KEY_BACKSPACE
				9: return KEY_TAB
				13: return KEY_ENTER
				16: return KEY_SHIFT
				17: return KEY_CTRL
				18: return KEY_ALT
				27: return KEY_ESCAPE
				37: return KEY_LEFT
				38: return KEY_UP
				39: return KEY_RIGHT
				40: return KEY_DOWN
			return 0
		return 0
	static func key_name_from_flixel(code) -> String:
		if code == null: return "NONE"
		if code is String: return (code as String).to_upper()
		var c := int(HxApi.num(code, -1))
		if c <= 0: return "NONE"
		if c == 32: return "SPACE"
		if c >= 65 and c <= 90: return String.chr(c)
		if c >= 48 and c <= 57: return String.chr(c)
		if c >= 112 and c <= 123: return "F" + str(c - 111)
		match c:
			8: return "BACKSPACE"
			9: return "TAB"
			13: return "ENTER"
			16: return "SHIFT"
			17: return "CTRL"
			18: return "ALT"
			27: return "ESCAPE"
			37: return "LEFT"
			38: return "UP"
			39: return "RIGHT"
			40: return "DOWN"
		return str(c)
	static func _check_single(code, mode: String) -> bool:
		var gk := flixel_to_godot_key(code)
		if gk == 0: return false
		if gk == -2:
			match mode:
				"justPressed": return not just_pressed_keys.is_empty()
				"justReleased": return not just_released_keys.is_empty()
				_: return not active_keys.is_empty()
		match mode:
			"justPressed": return just_pressed_keys.has(gk)
			"justReleased": return just_released_keys.has(gk)
			_: return active_keys.has(gk) or Input.is_key_pressed(gk)
	func anyJustPressed(codes = null) -> bool:
		if not (codes is Array): return _check_single(codes, "justPressed")
		for c in codes:
			if _check_single(c, "justPressed"): return true
		return false
	func anyPressed(codes = null) -> bool:
		if not (codes is Array): return _check_single(codes, "pressed")
		for c in codes:
			if _check_single(c, "pressed"): return true
		return false
	func anyJustReleased(codes = null) -> bool:
		if not (codes is Array): return _check_single(codes, "justReleased")
		for c in codes:
			if _check_single(c, "justReleased"): return true
		return false

class InputUtilShim extends Shim:
	func hx_type_name() -> String: return "InputUtil"
	func getKeyName(code = null) -> String:
		return FlxKeysShim.key_name_from_flixel(code)

class PolymodHandlerShim extends Shim:
	func hx_type_name() -> String: return "PolymodHandler"
	func hx_get_loadedModIds() -> Array:
		return Paths.enabled_mod_ids()

class PlayerSettingsShim extends Shim:
	func hx_type_name() -> String: return "PlayerSettings"
	func hx_get_player1():
		var ctrl := QuietShim.new("Controls").with({
			"UI_LEFT_P": Input.is_action_just_pressed("menu_left"),
			"UI_RIGHT_P": Input.is_action_just_pressed("menu_right"),
			"UI_UP_P": Input.is_action_just_pressed("menu_up"),
			"UI_DOWN_P": Input.is_action_just_pressed("menu_down"),
			"ACCEPT": Input.is_action_just_pressed("ui_accept"),
			"BACK": Input.is_action_just_pressed("ui_cancel"),
			"active": true,
			"getDialogueNameFromToken": func(t = "", _s = false):
				var tok := str(t).to_upper()
				if tok == "FREEPLAY_LEFT": return "Q"
				if tok == "FREEPLAY_RIGHT": return "E"
				if tok == "BACK": return "ESC"
				return "ENTER",
		})
		return QuietShim.new("PlayerSettings").with({"controls": ctrl})

class VocalsShim extends Shim:
	var ps: Node
	static func make(p: Node) -> VocalsShim:
		var v := VocalsShim.new(); v.ps = p; return v
	func hx_type_name() -> String: return "VoicesGroup"
	func pause() -> void:
		if ps and is_instance_valid(ps):
			for pl in ps.player_voices + ps.opponent_voices:
				if is_instance_valid(pl): pl.stream_paused = true
	func resume() -> void:
		if ps and is_instance_valid(ps):
			for pl in ps.player_voices + ps.opponent_voices:
				if is_instance_valid(pl): pl.stream_paused = false
	func hx_get_volume() -> float: return 1.0
	func hx_set_volume(val) -> void:
		var db := linear_to_db(maxf(0.0001, HxApi.num(val, 1.0)))
		if ps and is_instance_valid(ps):
			for pl in ps.player_voices + ps.opponent_voices:
				if is_instance_valid(pl):
					pl.volume_db = db
					if ps.has_method("mark_script_vocal_volume"):
						ps.mark_script_vocal_volume(pl)
	func hx_get_playerVolume() -> float: return 1.0
	func hx_set_playerVolume(val) -> void:
		var db := linear_to_db(maxf(0.0001, HxApi.num(val, 1.0)))
		if ps and is_instance_valid(ps):
			for pl in ps.player_voices:
				if is_instance_valid(pl):
					pl.volume_db = db
					if ps.has_method("mark_script_vocal_volume"):
						ps.mark_script_vocal_volume(pl)
	func hx_get_opponentVolume() -> float: return 1.0
	func hx_set_opponentVolume(val) -> void:
		var db := linear_to_db(maxf(0.0001, HxApi.num(val, 1.0)))
		if ps and is_instance_valid(ps):
			for pl in ps.opponent_voices:
				if is_instance_valid(pl): pl.volume_db = db

class SongNoteDataShim extends Shim:
	var time := 0.0
	var data := 0
	var length := 0.0
	var kind := ""
	static func make(args: Array) -> SongNoteDataShim:
		var s := SongNoteDataShim.new()
		s.time = HxApi.arg(args, 0)
		s.data = int(HxApi.arg(args, 1))
		s.length = HxApi.arg(args, 2)
		s.kind = str(args[3]) if args.size() > 3 and args[3] != null else ""
		return s
	var params: Array = []
	func hx_type_name() -> String: return "SongNoteData"
	# SongNoteData.getDirection(numStrums = 4) / getMustHitNote(numStrums = 4): scripts may pass the key count.
	func getDirection(_num_strums = 4) -> int: return data % 4
	func getMustHitNote(_num_strums = 4) -> bool: return data < 4
	func getParam(param_name = ""):
		var key := str(param_name)
		for p in params:
			if p is Dictionary and str(p.get("n", p.get("name", ""))) == key:
				return p.get("v", p.get("value", null))
		return null

class NoteSpriteShim extends HxApi.SpriteShim:
	var noteData = null
	var mayHit := false
	var hasMissed := false
	var hasBeenHit := false
	var handledMiss := false
	static func make(args: Array) -> NoteSpriteShim:
		var s := FunkinSprite.new()
		HxApi.track_node(s)
		var sh := NoteSpriteShim.new()
		sh.spr = s
		sh.animation = HxApi.AnimShim.new()
		sh.animation.owner = sh
		s.set_meta("hx_shim", sh)
		var dir := int(HxApi.arg(args, 1)) if args.size() > 1 else 0
		var dirs := ["purple", "blue", "green", "red"]
		if Paths.exists(Paths.image("NOTE_assets", ".png")):
			s.load_sparrow("NOTE_assets")
			s.add_by_prefix("scroll", dirs[dir % 4] + "0", 24, false)
			s.play("scroll")
			s.scale = Vector2(0.7, 0.7)
		return sh
	func hx_type_name() -> String: return "NoteSprite"
	func getParam(param_name = ""):
		if noteData != null:
			var fn = HxApi.read_any(noteData, "getParam")
			if fn != null: return HxApi.call_any(fn, [param_name])
		return null

class VideoBitmapShim extends Shim:
	var owner = null
	var volumeAdjust: float = 1.0
	var onFormatSetup: SignalShim = null
	var onEndReached: SignalShim = null
	var onEncounteredError: SignalShim = null
	func hx_type_name() -> String: return "VideoBitmap"
	func hx_get_isPlaying() -> bool: return owner != null and owner._is_playing
	func hx_get_volumeAdjust() -> float: return volumeAdjust
	func hx_set_volumeAdjust(v) -> void:
		volumeAdjust = HxApi.num(v, 1.0)
		if owner != null: owner._apply_volume()
	func hx_get_time() -> float:
		if owner != null and owner._vlc and is_instance_valid(owner._vlc) and owner._vlc.has_method("get_time"):
			return float(owner._vlc.call("get_time"))
		return 0.0
	func hx_set_time(v) -> void:
		if owner != null and owner._vlc and is_instance_valid(owner._vlc) and owner._vlc.has_method("set_time"):
			owner._vlc.call("set_time", int(maxf(0.0, HxApi.num(v, 0.0))), false)
	func hx_get_bitmapData():
		var sz: Vector2i = owner._video_size if owner != null else Vector2i(1280, 720)
		return QuietShim.new("BitmapData").with({"width": sz.x, "height": sz.y})
	func play() -> bool: return owner.play() if owner != null else false
	func pause() -> void:
		if owner != null: owner.pause()
	func resume() -> void:
		if owner != null: owner.resume()
	func stop() -> void:
		if owner != null: owner.stop()
	func hx_call_any(_n: String, _a: Array): return null

class _VideoTicker extends Node:
	var video_shim = null
	var _last_tex: Texture2D = null
	var _last_sz := Vector2i.ZERO
	var _last_time := -1.0
	var _stall := 0.0
	func _process(delta: float) -> void:
		if video_shim == null or video_shim._vlc == null or not is_instance_valid(video_shim._vlc) or video_shim.spr == null or not is_instance_valid(video_shim.spr):
			return
		var vlc: Object = video_shim._vlc
		var tex: Texture2D = null
		if vlc.has_method("get_texture"):
			tex = vlc.call("get_texture")
		elif vlc.has_method("get_video_texture"):
			tex = vlc.call("get_video_texture")
		if tex != null:
			var sz := Vector2i(int(tex.get_size().x), int(tex.get_size().y))
			if tex != _last_tex or (sz.x > 0 and sz.y > 0 and sz != _last_sz):
				_last_tex = tex
				if sz.x > 1 and sz.y > 1:
					_last_sz = sz
					video_shim._video_size = sz
					video_shim.spr.load_texture(tex)
					if not video_shim._format_dispatched:
						video_shim._format_dispatched = true
						video_shim._on_format.dispatch([])
			if video_shim._is_playing:
				video_shim.spr.queue_redraw()
		if video_shim._want_paused and vlc.has_method("get_state") and int(vlc.call("get_state")) == 3:
			video_shim._pause_vlc()
		if video_shim._is_playing:
			var t := float(vlc.call("get_time")) if vlc.has_method("get_time") else -1.0
			var length := float(vlc.call("get_length")) if vlc.has_method("get_length") else -1.0
			if t != _last_time:
				_last_time = t
				_stall = 0.0
			else:
				_stall += delta
			if length > 0.0 and t >= length - 50.0 and _stall > 0.35:
				video_shim._is_playing = false
				if not video_shim._manual_stop and not video_shim._end_dispatched:
					video_shim._end_dispatched = true
					video_shim._on_end.dispatch([])

## funkin.graphics.video.FunkinVideoSprite (VivaciousIntro, PVE_VideoModule, etc.) backed by godot-vlc when available.
class FunkinVideoSpriteShim extends HxApi.SpriteShim:
	static var active_videos: Array = []
	static func set_all_paused(p: bool) -> void:
		for v in active_videos:
			if v._vlc and is_instance_valid(v._vlc):
				if p:
					v._pause_vlc()
				elif v._is_playing and not v._want_paused:
					# Script-paused videos (play(); pause(); until an event resumes them) stay paused.
					v._vlc.call("play")
	static func clear_all() -> void:
		for v in active_videos.duplicate():
			v.destroy()
		active_videos.clear()
	var _vlc: Control = null
	var _ticker: _VideoTicker = null
	var _path := ""
	var _on_format: SignalShim = null
	var _on_end: SignalShim = null
	var _on_error: SignalShim = null
	var _manual_stop := false
	var _is_playing := false
	var _format_dispatched := false
	var _end_dispatched := false
	var _video_size := Vector2i(1280, 720)
	var _want_paused := false   # script asked for pause; re-applied once playback actually starts
	var _bitmap: VideoBitmapShim = null
	static func make(args: Array) -> FunkinVideoSpriteShim:
		var s := FunkinSprite.new()
		HxApi.track_node(s)
		var sh := FunkinVideoSpriteShim.new()
		sh.spr = s
		sh.animation = HxApi.AnimShim.new()
		sh.animation.owner = sh
		sh._on_format = SignalShim.new()
		sh._on_end = SignalShim.new()
		sh._on_error = SignalShim.new()
		sh._bitmap = VideoBitmapShim.new()
		sh._bitmap.owner = sh
		sh._bitmap.onFormatSetup = sh._on_format
		sh._bitmap.onEndReached = sh._on_end
		sh._bitmap.onEncounteredError = sh._on_error
		s.set_meta("hx_shim", sh)
		sh.hx_super_new(args)
		active_videos.append(sh)
		return sh
	func hx_type_name() -> String: return "FunkinVideoSprite"
	func hx_get_bitmap(): return _bitmap
	func _apply_volume() -> void:
		if _vlc and is_instance_valid(_vlc) and _vlc.has_method("set_volume"):
			var vol: float = _bitmap.volumeAdjust if _bitmap != null else 1.0
			_vlc.call("set_volume", int(clampf(vol * 100.0, 0.0, 100.0)))
	func load(path = "", _opts = null) -> bool:
		if spr == null or not is_instance_valid(spr):
			return false
		_path = str(path)
		_format_dispatched = false
		_end_dispatched = false
		var vpl_script = load("res://scripts/play/VideoPlayerLayer.gd")
		var resolved: String = vpl_script.resolve(_path)
		var file: String = vpl_script._real_file(resolved) if resolved != "" else ""
		if file != "" and vpl_script.available():
			var media = ClassDB.class_call_static("VLCMedia", "load_from_file", file)
			if media != null:
				if _vlc and is_instance_valid(_vlc):
					_vlc.queue_free()
				_vlc = ClassDB.instantiate("VLCMediaPlayer")
				if _vlc.has_method("set_media"):
					_vlc.call("set_media", media)
				else:
					_vlc.set("media", media)
				_vlc.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_vlc.visible = false
				spr.add_child(_vlc)
				if _ticker == null or not is_instance_valid(_ticker):
					_ticker = _VideoTicker.new()
					_ticker.video_shim = self
					spr.add_child(_ticker)
				if _vlc.has_signal("stopped"):
					_vlc.connect("stopped", func(_a = null):
						_is_playing = false
						if not _manual_stop and not _end_dispatched:
							_end_dispatched = true
							_on_end.dispatch([]))
				if _vlc.has_signal("error"):
					_vlc.connect("error", func(_a = null, _b = null):
						_is_playing = false
						_on_error.dispatch([]))
		return _vlc != null
	func play() -> bool:
		_want_paused = false
		_manual_stop = false
		_end_dispatched = false
		if _vlc and is_instance_valid(_vlc):
			_vlc.call("play")
			_is_playing = true
			_apply_volume()
			var tex = _vlc.call("get_texture") if _vlc.has_method("get_texture") else (_vlc.call("get_video_texture") if _vlc.has_method("get_video_texture") else null)
			if tex != null and spr != null and is_instance_valid(spr):
				var sz := Vector2i(int(tex.get_size().x), int(tex.get_size().y))
				if sz.x > 1 and sz.y > 1:
					_video_size = sz
					spr.load_texture(tex)
					if not _format_dispatched:
						_format_dispatched = true
						_on_format.dispatch([])
		return _vlc != null
	func resume() -> void: play()
	## godot-vlc pause() toggles, and a pause issued before playback has started (state opening/stopped)
	## is lost, so the media then plays to its end (QT Rewired obliterated erect: the ending video ran
	## hidden from song start and its onEndReached played KB's tsundere ending animation mid-song).
	## Pause only while actually playing; otherwise remember it and let the ticker pause once playing.
	func _pause_vlc() -> void:
		if _vlc == null or not is_instance_valid(_vlc):
			return
		var st := int(_vlc.call("get_state")) if _vlc.has_method("get_state") else -1
		if st == 3 or (st < 0 and _vlc.has_method("is_playing") and bool(_vlc.call("is_playing"))):
			if _vlc.has_method("set_pause"):
				_vlc.call("set_pause", true)
			elif _vlc.has_method("pause"):
				_vlc.call("pause")

	func pause() -> void:
		_want_paused = true
		_is_playing = false
		_pause_vlc()
	func stop() -> void:
		_manual_stop = true
		_is_playing = false
		if _vlc and is_instance_valid(_vlc):
			if _vlc.has_method("stop_async"): _vlc.call("stop_async")
			elif _vlc.has_method("stop"): _vlc.call("stop")
	func destroy() -> void:
		stop()
		active_videos.erase(self)
		if _ticker and is_instance_valid(_ticker): _ticker.queue_free()
		_ticker = null
		if _vlc and is_instance_valid(_vlc): _vlc.queue_free()
		_vlc = null
		if spr and is_instance_valid(spr): spr.queue_free()
		spr = null

class SongMenuItemShim extends Shim:
	var cap: FreeplayCapsule
	static func make(c: FreeplayCapsule) -> SongMenuItemShim:
		var s := SongMenuItemShim.new(); s.cap = c; return s
	func hx_type_name() -> String: return "SongMenuItem"
	func hx_get_alive() -> bool: return cap != null and is_instance_valid(cap) and cap.visible
	func hx_get_freeplayData():
		if cap == null or cap.entry == null: return null
		return QuietShim.new("FreeplaySongData").with({
			"levelId": str(cap.entry.get("level", "")),
			"data": QuietShim.new("Song").with({"id": str(cap.entry.get("id", ""))}),
			"songName": str(cap.entry.get("name", "")),
		})
	func hx_get_weekType():
		if cap == null or cap.week_type_spr == null: return null
		cap.week_type_spr.visible = true
		if cap.week_text: cap.week_text.visible = false
		return HxApi.SpriteShim.wrap(cap.week_type_spr)
	func checkWeek(_id = "") -> void:
		if cap and cap.week_text: cap.week_text.visible = true
		if cap and cap.week_type_spr: cap.week_type_spr.visible = false
	func hx_m_add(obj = null):
		var n := HxShims.node_of(obj)
		if n and cap and is_instance_valid(cap):
			if n.get_parent(): n.get_parent().remove_child(n)
			cap.add_child(n)
		return obj
	func hx_call_any(_n: String, _a: Array): return null

class FreeplayStateShim extends Shim:
	var fp: Node
	var _letter_sort = null
	static func make(f: Node) -> FreeplayStateShim:
		var s := FreeplayStateShim.new(); s.fp = f; return s
	func hx_type_name() -> String: return "FreeplayState"
	func hx_get_grpCapsules():
		var mems: Array = []
		if fp and is_instance_valid(fp):
			for c in fp.capsules:
				if c is FreeplayCapsule: mems.append(SongMenuItemShim.make(c))
		return QuietShim.new("FlxTypedGroup").with({"members": mems, "length": mems.size()})
	func hx_get_letterSort():
		if _letter_sort == null:
			_letter_sort = QuietShim.new("LetterSort").with({"changeSelectionCallback": func(_s = ""): pass})
		return _letter_sort
	func hx_get_diffSelLeft(): return HxApi.SpriteShim.wrap(fp.sel_left) if fp and is_instance_valid(fp) else null
	func hx_get_diffSelRight(): return HxApi.SpriteShim.wrap(fp.sel_right) if fp and is_instance_valid(fp) else null
	func hx_get_funnyCam(): return HxBridge.globals["FlxG"].camera
	func hx_get_controls(): return QuietShim.new("Controls").with({"active": true})
	func hx_get_songs() -> Array:
		var out: Array = []
		if fp and is_instance_valid(fp):
			for c in fp.capsules:
				if c is FreeplayCapsule and c.entry != null:
					out.append(QuietShim.new("FreeplaySongData").with({
						"levelId": str(c.entry.get("level", "")),
						"songId": str(c.entry.get("id", "")),
						"songName": str(c.entry.get("name", "")),
						"data": QuietShim.new("Song").with({"id": str(c.entry.get("id", ""))}),
					}))
		return out
	func hx_set_songs(_v) -> void: pass
	func hx_get_curSelected() -> int:
		if fp and is_instance_valid(fp) and "selected" in fp: return int(fp.selected)
		return 0
	func hx_set_curSelected(v) -> void:
		if fp and is_instance_valid(fp) and "selected" in fp: fp.selected = int(HxApi.num(v))
	func changeSelection(_delta = 0, _force = false) -> void: pass


## funkin.util.assets.FlxAnimationUtil: batch-add character/prop animations to a FunkinSprite/Bopper.
class FlxAnimationUtilShim extends Shim:
	func hx_type_name() -> String: return "FlxAnimationUtil"
	func addTextureAtlasAnimations(sprite = null, anims = null) -> void:
		var n := HxShims.node_of(sprite)
		if not (n is FunkinSprite) or not (anims is Array): return
		var fs: FunkinSprite = n
		for a in anims:
			if not (a is Dictionary): continue
			var nm := str(a.get("name", ""))
			var pref := str(a.get("prefix", nm))
			if nm == "": continue
			var fps := HxApi.num(a.get("frameRate", 24.0), 24.0)
			var looped := bool(a.get("looped", false))
			var indices = a.get("frameIndices", [])
			var by_sym := str(a.get("animType", "framelabel")).to_lower() == "symbol"
			fs.add_animate_anim(nm, pref, fps, looped, indices if indices is Array else [], by_sym)
			var off = a.get("offsets", null)
			if fs.anims.has(nm) and off is Array and off.size() >= 2:
				fs.anims[nm]["offsets"] = Vector2(HxApi.num(off[0]), HxApi.num(off[1]))
	func addAtlasAnimations(sprite = null, anims = null) -> void:
		var n := HxShims.node_of(sprite)
		if not (n is FunkinSprite) or not (anims is Array): return
		var fs: FunkinSprite = n
		for a in anims:
			if not (a is Dictionary): continue
			var nm := str(a.get("name", ""))
			var pref := str(a.get("prefix", nm))
			if nm == "": continue
			var fps := HxApi.num(a.get("frameRate", 24.0), 24.0)
			var looped := bool(a.get("looped", false))
			var indices = a.get("frameIndices", [])
			fs.add_by_prefix(nm, pref, fps, looped, indices if indices is Array else [])
			var off = a.get("offsets", null)
			if fs.anims.has(nm) and off is Array and off.size() >= 2:
				fs.anims[nm]["offsets"] = Vector2(HxApi.num(off[0]), HxApi.num(off[1]))
	func hx_call_any(_n: String, _a: Array): return null


## Vs. Vamp MiddleNote (scripts/modules/MiddleNote.hxc) places its middle receptor with V-Slice desktop/mobile constants
## (strumline.x + width/2 - 26 - 3 - 80, strumline.y + 52) that assume vanilla strum size/spacing, so with our scaled
## (and split) player strumline it lands left of and below the gap between down/up. After the module's onUpdate we
## shift the receptor, its touch hitbox and the space notes so the receptor's centre sits exactly between the
## down/up receptors and on their centre line (keeping the mod's intro slide as a relative offset).
class MiddleNoteAlign:
	static var _inst = null
	static var _last_x := INF
	static var _last_y := INF
	static var _rest_dy := 0.0
	static var debug := false
	static func _f(o, n: String) -> float:
		return float(o.call("hx_get_" + n)) if o != null and o.has_method("hx_get_" + n) else 0.0
	static func _s(o, n: String, v: float) -> void:
		if o != null and o.has_method("hx_set_" + n): o.call("hx_set_" + n, v)
	## Unscaled size of the receptor's idle ('static') frame, falling back to the current frame.
	static func _ref_size(spr: FunkinSprite) -> Vector2:
		var a = spr.anims.get("static", null)
		if a is Dictionary and not (a["frames"] as Array).is_empty():
			var sz: Vector2 = a["frames"][0]["size"]
			if sz.x > 0.0 and sz.y > 0.0: return sz
		var fsz := spr.frame_size()
		return fsz if fsz != Vector2.ZERO else Vector2(40.0, 40.0)
	static func apply(ps) -> void:
		var m = HxBridge.module_instances.get("MiddleNote")
		if m == null or not (m is HxInterp.HxInstance): return
		var ss = m.fields.get("spaceStrum")
		var sl = ps.player_strumline if ps else null
		if ss == null or not (ss is HxApi.SpriteShim) or sl == null or not is_instance_valid(sl) or sl.strums.size() < 4: return
		var spr: FunkinSprite = ss.spr
		if spr == null or not is_instance_valid(spr) or not spr.is_inside_tree(): return
		if _inst != ss:
			_inst = ss; _last_x = INF; _last_y = INF
		# Draw order: the player strumline sits at z 1001 on the HUD, script HUD objects at 0, so the middle
		# receptor / its notes were hidden behind down/up. Keep them just above the strumline.
		var top_z: int = int(sl.z_index) + 1
		if spr.get_parent() == sl.get_parent() and spr.z_index < top_z: spr.z_index = top_z
		# target: midpoint of the down/up receptors (screen space), mapped into the receptor's own (HUD) space
		var c1: Vector2 = TouchUtilShim._node_screen_rect(sl.strums[1]).get_center()
		var c2: Vector2 = TouchUtilShim._node_screen_rect(sl.strums[2]).get_center()
		# measure the receptor by its 'static' frame: confirm/press frames are larger with negative trim offsets
		# (Flixel keeps every frame's top-left at x/y), so the current frame's centre would drift on every hit
		var ref := _ref_size(spr)
		var cur: Vector2 = spr.get_global_transform_with_canvas() * (ref * 0.5)
		var d_screen := (c1 + c2) * 0.5 - cur
		var inv: Transform2D = spr.get_canvas_transform().affine_inverse()
		var d: Vector2 = inv.basis_xform(d_screen)
		var x := _f(ss, "x"); var y := _f(ss, "y")
		# the mod rewrites y only during its intro slide (rest = strumline.y + yOffset): keep that offset
		var tween_dy: float = (y - (float(sl.position.y) + 52.0)) if absf(y - _last_y) > 0.01 else 0.0
		x += d.x
		y += d.y
		var cx := x + ref.x * absf(spr.scale.x) * 0.5
		var cy := y + ref.y * absf(spr.scale.y) * 0.5
		y += tween_dy
		_s(ss, "x", x); _s(ss, "y", y)
		_last_x = x; _last_y = y
		var hb = m.fields.get("spaceStrumHitbox")
		if hb != null:
			_s(hb, "x", cx - _f(hb, "width") * 0.5); _s(hb, "y", cy - _f(hb, "height") * 0.5)
		# space notes: x was copied from spaceStrum.x once; y = strumline.y - INITIAL_OFFSET + getNoteY each frame
		var notes = m.fields.get("spaceNotes")
		if notes is Array:
			var base_y: float = float(sl.position.y) - Strumline.INITIAL_OFFSET
			for n in notes:
				if n == null: continue
				_s(n, "x", cx - _f(n, "width") * 0.5)
				if n is Object and "spr" in n and is_instance_valid(n.spr) and n.spr.get_parent() == sl.get_parent() and n.spr.z_index < top_z:
					n.spr.z_index = top_z
				var ny := _f(n, "y")
				var key := "mn_y"
				if n is Object and n.has_meta(key) and absf(ny - float(n.get_meta(key))) < 0.01: continue
				ny = ny - base_y + cy - _f(n, "height") * 0.5
				_s(n, "y", ny)
				if n is Object: n.set_meta(key, ny)
		if debug and Engine.get_process_frames() % 90 == 0:
			var t := "MNA"
			for k in 4: t += " %s" % TouchUtilShim._node_screen_rect(sl.strums[k]).get_center()
			t += " | mid %s" % TouchUtilShim._node_screen_rect(spr).get_center()
			if hb != null and hb is HxApi.SpriteShim: t += " hb %s" % TouchUtilShim._node_screen_rect(hb.spr).get_center()
			if notes is Array:
				for n in notes:
					if n is HxApi.SpriteShim and is_instance_valid(n.spr) and n.spr.is_inside_tree() and n.spr.visible:
						var nc := TouchUtilShim._node_screen_rect(n.spr).get_center()
						if absf(nc.y - cy) < 400.0: t += " note %s" % nc; break
			for bn in ["blood1", "blood2", "blood3", "blood4", "bloodFlash"]:
				var b = m.fields.get(bn)
				if b is HxApi.SpriteShim and is_instance_valid(b.spr) and b.spr.is_inside_tree():
					t += " %s=%s/%s/%s" % [bn, TouchUtilShim._node_screen_rect(b.spr), b.spr.get_parent().name, b.spr.visible]
			print(t)


# ------------------------------------------------------------------ V-Slice OptionsState / PreferencesMenu shims
class OptionsStateShim extends Shim:
	var state: Node = null
	var optionsCodex: OptionsCodexShim = null
	func _init(s: Node = null, codex: OptionsCodexShim = null) -> void:
		state = s
		optionsCodex = codex
	func hx_type_name() -> String: return "OptionsState"
	func hx_class_path() -> String: return "funkin.ui.options.OptionsState"
	func hx_get_optionsCodex(): return optionsCodex
	func hx_get_codex(): return optionsCodex
	func hx_get_members() -> Array: return []
	func hx_get_any(_k: String): return null
	func hx_set_any(_k: String, _v) -> void: pass
	func hx_call_any(_n: String, _a: Array): return null

class OptionsCodexShim extends Shim:
	var state: Node = null
	var pages := {}
	func _init(s: Node = null) -> void:
		state = s
	func hx_type_name() -> String: return "Codex"
	func hx_class_path() -> String: return "funkin.ui.options.Codex"
	func hx_get_pages() -> Dictionary: return pages
	func hx_get_currentName() -> String:
		if state and is_instance_valid(state) and state.has_method("current_page_name"):
			return str(state.current_page_name())
		return "options"
	func hx_get_currentPage():
		return pages.get(hx_get_currentName(), null)
	func switchPage(name = "options") -> void:
		if state and is_instance_valid(state) and state.has_method("switch_page"):
			state.switch_page(str(name))
	func setPage(name = "options") -> void:
		switchPage(name)
	func addPage(name = "", page = null):
		if page is PreferencesMenuShim and page.state == null:
			page.state = state
		pages[str(name)] = page
		return page
	func hx_call_any(_n: String, _a: Array): return null

class MenuTypedListShim extends Shim:
	var members: Array = []
	func hx_type_name() -> String: return "MenuTypedList"
	func hx_get_members() -> Array: return members
	func hx_get_length() -> int: return members.size()
	func clear() -> void: members.clear()
	func append(v) -> void: members.append(v)
	func getItem(name = ""):
		var nm := str(name)
		for m in members:
			if m is Dictionary and str(m.get("name", "")) == nm: return m
		return null
	func hx_call_any(_n: String, _a: Array): return null

class OptionsPageShim extends Shim:
	var state: Node = null
	var items := MenuTypedListShim.new()
	var onExit := SignalShim.new()
	func _init(s: Node = null) -> void:
		state = s
	func hx_type_name() -> String: return "OptionsMenu"
	func hx_class_path() -> String: return "funkin.ui.options.OptionsMenu"
	func hx_get_items(): return items
	func createItem(label = "", cb = null, _fire = false):
		var entry := {"name": str(label), "callback": cb, "y": 0.0}
		items.members.append(entry)
		return entry
	func hx_call_any(_n: String, _a: Array): return null

class PreferencesMenuShim extends Shim:
	var state: Node = null
	var items := MenuTypedListShim.new()
	var preferenceItems := MenuTypedListShim.new()
	var preferenceDesc := []
	var onExit := SignalShim.new()
	func _init(s: Node = null) -> void:
		state = s
	func hx_type_name() -> String: return "PreferencesMenu"
	func hx_class_path() -> String: return "funkin.ui.options.PreferencesMenu"
	func hx_get_items(): return items
	func hx_get_preferenceItems(): return preferenceItems
	func hx_get_preferenceDesc() -> Array: return preferenceDesc
	func hx_set_preferenceDesc(v) -> void: preferenceDesc = v if v is Array else []
	func createPrefItemCheckbox(prefName = "", prefDesc = "", onChange = null, defaultValue = false):
		if state and is_instance_valid(state) and state.has_method("add_mod_pref_checkbox"):
			var entry: Dictionary = state.add_mod_pref_checkbox(str(prefName), str(prefDesc), onChange, bool(defaultValue))
			items.append(entry)
			preferenceItems.append(entry)
			preferenceDesc.append(str(prefDesc))
			return entry
		return null
	func createPrefItemNumber(prefName = "", prefDesc = "", onChange = null, valueFormatter = null, defaultValue = 0.0, minVal = 0.0, maxVal = 100.0, stepVal = 1.0, precision = 0):
		if state and is_instance_valid(state) and state.has_method("add_mod_pref_number"):
			var entry: Dictionary = state.add_mod_pref_number(
				str(prefName), str(prefDesc), onChange, valueFormatter,
				HxApi.num(defaultValue, 0.0), HxApi.num(minVal, 0.0), HxApi.num(maxVal, 100.0),
				HxApi.num(stepVal, 1.0), int(HxApi.num(precision, 0))
			)
			items.append(entry)
			preferenceItems.append(entry)
			preferenceDesc.append(str(prefDesc))
			return entry
		return null
	func createPrefItemPercentage(prefName = "", prefDesc = "", onChange = null, defaultValue = 50, minVal = 0, maxVal = 100):
		if state and is_instance_valid(state) and state.has_method("add_mod_pref_percentage"):
			var entry: Dictionary = state.add_mod_pref_percentage(
				str(prefName), str(prefDesc), onChange,
				int(round(HxApi.num(defaultValue, 50.0))),
				int(round(HxApi.num(minVal, 0.0))),
				int(round(HxApi.num(maxVal, 100.0)))
			)
			items.append(entry)
			preferenceItems.append(entry)
			preferenceDesc.append(str(prefDesc))
			return entry
		return null
	func createPrefItemEnum(prefName = "", prefDesc = "", values = null, onChange = null, defaultValue = null):
		if state and is_instance_valid(state) and state.has_method("add_mod_pref_enum"):
			var entry: Dictionary = state.add_mod_pref_enum(str(prefName), str(prefDesc), values, onChange, defaultValue)
			items.append(entry)
			preferenceItems.append(entry)
			preferenceDesc.append(str(prefDesc))
			return entry
		return null
	func createPrefSeparator(text = ""):
		if state and is_instance_valid(state) and state.has_method("add_mod_pref_section"):
			return state.add_mod_pref_section(str(text))
		return null
	func createPrefHeader(text = ""):
		return createPrefSeparator(text)
	func createPrefCategory(text = ""):
		return createPrefSeparator(text)
	func hx_call_any(_n: String, _a: Array): return null

# ------------------------------------------------------------------ FlxRect / List / FlxObject / FlxBar / TypeText / DataAssets / LevelRegistry
class FlxRectClass extends Shim:
	func hx_type_name() -> String: return "FlxRect"
	static func make(x = 0.0, y = 0.0, w = 0.0, h = 0.0) -> QuietShim:
		return QuietShim.new("FlxRect").with({"x": HxApi.num(x), "y": HxApi.num(y), "width": HxApi.num(w), "height": HxApi.num(h)})
	func hx_m_get(x = 0.0, y = 0.0, w = 0.0, h = 0.0): return FlxRectClass.make(x, y, w, h)
	func weak(x = 0.0, y = 0.0, w = 0.0, h = 0.0): return FlxRectClass.make(x, y, w, h)

class DataAssetsShim extends Shim:
	func hx_type_name() -> String: return "DataAssets"
	func listDataFilesInPath(subpath = "") -> Array:
		var sub := str(subpath).trim_prefix("/").trim_suffix("/")
		var seen := {}
		var out: Array = []
		var prefix := "data/" + sub + "/" if sub != "" else "data/"
		# Mod files are indexed under their asset library (res://assets/preload/data/... for mod data/).
		var res_prefix := Paths.data("") + (sub + "/" if sub != "" else "")
		for rel in Paths._mod_files.keys():
			var s := str(rel)
			if s.begins_with(res_prefix) and s.ends_with(".json"):
				var rest := s.substr(res_prefix.length())
				if not rest.contains("/"):
					var id := rest.get_basename()
					if not seen.has(id): seen[id] = true; out.append(id)
		var da := DirAccess.open("res://assets/" + prefix)
		if da:
			da.list_dir_begin()
			var fn := da.get_next()
			while fn != "":
				if not da.current_is_dir() and fn.ends_with(".json"):
					var id2 := fn.get_basename()
					if not seen.has(id2): seen[id2] = true; out.append(id2)
				fn = da.get_next()
		out.sort()
		return out

class LevelRegistryShim extends Shim:
	func hx_type_name() -> String: return "LevelRegistry"
	func hx_get_instance(): return self
	func listBaseGameEntryIds() -> Array:
		return ["tutorial", "week1", "week2", "week3", "week4", "week5", "week6", "week7", "weekend1"]
	func listEntryIds() -> Array:
		var out := listBaseGameEntryIds()
		for id in DataAssetsShim.new().listDataFilesInPath("levels"):
			if not out.has(id): out.append(id)
		return out
	func fetchEntry(id = ""): return HxShims.level_for(str(id))

class FunkinActionShim extends Shim:
	func hx_type_name() -> String: return "FunkinAction"
	func hx_get_lastDeviceUsed() -> String:
		return "TOUCH" if Save.use_touch() else "KEYBOARD"

class HxListShim extends Shim:
	var _items: Array = []
	func hx_type_name() -> String: return "List"
	func hx_get_length() -> int: return _items.size()
	func hx_m_add(v = null) -> void: _items.append(v)
	func push(v = null) -> void: _items.push_front(v)
	func pop(): return _items.pop_front() if not _items.is_empty() else null
	func first(): return _items[0] if not _items.is_empty() else null
	func last(): return _items[_items.size() - 1] if not _items.is_empty() else null
	func isEmpty() -> bool: return _items.is_empty()
	func clear() -> void: _items.clear()
	func hx_m_remove(v = null) -> bool:
		var idx := _items.find(v)
		if idx >= 0: _items.remove_at(idx); return true
		return false
	func iterator() -> Array: return _items.duplicate()
	func join(sep = ",") -> String: return HxInterp.to_str_array(_items, str(sep))
	func toString() -> String: return "{" + join(", ") + "}"

class FlxObjectShim extends Shim:
	var x := 0.0
	var y := 0.0
	var width := 0.0
	var height := 0.0
	var active := true
	var visible := true
	var alive := true
	var exists := true
	var scrollFactor: VecShim = VecShim.local(1.0, 1.0)
	var velocity: VecShim = VecShim.local(0.0, 0.0)
	var acceleration: VecShim = VecShim.local(0.0, 0.0)
	var cameras: Array = []
	static func make(a: Array) -> FlxObjectShim:
		var o := FlxObjectShim.new()
		o.x = HxApi.arg(a, 0)
		o.y = HxApi.arg(a, 1)
		o.width = HxApi.arg(a, 2)
		o.height = HxApi.arg(a, 3)
		return o
	func hx_type_name() -> String: return "FlxObject"
	func setPosition(nx = 0.0, ny = 0.0) -> void: x = HxApi.num(nx); y = HxApi.num(ny)
	func setSize(w = 0.0, h = 0.0) -> void: width = HxApi.num(w); height = HxApi.num(h)
	func getMidpoint(_p = null): return VecShim.local(x + width * 0.5, y + height * 0.5)
	func getPosition(_p = null): return VecShim.local(x, y)
	func destroy() -> void: alive = false; exists = false
	func kill() -> void: alive = false; exists = false
	func revive() -> void: alive = true; exists = true
	func hx_call_any(_n: String, _a: Array): return null

class FlxBarShim extends HxApi.SpriteShim:
	var _fill_dir := 0
	var _bar_w := 100.0
	var _bar_h := 10.0
	var _min := 0.0
	var _max := 100.0
	var _val := 0.0
	static func make_bar(a: Array) -> FlxBarShim:
		var s := FunkinSprite.new()
		HxApi.track_node(s)
		var sh := FlxBarShim.new()
		sh.spr = s
		sh.animation = HxApi.AnimShim.new()
		sh.animation.owner = sh
		s.set_meta("hx_shim", sh)
		s.world_pos = Vector2(HxApi.arg(a, 0), HxApi.arg(a, 1))
		s.position = s.world_pos
		sh._fill_dir = int(HxApi.num(a[2], 0)) if a.size() > 2 and a[2] != null else 0
		sh._bar_w = HxApi.num(a[3], 100.0) if a.size() > 3 and a[3] != null else 100.0
		sh._bar_h = HxApi.num(a[4], 10.0) if a.size() > 4 and a[4] != null else 10.0
		if a.size() > 7 and a[7] != null: sh._min = HxApi.num(a[7], 0.0)
		if a.size() > 8 and a[8] != null: sh._max = HxApi.num(a[8], 100.0)
		return sh
	func hx_type_name() -> String: return "FlxBar"
	func createImageBar(_empty = null, fill = null, _empty_bg = 0, _fill_bg = 0):
		if not _ok(): return self
		if fill != null and str(fill) != "":
			loadGraphic(str(fill))
		else:
			makeGraphic(_bar_w, _bar_h, 0xFFFFFFFF)
		_update_clip()
		return self
	func createFilledBar(_empty = 0xFF000000, fill = 0xFF00FF00, _border = false, _bcol = 0xFFFFFFFF):
		if not _ok(): return self
		makeGraphic(_bar_w, _bar_h, fill)
		_update_clip()
		return self
	func setRange(lo = 0.0, hi = 100.0) -> void:
		_min = HxApi.num(lo, 0.0)
		_max = HxApi.num(hi, 100.0)
		_update_clip()
	func hx_get_value() -> float: return _val
	func hx_set_value(v) -> void:
		_val = HxApi.num(v, 0.0)
		_update_clip()
	func hx_get_percent() -> float:
		var span := _max - _min
		return clampf((_val - _min) / span, 0.0, 1.0) * 100.0 if span > 0.0 else 0.0
	func hx_set_percent(p) -> void:
		_val = _min + clampf(HxApi.num(p, 0.0) / 100.0, 0.0, 1.0) * (_max - _min)
		_update_clip()
	func _update_clip() -> void:
		if not _ok(): return
		var span := _max - _min
		var frac := clampf((_val - _min) / span, 0.0, 1.0) if span > 0.0 else 0.0
		var w := spr.flx_graphic_size.x if spr.flx_graphic_size.x > 0.0 else _bar_w
		var h := spr.flx_graphic_size.y if spr.flx_graphic_size.y > 0.0 else _bar_h
		match _fill_dir:
			3: # BOTTOM_TO_TOP
				var fh := h * frac
				spr.clip_obj = FlxRectClass.make(0.0, h - fh, w, fh)
			2: # TOP_TO_BOTTOM
				spr.clip_obj = FlxRectClass.make(0.0, 0.0, w, h * frac)
			1: # RIGHT_TO_LEFT
				var fw := w * frac
				spr.clip_obj = FlxRectClass.make(w - fw, 0.0, fw, h)
			_: # LEFT_TO_RIGHT
				spr.clip_obj = FlxRectClass.make(0.0, 0.0, w * frac, h)
		spr.queue_redraw()

class TypeTextShim extends HxApi.TextShim:
	var sounds: Array = []
	var prefix := ""
	var completeCallback = null
	var eraseCallback = null
	var delay := 0.05
	var _full_text := ""
	var _tw: Tween = null
	static func make_type_text(a: Array) -> TypeTextShim:
		var s := HxTextSprite.new()
		HxApi.track_node(s)
		var sh := TypeTextShim.new()
		sh.spr = s
		sh.t = s
		sh.animation = HxApi.AnimShim.new()
		sh.animation.owner = sh
		s.set_meta("hx_shim", sh)
		s.world_pos = Vector2(HxApi.arg(a, 0), HxApi.arg(a, 1))
		s.position = s.world_pos
		sh.hx_set_fieldWidth(HxApi.arg(a, 2))
		sh._full_text = str(a[3]) if a.size() > 3 and a[3] != null else ""
		sh.hx_set_text(sh._full_text)
		sh.hx_set_size(HxApi.arg(a, 4, 16))
		return sh
	func hx_type_name() -> String: return "FunkinTypeText"
	func hx_get_sounds() -> Array: return sounds
	func hx_set_sounds(v) -> void: sounds = v if v is Array else []
	func resetText(txt = "") -> void:
		_full_text = str(txt) if txt != null else ""
		# FlxTypeText.resetText: the prefix stays visible, only the new text is typed after it.
		if _ok(): hx_set_text(prefix)
	func start(d = null, _force = false, _auto_erase = false, _skip_keys = null, cb = null) -> void:
		if d != null: delay = HxApi.num(d, 0.05)
		if cb != null: completeCallback = cb
		if _tw and _tw.is_valid(): _tw.kill()
		if not _ok(): return
		var full := prefix + _full_text
		var n := full.length()
		var from := 0 if bool(_force) else mini(prefix.length(), n)
		if bool(_force) and _ok(): hx_set_text("")
		if n == 0 or delay <= 0.0 or not t.is_inside_tree() or from >= n:
			hx_set_text(full)
			if completeCallback != null: _fire_cb(completeCallback)
			return
		if from > 0: hx_set_text(full.substr(0, from))
		_tw = t.create_tween()
		var dur := maxf(0.05, float(n - from) * delay)
		_tw.tween_method(func(k: int):
			if _ok():
				hx_set_text(full.substr(0, clampi(k, 0, n)))
		, from, n, dur)
		_tw.tween_callback(func():
			if completeCallback != null: _fire_cb(completeCallback)
		)
	func _fire_cb(fn) -> void:
		if fn is HxInterp.HxFunction: fn.call_v([])
		elif fn is Callable: fn.call()
	func skip() -> void:
		if _tw and _tw.is_valid(): _tw.kill()
		if _ok(): hx_set_text(prefix + _full_text)
		if completeCallback != null: _fire_cb(completeCallback)
	func erase(_d = null, _force = false, _skip = null, cb = null) -> void:
		if _tw and _tw.is_valid(): _tw.kill()
		if _ok(): hx_set_text("")
		if cb != null: _fire_cb(cb)
		elif eraseCallback != null: _fire_cb(eraseCallback)


# ------------------------------------------------------------------ Main Menu state for mod scripts (MCM Reboot MCMMainMenu)
## funkin.ui.mainmenu.MainMenuState as seen by scripts: bg / magenta backgrounds, menuItems, curSelected, add().
class MainMenuStateShim extends Shim:
	var node: Node = null
	var members: Array = []
	func hx_type_name() -> String: return "MainMenuState"
	func hx_class_path() -> String: return "funkin.ui.mainmenu.MainMenuState"
	func _ok() -> bool: return node != null and is_instance_valid(node)
	func hx_get_bg():
		if not _ok() or node.bg == null: return null
		var sh = HxApi.SpriteShim.wrap(node.bg)
		node.bg.world_pos = node.bg.position
		return sh
	func hx_get_magenta():
		if not _ok() or node.magenta == null: return null
		var sh = HxApi.SpriteShim.wrap(node.magenta)
		node.magenta.world_pos = node.magenta.position
		return sh
	func hx_get_curSelected() -> int: return int(node.cur) if _ok() else 0
	func hx_set_curSelected(v) -> void:
		if _ok(): node._select(int(HxApi.num(v)), false)
	func hx_get_menuItems():
		if not _ok(): return []
		var out: Array = []
		for s in node.sprites: out.append(HxApi.SpriteShim.wrap(s))
		return out
	func hx_get_members() -> Array: return members
	func hx_m_add(obj = null):
		var n := HxShims.node_of(obj)
		if n and _ok():
			if n.get_parent(): n.get_parent().remove_child(n)
			node.add_child(n)
			if n is Node2D and n is FunkinSprite:
				(n as Node2D).position = (n as FunkinSprite).world_pos
			members.append(obj)
			if not node.hx_added.has(n): node.hx_added.append(n)
		return obj
	func add(obj = null): return hx_m_add(obj)
	func hx_m_remove(obj = null, _splice = false):
		var n := HxShims.node_of(obj)
		if n and n.get_parent(): n.get_parent().remove_child(n)
		members.erase(obj)
		return obj
	func hx_get_subState(): return null
	func hx_get_any(_k: String): return null
	func hx_set_any(_k: String, _v) -> void: pass
	func hx_call_any(_n: String, _a: Array): return null

# ------------------------------------------------------------------ scripted substates (MusicBeatSubState) for mod pause menus
## Host of a script class extending MusicBeatSubState / ScriptedMusicBeatSubState / FlxSubState.
## Members added with add() go to the owning PlayState's pause layer (screen space, above everything).
class SubStateHost extends Shim:
	var inst = null
	var owner_ps: Node = null
	var members: Array = []
	var nodes: Array = []
	var opened := false
	var closed := false
	var _cameras: Array = []
	var _controls = null
	func hx_type_name() -> String: return "MusicBeatSubState"
	func hx_bind_script(i) -> void: inst = i
	func hx_get_controls():
		if _controls == null: _controls = SubStateControls.new()
		return _controls
	func hx_get_cameras() -> Array: return _cameras
	func hx_set_cameras(v) -> void:
		_cameras = v if v is Array else []
		for m in members:
			var u = HxShims.unwrap(m)
			if u is HxApi.SpriteShim and _cameras.size() > 0:
				u.cam_list = _cameras
	func hx_get_camera(): return _cameras[0] if _cameras.size() > 0 else HxBridge.globals["FlxG"].camera
	func hx_set_camera(v) -> void: hx_set_cameras([v])
	func hx_get_members() -> Array: return members
	func _layer() -> Node:
		var ps = owner_ps if owner_ps != null and is_instance_valid(owner_ps) else HxApi.play_state
		if ps != null and is_instance_valid(ps) and ps.pause_layer != null:
			return ps.pause_layer
		return Transition.current
	func hx_m_add(obj = null):
		var u = HxShims.unwrap(obj)
		var n: Node = null
		if u is GroupShim:
			n = u.node
		else:
			n = HxShims.node_of(obj)
		if n != null:
			if n.get_parent(): n.get_parent().remove_child(n)
			var layer := _layer()
			if layer != null: layer.add_child(n)
			if n is FunkinSprite:
				(n as FunkinSprite).position = (n as FunkinSprite).world_pos
			if _cameras.size() > 0 and u is HxApi.SpriteShim:
				u.cam_list = _cameras
			nodes.append(n)
		members.append(obj)
		return obj
	func add(obj = null): return hx_m_add(obj)
	func hx_m_remove(obj = null, _splice = false):
		var u = HxShims.unwrap(obj)
		var n: Node = u.node if u is GroupShim else HxShims.node_of(obj)
		if n != null and n.get_parent(): n.get_parent().remove_child(n)
		nodes.erase(n)
		members.erase(obj)
		return obj
	func remove(obj = null, splice = false): return hx_m_remove(obj, splice)
	## Keep drawn positions in sync with script world_pos (PlayState skips its own sync while paused).
	func sync_positions() -> void:
		for n in nodes:
			if n != null and is_instance_valid(n):
				_sync_node(n)
	func _sync_node(n: Node) -> void:
		if n is FunkinSprite:
			(n as FunkinSprite).position = (n as FunkinSprite).world_pos
		for c in n.get_children():
			if c is FunkinSprite or c is HxGroupNode:
				_sync_node(c)
	func open() -> void:
		if opened: return
		opened = true
		if inst != null and inst.has_method_hx("create"):
			inst.call_hx("create", [])
	func tick(elapsed: float) -> void:
		if closed or not opened: return
		if inst != null and inst.has_method_hx("update"):
			inst.call_hx("update", [elapsed])
		sync_positions()
	## FlxSubState.close(): closes this substate and returns to the parent state.
	func close() -> void:
		if closed: return
		var ps = owner_ps if owner_ps != null and is_instance_valid(owner_ps) else HxApi.play_state
		if ps != null and is_instance_valid(ps) and ps.has_method("hx_close_substate"):
			ps.hx_close_substate(self)
		else:
			destroy()
	func destroy() -> void:
		if closed: return
		closed = true
		if inst != null and inst.has_method_hx("destroy"):
			inst.call_hx("destroy", [])
		var cb = null
		if inst != null:
			cb = inst.fields.get("closeCallback", null)
		for n in nodes:
			if n != null and is_instance_valid(n):
				if n.get_parent(): n.get_parent().remove_child(n)
				n.queue_free()
		nodes.clear()
		members.clear()
		if cb != null:
			HxApi.call_any(cb, [])
	func hx_get_any(_k: String): return null
	func hx_call_any(_n: String, _a: Array): return null

## MusicBeatSubState.controls: ACCEPT is the held state (scripts detect the edge themselves).
class SubStateControls extends Shim:
	func hx_type_name() -> String: return "Controls"
	func hx_get_UI_UP_P() -> bool: return Input.is_action_just_pressed("menu_up")
	func hx_get_UI_DOWN_P() -> bool: return Input.is_action_just_pressed("menu_down")
	func hx_get_UI_LEFT_P() -> bool: return Input.is_action_just_pressed("menu_left")
	func hx_get_UI_RIGHT_P() -> bool: return Input.is_action_just_pressed("menu_right")
	func hx_get_UI_UP() -> bool: return Input.is_action_pressed("menu_up")
	func hx_get_UI_DOWN() -> bool: return Input.is_action_pressed("menu_down")
	func hx_get_ACCEPT() -> bool: return Input.is_action_pressed("accept") or Input.is_action_just_pressed("accept")
	func hx_get_ACCEPT_P() -> bool: return Input.is_action_just_pressed("accept")
	func hx_get_BACK() -> bool: return Input.is_action_just_pressed("back")
	func hx_get_BACK_P() -> bool: return Input.is_action_just_pressed("back")
	func hx_get_PAUSE() -> bool: return false
	func hx_get_PAUSE_P() -> bool: return false
	func hx_get_any(_n: String): return false

# ------------------------------------------------------------------ lime window / graphics
## True on Android / mobile, where scripts must never touch the OS window.
static func window_locked() -> bool:
	return OS.has_feature("android") or OS.has_feature("mobile") or Paths.fake_android()

## lime.app.Application.current.window
class LimeWindowShim extends Shim:
	var _title := "Friday Night Funkin'"
	func hx_type_name() -> String: return "Window"
	func hx_get_title() -> String:
		var w := HxApi.tree().root if HxApi.tree() != null else null
		if w != null and w.title != "": return w.title
		return _title
	func hx_set_title(v) -> void:
		_title = str(v)
		if HxShims.window_locked(): return
		var w := HxApi.tree().root if HxApi.tree() != null else null
		if w != null: w.title = _title
	func hx_get_width() -> int: return DisplayServer.window_get_size().x
	func hx_get_height() -> int: return DisplayServer.window_get_size().y
	func hx_set_width(v) -> void:
		if HxShims.window_locked(): return
		var w := int(HxApi.num(v, 0))
		if w <= 0: return
		DisplayServer.window_set_size(Vector2i(w, DisplayServer.window_get_size().y))
	func hx_set_height(v) -> void:
		if HxShims.window_locked(): return
		var h := int(HxApi.num(v, 0))
		if h <= 0: return
		DisplayServer.window_set_size(Vector2i(DisplayServer.window_get_size().x, h))
	func hx_get_x() -> int: return DisplayServer.window_get_position().x
	func hx_get_y() -> int: return DisplayServer.window_get_position().y
	func hx_set_x(v) -> void:
		if HxShims.window_locked(): return
		DisplayServer.window_set_position(Vector2i(int(HxApi.num(v)), DisplayServer.window_get_position().y))
	func hx_set_y(v) -> void:
		if HxShims.window_locked(): return
		DisplayServer.window_set_position(Vector2i(DisplayServer.window_get_position().x, int(HxApi.num(v))))
	func _is_fullscreen() -> bool:
		var m := DisplayServer.window_get_mode()
		return m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	func hx_get_fullscreen() -> bool: return _is_fullscreen()
	func hx_set_fullscreen(v) -> void:
		if HxShims.window_locked(): return
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if bool(v) else DisplayServer.WINDOW_MODE_WINDOWED)
	func setIcon(img = null) -> void:
		if HxShims.window_locked() or img == null: return
		var im: Image = null
		if img is LimeImageShim: im = img.image
		elif img is Image: im = img
		if im != null:
			DisplayServer.set_icon(im)
	func hx_get_onFocusOut(): return SignalShim.new()
	func hx_get_onFocusIn(): return SignalShim.new()
	func hx_get_any(_k: String): return null
	func hx_set_any(_k: String, _v) -> void: pass
	func hx_call_any(_n: String, _a: Array): return null

## lime.graphics.Image (only used by mods to set the window icon).
class LimeImageShim extends Shim:
	var image: Image = null
	var path := ""
	func hx_type_name() -> String: return "Image"
	func hx_get_width() -> int: return image.get_width() if image else 0
	func hx_get_height() -> int: return image.get_height() if image else 0
	func hx_get_buffer(): return self
	static func from_bitmap_data(bmp) -> LimeImageShim:
		var s := LimeImageShim.new()
		var p := ""
		if bmp is String: p = bmp
		elif bmp is HxInterp.HxBound and bmp.obj is String: p = bmp.obj
		elif bmp is BitmapDataShim: p = bmp.path
		if p == "": return s
		s.path = p
		var tex: Texture2D = Paths.texture(p)
		if tex != null:
			var im := tex.get_image()
			if im != null:
				if im.is_compressed(): im.decompress()
				s.image = im
		return s

class LimeImageClass extends Shim:
	func hx_type_name() -> String: return "Image"
	func fromBitmapData(bmp = null, _pre = true): return LimeImageShim.from_bitmap_data(bmp)
	func fromBytes(_b = null): return LimeImageShim.new()
	func hx_call_any(_n: String, _a: Array): return null

## openfl.display.BitmapData stand-in: remembers the asset path it was loaded from.
class BitmapDataShim extends Shim:
	var path := ""
	func hx_type_name() -> String: return "BitmapData"
	func hx_get_image(): return self

class SystemShim extends Shim:
	func hx_type_name() -> String: return "System"
	func vibrate(ms = 0, _period = 0) -> void:
		if Save.haptics_enabled():
			Haptics.vibrate(maxf(0.0, HxApi.num(ms)) / 1000.0, 1.0)
	func exit(_code = 0) -> void: pass
	func hx_call_any(_n: String, _a: Array): return null

## FlxG.touches: list of touches that started this frame / are held.
class FlxTouchesShim extends Shim:
	func hx_type_name() -> String: return "FlxTouchManager"
	func hx_get_list() -> Array:
		var out: Array = []
		for id in TouchUtilShim.active_touches.keys():
			out.append(FlxTouchShim.make(TouchUtilShim.active_touches[id], TouchUtilShim.just_pressed_touches.has(id), false))
		for id in TouchUtilShim.just_released_touches.keys():
			if not TouchUtilShim.active_touches.has(id):
				out.append(FlxTouchShim.make(TouchUtilShim.just_released_touches[id], false, true))
		return out
	func reset() -> void: TouchUtilShim.reset_touches()
	func hx_get_enabled() -> bool: return true
	func hx_set_enabled(_v) -> void: pass
	func hx_call_any(_n: String, _a: Array): return null

class FlxTouchShim extends Shim:
	var pos := Vector2.ZERO
	var just_pressed := false
	var just_released := false
	static func make(p: Vector2, jp: bool, jr: bool) -> FlxTouchShim:
		var t := FlxTouchShim.new()
		t.pos = p
		t.just_pressed = jp
		t.just_released = jr
		return t
	func hx_type_name() -> String: return "FlxTouch"
	func hx_get_x() -> float: return pos.x
	func hx_get_y() -> float: return pos.y
	func hx_get_screenX() -> float: return pos.x
	func hx_get_screenY() -> float: return pos.y
	func hx_get_justPressed() -> bool: return just_pressed
	func hx_get_justReleased() -> bool: return just_released
	func hx_get_pressed() -> bool: return not just_released
	func overlaps(obj = null, _cam = null) -> bool:
		var n := HxShims.node_of(obj)
		if n == null or not is_instance_valid(n) or not (n is CanvasItem) or not (n as CanvasItem).is_visible_in_tree():
			return false
		if n is FunkinSprite:
			var fs: FunkinSprite = n
			var xf: Transform2D = fs.get_global_transform_with_canvas()
			var fsz: Vector2 = fs.frame_size()
			var origin := -fsz * 0.5 if fs.centered else Vector2.ZERO
			# script hitboxes are often scaled with setGraphicSize; include the node scale via the transform
			var p0: Vector2 = xf * origin
			var p1: Vector2 = xf * (origin + fsz)
			return Rect2(p0, p1 - p0).abs().has_point(pos)
		return false
	func hx_get_any(_k: String): return null

## State classes used as constructors in `FlxG.switchState(() -> new FreeplayState())`.
class StateCtorShim extends Shim:
	var tname := ""
	func _init(n := "") -> void: tname = n
	func hx_type_name() -> String: return tname

## Maps a script state object (constructor result / class) to a Godot state script.
static func state_path_of(target) -> String:
	var tn := ""
	if target is StateCtorShim: tn = target.tname
	elif target is Shim: tn = target.hx_type_name()
	elif target is HxInterp.HxInstance: tn = str(target.cls.get("name", ""))
	elif target is HxInterp.HxClassRef: tn = str(target.cls.get("name", ""))
	elif target is String: tn = target
	match tn:
		"FreeplayState": return "res://scripts/ui/FreeplayState.gd"
		"OptionsState": return "res://scripts/ui/OptionsState.gd"
		"MainMenuState": return "res://scripts/ui/MainMenuState.gd"
		"StoryMenuState": return "res://scripts/ui/StoryMenuState.gd"
		"TitleState": return "res://scripts/ui/TitleState.gd"
		"PlayState": return "res://scripts/play/PlayState.gd"
	return ""

## Paths.getSparrowAtlas(key): FlxAtlasFrames. Frames are exposed as a list so scripts can test
## `atlas.frames.length > 0`; assigning it to sprite.frames loads the sparrow atlas by key.
class SparrowAtlasShim extends Shim:
	var key := ""
	var _frames: Array = []
	static func make(k: String) -> SparrowAtlasShim:
		var a := SparrowAtlasShim.new()
		a.key = k
		var path := Paths.image(k, ".xml")
		if Paths.exists(path):
			var atlas = SparrowAtlas.get_atlas(Paths.image(k, ".png"), path)
			if atlas != null:
				a._frames = atlas.frames
		return a
	func hx_type_name() -> String: return "FlxAtlasFrames"
	func hx_get_frames() -> Array: return _frames
	func hx_get_parent(): return self

# ------------------------------------------------------------------ Story Menu mod support (scripted Levels, X-PANSION bonus week)
## funkin.ui.story.Level base behaviour for ScriptedLevel hosts (super.getTitle(), super.buildProps()...).
class LevelHost extends Shim:
	var id := ""
	var inst = null
	func hx_type_name() -> String: return "Level"
	func hx_bind_script(i) -> void: inst = i
	func hx_super_new(a: Array) -> void:
		if a.size() > 0 and a[0] != null: id = str(a[0])
	func _data() -> Dictionary: return LevelData.fetch(id)
	func hx_get_id() -> String: return id
	func hx_get__data() -> Dictionary: return _data()
	func getSongs() -> Array:
		var s = _data().get("songs", [])
		return (s as Array).duplicate() if s is Array else []
	func getTitle() -> String: return str(_data().get("name", "Unknown"))
	func getCapsuleTitle():
		var c = _data().get("capsule", null)
		if c is Dictionary and c.has("name"): return c["name"]
		return null
	func getCapsuleTitleOffsets() -> Array:
		var c = _data().get("capsule", null)
		if c is Dictionary and c.get("offsets", null) is Array: return c["offsets"]
		return [0.0, 0.0]
	func getSongDisplayNames(difficulty = "normal") -> Array:
		var out: Array = []
		for sid in getSongs():
			var song := SongRegistry.fetch(str(sid))
			out.append(song.get_song_name() if song else "Unknown")
		return out
	func isVisible() -> bool: return bool(_data().get("visible", true))
	func isUnlocked() -> bool: return true
	func getBackgroundColor(): return str(_data().get("background", "#F9CF51"))
	func buildProps(existing = null) -> Array:
		# V-Slice updates existing props with the current level's data. G-Slice frees the previous week's props
		# when changing weeks, so reuse existing props only when refreshing the same week.
		if existing is Array and not (existing as Array).is_empty():
			var reusable := true
			for old in existing:
				var n = HxShims.node_of(old)
				if not is_instance_valid(n):
					reusable = false
					break
				if (n as Node).is_queued_for_deletion() or not (n as Node).has_meta("hx_prop_level") or str((n as Node).get_meta("hx_prop_level")) != id:
					reusable = false
					break
			if reusable:
				return existing
		var out: Array = []
		var props = _data().get("props", [])
		if props is Array:
			for i in (props as Array).size():
				var pd = props[i]
				if not (pd is Dictionary): continue
				var lp = LevelPropClass.build(pd)
				if lp == null: continue
				HxShims.node_of(lp).set_meta("hx_prop_level", id)
				var off: Array = pd.get("offsets", [0, 0]) if pd.get("offsets", null) is Array else [0, 0]
				lp.hx_set_x(HxApi.num(off[0]) + float(HxApi.tree().root.get_visible_rect().size.x) * 0.25 * i)
				out.append(lp)
		return out
	func hx_get_any(_k: String): return null

## Calls a Level method: the script override when the ScriptedLevel defines it, else the base Level.
static func level_call(level, method: String, args: Array = []):
	if level == null: return null
	if level is HxInterp.HxInstance:
		if level.has_method_hx(method):
			return level.call_hx(method, args)
		if level.host != null and level.host.has_method(method):
			return level.host.callv(method, args)
		return null
	if level is Shim and level.has_method(method):
		return level.callv(method, args)
	return null

static var _level_cache := {}
## LevelRegistry.fetchEntry(id): the ScriptedLevel instance when a mod script defines one for this id, else a base Level.
static func level_for(id: String):
	HxBridge.load_all()
	if _level_cache.has(id):
		return _level_cache[id]
	var lvl = null
	var entry = HxBridge.scripts.get("level", {}).get(id, null)
	if entry != null:
		var host := LevelHost.new()
		host.id = id
		lvl = HxBridge.create_instance(entry, host, entry.get("ctor_args", []))
		if lvl != null and host.id == "": host.id = id
	if lvl == null:
		lvl = LevelHost.new()
		lvl.id = id
	_level_cache[id] = lvl
	return lvl

## funkin.ui.story.LevelProp (story menu character props) as a sprite shim carrying propData.
class LevelPropClass extends Shim:
	func hx_type_name() -> String: return "LevelProp"
	static func build(pd = null):
		if not (pd is Dictionary): return null
		var d: Dictionary = pd
		var s := FunkinSprite.new()
		HxApi.track_node(s)
		var ap := str(d.get("assetPath", ""))
		var anims = d.get("animations", [])
		if anims is Array and not (anims as Array).is_empty() and Paths.exists(Paths.image(ap, ".xml")):
			s.load_sparrow(ap)
		else:
			s.load_image(Paths.image(ap))
		if anims is Array:
			for a in anims:
				if not (a is Dictionary): continue
				var ao = a.get("offsets", [0, 0])
				if not (ao is Array) or (ao as Array).size() < 2: ao = [0, 0]
				s.add_by_prefix(str(a.get("name", "")), str(a.get("prefix", "")), HxApi.num(a.get("frameRate", 24), 24), bool(a.get("looped", false)), a.get("frameIndices", []) if a.get("frameIndices", null) is Array else [], Vector2(HxApi.num(ao[0]), HxApi.num(ao[1])))
		var start := str(d.get("startingAnimation", "")) if d.get("startingAnimation", null) != null else ""
		if start != "" and s.anims.has(start): s.play(start)
		elif s.anims.has("danceLeft"):
			s.play("danceLeft")
			s.anim_paused = true
		elif s.anims.has("idle"):
			s.play("idle")
			s.anim_paused = true
		var sc := HxApi.num(d.get("scale", 1.0), 1.0) * (6.0 if bool(d.get("isPixel", false)) else 1.0)
		s.scale = Vector2(sc, sc)
		s.flip_x = bool(d.get("flipX", false))
		if d.get("alpha", null) != null: s.modulate.a = HxApi.num(d.get("alpha"), 1.0)
		var off = d.get("offsets", [0, 0])
		if off is Array and (off as Array).size() >= 2:
			s.world_pos = Vector2(HxApi.num(off[0]), HxApi.num(off[1]))
		s.set_meta("hx_prop_data", d)
		s.set_meta("hx_level_prop", true)
		var sh: HxApi.SpriteShim = HxApi.SpriteShim.wrap(s)
		s.set_meta("hx_shim", sh)
		return sh

## LevelProp statics: LevelProp.build(propData).
class LevelPropStatics extends Shim:
	func hx_type_name() -> String: return "LevelProp"
	func build(pd = null): return LevelPropClass.build(pd)

## StoryMenuState.levelProps: group of LevelProp shims.
class LevelPropsGroupShim extends Shim:
	var members: Array = []
	func hx_type_name() -> String: return "FlxTypedGroup"
	func hx_get_members() -> Array: return members
	func hx_get_length() -> int: return members.size()
	func hx_get_any(_k: String): return null

## StoryMenuState.levelTitles.members[i]: LevelTitle (group) with .title sprite and .level.
class LevelTitleShim extends Shim:
	var node: Node = null
	var menu: Node = null
	var index := 0
	func hx_type_name() -> String: return "LevelTitle"
	func _ok() -> bool: return node != null and is_instance_valid(node)
	func hx_get_title():
		if not _ok(): return null
		return HxApi.SpriteShim.wrap(node)
	func hx_get_level():
		if menu == null or not is_instance_valid(menu) or index >= menu.levels.size(): return null
		return HxShims.level_for(str(menu.levels[index]))
	func hx_get_x() -> float: return (node as Node2D).position.x if _ok() else 0.0
	func hx_get_y() -> float: return (node as Node2D).position.y if _ok() else 0.0
	func hx_get_alpha() -> float: return (node as CanvasItem).modulate.a if _ok() else 1.0
	func hx_set_alpha(v) -> void:
		if _ok(): (node as CanvasItem).modulate.a = HxApi.num(v, 1.0)
	func hx_get_visible() -> bool: return (node as CanvasItem).visible if _ok() else false
	func hx_get_width() -> float: return (node as FunkinSprite).get_size().x if _ok() else 0.0
	func hx_get_height() -> float: return (node as FunkinSprite).get_size().y if _ok() else 0.0
	func hx_get_offset():
		if not _ok(): return HxShims.VecShim.local()
		return HxApi.SpriteShim.wrap(node).hx_get_offset()
	func hx_get_scale():
		if not _ok(): return HxShims.VecShim.local(1, 1)
		return HxApi.SpriteShim.wrap(node).hx_get_scale()
	func hx_get_any(_k: String): return null
	func hx_set_any(_k: String, _v) -> void: pass

class LevelTitlesGroupShim extends Shim:
	var menu: Node = null
	func hx_type_name() -> String: return "FlxTypedGroup"
	func hx_get_members() -> Array:
		var out: Array = []
		if menu == null or not is_instance_valid(menu): return out
		for i in menu.title_sprites.size():
			var t = menu.title_sprites[i]
			var sh := LevelTitleShim.new()
			sh.node = t
			sh.menu = menu
			sh.index = i
			out.append(sh)
		return out
	func hx_get_length() -> int: return menu.title_sprites.size() if menu and is_instance_valid(menu) else 0

## StoryMenuState.levelBackground (ColorRect): FlxSprite.color.
class LevelBgShim extends Shim:
	var node: ColorRect = null
	func hx_type_name() -> String: return "FlxSprite"
	func _ok() -> bool: return node != null and is_instance_valid(node)
	func hx_get_color() -> int:
		if not _ok(): return 0xFFFFFFFF
		var c := node.color
		return 0xFF000000 | (c.r8 << 16) | (c.g8 << 8) | c.b8
	func hx_set_color(v) -> void:
		if _ok(): node.color = HxApi.color_from(v)
	func hx_get_alpha() -> float: return node.modulate.a if _ok() else 1.0
	func hx_set_alpha(v) -> void:
		if _ok(): node.modulate.a = HxApi.num(v, 1.0)
	func hx_get_x() -> float: return node.position.x if _ok() else 0.0
	func hx_get_y() -> float: return node.position.y if _ok() else 0.0
	func hx_get_any(_k: String): return null
	func hx_set_any(_k: String, _v) -> void: pass

## Story menu controls as seen by mod scripts (FREEPLAY_LEFT / FREEPLAY_RIGHT = Q / E, like V-Slice defaults).
class StoryControlsShim extends Shim:
	func hx_type_name() -> String: return "Controls"
	## Just-pressed Q / E, recorded from key events by StoryMenuState (menus do not feed FlxKeys).
	static var edge := {}
	static func notify_key(keycode: int, pressed: bool, echo: bool) -> void:
		if pressed and not echo and (keycode == KEY_Q or keycode == KEY_E):
			edge[keycode] = Time.get_ticks_msec()
	func _jp(k: Key) -> bool:
		if not edge.has(k): return false
		return true
	func hx_get_FREEPLAY_LEFT() -> bool: return _jp(KEY_Q)
	func hx_get_FREEPLAY_RIGHT() -> bool:
		return _jp(KEY_E)
	func hx_get_ACCEPT_P() -> bool: return Input.is_action_just_pressed("accept")
	func hx_get_ACCEPT() -> bool: return hx_get_ACCEPT_P()
	func hx_get_BACK_P() -> bool: return Input.is_action_just_pressed("back")
	func hx_get_UI_LEFT_P() -> bool: return Input.is_action_just_pressed("menu_left")
	func hx_get_UI_RIGHT_P() -> bool: return Input.is_action_just_pressed("menu_right")
	func hx_get_UI_UP_P() -> bool: return Input.is_action_just_pressed("menu_up")
	func hx_get_UI_DOWN_P() -> bool: return Input.is_action_just_pressed("menu_down")
	func getDialogueNameFromToken(_t = "", _s = false) -> String: return "ENTER"
	func getInputsFor(_c = null, _d = null) -> Array: return []
	func hx_get_any(_n: String): return false

## funkin.ui.story.StoryMenuState exposed to mod modules.
class StoryMenuStateShim extends Shim:
	var node: Node = null
	var members: Array = []
	var _titles := LevelTitlesGroupShim.new()
	var _bg := LevelBgShim.new()
	var _controls := StoryControlsShim.new()
	func hx_type_name() -> String: return "StoryMenuState"
	func hx_class_path() -> String: return "funkin.ui.story.StoryMenuState"
	func _ok() -> bool: return node != null and is_instance_valid(node)
	func hx_get_levelList() -> Array: return node.levels if _ok() else []
	func hx_set_levelList(v) -> void:
		if _ok() and v is Array: node.levels = v
	func hx_get_currentLevelId() -> String:
		if not _ok() or node.levels.is_empty(): return ""
		return str(node.levels[node.cur_level])
	func hx_get_currentLevel():
		var id := hx_get_currentLevelId()
		return HxShims.level_for(id) if id != "" else null
	func hx_get_currentDifficultyId() -> String:
		if not _ok(): return "normal"
		return str(node.difficulties[node.cur_diff])
	func hx_get_leftDifficultyArrow(): return _spr(node.arrow_left) if _ok() else null
	func hx_get_rightDifficultyArrow(): return _spr(node.arrow_right) if _ok() else null
	func hx_get_difficultySprite(): return _spr(node.diff_sprite) if _ok() else null
	func hx_get_backButton(): return _spr(node.back_button) if _ok() and node.back_button else null
	func _spr(n):
		if n == null or not is_instance_valid(n): return null
		var sh: HxApi.SpriteShim = HxApi.SpriteShim.wrap(n)
		# Menu sprites are placed with Node2D.position; expose that as FlxSprite.x/y.
		(n as FunkinSprite).world_pos = (n as Node2D).position
		return sh
	func hx_get_levelTitles():
		_titles.menu = node
		return _titles
	func hx_get_levelProps():
		if not _ok(): return LevelPropsGroupShim.new()
		return node.hx_level_props
	func hx_get_levelBackground():
		_bg.node = node.yellow if _ok() else null
		return _bg
	func hx_get_controls(): return _controls
	func hx_get_selectedLevel() -> bool: return bool(node.input_locked) if _ok() else false
	func hx_set_selectedLevel(v) -> void:
		if _ok(): node.input_locked = bool(v)
	func hx_get_exitingMenu() -> bool: return bool(node.hx_exiting) if _ok() else false
	func hx_set_exitingMenu(v) -> void:
		if _ok(): node.hx_exiting = bool(v)
	func hx_get_stickerSubState(): return null
	func hx_get_subState(): return null
	func hx_get_highScore() -> int: return int(node.hx_high_score) if _ok() else 0
	func hx_set_highScore(v) -> void:
		if _ok(): node.hx_high_score = int(HxApi.num(v))
	func hx_get_members() -> Array: return members
	func hx_m_add(obj = null):
		var u = HxShims.unwrap(obj)
		var n: Node = u.node if u is GroupShim else HxShims.node_of(obj)
		if n and _ok():
			if n.get_parent(): n.get_parent().remove_child(n)
			node.add_child(n)
			if n is FunkinSprite:
				(n as FunkinSprite).position = node._hx_menu_position(n as FunkinSprite)
				n.set_meta("hx_story_script", true)
			members.append(obj)
			if not node.hx_added.has(n): node.hx_added.append(n)
		return obj
	func add(obj = null): return hx_m_add(obj)
	func hx_m_remove(obj = null, _splice = false):
		var u = HxShims.unwrap(obj)
		var n: Node = u.node if u is GroupShim else HxShims.node_of(obj)
		if n and n.get_parent(): n.get_parent().remove_child(n)
		members.erase(obj)
		return obj
	func refresh() -> void: pass
	func updateData() -> void: pass
	func buildLevelTitles() -> void:
		if _ok(): node.hx_rebuild_titles()
	func changeLevel(change = 0) -> void:
		if _ok(): node.hx_change_level_keep(int(HxApi.num(change)))
	func repositionTitles() -> void: pass
	func updateText() -> void:
		if _ok(): node.hx_update_text()
	func updateProps() -> void:
		if _ok(): node.hx_update_props_scripted()
	func hx_get_any(_k: String): return null
	func hx_set_any(_k: String, _v) -> void: pass
	func hx_call_any(_n: String, _a: Array): return null

## funkin.data.story.level.LevelRegistry
## (replaces the earlier stub below; kept registered name)

## funkin.data.freeplay.player.PlayerRegistry
class PlayerRegistryShim extends Shim:
	func hx_type_name() -> String: return "PlayerRegistry"
	func hx_get_instance(): return self
	func fetchEntry(id = ""):
		var pid := str(id)
		var pj = Paths.json(Paths.data("players/" + pid + ".json"))
		if not (pj is Dictionary): return null
		var nm := str((pj as Dictionary).get("name", pid))
		return QuietShim.new("PlayableCharacter").with({"id": pid, "name": nm, "getName": func(): return nm, "_data": pj})
	func hasEntry(id = "") -> bool: return Paths.exists(Paths.data("players/" + str(id) + ".json"))

## funkin.util.SortUtil
class SortUtilShim extends Shim:
	func hx_type_name() -> String: return "SortUtil"
	func defaultsThenAlphabetically(defaults = null, a = "", b = "") -> int:
		var d: Array = defaults if defaults is Array else []
		var ia := d.find(a)
		var ib := d.find(b)
		if ia != -1 and ib != -1: return ia - ib
		if ia != -1: return -1
		if ib != -1: return 1
		var sa := str(a)
		var sb := str(b)
		if sa < sb: return -1
		if sa > sb: return 1
		return 0

## funkin.ui.transition.LoadingState.loadPlayState(params, shouldStopMusic)
class LoadingStateShim extends Shim:
	func hx_type_name() -> String: return "LoadingState"
	func loadPlayState(params = null, _stop = false) -> void:
		var p: Dictionary = params if params is Dictionary else {}
		var song = p.get("targetSong", null)
		var sid := ""
		if song is HxShims.SongShim: sid = (song as HxShims.SongShim).id
		elif song is String: sid = song
		elif song != null: sid = str(HxApi.read_any(song, "id"))
		if sid == "":
			HxBridge.warn("LoadingState.loadPlayState: target song not found")
			return
		var pl: Array = PlaylistShim.full.duplicate()
		if not pl.has(sid):
			var rest = PlaylistShim.stored.get("playlistSongIds", [])
			pl = [sid]
			if rest is Array: pl.append_array(rest)
		var diff := str(p.get("targetDifficulty", PlaylistShim.stored.get("campaignDifficulty", "normal")))
		var vari := str(p.get("targetVariation", "default")) if p.get("targetVariation", null) != null else "default"
		var story := bool(PlaylistShim.stored.get("isStoryMode", true))
		var lid := str(PlaylistShim.stored.get("campaignId", ""))
		var args := {"song": sid, "difficulty": diff, "variation": vari, "story": story, "playlist": pl,
			"level_id": lid, "campaign_score": 0}
		var ct = PlaylistShim.stored.get("campaignTitle", null)
		if ct != null and str(ct) != "": args["level_name"] = str(ct)
		print("[StoryMenu] LoadingState.loadPlayState song=%s variation=%s difficulty=%s playlist=%s level=%s" % [sid, vari, diff, str(pl), lid])
		Transition.switch_state("res://scripts/play/PlayState.gd", args)

class_name HxBridge
extends RefCounted
## HScript bridge: script registry (.hxc files), globals/classes registry, native member protocol
## and dispatch of V-Slice script callbacks (onCreate, onBeatHit, onStepHit, onUpdate...).
##
## Extending: HxBridge.register_global("Name", value) / HxBridge.register_class("Type", callable_ctor).
## Native objects exposed to scripts may implement:
##   hx_get_<name>() / hx_set_<name>(v)   computed properties
##   any normal method / property          called / read directly (extra args are trimmed)

const SCRIPT_ROOT := "res://assets/preload/scripts"

static var globals := {}
static var classes := {}        # type name -> Callable(args: Array) -> Object
static var scripts := {}        # category -> {id -> entry}
static var module_instances := {} # module id -> singleton HxInterp.HxInstance (persists across PlayState restarts)
static var class_index := {}    # class name -> entry (every class of every .hxc, for `new X()` and inheritance)
static var warnings: Array = []
static var _warned := {}
static var error_count := 0
static var _loaded := false
static var _argc_cache := {}
static var verbose := true
static var current_dispatch_path := ""

# ================================================================== registry
static func register_global(name: String, value) -> void:
	globals[name] = value

static func register_class(type_name: String, ctor: Callable) -> void:
	classes[type_name] = ctor

static var quiet := false   # set while probing script constructors at load time

static func warn(msg: String) -> void:
	if quiet:
		return
	if _warned.has(msg):
		return
	_warned[msg] = true
	warnings.append(msg)
	if verbose:
		print("[HScript] WARN " + msg)
	if _warned.size() <= 200 and Engine.get_main_loop() != null and Paths != null:
		Paths.crumb("[HScript] WARN " + msg)

static func error(msg: String) -> void:
	error_count += 1
	warn("ERROR " + msg)

## Forget every parsed script (mods were enabled/disabled); the next has_script()/create() reloads.
static var _load_active := false
static var _load_files: Array = []
static var _load_idx := 0
static var _load_t0 := 0

static func reset() -> void:
	_loaded = false
	_load_active = false
	_load_files.clear()
	_load_idx = 0
	scripts = {}
	module_instances = {}
	class_index = {}
	_argc_cache = {}
	warnings.clear()
	_warned.clear()
	error_count = 0

## Phase 1 of incremental script loading: collects all base + enabled mod .hxc/.hx paths.
## Returns {done, total}.
static func begin_load_all() -> Dictionary:
	Paths.ensure_mods_loaded()
	if _loaded:
		return {"done": true, "total": 0}
	HxApi.install()
	scripts = {"stage": {}, "song": {}, "character": {}, "module": {}, "notekind": {}, "event": {}, "level": {}}
	HxShims._level_cache = {}
	var files: Array = []
	_walk(SCRIPT_ROOT, files)
	if files.is_empty() and FileAccess.file_exists(SCRIPT_ROOT + "/index.txt"):
		# Fallback if directory listing is unavailable on a platform: index.txt lists the scripts.
		for l in FileAccess.get_file_as_string(SCRIPT_ROOT + "/index.txt").split("\n"):
			if l.strip_edges() != "":
				files.append(SCRIPT_ROOT + "/" + l.strip_edges())
	for mf in Paths.mod_files_under(SCRIPT_ROOT):
		if _is_script_file(mf) and not files.has(mf):
			files.append(mf)
	# Polymod registers every .hxc of a mod, not only those under scripts/ (e.g. Accelerant's
	# ChangeCharacterEvent.hxc sits at the mod root).
	for mf in Paths.mod_files_under(Paths.ROOT):
		if (mf as String).ends_with(".hxc") and not files.has(mf):
			files.append(mf)
	_load_files = files
	_load_idx = 0
	_load_t0 = Time.get_ticks_msec()
	_load_active = true
	return {"done": files.is_empty(), "total": files.size()}

## Phase 2 of incremental script loading: parses script files up to budget_ms (>0) per frame.
## Returns {done, current, total, file, path (full/absolute), mod (owning mod label)}.
static func step_load_all(budget_ms := 12) -> Dictionary:
	if _loaded or not _load_active:
		return {"done": true, "current": _load_files.size(), "total": _load_files.size(), "file": "", "path": "", "mod": ""}
	var t0 := Time.get_ticks_msec()
	var total := _load_files.size()
	var last_file := ""
	var last_path := ""
	var last_mod := ""
	while _load_idx < total:
		var f: String = _load_files[_load_idx]
		last_file = f.get_file()
		last_path = Paths.real_path(f)
		last_mod = Paths.mod_label(f)
		_parse_file(f)
		_load_idx += 1
		if budget_ms > 0 and _load_idx < total and Time.get_ticks_msec() - t0 >= budget_ms:
			break
	return {"done": _load_idx >= total, "current": _load_idx, "total": total, "file": last_file, "path": last_path, "mod": last_mod}

## Phase 3 of incremental script loading: links inheritance, runs static initializers and registers classes.
static func finish_load_all() -> void:
	if _loaded or not _load_active:
		return
	_load_active = false
	_loaded = true
	# link script parents (class B extends A where A is another script class)
	for name in class_index.keys():
		var e: Dictionary = class_index[name]
		var parent = class_index.get(str(e["cls"]["extends"]), null)
		if parent != null and parent != e:
			e["cls"]["parent_cls"] = parent["cls"]
	for name in class_index.keys():
		var ce: Dictionary = class_index[name]
		HxInterp.new(ce["file"]).init_statics(ce["cls"])
	for name in class_index.keys():
		_register_class(class_index[name])
	print("[HScript] loaded %d script files in %d ms" % [_load_files.size(), Time.get_ticks_msec() - _load_t0])
	_load_files.clear()
	HxApi.sweep_orphan_nodes()
	if Engine.get_main_loop() != null and Paths != null:
		Paths.evict_unreferenced_textures()

## Loads every .hxc script below res://assets/preload/scripts (once), plus the scripts of enabled mods
## (<mod>/scripts/**.hxc). A mod file with the same relative path replaces the base script, like Polymod.
static func load_all() -> void:
	if _loaded:
		return
	begin_load_all()
	while _load_active:
		if step_load_all(0)["done"]:
			break
	finish_load_all()

## Polymod scriptClassExt = [".hxc", ".hx"]; import.hx only holds shared imports (no class).
static func _is_script_file(f: String) -> bool:
	return f.ends_with(".hxc") or (f.ends_with(".hx") and f.get_file() != "import.hx")

static func _walk(d: String, out: Array) -> void:
	var da := DirAccess.open(d)
	if da == null:
		return
	for f in da.get_files():
		f = f.trim_suffix(".remap")
		if _is_script_file(f) and not out.has(d + "/" + f):
			out.append(d + "/" + f)
	for sd in da.get_directories():
		_walk(d + "/" + sd, out)

static func defines() -> Dictionary:
	var fake := Paths.fake_android()
	var mobile := OS.has_feature("mobile") or fake
	return {"mobile": mobile, "desktop": not mobile, "android": OS.has_feature("android") or fake,
		"web": OS.has_feature("web"), "html5": OS.has_feature("web"), "FEATURE_HAPTICS": true,
		# V-Slice project.hxp: FEATURE_TOUCH_CONTROLS.apply(this, isMobile())
		"FEATURE_TOUCH_CONTROLS": mobile}

static func _parse_file(path: String):
	var src := Paths.read_text(path)
	if src == "":
		return null
	var mod := HxParser.parse_source(src, path.get_file(), defines())
	for e in mod["errors"]:
		error("%s: parse error %s" % [path.get_file(), str(e)])
	# one module environment per file (enums + module-level statements)
	var env := HxInterp.Env.new()
	var enums: Dictionary = mod.get("enums", {})
	for en in enums.keys():
		env.vars[en] = enums[en]
	var it := HxInterp.new(path.get_file())
	for st in mod["statements"]:
		it.exec(st, env, null)
	for cls in mod["classes"]:
		cls["env"] = env
		cls["script_path"] = path
		class_index[str(cls["name"])] = {"file": path.get_file(), "path": path, "cls": cls, "module": mod, "category": "", "id": ""}
	return mod

## Native base class at the root of a (possibly script-derived) class chain.
static func root_base(cls: Dictionary) -> String:
	var c = cls
	var guard := 0
	while c.get("parent_cls") != null and guard < 32:
		c = c["parent_cls"]
		guard += 1
	return str(c["extends"])

static func _register_class(entry: Dictionary) -> void:
	var cls: Dictionary = entry["cls"]
	var cat := category_for(root_base(cls))
	if cat == "":
		return
	entry["category"] = cat
	# Probe instance: runs the constructor to learn the id passed to super('id'). Constructors that take the id
	# as a parameter (NeneBaseCharacter(characterId)) get "UNKNOWN", like V-Slice's scripted class init.
	var ctor = HxInterp.find_method(cls, "new")
	entry["ctor_args"] = ["UNKNOWN"] if ctor != null and (ctor[1][3] as Array).size() > 0 else []
	quiet = true
	var probe := create_instance(entry, null, entry["ctor_args"])
	quiet = false
	if probe != null and probe.super_args.size() > 0:
		entry["id"] = str(probe.super_args[0])
	if entry["id"] == "":
		entry["id"] = str(cls["name"])
	# Scripted song variations: super('senpai', {variation: 'sky'}) is registered as "senpai:sky"
	# (SongRegistry.scriptedSongVariations) so it never replaces the base song's own script.
	var key: String = entry["id"]
	if cat == "song" and probe != null and probe.super_args.size() > 1 and probe.super_args[1] is Dictionary:
		var vari := str(probe.super_args[1].get("variation", ""))
		if vari != "" and vari != "default":
			key = key + ":" + vari
	scripts[cat][key] = entry

static func category_for(base: String) -> String:
	match base:
		"Stage": return "stage"
		"Song": return "song"
		"Module", "ScriptedModule": return "module"
		"Level", "ScriptedLevel": return "level"
		"NoteKind", "ScriptedNoteKind": return "notekind"
		"SongEvent", "ScriptedSongEvent": return "event"
	if base.ends_with("Character"):
		return "character"
	return ""

static func list_ids(category: String) -> Array:
	load_all()
	return scripts.get(category, {}).keys()

## True when the script registered for category/id comes from an enabled mod (Polymod prototype).
static func is_mod_script(category: String, id: String) -> bool:
	load_all()
	var e = scripts.get(category, {}).get(id)
	return e != null and Paths.is_mod_file(str(e.get("path", "")))

static func has_script(category: String, id: String) -> bool:
	load_all()
	return scripts.get(category, {}).has(id)

## Creates a fresh script instance bound to `host` (StageHost / CharacterShim / SongHost).
## Returns the persistent singleton instance for a Module script (V-Slice ModuleHandler).
static func get_module(id: String) -> HxInterp.HxInstance:
	load_all()
	if module_instances.has(id):
		return module_instances[id]
	var entry = scripts.get("module", {}).get(id)
	if entry == null:
		return null
	var inst := create_instance(entry, HxApi.ModuleHost.new(), entry.get("ctor_args", []))
	if inst != null:
		module_instances[id] = inst
	return inst

## Returns all registered Module singletons, sorted by priority (ascending, like V-Slice ModuleHandler).
static func get_all_modules(state_name: String = "") -> Array:
	load_all()
	var mods: Array = []
	for mid in scripts.get("module", {}).keys():
		var m := get_module(mid)
		if m != null:
			if state_name != "" and m.host is HxApi.ModuleHost and not m.host.matches_state(state_name):
				continue
			mods.append(m)
	mods.sort_custom(func(a, b):
		var pa := int(a.super_args[1]) if a.super_args.size() > 1 and (a.super_args[1] is int or a.super_args[1] is float) else 1000
		var pb := int(b.super_args[1]) if b.super_args.size() > 1 and (b.super_args[1] is int or b.super_args[1] is float) else 1000
		return pa < pb)
	return mods

static func create(category: String, id: String, host: Object) -> HxInterp.HxInstance:
	load_all()
	var entry = scripts.get(category, {}).get(id)
	if entry == null:
		return null
	return create_instance(entry, host, entry.get("ctor_args", []))

static func create_instance(entry: Dictionary, host: Object, args: Array = []) -> HxInterp.HxInstance:
	var it := HxInterp.new(entry["file"])
	var env: HxInterp.Env = entry["cls"].get("env", HxInterp.Env.new())
	var inst := it.instantiate_bound(entry["cls"], env, host, args)
	return inst

## Calls `callback(event)` on every given instance that defines it.
static func dispatch(instances: Array, callback: String, event: Dictionary = {}) -> Dictionary:
	# ScriptEvent base fields. Without them `if (event.eventCanceled) return;` (bf-christmas, pico-playable)
	# read a missing key, got a truthy bound-member object and skipped super.onNoteHit -> no sing animations.
	if not event.has("eventCanceled"): event["eventCanceled"] = false
	if not event.has("shouldPropagate"): event["shouldPropagate"] = true
	if not event.has("cancelable"): event["cancelable"] = true
	for inst in instances.duplicate():
		if inst == null:
			continue
		var i: HxInterp.HxInstance = inst
		if i.host is HxApi.SpriteShim and (not is_instance_valid(i.host.spr) or i.host.spr.is_queued_for_deletion()):
			continue
		if i.host is HxApi.ModuleHost and i.host.state_filter != "":
			if callback in ["onStateChangeEnd", "onStateChangeBegin", "onSubStateOpenEnd", "onSubStateOpenBegin"]:
				var ts = event.get("targetState", null)
				if ts != null and not HxApi.StdShim.is_of_type(ts, i.host.state_filter):
					continue
		var prev_path := current_dispatch_path
		current_dispatch_path = str(i.cls.get("script_path", ""))
		var initial_stage = null
		if callback == "onCreate" and i.host is HxApi.StageHost and not i.host._initial_create_done:
			initial_stage = i.host
			initial_stage._initial_create_done = true
			initial_stage._creating_initial = true
		if i.has_method_hx(callback):
			i.call_hx(callback, [event])
		elif i.host != null and i.host.has_method(callback):
			# base class implementation (e.g. Stage.onCreate -> buildStage)
			i.host.call(callback, event)
		if initial_stage != null:
			initial_stage.finish_initial_create()
		current_dispatch_path = prev_path
		if event.get("shouldPropagate", true) == false:
			break  # ScriptEvent.stopPropagation / shouldPropagate = false
	return event

# ================================================================== construction
static func construct(type_name: String, args: Array, file: String, ln: int):
	var short := type_name.get_slice("<", 0)
	if short.contains("."):
		short = short.get_slice(".", short.get_slice_count(".") - 1)
	if class_index.has(short):
		# script class (props, shaders, ...): instantiate on a native host for its root base class
		var entry: Dictionary = class_index[short]
		var host = HxShims.make_host(root_base(entry["cls"]), args)
		return create_instance(entry, host, args)
	if classes.has(short):
		return (classes[short] as Callable).call(args)
	if short in ["Map", "StringMap", "IntMap", "ObjectMap"]:
		return {}
	if short == "Array":
		return []
	warn("%s:%d: 'new %s()' is not supported" % [file, ln, short])
	return null

# ================================================================== native member protocol
static func describe(obj: Object) -> String:
	if obj.has_method("hx_type_name"):
		return obj.hx_type_name()
	var s = obj.get_script()
	if s != null and s.get_global_name() != "":
		return s.get_global_name()
	return obj.get_class()

## Declared members only (no hx_get_any catch-all): used to decide whether an identifier inside a script class
## refers to its native base object.
static func has_member_strict(obj: Object, name: String) -> bool:
	return obj.has_method("hx_get_" + name) or obj.has_method("hx_m_" + name) or obj.has_method(name) or (name in obj)

static func has_member(obj: Object, name: String) -> bool:
	return obj.has_method("hx_get_" + name) or obj.has_method("hx_m_" + name) or obj.has_method(name) or (name in obj) or obj.has_method("hx_get_any")

static func get_native_member(obj: Object, name: String):
	if obj.has_method("hx_get_" + name):
		return obj.call("hx_get_" + name)
	if obj.has_method("hx_m_" + name):
		var mb := HxInterp.HxBound.new()
		mb.obj = obj
		mb.name = name
		return mb
	if name in obj:
		return obj.get(name)
	if obj.has_method(name):
		var b := HxInterp.HxBound.new()
		b.obj = obj
		b.name = name
		return b
	if obj.has_method("hx_get_any"):
		return obj.hx_get_any(name)
	return null

static func set_native_member(obj: Object, name: String, value) -> void:
	if obj.has_method("hx_set_" + name):
		obj.call("hx_set_" + name, value)
		return
	if name in obj:
		obj.set(name, value)
		return
	if obj.has_method("hx_set_any"):
		obj.hx_set_any(name, value)
		return
	warn("cannot set '%s.%s' (not supported)" % [describe(obj), name])

static func call_native(obj: Object, name: String, args: Array, file: String, ln: int):
	if obj.has_method("hx_m_" + name):
		# shim methods whose Haxe name clashes with a Godot Object method (set, get, add, kill, update...)
		var mn := "hx_m_" + name
		var k := _method_argc(obj, mn)
		if k >= 0 and args.size() > k:
			args = args.slice(0, k)
		return obj.callv(mn, args)
	if obj.has_method(name):
		var n := _method_argc(obj, name)
		if n >= 0 and args.size() > n:
			args = args.slice(0, n)
		return obj.callv(name, args)
	if name in obj:
		var v = obj.get(name)
		if v is HxInterp.HxFunction or v is Callable:
			return (v as HxInterp.HxFunction).call_v(args) if v is HxInterp.HxFunction else (v as Callable).callv(args)
	if obj.has_method("hx_call_any"):
		return obj.hx_call_any(name, args)
	warn("%s:%d: unsupported call %s.%s()" % [file, ln, describe(obj), name])
	return null

static func _method_argc(obj: Object, name: String) -> int:
	var s = obj.get_script()
	var key := str(s.get_instance_id() if s else obj.get_class()) + "::" + name
	if _argc_cache.has(key):
		return _argc_cache[key]
	var n := -1
	for m in obj.get_method_list():
		if m["name"] == name:
			n = -1 if (m["flags"] & METHOD_FLAG_VARARG) else m["args"].size()
			break
	_argc_cache[key] = n
	return n

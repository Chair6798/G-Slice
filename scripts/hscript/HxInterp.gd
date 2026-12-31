class_name HxInterp
extends RefCounted
## Tree-walking interpreter for the HScript AST produced by HxParser.
## Never crashes on unsupported code: problems are reported through HxBridge.warn() and evaluate to null.

enum Flow { NONE, RETURN, BREAK, CONTINUE }

var file := ""
var flow := Flow.NONE
var ret_val = null
var depth := 0
var cls_stack: Array = []   # class owning the currently executing method (for super / super.x)
const MAX_DEPTH := 200
const MAX_LOOP := 1000000

class Env extends RefCounted:
	var vars := {}
	var parent: Env = null
	func _init(p: Env = null) -> void:
		parent = p
	func lookup(name: String) -> Env:
		var e: Env = self
		while e != null:
			if e.vars.has(name):
				return e
			e = e.parent
		return null

## Script function / closure.
class HxFunction extends RefCounted:
	var name := ""
	var params: Array = []
	var body: Array = []
	var closure: Env = null
	var this_obj = null
	var owner_cls = null           # Dictionary of the script class that defines this method
	var interp: HxInterp = null
	var bound_args: Array = []
	func bind_args(extra: Array) -> HxFunction:
		var nf := HxFunction.new()
		nf.name = name; nf.params = params; nf.body = body
		nf.closure = closure; nf.this_obj = this_obj
		nf.owner_cls = owner_cls; nf.interp = interp
		nf.bound_args = bound_args + extra
		return nf
	func call_v(args: Array):
		return interp.call_function(self, args)
	## GDScript Callable wrapper (for signals / tweens / timers): f.callable(0..3 args)
	func callable() -> Callable:
		return Callable(self, "_call0")
	func _call0(a = null, b = null, c = null, d = null):
		var args: Array = []
		for x in [a, b, c, d]:
			if x != null: args.append(x)
		return call_v(args)

## Instance of a script class (class X extends Stage ...).
class HxInstance extends RefCounted:
	var cls: Dictionary = {}
	var fields := {}
	var host: Object = null        # native object standing in for the Haxe base class (Stage, Song...)
	var super_args: Array = []
	var interp: HxInterp = null
	var module_env: Env = null
	var _in_getter := {}
	var _in_setter := {}
	func has_method_hx(n: String) -> bool:
		return HxInterp.find_method(cls, n) != null
	func call_hx(n: String, args: Array = []):
		if HxInterp.find_method(cls, n) == null:
			return null
		return interp.call_function(interp.bind_method(self, n), args)

## Reference to a script class used as a value (static fields / static functions: `TankmanSpriteGroup.MAX_SIZE`).
class HxClassRef extends RefCounted:
	var cls: Dictionary = {}

## A member function of a native value bound to its receiver (e.g. `var f = arr.push;`).
class HxBound extends RefCounted:
	var obj
	var name := ""

func _init(file_name := "") -> void:
	file = file_name

func warn(msg: String, ln: int) -> void:
	HxBridge.warn("%s:%d: %s" % [file, ln, msg])

# ================================================================== classes / instances
## Finds a method in a class or its script parents: returns [owner_cls, func_ast] or null.
static func find_prop(cls: Dictionary, n: String) -> Variant:
	var c = cls
	var guard := 0
	while c != null and guard < 32:
		var props = c.get("props", null)
		if props is Dictionary and props.has(n):
			return props[n]
		c = c.get("parent_cls", null)
		guard += 1
	return null

func _inst_get(inst: HxInstance, name: String):
	var pr = find_prop(inst.cls, name)
	if pr != null and pr[0] == "get" and not inst._in_getter.get(name, false) and find_method(inst.cls, "get_" + name) != null:
		inst._in_getter[name] = true
		var rv = call_function(bind_method(inst, "get_" + name), [])
		inst._in_getter[name] = false
		return rv
	return inst.fields.get(name, null)

func _inst_set(inst: HxInstance, name: String, value) -> void:
	var pr = find_prop(inst.cls, name)
	if pr != null and pr[1] == "set" and not inst._in_setter.get(name, false) and find_method(inst.cls, "set_" + name) != null:
		inst._in_setter[name] = true
		call_function(bind_method(inst, "set_" + name), [value])
		inst._in_setter[name] = false
		return
	inst.fields[name] = value

func _bind_static_method(cls: Dictionary, n: String) -> HxFunction:
	var found = find_method(cls, n)
	if found == null:
		return null
	var hf := HxFunction.new()
	hf.name = n
	hf.params = found[1][3]
	hf.body = found[1][4]
	hf.closure = found[0].get("env", Env.new())
	hf.owner_cls = found[0]
	hf.interp = self
	return hf

func _static_get(cls: Dictionary, name: String):
	init_statics(cls)
	if not cls.has("_in_static_getter"):
		cls["_in_static_getter"] = {}
	var pr = find_prop(cls, name)
	if pr != null and pr[0] == "get" and not cls["_in_static_getter"].get(name, false) and find_method(cls, "get_" + name) != null:
		cls["_in_static_getter"][name] = true
		var rv = call_function(_bind_static_method(cls, "get_" + name), [])
		cls["_in_static_getter"][name] = false
		return rv
	return cls["static_vals"].get(name, null)

func _static_set(cls: Dictionary, name: String, value) -> void:
	init_statics(cls)
	if not cls.has("_in_static_setter"):
		cls["_in_static_setter"] = {}
	var pr = find_prop(cls, name)
	if pr != null and pr[1] == "set" and not cls["_in_static_setter"].get(name, false) and find_method(cls, "set_" + name) != null:
		cls["_in_static_setter"][name] = true
		call_function(_bind_static_method(cls, "set_" + name), [value])
		cls["_in_static_setter"][name] = false
		return
	cls["static_vals"][name] = value

static func find_method(cls: Dictionary, n: String) -> Variant:
	var c = cls
	var guard := 0
	while c != null and guard < 32:
		if c["funcs"].has(n):
			return [c, c["funcs"][n]]
		c = c.get("parent_cls", null)
		guard += 1
	return null

static func class_chain(cls: Dictionary) -> Array:
	var chain: Array = []
	var c = cls
	while c != null and chain.size() < 32:
		chain.push_front(c)
		c = c.get("parent_cls", null)
	return chain

func instantiate(cls: Dictionary, module_env: Env, host: Object, args: Array = []) -> HxInstance:
	var inst := HxInstance.new()
	inst.cls = cls
	inst.host = host
	inst.interp = self
	inst.module_env = module_env
	for c in class_chain(cls):
		var env := Env.new(c.get("env", module_env))
		for v in c["vars"]:
			if v.size() > 2 and v[2]:
				continue  # static: lives on the class
			inst.fields[v[0]] = eval(v[1], env, inst) if v[1] != null else null
	if find_method(cls, "new") != null:
		call_function(bind_method(inst, "new"), args)
	return inst

## Like instantiate(), but lets the host know its script instance before the constructor runs.
func instantiate_bound(cls: Dictionary, module_env: Env, host: Object, args: Array = []) -> HxInstance:
	var inst := HxInstance.new()
	inst.cls = cls
	inst.host = host
	inst.interp = self
	inst.module_env = module_env
	if host != null and host.has_method("hx_bind_script"):
		host.hx_bind_script(inst)
	for c in class_chain(cls):
		var env := Env.new(c.get("env", module_env))
		for v in c["vars"]:
			if v.size() > 2 and v[2]:
				continue
			inst.fields[v[0]] = eval(v[1], env, inst) if v[1] != null else null
	if find_method(cls, "new") != null:
		call_function(bind_method(inst, "new"), args)
	elif host != null and host.has_method("hx_super_new"):
		host.hx_super_new(args)
	return inst

func bind_method(inst, n: String, from_cls = null) -> HxFunction:
	var found = find_method(from_cls if from_cls != null else inst.cls, n)
	if found == null:
		return null
	var f: Array = found[1]
	var hf := HxFunction.new()
	hf.name = n
	hf.params = f[3]
	hf.body = f[4]
	hf.closure = found[0].get("env", inst.module_env if inst is HxInstance else null)
	if hf.closure == null:
		hf.closure = Env.new()
	hf.this_obj = inst if inst is HxInstance else null
	hf.owner_cls = found[0]
	hf.interp = self
	return hf

## Evaluates `static var/final` initializers once (class load).
func init_statics(cls: Dictionary) -> void:
	if cls.has("static_vals"):
		return
	cls["static_vals"] = {}
	var env := Env.new(cls.get("env", null))
	for v in cls["vars"]:
		if v.size() > 2 and v[2]:
			cls["static_vals"][v[0]] = eval(v[1], env, null) if v[1] != null else null

## Static field read / static function of a script class.
func class_static_get(ref: HxClassRef, name: String, ln: int):
	var cls := ref.cls
	init_statics(cls)
	if cls["static_vals"].has(name) or find_prop(cls, name) != null:
		return _static_get(cls, name)
	var hf := _bind_static_method(cls, name)
	if hf != null:
		return hf
	warn("class %s has no static '%s'" % [cls.get("name", "?"), name], ln)
	return null

func call_function(f: HxFunction, args: Array):
	if not f.bound_args.is_empty():
		args = f.bound_args + args
	if depth > MAX_DEPTH:
		warn("call stack too deep in %s()" % f.name, f.body[1] if f.body.size() > 1 else 0)
		return null
	depth += 1
	var env := Env.new(f.closure)
	for k in f.params.size():
		var p: Array = f.params[k]
		if k < args.size():
			env.vars[p[0]] = args[k]
		elif p[1] != null:
			env.vars[p[0]] = eval(p[1], env, f.this_obj)
		else:
			env.vars[p[0]] = null
	var saved_flow := flow
	var saved_ret = ret_val
	flow = Flow.NONE
	ret_val = null
	cls_stack.append(f.owner_cls)
	var result = exec(f.body, env, f.this_obj)
	cls_stack.pop_back()
	if flow == Flow.RETURN:
		result = ret_val
	elif f.body[0] != "ret" and f.body[0] != "block":
		pass
	elif f.body[0] == "block":
		result = null
	flow = saved_flow
	ret_val = saved_ret
	depth -= 1
	return result

## Calls any callable value (HxFunction, Callable, HxBound) with args.
func call_value(fn, args: Array, ln := 0):
	if fn is HxFunction:
		return call_function(fn, args)
	if fn is Callable:
		if not (fn as Callable).is_valid():
			warn("call of an invalid callable", ln)
			return null
		return (fn as Callable).callv(args)
	if fn is HxBound:
		return call_method(fn.obj, fn.name, args, ln)
	if fn == null:
		warn("call of null (unknown function)", ln)
	else:
		warn("value is not callable: %s" % type_string(typeof(fn)), ln)
	return null

# ================================================================== statements
func exec(node, env: Env, this_obj):
	if node == null:
		return null
	var kind: String = node[0]
	match kind:
		"block":
			var benv := Env.new(env)
			var last = null
			for s in node[2]:
				last = exec(s, benv, this_obj)
				if flow != Flow.NONE:
					return last
			return last
		"block_inline":
			for s in node[2]:
				exec(s, env, this_obj)
			return null
		"var":
			var v = null
			if node[3] != null:
				if node[3][0] == "func":
					# local named function: allow recursion
					env.vars[node[2]] = null
				v = eval(node[3], env, this_obj)
			env.vars[node[2]] = v
			return null
		"if":
			if truthy(eval(node[2], env, this_obj)):
				return exec(node[3], env, this_obj)
			elif node[4] != null:
				return exec(node[4], env, this_obj)
			return null
		"while":
			var guard := 0
			while truthy(eval(node[2], env, this_obj)):
				exec(node[3], env, this_obj)
				if _loop_flow(): break
				guard += 1
				if guard > MAX_LOOP:
					warn("loop limit reached", node[1]); break
			return null
		"dowhile":
			var guard2 := 0
			while true:
				exec(node[3], env, this_obj)
				if _loop_flow(): break
				if not truthy(eval(node[2], env, this_obj)): break
				guard2 += 1
				if guard2 > MAX_LOOP:
					warn("loop limit reached", node[1]); break
			return null
		"for":
			var items := iterate(eval(node[3], env, this_obj), node[1])
			for item in items:
				var fenv := Env.new(env)
				fenv.vars[node[2]] = item
				exec(node[4], fenv, this_obj)
				if _loop_flow(): break
			return null
		"forkv":
			var coll = eval(node[4], env, this_obj)
			var pairs: Array = []
			if coll is Dictionary:
				for k in coll.keys(): pairs.append([k, coll[k]])
			elif coll is Array:
				for k in coll.size(): pairs.append([k, coll[k]])
			for pr in pairs:
				var kenv := Env.new(env)
				kenv.vars[node[2]] = pr[0]
				kenv.vars[node[3]] = pr[1]
				exec(node[5], kenv, this_obj)
				if _loop_flow(): break
			return null
		"ret":
			ret_val = eval(node[2], env, this_obj) if node[2] != null else null
			flow = Flow.RETURN
			return ret_val
		"break":
			flow = Flow.BREAK
			return null
		"cont":
			flow = Flow.CONTINUE
			return null
		"throw":
			warn("throw: %s" % str(eval(node[2], env, this_obj)), node[1])
			flow = Flow.RETURN
			ret_val = null
			return null
		"try":
			# No exceptions in GDScript: run the body; catch blocks are never entered.
			return exec(node[2], env, this_obj)
	return eval(node, env, this_obj)

func _loop_flow() -> bool:
	if flow == Flow.BREAK:
		flow = Flow.NONE
		return true
	if flow == Flow.CONTINUE:
		flow = Flow.NONE
		return false
	return flow == Flow.RETURN

func iterate(v, ln: int) -> Array:
	if v is Array:
		return v
	if v is Dictionary:
		return v.values()
	if v is HxRange:
		return v.to_array()
	if v is String:
		var out: Array = []
		for c in v: out.append(c)
		return out
	if v is PackedStringArray or v is PackedInt32Array or v is PackedFloat32Array:
		return Array(v)
	if v is Object and v.has_method("hx_iterator"):
		return v.hx_iterator()
	if v != null:
		warn("cannot iterate over %s" % type_string(typeof(v)), ln)
	return []

class HxRange extends RefCounted:
	var a := 0
	var b := 0
	func to_array() -> Array:
		return range(a, b)

# ================================================================== expressions
func eval(node, env: Env, this_obj):
	if node == null:
		return null
	var kind: String = node[0]
	match kind:
		"lit":
			return node[2]
		"id":
			return _get_id(node[2], env, this_obj, node[1])
		"this":
			return this_obj
		"super":
			return this_obj.host if this_obj is HxInstance else null
		"interp":
			var s := ""
			for p in node[2]:
				s += p if p is String else to_str(eval(p, env, this_obj))
			return s
		"field":
			var obj = eval(node[2], env, this_obj)
			if obj == null and node[4]:
				return null
			if node[2][0] == "super":
				return _get_super_member(this_obj, node[3], node[1])
			return get_member(obj, node[3], node[1])
		"index":
			var o = eval(node[2], env, this_obj)
			var k = eval(node[3], env, this_obj)
			return _index_get(o, k, node[1])
		"call":
			return _eval_call(node, env, this_obj)
		"new":
			var args: Array = []
			for a in node[3]: args.append(eval(a, env, this_obj))
			return HxBridge.construct(node[2], args, file, node[1])
		"bin":
			return _eval_bin(node, env, this_obj)
		"un":
			var v = eval(node[3], env, this_obj)
			match node[2]:
				"!": return not truthy(v)
				"-":
					if v is int or v is float: return -v
					warn("unary - on %s" % type_string(typeof(v)), node[1]); return null
				"~":
					if v is int: return ~v
					return null
		"incdec":
			var cur = eval(node[3], env, this_obj)
			if not (cur is int or cur is float):
				warn("++/-- on non-number", node[1])
				return null
			var nv = cur + (1 if node[2] == "++" else -1)
			_assign_to(node[3], nv, env, this_obj)
			return cur if node[4] else nv
		"assign":
			if node[2] == "??=":
				var old_c = eval(node[3], env, this_obj)
				if old_c != null:
					return old_c
				var val_c = eval(node[4], env, this_obj)
				_assign_to(node[3], val_c, env, this_obj)
				return val_c
			var value = eval(node[4], env, this_obj)
			if node[2] != "=":
				var old = eval(node[3], env, this_obj)
				value = binop(node[2].substr(0, node[2].length() - 1), old, value, node[1])
			_assign_to(node[3], value, env, this_obj)
			return value
		"tern":
			return eval(node[3], env, this_obj) if truthy(eval(node[2], env, this_obj)) else eval(node[4], env, this_obj)
		"coalesce":
			var a = eval(node[2], env, this_obj)
			return a if a != null else eval(node[3], env, this_obj)
		"is":
			var iv = eval(node[2], env, this_obj)
			var tn: String = node[3] if node.size() > 3 else ""
			return HxApi.StdShim.is_of_type(iv, tn) if tn != "" else (iv != null)
		"arr":
			var out: Array = []
			for e in node[2]: out.append(eval(e, env, this_obj))
			return out
		"map":
			var d := {}
			for k in node[2].size():
				d[eval(node[2][k], env, this_obj)] = eval(node[3][k], env, this_obj)
			return d
		"obj":
			var o2 := {}
			for k in node[2].size():
				o2[node[2][k]] = eval(node[3][k], env, this_obj)
			return o2
		"func":
			var f := HxFunction.new()
			f.name = node[2]
			f.params = node[3]
			f.body = node[4]
			f.closure = env
			f.this_obj = this_obj
			f.owner_cls = cls_stack.back() if not cls_stack.is_empty() else null
			f.interp = self
			if node[2] != "" and env.vars.has(node[2]):
				env.vars[node[2]] = f
			return f
		"range":
			var r := HxRange.new()
			var ra = eval(node[2], env, this_obj)
			var rb = eval(node[3], env, this_obj)
			r.a = int(ra) if (ra is int or ra is float or ra is bool or ra is String) else 0
			r.b = int(rb) if (rb is int or rb is float or rb is bool or rb is String) else 0
			return r
		"comp":
			return _eval_comprehension(node, env, this_obj)
		"block", "if", "switch", "var", "ret", "while", "for", "forkv", "try", "dowhile", "break", "cont", "throw", "block_inline":
			if kind == "switch":
				return _eval_switch(node, env, this_obj)
			return exec(node, env, this_obj)
	warn("unsupported expression '%s'" % kind, node[1] if node.size() > 1 else 0)
	return null

func _eval_switch(node: Array, env: Env, this_obj):
	var v = eval(node[2], env, this_obj)
	for c in node[3]:
		for pat in c[0]:
			if pat[0] == "id" and pat[2] == "_":
				return exec(c[1], env, this_obj)
			if eq(v, eval(pat, env, this_obj)):
				return exec(c[1], env, this_obj)
	if node[4] != null:
		return exec(node[4], env, this_obj)
	return null

## [for (x in xs) if (c) f(x)]  — collects the values of the innermost expression statements.
func _eval_comprehension(node: Array, env: Env, this_obj) -> Array:
	var out: Array = []
	_comp_walk(node[2], env, this_obj, out)
	return out

func _comp_walk(n: Array, env: Env, this_obj, out: Array) -> void:
	match n[0]:
		"for":
			for item in iterate(eval(n[3], env, this_obj), n[1]):
				var e := Env.new(env)
				e.vars[n[2]] = item
				_comp_walk(n[4], e, this_obj, out)
		"while":
			var g := 0
			while truthy(eval(n[2], env, this_obj)) and g < MAX_LOOP:
				_comp_walk(n[3], env, this_obj, out)
				g += 1
		"if":
			if truthy(eval(n[2], env, this_obj)):
				_comp_walk(n[3], env, this_obj, out)
			elif n[4] != null:
				_comp_walk(n[4], env, this_obj, out)
		"block":
			for s in n[2]: _comp_walk(s, env, this_obj, out)
		_:
			out.append(eval(n, env, this_obj))

# ------------------------------------------------------------------ identifiers / members
func _get_id(name: String, env: Env, this_obj, ln: int):
	var e := env.lookup(name)
	if e != null:
		return e.vars[name]
	if this_obj is HxInstance:
		var inst: HxInstance = this_obj
		if inst.fields.has(name) or find_prop(inst.cls, name) != null:
			return _inst_get(inst, name)
		if find_method(inst.cls, name) != null:
			return bind_method(inst, name)
		if name == "superClass":
			return inst
		if inst.host != null and HxBridge.has_member_strict(inst.host, name):
			return HxBridge.get_native_member(inst.host, name)
	if not cls_stack.is_empty() and cls_stack.back() != null:
		var oc: Dictionary = cls_stack.back()
		init_statics(oc)
		if oc["static_vals"].has(name) or find_prop(oc, name) != null:
			return _static_get(oc, name)
		if this_obj == null and find_method(oc, name) != null:
			return _bind_static_method(oc, name)
	if HxBridge.globals.has(name):
		return HxBridge.globals[name]
	if HxBridge.class_index.has(name):
		var ref := HxClassRef.new()
		ref.cls = HxBridge.class_index[name]["cls"]
		return ref
	warn("unknown identifier '%s'" % name, ln)
	return null

## True when `o` is a Godot Object that has already been freed (e.g. a sprite kept by a persistent
## module after its PlayState was freed). Such values must behave like null instead of raising
## "previously freed instance" errors (or crashing in native code on some platforms).
static func is_freed(o) -> bool:
	return typeof(o) == TYPE_OBJECT and not is_instance_valid(o)

func get_member(obj, name: String, ln: int):
	if is_freed(obj):
		warn("access of '.%s' on a freed object" % name, ln)
		return null
	if obj is HxClassRef:
		return class_static_get(obj, name, ln)
	if obj is HxInstance:
		var inst: HxInstance = obj
		if inst.fields.has(name) or find_prop(inst.cls, name) != null:
			return _inst_get(inst, name)
		if find_method(inst.cls, name) != null:
			return bind_method(inst, name)
		if name == "superClass":
			return inst
		if inst.host != null:
			return get_member(inst.host, name, ln)
		warn("unknown member '%s'" % name, ln)
		return null
	if obj is Dictionary:
		if obj.has(name):
			return obj[name]
		if name == "length": return obj.size()
		if name in ["get", "set", "exists", "remove", "keys", "iterator", "clear", "copy", "keyValueIterator", "toString"]:
			var b := HxBound.new(); b.obj = obj; b.name = name
			return b
		return null
	if obj is String:
		if name == "length": return (obj as String).length()
		var bs := HxBound.new(); bs.obj = obj; bs.name = name
		return bs
	if obj is Array:
		if name == "length": return (obj as Array).size()
		# Mods treat plain arrays like FlxGroups (MCM Reboot pause: videoSpriteGroup.members.length)
		if name == "members": return obj
		var ba := HxBound.new(); ba.obj = obj; ba.name = name
		return ba
	if obj is Object:
		if HxBridge.has_member(obj, name):
			var v = HxBridge.get_native_member(obj, name)
			# "var f = new FlxTimer().start;" - a bare Callable does not keep a temporary RefCounted alive,
			# so it went invalid before the call; bind the method to a strong reference instead.
			if v is Callable and obj is RefCounted and (v as Callable).get_object() == obj:
				var bo := HxBound.new(); bo.obj = obj; bo.name = name
				return bo
			return v
		warn("'%s' has no member '%s'" % [HxBridge.describe(obj), name], ln)
		return null
	if obj == null:
		warn("access of '.%s' on null" % name, ln)
		return null
	warn("cannot read '.%s' of %s" % [name, type_string(typeof(obj))], ln)
	return null

func _get_super_member(this_obj, name: String, ln: int):
	var oc = cls_stack.back() if not cls_stack.is_empty() else null
	if this_obj is HxInstance and oc != null and oc.get("parent_cls") != null and find_method(oc["parent_cls"], name) != null:
		return bind_method(this_obj, name, oc["parent_cls"])
	var b := HxBound.new()
	b.obj = this_obj.host if this_obj is HxInstance else null
	b.name = "__super__" + name
	return b

func _index_get(o, k, ln: int):
	if o is Array:
		if (k is int or k is float) and int(k) >= 0 and int(k) < (o as Array).size():
			return o[int(k)]
		return null
	if o is Dictionary:
		return o.get(k, null)
	if o is String and (k is int):
		return (o as String)[k] if k >= 0 and k < (o as String).length() else null
	if o is Object and o.has_method("hx_m_get"):
		return o.hx_m_get(k)
	warn("cannot index %s" % type_string(typeof(o)), ln)
	return null

func _assign_to(target: Array, value, env: Env, this_obj) -> void:
	match target[0]:
		"id":
			var name: String = target[2]
			var e := env.lookup(name)
			if e != null:
				e.vars[name] = value
				return
			if not cls_stack.is_empty() and cls_stack.back() != null:
				var oc: Dictionary = cls_stack.back()
				init_statics(oc)
				if oc["static_vals"].has(name) or (this_obj == null and find_prop(oc, name) != null):
					_static_set(oc, name, value)
					return
			if this_obj is HxInstance:
				var inst: HxInstance = this_obj
				if inst.fields.has(name) or find_prop(inst.cls, name) != null or inst.host == null or not HxBridge.has_member_strict(inst.host, name):
					_inst_set(inst, name, value)
					return
				HxBridge.set_native_member(inst.host, name, value)
				return
			warn("assignment to unknown variable '%s'" % name, target[1])
		"field":
			var obj = eval(target[2], env, this_obj)
			if obj == null and target.size() > 4 and target[4]:
				return  # a?.b = v does nothing when a is null
			set_member(obj, target[3], value, target[1])
		"index":
			var o = eval(target[2], env, this_obj)
			var k = eval(target[3], env, this_obj)
			if o is Array:
				var idx := int(k)
				if idx >= (o as Array).size():
					(o as Array).resize(idx + 1)
				o[idx] = value
			elif o is Dictionary:
				o[k] = value
			elif o is Object and o.has_method("hx_m_set"):
				o.hx_m_set(k, value)
			else:
				warn("cannot index-assign %s" % type_string(typeof(o)), target[1])
		_:
			warn("invalid assignment target", target[1])

func set_member(obj, name: String, value, ln: int) -> void:
	if is_freed(obj):
		warn("cannot set '.%s' on a freed object" % name, ln)
		return
	if obj is HxClassRef:
		_static_set(obj.cls, name, value)
		return
	if obj is HxInstance:
		var inst: HxInstance = obj
		if inst.fields.has(name) or find_prop(inst.cls, name) != null or inst.host == null or not HxBridge.has_member_strict(inst.host, name):
			_inst_set(inst, name, value)
		else:
			HxBridge.set_native_member(inst.host, name, value)
		return
	if obj is Dictionary:
		obj[name] = value
		return
	if obj is Object:
		HxBridge.set_native_member(obj, name, value)
		return
	warn("cannot set '.%s' on %s" % [name, type_string(typeof(obj))], ln)

# ------------------------------------------------------------------ calls
func _eval_call(node: Array, env: Env, this_obj):
	var callee: Array = node[2]
	# a?.f(args): when `a` is null the arguments are not evaluated (Haxe short-circuit)
	var pre_obj = null
	var pre_done := false
	if callee[0] == "field" and callee[2][0] != "super" and callee[4]:
		pre_obj = eval(callee[2], env, this_obj)
		pre_done = true
		if pre_obj == null:
			return null
	var args: Array = []
	for a in node[3]:
		args.append(eval(a, env, this_obj))
	# super(...) in a constructor
	if callee[0] == "super":
		if this_obj is HxInstance:
			var oc = cls_stack.back() if not cls_stack.is_empty() else null
			if oc != null and oc.get("parent_cls") != null and find_method(oc["parent_cls"], "new") != null:
				return call_function(bind_method(this_obj, "new", oc["parent_cls"]), args)
			this_obj.super_args = args
			if this_obj.host != null and this_obj.host.has_method("hx_super_new"):
				this_obj.host.hx_super_new(args)
		return null
	if callee[0] == "field":
		if callee[2][0] == "super":
			# super.method(args): script parent class, then the base class (native host) implementation, or nothing
			var oc2 = cls_stack.back() if not cls_stack.is_empty() else null
			if this_obj is HxInstance and oc2 != null and oc2.get("parent_cls") != null and find_method(oc2["parent_cls"], callee[3]) != null:
				return call_function(bind_method(this_obj, callee[3], oc2["parent_cls"]), args)
			if this_obj is HxInstance and this_obj.host != null and HxBridge.has_member_strict(this_obj.host, callee[3]):
				return call_method(this_obj.host, callee[3], args, node[1])
			return null
		var obj = pre_obj if pre_done else eval(callee[2], env, this_obj)
		if obj == null:
			if callee[4]:
				return null
			warn("call of '.%s()' on null" % callee[3], node[1])
			return null
		return call_method(obj, callee[3], args, node[1])
	var fn = eval(callee, env, this_obj)
	return call_value(fn, args, node[1])

func call_method(obj, name: String, args: Array, ln: int):
	if is_freed(obj):
		warn("cannot call '.%s()' on a freed object" % name, ln)
		return null
	if obj is HxFunction and name == "bind":
		return obj.bind_args(args)
	if obj is HxClassRef:
		return call_value(class_static_get(obj, name, ln), args, ln)
	if obj is HxInstance:
		var inst: HxInstance = obj
		if find_method(inst.cls, name) != null:
			return call_function(bind_method(inst, name), args)
		if inst.fields.has(name):
			return call_value(inst.fields[name], args, ln)
		if name == "scriptCall" and args.size() > 0:
			# IScriptedClass.scriptCall(funcName, args): dynamic call of a script method
			var sargs = args[1] if args.size() > 1 and args[1] is Array else []
			if find_method(inst.cls, str(args[0])) != null:
				return call_function(bind_method(inst, str(args[0])), sargs)
			return null
		if name in ["scriptGet", "scriptSet"] and args.size() > 0:
			if name == "scriptGet": return inst.fields.get(str(args[0]), null)
			inst.fields[str(args[0])] = args[1] if args.size() > 1 else null
			return null
		if inst.host != null:
			return call_method(inst.host, name, args, ln)
		warn("unknown method '%s'" % name, ln)
		return null
	if name.begins_with("__super__"):
		var real := name.substr(9)
		if obj is Object and HxBridge.has_member(obj, real):
			return call_method(obj, real, args, ln)
		return null
	if obj is String:
		return HxBuiltins.string_method(self, obj, name, args, ln)
	if obj is Array:
		return HxBuiltins.array_method(self, obj, name, args, ln)
	if obj is Dictionary:
		if obj.has(name):
			return call_value(obj[name], args, ln)
		return HxBuiltins.map_method(self, obj, name, args, ln)
	if obj is Object:
		return HxBridge.call_native(obj, name, args, file, ln)
	warn("cannot call '.%s()' on %s" % [name, type_string(typeof(obj))], ln)
	return null

# ------------------------------------------------------------------ operators
func _eval_bin(node: Array, env: Env, this_obj):
	var op: String = node[2]
	if op == "&&":
		return truthy(eval(node[3], env, this_obj)) and truthy(eval(node[4], env, this_obj))
	if op == "||":
		return truthy(eval(node[3], env, this_obj)) or truthy(eval(node[4], env, this_obj))
	return binop(op, eval(node[3], env, this_obj), eval(node[4], env, this_obj), node[1])

func binop(op: String, a, b, ln: int):
	var an := a is int or a is float
	var bn := b is int or b is float
	match op:
		"==": return eq(a, b)
		"!=": return not eq(a, b)
		"+":
			if a is String or b is String:
				return to_str(a) + to_str(b)
			if an and bn: return a + b
		"-":
			if an and bn: return a - b
		"*":
			if an and bn: return a * b
		"/":
			if an and bn:
				if float(b) == 0.0:
					return INF if float(a) > 0 else (-INF if float(a) < 0 else NAN)
				return float(a) / float(b)
		"%":
			if a is int and b is int:
				return a % b if b != 0 else 0
			if an and bn: return fmod(float(a), float(b))
		"<":
			if an and bn: return a < b
			if a is String and b is String: return a < b
		">":
			if an and bn: return a > b
			if a is String and b is String: return a > b
		"<=":
			if an and bn: return a <= b
		">=":
			if an and bn: return a >= b
		"&":
			if a is int and b is int: return a & b
			if a is bool and b is bool: return a and b
		"|":
			if a is int and b is int: return a | b
			if a is bool and b is bool: return a or b
		"^":
			if a is int and b is int: return a ^ b
		"<<":
			if a is int and b is int: return a << b
		">>":
			if a is int and b is int: return a >> b
	warn("operator '%s' not supported for %s and %s" % [op, type_string(typeof(a)), type_string(typeof(b))], ln)
	return null

static func eq(a, b) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return float(a) == float(b)
	if typeof(a) != typeof(b):
		return false
	return a == b

static func truthy(v) -> bool:
	if v == null: return false
	if v is bool: return v
	if v is int or v is float: return v != 0
	if v is String: return v != ""
	return true

static func to_str_array(arr: Array, sep: String) -> String:
	var parts: Array = []
	for x in arr: parts.append(to_str(x))
	return sep.join(parts)

static func to_str(v) -> String:
	if v == null: return "null"
	if v is bool: return "true" if v else "false"
	if v is float:
		if v == floor(v) and absf(v) < 1e15:
			return str(int(v))
		return str(v)
	if v is HxInstance: return "[" + str(v.cls["name"]) + "]"
	if v is Array:
		var parts: Array = []
		for x in v: parts.append(to_str(x))
		return "[" + ",".join(parts) + "]"
	return str(v)

class_name GlslPort
extends RefCounted
## General translator of Flixel/OpenFL runtime fragment shaders (FlxRuntimeShader, `#pragma header`, GLSL ES 1.0
## as written for desktop GL) to Godot canvas_item shaders, run when a mod creates the shader.
##
## OpenFL -> Godot mapping
##   bitmap / openfl_TextureCoordv / openfl_TextureSize  -> TEXTURE, UV, 1/TEXTURE_PIXEL_SIZE (sprite shader)
##                                                        or the screen texture, SCREEN_UV, 1/SCREEN_PIXEL_SIZE
##                                                        (camera filter, `screen` = true)
##   texture2D / flixel_texture2D / gl_FragColor / gl_FragCoord / openfl_Alphav -> helpers, COLOR, FRAGCOORD
##   colours are premultiplied like OpenFL (render_mode blend_premul_alpha), flixel_texture2D applies the
##   sprite alpha / tint (vertex colour).
## Godot does not allow built-ins (TEXTURE, UV...) or varyings inside user functions, so every user function gets
## hidden parameters carrying them, and every call passes them on. Other rewrites: object-like #defines expanded,
## non-constant globals made `const`, locals/params shadowing uniforms renamed, identifiers clashing with Godot
## built-ins renamed, prototypes dropped, `void main()` becomes `void fragment()`.
## Several variants are tried (e.g. integer literals as floats for desktop-GL-only code); the first that compiles
## wins. Results are cached in memory and on disk (user://glsl_cache). A shader that cannot be translated returns
## null and the effect is simply skipped.

const CACHE_DIR := "user://glsl_cache"
const VERSION := 5
static var _cache := {}
static var last_error := ""

const HID_PARAMS := "sampler2D _ofl_tex, vec2 _ofl_uv, vec2 _ofl_size, vec4 _ofl_vc, vec4 _ofl_fragcoord"
const HID_ARGS := "_ofl_tex, _ofl_uv, _ofl_size, _ofl_vc, _ofl_fragcoord"
const TYPES := ["void", "bool", "int", "uint", "float", "vec2", "vec3", "vec4", "ivec2", "ivec3", "ivec4", "uvec2",
	"uvec3", "uvec4", "bvec2", "bvec3", "bvec4", "mat2", "mat3", "mat4", "sampler2D", "isampler2D", "usampler2D",
	"samplerCube", "sampler2DArray", "sampler3D"]
## identifiers that are reserved / built in for Godot canvas_item shaders but legal in GLSL ES
const GODOT_RESERVED := ["COLOR", "UV", "TEXTURE", "TIME", "VERTEX", "FRAGCOORD", "SCREEN_UV", "SCREEN_PIXEL_SIZE",
	"TEXTURE_PIXEL_SIZE", "NORMAL", "NORMAL_MAP", "NORMAL_MAP_DEPTH", "MODEL_MATRIX", "CANVAS_MATRIX", "SCREEN_MATRIX",
	"INSTANCE_CUSTOM", "INSTANCE_ID", "VERTEX_ID", "AT_LIGHT_PASS", "POINT_SIZE", "POINT_COORD", "LIGHT", "SHADOW",
	"SPECULAR_SHININESS", "REGION_RECT", "CUSTOM0", "CUSTOM1",
	"instance", "global", "group_uniforms", "source_color", "hint_range", "render_mode", "shader_type", "flat",
	"smooth", "uint", "uvec2", "uvec3", "uvec4", "switch", "case", "default", "sample", "filter_linear",
	"filter_nearest", "repeat_enable", "repeat_disable", "hint_screen_texture", "varying", "precision"]
## Godot built-in functions a GLSL ES 1.0 shader may define for itself (e.g. its own `round`)
const GODOT_FUNCS := ["round", "roundEven", "trunc", "modf", "isnan", "isinf", "fma", "frexp", "ldexp", "inverse",
	"transpose", "determinant", "outerProduct", "sinh", "cosh", "tanh", "asinh", "acosh", "atanh", "textureSize",
	"texelFetch", "textureLod", "textureProj", "textureGrad", "textureQueryLod", "textureQueryLevels", "dFdx",
	"dFdy", "fwidth", "packHalf2x16", "unpackHalf2x16", "packUnorm2x16", "unpackUnorm2x16", "packSnorm2x16",
	"unpackSnorm2x16", "packUnorm4x8", "unpackUnorm4x8", "packSnorm4x8", "unpackSnorm4x8", "bitfieldExtract",
	"bitfieldInsert", "bitfieldReverse", "bitCount", "findLSB", "findMSB", "imulExtended", "umulExtended",
	"uaddCarry", "usubBorrow", "floatBitsToInt", "floatBitsToUint", "intBitsToFloat", "uintBitsToFloat",
	"texture", "mix", "step", "smoothstep", "clamp", "min", "max", "abs", "sign", "floor", "ceil", "fract", "mod",
	"pow", "exp", "log", "exp2", "log2", "sqrt", "inversesqrt", "sin", "cos", "tan", "asin", "acos", "atan",
	"radians", "degrees", "length", "distance", "dot", "cross", "normalize", "reflect", "refract", "faceforward",
	"matrixCompMult", "lessThan", "greaterThan", "lessThanEqual", "greaterThanEqual", "equal", "notEqual", "any",
	"all", "not"]

## Translated + compiled shader for `src`, or null (cached).
static func port(src: String, screen: bool) -> Shader:
	var key := "%d_%s_v%d" % [src.hash(), "s" if screen else "t", VERSION]
	if _cache.has(key):
		return _cache[key]
	var sh: Shader = null
	var cpath := CACHE_DIR + "/" + key + ".gdshader"
	if FileAccess.file_exists(cpath):
		var code := FileAccess.get_file_as_string(cpath)
		if code == "FAIL":
			_cache[key] = null
			return null
		sh = _compile(code)
	if sh == null:
		for code in translate_variants(src, screen):
			sh = _compile(code)
			if sh != null:
				_store(cpath, code)
				break
		if sh == null:
			_store(cpath, "FAIL")
			push_warning("GlslPort: shader could not be translated, effect disabled")
	_cache[key] = sh
	return sh

static func _store(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(text)
		f.close()

## A shader that failed to compile reports no uniforms (ours always has _ofl_ok).
static func _compile(code: String) -> Shader:
	var sh := Shader.new()
	sh.code = code
	for u in sh.get_shader_uniform_list():
		if str(u.get("name", "")) == "_ofl_ok":
			return sh
	return null

## Backwards-compatible single translation (first variant).
static func translate(src: String, screen: bool) -> String:
	var v := translate_variants(src, screen)
	return v[0] if not v.is_empty() else ""

static func translate_variants(src: String, screen: bool) -> Array:
	var out: Array = []
	for deriv in [true, false]:
		var base := _prepare(src, deriv)
		if base == "":
			return []
		for floats in [false, true]:
			var code := _build(base, screen, floats)
			if code != "" and not out.has(code):
				out.append(code)
	return out

# ------------------------------------------------------------------ steps
static func _rx(p: String) -> RegEx:
	var r := RegEx.new()
	r.compile(p)
	return r

static func _strip_comments(s: String) -> String:
	var out := ""
	var i := 0
	var n := s.length()
	while i < n:
		var c := s[i]
		if c == "/" and i + 1 < n and s[i + 1] == "/":
			while i < n and s[i] != "\n":
				i += 1
			continue
		if c == "/" and i + 1 < n and s[i + 1] == "*":
			var e := s.find("*/", i + 2)
			var chunk := s.substr(i, (e + 2 - i) if e >= 0 else n - i)
			out += "\n".repeat(chunk.count("\n"))
			i = (e + 2) if e >= 0 else n
			continue
		out += c
		i += 1
	return out

## Comments, OpenFL header lines, object-like #defines (expanded here so later steps see the real names).
static func _pp_eval(expr: String, env: Dictionary, defines: Dictionary) -> bool:
	var e := expr.strip_edges()
	e = _rx("defined\\s*\\(\\s*(\\w+)\\s*\\)").sub(e, "__DEF_$1", true)
	e = _rx("defined\\s+(\\w+)").sub(e, "__DEF_$1", true)
	for m in _rx("__DEF_(\\w+)").search_all(e):
		e = e.replace(m.get_string(0), "true" if (env.has(m.get_string(1)) or defines.has(m.get_string(1))) else "false")
	for k in env.keys():
		e = _rx("\\b" + k + "\\b").sub(e, str(env[k]), true)
	for k in defines.keys():
		e = _rx("\\b" + k + "\\b").sub(e, str(defines[k]) if str(defines[k]) != "" else "1", true)
	e = e.replace("&&", " and ").replace("||", " or ")
	e = _rx("!(?!=)").sub(e, " not ", true)
	var ex := Expression.new()
	if ex.parse(e) != OK:
		return false
	var v = ex.execute()
	if ex.has_execute_failed():
		return false
	return bool(v) if not (v is int or v is float) else v != 0

static func _prepare(src: String, derivatives := false) -> String:
	var s := _strip_comments(src.replace("\r", ""))
	var lines: PackedStringArray = []
	var defines := {}
	var order: Array = []
	# join backslash-continued lines
	s = s.replace("\\\n", " ")
	# conditional compilation is resolved here (OpenFL desktop GL: no GL_ES, __VERSION__ 120; with `derivatives`
	# the GLES + OES_standard_derivatives branch is taken so fwidth()/dFdx() code paths are kept)
	var env := {"__VERSION__": "120"}
	if derivatives:
		env["GL_ES"] = "1"
		env["GL_OES_standard_derivatives"] = "1"
	var stack: Array = []   # [active, taken]
	for l in s.split("\n"):
		var t := l.strip_edges()
		var active: bool = stack.is_empty() or stack.back()[0]
		if t.begins_with("#ifdef") or t.begins_with("#ifndef") or t.begins_with("#if ") or t.begins_with("#if("):
			var cond := false
			if t.begins_with("#ifdef"):
				cond = env.has(t.substr(6).strip_edges()) or defines.has(t.substr(6).strip_edges())
			elif t.begins_with("#ifndef"):
				cond = not (env.has(t.substr(7).strip_edges()) or defines.has(t.substr(7).strip_edges()))
			else:
				cond = _pp_eval(t.substr(3), env, defines)
			stack.append([active and cond, cond])
			continue
		if t.begins_with("#elif"):
			if not stack.is_empty():
				var top: Array = stack.back()
				var parent_active: bool = stack.size() < 2 or stack[stack.size() - 2][0]
				var c2: bool = (not top[1]) and _pp_eval(t.substr(5), env, defines)
				stack[stack.size() - 1] = [parent_active and c2, top[1] or c2]
			continue
		if t.begins_with("#else"):
			if not stack.is_empty():
				var top2: Array = stack.back()
				var parent_active2: bool = stack.size() < 2 or stack[stack.size() - 2][0]
				stack[stack.size() - 1] = [parent_active2 and not top2[1], true]
			continue
		if t.begins_with("#endif"):
			if not stack.is_empty(): stack.pop_back()
			continue
		if not active:
			continue
		if t.begins_with("#undef"):
			defines.erase(t.substr(6).strip_edges())
			order.erase(t.substr(6).strip_edges())
			continue
		if t.begins_with("#pragma") or t.begins_with("precision ") or t.begins_with("#version") or t.begins_with("#extension"):
			continue
		if t.begins_with("#define"):
			var m := _rx("^#define\\s+(\\w+)(\\s+(.*))?$").search(t)
			if m and not t.substr(7).strip_edges().substr(m.get_string(1).length()).begins_with("("):
				defines[m.get_string(1)] = m.get_string(3).strip_edges()
				order.append(m.get_string(1))
				continue
		lines.append(l)
	s = "\n".join(lines)
	# expand object-like macros (a few passes for macros that use other macros)
	for _pass in 4:
		var changed := false
		for k in order:
			var r := _rx("\\b" + k + "\\b")
			if r.search(s) != null:
				s = r.sub(s, str(defines[k]).replace("$", "$$"), true)
				changed = true
		if not changed:
			break
	if _rx("\\bvoid\\s+main\\s*\\(\\s*(void)?\\s*\\)").search(s) == null:
		return ""
	# attribute / varying declarations come from the OpenFL vertex shader
	s = _rx("(?m)^\\s*(attribute|varying)\\b[^;]*;").sub(s, "", true)
	# OpenFL names -> internal names
	var ren := {
		"gl_FragColor": "_ofl_fc", "gl_FragCoord": "_ofl_fragcoord", "openfl_TextureCoordv": "_ofl_uv",
		"openfl_TextureSize": "_ofl_size", "bitmap": "_ofl_tex", "flixel_texture2D": "_ofl_ftex2d",
		"texture2D": "_ofl_tex2d", "texture2DLod": "textureLod", "texture2DLodEXT": "textureLod",
		"openfl_Alphav": "_ofl_vc.a", "openfl_ColorMultiplierv": "vec4(1.0)", "openfl_ColorOffsetv": "vec4(0.0)",
		"openfl_HasColorTransform": "false", "hasTransform": "false", "hasColorTransform": "false",
		"iChannel0": "_ofl_tex"}
	for k in ren.keys():
		s = _rx("\\b" + k + "\\b").sub(s, ren[k], true)
	# extra sampler uniforms (masks, palettes): Godot forbids passing both built-in and uniform textures
	# through one sampler parameter, so each gets its own premultiplying fetch helper reading the global
	for m in _rx("uniform\\s+(?:(?:lowp|mediump|highp)\\s+)?sampler2D\\s+(\\w+)\\s*;").search_all(s):
		var nm: String = m.get_string(1)
		if nm == "_ofl_tex":
			continue
		s = _rx("\\b_ofl_f?tex2d\\s*\\(\\s*" + nm + "\\s*,").sub(s, "_ofl_tex2d_" + nm + "(", true)
		var decl: String = m.get_string(0)
		s = s.replace(decl, decl + "\nvec4 _ofl_tex2d_" + nm + "(vec2 uv) { vec4 c = texture(" + nm + ", uv); return vec4(c.rgb * c.a, c.a); }\n")
	# Godot-reserved identifiers used as names
	for k in GODOT_RESERVED:
		s = _rx("\\b" + k + "\\b").sub(s, "_g_" + k, true)
	# Godot's built-in constants PI / TAU / E: renamed only when the shader declares its own
	for k in ["PI", "TAU", "E"]:
		if _rx("\\b(float|int)\\s+" + k + "\\b").search(s) != null:
			s = _rx("\\b" + k + "\\b").sub(s, "_g_" + k, true)
	return s

## Splits the top level into chunks: {"kind": "func"/"proto"/"other", text, name, ret, params, body}.
static func _split(s: String) -> Array:
	var out: Array = []
	var i := 0
	var n := s.length()
	var other_start := 0
	var fre := _rx("^((?:(?:lowp|mediump|highp)\\s+)?\\w+)\\s+(\\w+)\\s*\\(")
	var depth := 0
	while i < n:
		var c := s[i]
		if c == "{":
			depth += 1
		elif c == "}":
			depth -= 1
		elif depth == 0 and (i == 0 or not (s[i - 1].is_valid_identifier() or s[i - 1] in "0123456789_")) and c.is_valid_identifier():
			var m := fre.search(s.substr(i, 300))
			if m and m.get_start() == 0 and not (m.get_string(1) in ["return", "else", "uniform", "const", "struct", "if", "while", "for"]):
				var po := i + m.get_end() - 1
				var pc := _match(s, po, "(", ")")
				if pc > 0:
					var j := pc + 1
					while j < n and s[j] in " \t\n":
						j += 1
					if j < n and (s[j] == "{" or s[j] == ";"):
						if other_start < i:
							out.append({"kind": "other", "text": s.substr(other_start, i - other_start)})
						if s[j] == ";":
							out.append({"kind": "proto", "text": s.substr(i, j + 1 - i)})
							i = j + 1
						else:
							var be := _match(s, j, "{", "}")
							if be < 0:
								return []
							out.append({"kind": "func", "ret": m.get_string(1), "name": m.get_string(2),
								"params": s.substr(po + 1, pc - po - 1), "body": s.substr(j, be + 1 - j)})
							i = be + 1
						other_start = i
						continue
		i += 1
	if other_start < n:
		out.append({"kind": "other", "text": s.substr(other_start)})
	return out

static func _match(s: String, open_i: int, o: String, c: String) -> int:
	var d := 0
	for k in range(open_i, s.length()):
		if s[k] == o:
			d += 1
		elif s[k] == c:
			d -= 1
			if d == 0:
				return k
	return -1

## Adds the hidden arguments to every call of the given functions in `text`.
static func _add_hidden_args(text: String, names: Array) -> String:
	if names.is_empty():
		return text
	var r := _rx("\\b(" + "|".join(names) + ")\\s*\\(")
	var starts: Array = []
	for m in r.search_all(text):
		starts.append(m.get_end() - 1)
	starts.reverse()
	for po in starts:
		var pc := _match(text, po, "(", ")")
		if pc < 0:
			continue
		var inner := text.substr(po + 1, pc - po - 1)
		var ins := HID_ARGS if inner.strip_edges() == "" else ", " + HID_ARGS
		text = text.substr(0, pc) + ins + text.substr(pc)
	return text

static func _floatify(s: String) -> String:
	var out: PackedStringArray = []
	var lit := _rx("(?<![\\w.])(\\d+)(?![\\w.])")
	for l in s.split("\n"):
		var t := l
		if not (_rx("\\b(int|ivec[234]|uint|for|while)\\b").search(l) != null or l.contains("[") or l.contains("%") or l.strip_edges().begins_with("#")):
			t = lit.sub(l, "$1.0", true)
		out.append(t)
	return "\n".join(out)

static func _build(src: String, screen: bool, floats: bool) -> String:
	var s := _floatify(src) if floats else src
	var chunks := _split(s)
	if chunks.is_empty():
		return ""
	# uniforms (names locals must not shadow)
	var uniforms: Array = []
	for m in _rx("\\buniform\\s+(?:(?:lowp|mediump|highp)\\s+)?\\w+\\s+([^;]+);").search_all(s):
		for part in m.get_string(1).split(","):
			var nm := part.strip_edges().get_slice("[", 0).get_slice("=", 0).strip_edges()
			if nm != "": uniforms.append(nm)
	# user functions (renaming ones that clash with Godot built-ins)
	var fnames: Array = []
	var frename := {}
	for ch in chunks:
		if ch["kind"] == "func" and ch["name"] != "main":
			var nm: String = ch["name"]
			if nm in GODOT_FUNCS:
				frename[nm] = "_u_" + nm
				nm = "_u_" + nm
			if not fnames.has(nm):
				fnames.append(nm)
	var tnames: Array = TYPES.duplicate()
	for m in _rx("\\bstruct\\s+(\\w+)").search_all(s):
		tnames.append(m.get_string(1))
	var hidden_fns: Array = fnames.duplicate()
	hidden_fns.append("_ofl_ftex2d")
	# globals: `float x = 1.;` -> const when never assigned
	var body_all := ""
	for ch in chunks:
		if ch["kind"] == "func": body_all += ch["body"] + "\n"
	var out := ""
	for ch in chunks:
		match ch["kind"]:
			"proto":
				continue
			"other":
				out += _fix_globals(ch["text"], body_all)
			"func":
				var nm: String = frename.get(ch["name"], ch["name"])
				var params: String = ch["params"]
				var body: String = ch["body"]
				for k in frename.keys():
					body = _rx("\\b" + k + "\\s*\\(").sub(body, frename[k] + "(", true)
				# params / locals shadowing a uniform
				for u in uniforms:
					var decl := _rx("\\b(" + "|".join(tnames) + ")\\s+" + u + "\\b(?!\\s*\\()")
					if decl.search(params) != null or decl.search(body) != null:
						params = _rx("\\b" + u + "\\b").sub(params, "_l_" + u, true)
						body = _rx("\\b" + u + "\\b").sub(body, "_l_" + u, true)
				body = _add_hidden_args(body, hidden_fns)
				if nm == "main":
					# user main() -> _ofl_main(inout gl_FragColor, hidden...) called from fragment()
					# (`return` is not allowed in Godot's fragment(); `discard` leaves a transparent pixel)
					body = _rx("\\bdiscard\\s*;").sub(body, "{ _ofl_fc = vec4(0.0); return; }", true)
					out += "void _ofl_main(inout vec4 _ofl_fc, " + HID_PARAMS + ") " + body + "\n"
					out += _fragment(screen)
				else:
					var p := params.strip_edges()
					if p == "void": p = ""
					p = HID_PARAMS if p == "" else p + ", " + HID_PARAMS
					out += ch["ret"] + " " + nm + "(" + p + ") " + body + "\n"
	return _head(screen) + out

static func _fix_globals(text: String, bodies: String) -> String:
	var r := _rx("(?m)^(\\s*)((?:(?:lowp|mediump|highp)\\s+)?(?:" + "|".join(TYPES) + "))\\s+(\\w+)(\\s*\\[[^\\]]*\\])?\\s*=([^;]*);")
	var res := text
	for m in r.search_all(text):
		var nm := m.get_string(3)
		var assigned := _rx("(\\b" + nm + "\\b\\s*(\\[[^\\]]*\\])?\\s*([-+*/]?=)(?!=))|(\\+\\+|--)\\s*\\b" + nm + "\\b|\\b" + nm + "\\b\\s*(\\+\\+|--)|\\b" + nm + "\\.[xyzwrgba]+\\s*([-+*/]?=)(?!=)")
		if assigned.search(bodies) == null:
			res = res.replace(m.get_string(0), m.get_string(1) + "const " + m.get_string(0).strip_edges())
	return res

static func _fragment(screen: bool) -> String:
	var tex := "_ofl_screen" if screen else "TEXTURE"
	var uv := "SCREEN_UV" if screen else "UV"
	var size := "(1.0 / SCREEN_PIXEL_SIZE)" if screen else "(1.0 / TEXTURE_PIXEL_SIZE)"
	return "void fragment() {\n\tvec4 _ofl_fc = COLOR;\n\t_ofl_main(_ofl_fc, %s, %s, %s, _ofl_vcol, FRAGCOORD);\n\tCOLOR = _ofl_fc;\n}\n" % [tex, uv, size]

static func _head(screen: bool) -> String:
	var h := "shader_type canvas_item;\nrender_mode blend_premul_alpha;\n"
	if screen:
		h += "uniform sampler2D _ofl_screen : hint_screen_texture, filter_linear, repeat_disable;\n"
	h += "uniform float _ofl_ok = 1.0;\nvarying vec4 _ofl_vcol;\n"
	h += "void vertex() { _ofl_vcol = COLOR; }\n"
	# OpenFL samples premultiplied colours
	h += "vec4 _ofl_tex2d(sampler2D s, vec2 uv) { vec4 c = texture(s, uv); return vec4(c.rgb * c.a, c.a); }\n"
	h += "vec4 _ofl_ftex2d(sampler2D s, vec2 uv, " + HID_PARAMS + ") { vec4 c = texture(s, uv); "
	h += "return vec4(c.rgb * c.a, c.a) * vec4(_ofl_vc.rgb * _ofl_vc.a, _ofl_vc.a); }\n"
	return h

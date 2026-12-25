class_name HxParser
extends RefCounted
## Recursive-descent parser for the HScript/Haxe subset (see README "HScript bridge").
## AST nodes are Arrays: [kind, line, ...]. Type annotations are parsed and discarded.
## Module result: {"imports": [...], "usings": [...], "classes": [class_node...], "errors": [...]}
## class_node = {"name", "extends", "vars": [[name, init_ast, is_static]], "funcs": {name: func_ast}, "line"}

const MODIFIERS := ["public", "private", "static", "override", "inline", "dynamic", "extern", "macro", "final", "abstract", "overload"]

var t: Array = []
var i := 0
var errors: Array = []
var file := ""

func _init(tokens: Array, file_name := "") -> void:
	t = tokens
	file = file_name

static func parse_source(source: String, file_name := "", defines := {}) -> Dictionary:
	var lx := HxLexer.new(source, defines)
	var toks := lx.tokenize()
	var p := HxParser.new(toks, file_name)
	var mod := p.parse_module()
	mod["errors"] = lx.errors + p.errors
	return mod

# ------------------------------------------------------------------ token helpers
func peek(o := 0) -> Array:
	return t[mini(i + o, t.size() - 1)]

func next() -> Array:
	var tok: Array = t[i]
	if i < t.size() - 1:
		i += 1
	return tok

func is_op(v: String, o := 0) -> bool:
	var tok := peek(o)
	return tok[0] == "op" and tok[1] == v

func is_id(v: String, o := 0) -> bool:
	var tok := peek(o)
	return tok[0] == "id" and tok[1] == v

func accept_op(v: String) -> bool:
	if is_op(v):
		next()
		return true
	return false

func expect_op(v: String) -> void:
	if not accept_op(v):
		_err("expected '%s' but found '%s'" % [v, str(peek()[1])])

func expect_id() -> String:
	var tok := peek()
	if tok[0] != "id":
		_err("expected identifier but found '%s'" % str(tok[1]))
		return ""
	next()
	return tok[1]

func line() -> int:
	return peek()[2]

func _err(msg: String) -> void:
	errors.append("%s:%d: %s" % [file, line(), msg])
	# error recovery: skip one token so we always make progress
	if peek()[0] != "eof":
		next()

# ------------------------------------------------------------------ module level
func parse_module() -> Dictionary:
	var mod := {"imports": [], "usings": [], "classes": [], "statements": []}
	var guard := 0
	while peek()[0] != "eof" and guard < 100000:
		guard += 1
		_skip_modifiers()
		if is_id("package"):
			next(); _skip_until_semicolon()
		elif is_id("import"):
			next(); mod["imports"].append(_read_path()); _skip_until_semicolon()
		elif is_id("using"):
			next(); mod["usings"].append(_read_path()); _skip_until_semicolon()
		elif is_id("class") or is_id("interface"):
			mod["classes"].append(_parse_class())
		elif is_id("enum") and peek(1)[0] == "id":
			_parse_enum(mod)
		elif is_id("typedef") or is_id("enum") or is_id("abstract"):
			_skip_type_decl()
		elif is_op(";"):
			next()
		else:
			# Plain HScript (statements at top level)
			var before := i
			mod["statements"].append(parse_statement())
			if i == before:
				next()
	return mod

func _read_path() -> String:
	var parts: Array = []
	while true:
		var tok := peek()
		if tok[0] == "id" or (tok[0] == "op" and tok[1] == "*"):
			parts.append(str(tok[1])); next()
		else:
			break
		if not accept_op("."):
			break
	return ".".join(parts)

func _skip_until_semicolon() -> void:
	while peek()[0] != "eof" and not is_op(";"):
		next()
	accept_op(";")

func _skip_modifiers() -> void:
	while peek()[0] == "id" and MODIFIERS.has(peek()[1]) and not (peek()[1] == "final" and (peek(1)[0] == "id" and not MODIFIERS.has(peek(1)[1]) and not is_id("function", 1) and not is_id("class", 1))):
		next()

## enum Name { A; B; C(x:Int); }  ->  mod["enums"][Name] = {A: "Name.A", ...} (simple constructors only)
func _parse_enum(mod: Dictionary) -> void:
	next()
	var ename := str(next()[1])
	var values := {}
	while peek()[0] != "eof" and not is_op("{"):
		next()
	if not accept_op("{"):
		return
	while peek()[0] != "eof" and not is_op("}"):
		var tok := next()
		if tok[0] == "id":
			values[str(tok[1])] = ename + "." + str(tok[1])
			if is_op("("):
				_skip_balanced("(", ")")
		accept_op(";")
	accept_op("}")
	if not mod.has("enums"):
		mod["enums"] = {}
	mod["enums"][ename] = values

func _skip_type_decl() -> void:
	# typedef X = {...}; / enum X {...} / abstract X(...) {...}
	while peek()[0] != "eof" and not is_op("{") and not is_op(";"):
		next()
	if is_op("{"):
		_skip_balanced("{", "}")
	accept_op(";")

func _skip_balanced(open: String, close: String) -> void:
	var depth := 0
	while peek()[0] != "eof":
		if is_op(open): depth += 1
		elif is_op(close):
			depth -= 1
			if depth == 0:
				next()
				return
		next()

func _parse_class() -> Dictionary:
	var ln := line()
	next()  # class / interface
	var name := expect_id()
	if is_op("<"):
		_skip_generic_params()
	var ext := ""
	while is_id("extends") or is_id("implements"):
		var kw: String = next()[1]
		var path := _read_path()
		if is_op("<"):
			_skip_generic_params()
		if kw == "extends":
			ext = path.get_slice(".", path.get_slice_count(".") - 1)
	var cls := {"name": name, "extends": ext, "vars": [], "funcs": {}, "props": {}, "line": ln}
	expect_op("{")
	var guard := 0
	while not is_op("}") and peek()[0] != "eof" and guard < 100000:
		guard += 1
		var is_static := false
		while peek()[0] == "id" and MODIFIERS.has(peek()[1]) and peek()[1] != "final":
			if peek()[1] == "static": is_static = true
			next()
		if is_id("var") or is_id("final"):
			next()
			var vname := expect_id()
			if is_op("("):  # property accessors (get, set)
				next()
				var pget := str(next()[1]) if peek()[0] == "id" else "default"
				accept_op(",")
				var pset := str(next()[1]) if peek()[0] == "id" else "default"
				while peek()[0] != "eof" and not is_op(")"): next()
				accept_op(")")
				cls["props"][vname] = [pget, pset]
			if accept_op(":"):
				_skip_type()
			var init = null
			if accept_op("="):
				init = parse_expr()
			accept_op(";")
			cls["vars"].append([vname, init, is_static])
		elif is_id("function"):
			next()
			var fname := expect_id()
			var f := _parse_function_rest(fname)
			cls["funcs"][fname] = f
		elif is_op(";"):
			next()
		else:
			_err("unexpected token in class body: '%s'" % str(peek()[1]))
	expect_op("}")
	return cls

func _skip_generic_params() -> void:
	var depth := 0
	while peek()[0] != "eof":
		var tok := peek()
		if tok[0] == "op":
			if tok[1] == "<": depth += 1
			elif tok[1] == ">": depth -= 1
			elif tok[1] == ">>": depth -= 2
			elif tok[1] == "->": pass
		next()
		if depth <= 0:
			return

## Skips a type annotation (Ident.Path<Params>, ?Type, (A, B) -> C, {a:Int}, A -> B).
func _skip_type() -> void:
	accept_op("?")
	if is_op("("):
		_skip_balanced("(", ")")
	elif is_op("{"):
		_skip_balanced("{", "}")
	else:
		_read_path()
		if is_op("<"):
			_skip_generic_params()
	if accept_op("->"):
		_skip_type()

# ------------------------------------------------------------------ functions
## After the name: (params) [: Ret] body
func _parse_function_rest(fname: String) -> Array:
	var ln := line()
	if is_op("<"):
		_skip_generic_params()
	expect_op("(")
	var params: Array = []
	while not is_op(")") and peek()[0] != "eof":
		accept_op("?")
		var pname := expect_id()
		if accept_op(":"):
			_skip_type()
		var def = null
		if accept_op("="):
			def = parse_expr()
		params.append([pname, def])
		if not accept_op(","):
			break
	expect_op(")")
	if accept_op(":"):
		_skip_type()
	var body
	if is_op("{"):
		body = parse_block()
	elif is_op(";"):
		next(); body = ["block", ln, []]
	else:
		body = ["ret", ln, parse_expr()]
	return ["func", ln, fname, params, body]

# ------------------------------------------------------------------ statements
func parse_block() -> Array:
	var ln := line()
	expect_op("{")
	var stmts: Array = []
	var guard := 0
	while not is_op("}") and peek()[0] != "eof" and guard < 100000:
		guard += 1
		var before := i
		stmts.append(parse_statement())
		if i == before:
			_err("could not parse statement")
	expect_op("}")
	return ["block", ln, stmts]

func parse_statement() -> Array:
	var ln := line()
	var tok := peek()
	if tok[0] == "op" and tok[1] == ";":
		next()
		return ["block", ln, []]
	if tok[0] == "op" and tok[1] == "{" and not _looks_like_object():
		return parse_block()
	if tok[0] == "id":
		match tok[1]:
			"var", "final":
				next()
				var decls: Array = []
				while true:
					var vname := expect_id()
					if accept_op(":"):
						_skip_type()
					var init = null
					if accept_op("="):
						init = parse_expr()
					decls.append(["var", ln, vname, init])
					if not accept_op(","):
						break
				accept_op(";")
				return decls[0] if decls.size() == 1 else ["block_inline", ln, decls]
			"function":
				if peek(1)[0] == "id":
					next()
					var fname := expect_id()
					var f := _parse_function_rest(fname)
					return ["var", ln, fname, f]
			"if":
				return _parse_if()
			"while":
				next(); expect_op("(")
				var c := parse_expr()
				expect_op(")")
				return ["while", ln, c, parse_statement()]
			"do":
				next()
				var body := parse_statement()
				if is_id("while"): next()
				expect_op("(")
				var c2 := parse_expr()
				expect_op(")")
				accept_op(";")
				return ["dowhile", ln, c2, body]
			"for":
				return _parse_for()
			"return":
				next()
				var e = null
				if not is_op(";") and not is_op("}"):
					e = parse_expr()
				accept_op(";")
				return ["ret", ln, e]
			"break":
				next(); accept_op(";")
				return ["break", ln]
			"continue":
				next(); accept_op(";")
				return ["cont", ln]
			"throw":
				next()
				var te := parse_expr()
				accept_op(";")
				return ["throw", ln, te]
			"try":
				next()
				var body2 := parse_statement()
				var catches: Array = []
				while is_id("catch"):
					next(); expect_op("(")
					var cname := expect_id()
					if accept_op(":"):
						_skip_type()
					expect_op(")")
					catches.append([cname, parse_statement()])
				return ["try", ln, body2, catches]
			"switch":
				var sw := _parse_switch()
				accept_op(";")
				return sw
	var ex := parse_expr()
	accept_op(";")
	return ex

func _parse_if() -> Array:
	var ln := line()
	next()
	expect_op("(")
	var c := parse_expr()
	expect_op(")")
	var a := parse_statement()
	var b = null
	# allow "; else"
	if is_op(";") and is_id("else", 1):
		next()
	if is_id("else"):
		next()
		b = parse_statement()
	return ["if", ln, c, a, b]

func _parse_for() -> Array:
	var ln := line()
	next()
	expect_op("(")
	var v1 := expect_id()
	var v2 := ""
	if accept_op("=>"):
		v2 = expect_id()
	if is_id("in"):
		next()
	else:
		_err("expected 'in'")
	var it := parse_expr()
	if accept_op("..."):
		it = ["range", ln, it, parse_expr()]
	expect_op(")")
	var body := parse_statement()
	if v2 != "":
		return ["forkv", ln, v1, v2, it, body]
	return ["for", ln, v1, it, body]

func _parse_switch() -> Array:
	var ln := line()
	next()
	var subject: Array
	if is_op("("):
		next()
		subject = parse_expr()
		expect_op(")")
	else:
		subject = parse_expr()
	expect_op("{")
	var cases: Array = []
	var default_body = null
	while not is_op("}") and peek()[0] != "eof":
		if is_id("case"):
			next()
			var values: Array = []
			while true:
				values.append(parse_expr())
				if not accept_op(","):
					break
			if is_id("if"):  # guard: case x if (cond):
				next(); parse_expr()
			expect_op(":")
			cases.append([values, _parse_case_body()])
		elif is_id("default"):
			next(); expect_op(":")
			default_body = _parse_case_body()
		else:
			_err("expected case/default in switch")
	expect_op("}")
	return ["switch", ln, subject, cases, default_body]

func _parse_case_body() -> Array:
	var ln := line()
	var stmts: Array = []
	while not is_id("case") and not is_id("default") and not is_op("}") and peek()[0] != "eof":
		var before := i
		stmts.append(parse_statement())
		if i == before:
			_err("could not parse case statement")
	return ["block", ln, stmts]

# ------------------------------------------------------------------ expressions
const ASSIGN_OPS := ["=", "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "<<=", ">>=", ">>>=", "??="]
const BIN_LEVELS := [
	["||"], ["&&"], ["==", "!=", "<", ">", "<=", ">="], ["|", "&", "^"], ["<<", ">>"], ["+", "-"], ["*", "/", "%"],
]

func parse_expr() -> Array:
	return _parse_assign()

func _parse_assign() -> Array:
	var ln := line()
	var left := _parse_ternary()
	var tok := peek()
	if tok[0] == "op" and ASSIGN_OPS.has(tok[1]):
		next()
		var right := _parse_assign()
		return ["assign", ln, tok[1], left, right]
	# ">>=" / ">>>=" may be lexed as ">" ">=" when after generics; ignore
	return left

func _parse_ternary() -> Array:
	var ln := line()
	var c := _parse_coalesce()
	if accept_op("?"):
		var a := _parse_assign()
		expect_op(":")
		var b := _parse_assign()
		return ["tern", ln, c, a, b]
	return c

func _parse_coalesce() -> Array:
	var ln := line()
	var a := _parse_bin(0)
	while accept_op("??"):
		a = ["coalesce", ln, a, _parse_bin(0)]
	return a

func _parse_bin(level: int) -> Array:
	if level >= BIN_LEVELS.size():
		return _parse_unary()
	var ln := line()
	var left := _parse_bin(level + 1)
	while true:
		var tok := peek()
		if tok[0] == "op" and BIN_LEVELS[level].has(tok[1]):
			next()
			left = ["bin", ln, tok[1], left, _parse_bin(level + 1)]
		elif level == 2 and tok[0] == "id" and tok[1] == "is":
			next()
			var tpath := _read_path()
			if is_op("<"): _skip_generic_params()
			var tname: String = tpath.split(".")[-1] if not tpath.is_empty() else ""
			left = ["is", ln, left, tname]
		else:
			break
	return left

func _parse_unary() -> Array:
	var ln := line()
	var tok := peek()
	if tok[0] == "op" and (tok[1] == "!" or tok[1] == "-" or tok[1] == "~"):
		next()
		return ["un", ln, tok[1], _parse_unary()]
	if tok[0] == "op" and (tok[1] == "++" or tok[1] == "--"):
		next()
		return ["incdec", ln, tok[1], _parse_unary(), false]
	return _parse_postfix(_parse_primary())

func _parse_postfix(e: Array) -> Array:
	while true:
		var ln := line()
		if is_op(".") or is_op("?."):
			var safe: bool = next()[1] == "?."
			var name := expect_id()
			e = ["field", ln, e, name, safe]
		elif is_op("("):
			e = ["call", ln, e, _parse_args()]
		elif is_op("["):
			next()
			var idx := parse_expr()
			expect_op("]")
			e = ["index", ln, e, idx]
		elif is_op("++") or is_op("--"):
			var op: String = next()[1]
			e = ["incdec", ln, op, e, true]
		else:
			break
	return e

func _parse_args() -> Array:
	expect_op("(")
	var args: Array = []
	while not is_op(")") and peek()[0] != "eof":
		args.append(parse_expr())
		if not accept_op(","):
			break
	expect_op(")")
	return args

func _looks_like_object() -> bool:
	# '{' followed by '}' or by (id|str) ':'
	if not is_op("{"):
		return false
	var a := peek(1)
	if a[0] == "op" and a[1] == "}":
		return true
	return (a[0] == "id" or a[0] == "str" or a[0] == "istr") and peek(2)[0] == "op" and peek(2)[1] == ":"

## True when the '(' at the current position starts an arrow function "(a, b) -> ...".
func _is_arrow_parens() -> bool:
	var depth := 0
	var k := 0
	while true:
		var tok := peek(k)
		if tok[0] == "eof":
			return false
		if tok[0] == "op":
			if tok[1] == "(": depth += 1
			elif tok[1] == ")":
				depth -= 1
				if depth == 0:
					var nx := peek(k + 1)
					return nx[0] == "op" and (nx[1] == "->" or (nx[1] == ":" and _arrow_after_type(k + 2)))
		k += 1
	return false

func _arrow_after_type(k: int) -> bool:
	# "(a):Type -> ..." is rare; only accept "(a):Void ->"
	return peek(k)[0] == "id" and peek(k + 1)[0] == "op" and peek(k + 1)[1] == "->"

func _parse_primary() -> Array:
	var ln := line()
	var tok := peek()
	match tok[0]:
		"num":
			next()
			return ["lit", ln, tok[1]]
		"str":
			next()
			return ["lit", ln, tok[1].replace("\\$", "$")]
		"istr":
			next()
			return _interpolate(tok[1], ln)
		"id":
			match tok[1]:
				"true": next(); return ["lit", ln, true]
				"false": next(); return ["lit", ln, false]
				"null": next(); return ["lit", ln, null]
				"this": next(); return ["this", ln]
				"super": next(); return ["super", ln]
				"new":
					next()
					var path := _read_path()
					if is_op("<"):
						_skip_generic_params()
					var args: Array = _parse_args() if is_op("(") else []
					return ["new", ln, path.get_slice(".", path.get_slice_count(".") - 1), args]
				"function":
					next()
					var fname := ""
					if peek()[0] == "id":
						fname = expect_id()
					return _parse_function_rest(fname)
				"cast":
					next()
					if is_op("("):
						next()
						var ce := parse_expr()
						if accept_op(","):
							_skip_type()
						expect_op(")")
						return ce
					return _parse_unary()
				"untyped":
					next()
					return _parse_unary()
				"if":
					return _parse_if()
				"switch":
					return _parse_switch()
				"var", "final":
					return parse_statement()
				"return":
					return parse_statement()
			# arrow function: x -> expr
			if is_op("->", 1):
				var pname: String = next()[1]
				next()
				return _arrow_body([[pname, null]], ln)
			next()
			return ["id", ln, tok[1]]
		"op":
			match tok[1]:
				"(":
					if _is_arrow_parens():
						next()
						var params: Array = []
						while not is_op(")") and peek()[0] != "eof":
							accept_op("?")
							var pn := expect_id()
							if accept_op(":"):
								_skip_type()
							var def = null
							if accept_op("="):
								def = parse_expr()
							params.append([pn, def])
							if not accept_op(","):
								break
						expect_op(")")
						if accept_op(":"):
							_skip_type()
						expect_op("->")
						return _arrow_body(params, ln)
					next()
					var e := parse_expr()
					if accept_op(":"):  # (expr : Type) type check
						_skip_type()
					expect_op(")")
					return e
				"[":
					return _parse_array_literal()
				"{":
					if _looks_like_object():
						return _parse_object()
					return parse_block()
	_err("unexpected '%s'" % str(tok[1]))
	return ["lit", ln, null]

func _arrow_body(params: Array, ln: int) -> Array:
	var body
	if is_op("{") and not _looks_like_object():
		body = parse_block()
	else:
		body = ["ret", ln, parse_expr()]
	return ["func", ln, "", params, body]

func _parse_object() -> Array:
	var ln := line()
	expect_op("{")
	var keys: Array = []
	var values: Array = []
	while not is_op("}") and peek()[0] != "eof":
		var k: Array = next()
		expect_op(":")
		keys.append(str(k[1]))
		values.append(parse_expr())
		if not accept_op(","):
			break
	expect_op("}")
	return ["obj", ln, keys, values]

func _parse_array_literal() -> Array:
	var ln := line()
	expect_op("[")
	if is_id("for") or is_id("while"):
		var loop := parse_statement()
		expect_op("]")
		return ["comp", ln, loop]
	var items: Array = []
	var map_keys: Array = []
	var is_map := false
	while not is_op("]") and peek()[0] != "eof":
		var e := parse_expr()
		if accept_op("=>"):
			is_map = true
			map_keys.append(e)
			items.append(parse_expr())
		else:
			items.append(e)
		if not accept_op(","):
			break
	expect_op("]")
	if is_map:
		return ["map", ln, map_keys, items]
	return ["arr", ln, items]

## 'text $name ${expr}' -> ["interp", ln, parts]
func _interpolate(s: String, ln: int) -> Array:
	var parts: Array = []
	var buf := ""
	var k := 0
	var n := s.length()
	while k < n:
		var c := s[k]
		if c == "\\" and k + 1 < n and s[k + 1] == "$":
			buf += "$"; k += 2; continue
		if c == "$" and k + 1 < n and s[k + 1] == "$":
			buf += "$"; k += 2; continue
		if c == "$" and k + 1 < n and s[k + 1] == "{":
			var depth := 1
			var e := k + 2
			while e < n and depth > 0:
				if s[e] == "'" or s[e] == "\"":
					var iq := s[e]
					e += 1
					while e < n and s[e] != iq:
						if s[e] == "\\" and e + 1 < n: e += 2; continue
						e += 1
					e += 1
					continue
				if s[e] == "{": depth += 1
				elif s[e] == "}": depth -= 1
				e += 1
			var inner := s.substr(k + 2, e - k - 3)
			if buf != "": parts.append(buf); buf = ""
			var lx := HxLexer.new(inner)
			var sub := HxParser.new(lx.tokenize(), file)
			parts.append(sub.parse_expr())
			errors.append_array(sub.errors)
			k = e
			continue
		if c == "$" and k + 1 < n and HxLexer._is_id_start(s[k + 1]):
			var e2 := k + 1
			while e2 < n and HxLexer._is_id_char(s[e2]): e2 += 1
			if buf != "": parts.append(buf); buf = ""
			parts.append(["id", ln, s.substr(k + 1, e2 - k - 1)])
			k = e2
			continue
		buf += c
		k += 1
	if buf != "" or parts.is_empty():
		parts.append(buf)
	if parts.size() == 1 and parts[0] is String:
		return ["lit", ln, parts[0]]
	return ["interp", ln, parts]

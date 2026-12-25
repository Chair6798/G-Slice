class_name HxLexer
extends RefCounted
## Tokenizer for the HScript / Haxe subset used by V-Slice .hxc scripts.
## Tokens are Arrays: [type, value, line] with type in "id" | "num" | "str" | "istr" | "op" | "eof".
## "istr" = single-quoted string (Haxe string interpolation: $name / ${expr}).
## Handles // and /* */ comments, @:metadata, and #if/#elseif/#else/#end conditional compilation.

const OPS := [
	">>>=", "...", "<<=", ">>=", "==", "!=", "<=", ">=", "&&", "||", "++", "--", "+=", "-=", "*=", "/=",
	"%=", "&=", "|=", "^=", "??=", "=>", "->", "<<", "??", "?.",
	"+", "-", "*", "/", "%", "=", "<", ">", "!", "&", "|", "^", "~", "?", ":", ";", ",", ".",
	"(", ")", "[", "]", "{", "}",
]

var src := ""
var pos := 0
var line := 1
var tokens: Array = []
var errors: Array = []
var defines := {}

func _init(source: String, defs := {}) -> void:
	src = source
	defines = defs

func tokenize() -> Array:
	var raw: Array = []
	var n := src.length()
	while pos < n:
		var c := src[pos]
		if c == "\n":
			line += 1; pos += 1; continue
		if c == " " or c == "\t" or c == "\r":
			pos += 1; continue
		if c == "/" and pos + 1 < n and src[pos + 1] == "/":
			while pos < n and src[pos] != "\n": pos += 1
			continue
		if c == "/" and pos + 1 < n and src[pos + 1] == "*":
			pos += 2
			while pos < n and not (src[pos] == "*" and pos + 1 < n and src[pos + 1] == "/"):
				if src[pos] == "\n": line += 1
				pos += 1
			pos += 2
			continue
		if c == "@":
			_skip_metadata(); continue
		if c == "#":
			var start := pos
			pos += 1
			while pos < n and _is_id_char(src[pos]): pos += 1
			var word := src.substr(start, pos - start)
			var rest := ""
			if word == "#if" or word == "#elseif":
				rest = _read_pp_cond()
			raw.append(["pp", word, line, rest])
			continue
		if c == "\"" or c == "'":
			raw.append(_read_string(c)); continue
		if _is_digit(c) or (c == "." and pos + 1 < n and _is_digit(src[pos + 1]) and not _prev_is_dotdot()):
			raw.append(_read_number()); continue
		if _is_id_start(c):
			var s := pos
			while pos < n and _is_id_char(src[pos]): pos += 1
			raw.append(["id", src.substr(s, pos - s), line]); continue
		var matched := false
		for op in OPS:
			if src.substr(pos, op.length()) == op:
				raw.append(["op", op, line])
				pos += op.length()
				matched = true
				break
		if not matched:
			errors.append("line %d: unexpected character '%s'" % [line, c])
			pos += 1
	tokens = _preprocess(raw)
	tokens.append(["eof", "", line])
	return tokens

func _prev_is_dotdot() -> bool:
	return pos >= 2 and src.substr(pos - 2, 2) == ".."

func _skip_metadata() -> void:
	# @:meta or @:meta(args) or @meta
	pos += 1
	if pos < src.length() and src[pos] == ":": pos += 1
	while pos < src.length() and _is_id_char(src[pos]): pos += 1
	if pos < src.length() and src[pos] == "(":
		var depth := 0
		while pos < src.length():
			if src[pos] == "(": depth += 1
			elif src[pos] == ")":
				depth -= 1
				if depth == 0:
					pos += 1
					break
			elif src[pos] == "\n": line += 1
			pos += 1

func _read_pp_cond() -> String:
	var n := src.length()
	while pos < n and (src[pos] == " " or src[pos] == "\t"):
		pos += 1
	var s := pos
	while pos < n and (src[pos] == "!" or src[pos] == " " or src[pos] == "\t"):
		pos += 1
	if pos < n and src[pos] == "(":
		var depth := 0
		while pos < n:
			if src[pos] == "(": depth += 1
			elif src[pos] == ")":
				depth -= 1
				if depth == 0:
					pos += 1
					break
			elif src[pos] == "\n": line += 1
			pos += 1
	else:
		while pos < n and _is_id_char(src[pos]):
			pos += 1
	return src.substr(s, pos - s).strip_edges()

func _read_string(q: String) -> Array:
	var start_line := line
	pos += 1
	var out := ""
	var n := src.length()
	while pos < n and src[pos] != q:
		var c := src[pos]
		if q == "'" and c == "$" and pos + 1 < n and src[pos + 1] == "$":
			out += "$"
			pos += 2
			continue
		if q == "'" and c == "$" and pos + 1 < n and src[pos + 1] == "{":
			out += "${"
			pos += 2
			var depth := 1
			while pos < n and depth > 0:
				var ic := src[pos]
				if ic == "'" or ic == "\"":
					var iq := ic
					out += ic
					pos += 1
					while pos < n and src[pos] != iq:
						if src[pos] == "\\" and pos + 1 < n:
							out += src.substr(pos, 2)
							pos += 2
							continue
						if src[pos] == "\n": line += 1
						out += src[pos]
						pos += 1
					if pos < n:
						out += src[pos]
						pos += 1
					continue
				if ic == "{": depth += 1
				elif ic == "}": depth -= 1
				elif ic == "\n": line += 1
				out += ic
				pos += 1
			continue
		if c == "\\" and pos + 1 < n:
			var e := src[pos + 1]
			match e:
				"n": out += "\n"
				"t": out += "\t"
				"r": out += "\r"
				"0": out += char(0)
				"\\": out += "\\"
				"\"": out += "\""
				"'": out += "'"
				"$": out += "\\$"   # keep escaped $ (resolved when splitting interpolation)
				_: out += e
			pos += 2
			continue
		if c == "\n": line += 1
		out += c
		pos += 1
	pos += 1
	return ["istr" if q == "'" else "str", out, start_line]

func _read_number() -> Array:
	var s := pos
	var n := src.length()
	if src.substr(pos, 2).to_lower() == "0x":
		pos += 2
		while pos < n and (src[pos].is_valid_hex_number() or src[pos] == "_"): pos += 1
		return ["num", src.substr(s + 2, pos - s - 2).replace("_", "").hex_to_int(), line]
	var is_float := false
	while pos < n:
		var c := src[pos]
		if _is_digit(c) or c == "_":
			pos += 1
		elif c == "." and not is_float and pos + 1 < n and src[pos + 1] != "." and not _is_id_start(src[pos + 1]):
			is_float = true; pos += 1
		elif (c == "e" or c == "E") and pos + 1 < n and (_is_digit(src[pos + 1]) or src[pos + 1] == "-" or src[pos + 1] == "+"):
			is_float = true; pos += 2
		else:
			break
	var txt := src.substr(s, pos - s).replace("_", "")
	if txt.ends_with("."):
		txt += "0"
	return ["num", txt.to_float() if is_float else txt.to_int(), line]

## Conditional compilation: #if cond ... #elseif cond ... #else ... #end
func _preprocess(raw: Array) -> Array:
	var out: Array = []
	var stack: Array = []  # [active_now, any_taken, parent_active]
	var active := true
	for t in raw:
		if t[0] == "pp":
			match t[1]:
				"#if":
					var c := _eval_cond(t[3])
					stack.append([active, c and active, active])
					active = active and c
				"#elseif":
					if stack.is_empty(): continue
					var top: Array = stack[-1]
					var c2 := _eval_cond(t[3])
					if top[1]:
						active = false
					else:
						active = top[2] and c2
						if active: top[1] = true
				"#else":
					if stack.is_empty(): continue
					var top2: Array = stack[-1]
					active = top2[2] and not top2[1]
					top2[1] = true
				"#end":
					if stack.is_empty(): continue
					var top3: Array = stack.pop_back()
					active = top3[2]
				_:
					pass  # #error etc: ignored
			continue
		if active:
			out.append(t)
	return out

func _eval_cond(expr: String) -> bool:
	# Supports: NAME, !NAME, (A || B), A && B (left to right, no precedence beyond that)
	var e := expr.replace("(", " ").replace(")", " ").strip_edges()
	if e.contains("||"):
		for part in e.split("||"):
			if _eval_cond(part): return true
		return false
	if e.contains("&&"):
		for part in e.split("&&"):
			if not _eval_cond(part): return false
		return true
	if e.begins_with("!"):
		return not _eval_cond(e.substr(1))
	return bool(defines.get(e.strip_edges(), false))

static func _is_digit(c: String) -> bool:
	return c >= "0" and c <= "9"

static func _is_id_start(c: String) -> bool:
	return (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or c == "_"

static func _is_id_char(c: String) -> bool:
	return _is_id_start(c) or _is_digit(c)

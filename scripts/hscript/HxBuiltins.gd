class_name HxBuiltins
extends RefCounted
## Haxe standard-library methods on String / Array / Map values (incl. `using StringTools`).

static func string_method(it: HxInterp, s: String, name: String, a: Array, ln: int):
	match name:
		"toUpperCase": return s.to_upper()
		"toLowerCase": return s.to_lower()
		"charAt": return s[int(a[0])] if a.size() > 0 and int(a[0]) >= 0 and int(a[0]) < s.length() else ""
		"charCodeAt": return s.unicode_at(int(a[0])) if a.size() > 0 and int(a[0]) < s.length() else null
		"indexOf": return s.find(str(a[0]), int(a[1]) if a.size() > 1 else 0)
		"lastIndexOf": return s.rfind(str(a[0]))
		"split": return Array(s.split(str(a[0])))
		"substr":
			var st := int(a[0])
			if st < 0: st = maxi(0, s.length() + st)
			return s.substr(st, int(a[1]) if a.size() > 1 and a[1] != null else -1)
		"substring":
			var b := int(a[0])
			var e := int(a[1]) if a.size() > 1 and a[1] != null else s.length()
			if b > e: var tmp := b; b = e; e = tmp
			return s.substr(b, e - b)
		"toString": return s
		# StringTools (using StringTools;)
		"startsWith": return s.begins_with(str(a[0]))
		"endsWith": return s.ends_with(str(a[0]))
		"contains": return s.contains(str(a[0]))
		"replace": return s.replace(str(a[0]), str(a[1]))
		"trim": return s.strip_edges()
		"ltrim": return s.strip_edges(true, false)
		"rtrim": return s.strip_edges(false, true)
		"lpad": return _pad(s, str(a[0]), int(a[1]), true)
		"rpad": return _pad(s, str(a[0]), int(a[1]), false)
		"isSpace": return s.substr(int(a[0]), 1).strip_edges() == ""
	it.warn("String.%s() is not supported" % name, ln)
	return null

static func _pad(s: String, c: String, l: int, left: bool) -> String:
	if c == "": return s
	while s.length() < l:
		s = (c + s) if left else (s + c)
	return s

static func array_method(it: HxInterp, arr: Array, name: String, a: Array, ln: int):
	match name:
		"push":
			arr.append(a[0] if a.size() > 0 else null)
			return arr.size()
		"pop": return arr.pop_back() if arr.size() > 0 else null
		"shift": return arr.pop_front() if arr.size() > 0 else null
		"unshift": arr.push_front(a[0]); return null
		"insert": arr.insert(clampi(int(a[0]), 0, arr.size()), a[1]); return null
		"remove":
			var idx := _find(arr, a[0])
			if idx >= 0:
				arr.remove_at(idx)
				return true
			return false
		"contains": return _find(arr, a[0]) >= 0
		"indexOf": return _find(arr, a[0])
		"lastIndexOf":
			var from_i: int = mini(arr.size() - 1, int(a[1])) if a.size() > 1 and a[1] != null else arr.size() - 1
			for j in range(from_i, -1, -1):
				if HxInterp.eq(arr[j], a[0]): return j
			return -1
		"join": return HxInterp.to_str_array(arr, str(a[0]) if a.size() > 0 else ",")
		"copy": return arr.duplicate()
		"concat": return arr + (a[0] as Array if a.size() > 0 and a[0] is Array else [])
		"reverse": arr.reverse(); return null
		"clear": arr.clear(); return null
		"slice":
			var st := int(a[0])
			var en := int(a[1]) if a.size() > 1 and a[1] != null else arr.size()
			return arr.slice(st, en)
		"splice":
			var pos := int(a[0])
			var cnt := int(a[1])
			var removed := arr.slice(pos, pos + cnt)
			for k in cnt:
				if pos < arr.size(): arr.remove_at(pos)
			return removed
		"map":
			var out: Array = []
			for x in arr: out.append(it.call_value(a[0], [x], ln))
			return out
		"filter":
			var out2: Array = []
			for x in arr:
				if HxInterp.truthy(it.call_value(a[0], [x], ln)): out2.append(x)
			return out2
		"sort":
			var f = a[0]
			arr.sort_custom(func(x, y): return int(it.call_value(f, [x, y], ln)) < 0)
			return null
		"iterator": return arr
		"resize": arr.resize(int(a[0])); return null
		"toString": return HxInterp.to_str(arr)
	it.warn("Array.%s() is not supported" % name, ln)
	return null

static func _find(arr: Array, v) -> int:
	for k in arr.size():
		if HxInterp.eq(arr[k], v):
			return k
	return -1

static func map_method(it: HxInterp, m: Dictionary, name: String, a: Array, ln: int):
	match name:
		"get": return m.get(a[0], null)
		"set": m[a[0]] = a[1]; return null
		"exists": return m.has(a[0])
		"remove": return m.erase(a[0])
		"keys": return m.keys()
		"iterator": return m.values()
		"keyValueIterator": return m.keys()
		"copy": return m.duplicate()
		"clear": m.clear(); return null
		"cancel", "cancelEvent":
			# ScriptEvent.cancel() / cancelEvent()
			m["eventCanceled"] = true
			return null
		"stopPropagation":
			m["shouldPropagate"] = false
			return null
	it.warn("Map/Object.%s() is not supported" % name, ln)
	return null

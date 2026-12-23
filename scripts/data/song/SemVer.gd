class_name SemVer
extends RefCounted
## Tiny port of thx.semver usage in V-Slice (VersionUtil.validateVersion with rules like "2.2.x", ">=2.0.0 <3.0.0").

static func parse(v: String) -> Array:
	var core := v.split("-")[0].split("+")[0]
	var parts := core.split(".")
	var out := [0, 0, 0]
	for i in range(min(3, parts.size())):
		out[i] = int(parts[i]) if parts[i].is_valid_int() else 0
	return out

static func compare(a: String, b: String) -> int:
	var pa := parse(a)
	var pb := parse(b)
	for i in 3:
		if pa[i] != pb[i]:
			return -1 if pa[i] < pb[i] else 1
	return 0

## Supports "x" wildcards ("2.2.x"), comparisons (">=2.0.0", "<3.0.0") and space-separated AND.
static func satisfies(version: String, rule: String) -> bool:
	for r in rule.strip_edges().split(" ", false):
		if not _satisfies_one(version, r):
			return false
	return true

static func _satisfies_one(version: String, r: String) -> bool:
	for op in [">=", "<=", ">", "<", "="]:
		if r.begins_with(op):
			var c := compare(version, r.substr(op.length()))
			match op:
				">=": return c >= 0
				"<=": return c <= 0
				">": return c > 0
				"<": return c < 0
				"=": return c == 0
	var vp := parse(version)
	var rp := r.split(".")
	for i in range(min(3, rp.size())):
		if rp[i] == "x" or rp[i] == "*":
			return true
		if int(rp[i]) != vp[i]:
			return false
	return true

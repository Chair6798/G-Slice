extends Node
## Runtime GDScript micro-mods ("gscripts") loaded from enabled Polymod mods.
##
## mods/<mod_id>/gscripts/globals/**/*.gd    -> persistent Node globals (children of GdModLoader/Globals)
## mods/<mod_id>/gscripts/play/**/*.gd       -> Node attached to every PlayState (PlayState/GdModPlayScripts)
## mods/<mod_id>/gscripts/songs/<song_id>/**/*.gd -> Node attached only for that song (case-insensitive)
##
## Optional hooks on the script: _on_mod_loaded(mod_id, mod_dir), _on_mod_unloaded(), _on_play_ready(play_state).
## Optional properties set before add_child: mod_id, mod_dir, play_state, song_id.

var globals_root: Node = null
## [{mod_id, script_path, script_name, node}]
var globals: Array = []
## [{mod_id, mod_dir, script_path, script_name, script}]
var play_scripts: Array = []
## song_id (lowercase) -> [{mod_id, mod_dir, script_path, script_name, script}]
var song_scripts: Dictionary = {}
## [{mod_id, script_path, error}]
var last_errors: Array = []
var mod_dirs: Dictionary = {}
var reload_count := 0

func _ready() -> void:
	if globals_root != null:
		return
	globals_root = Node.new()
	globals_root.name = "Globals"
	add_child(globals_root)

func get_global(gname: String) -> Node:
	for g in globals:
		if is_instance_valid(g["node"]) and (str(g["node"].name) == gname or g["script_name"] == gname or "%s/%s" % [g["mod_id"], g["script_name"]] == gname):
			return g["node"]
	return null

func get_mod_dir(mod_id: String) -> String:
	return str(mod_dirs.get(mod_id, ""))

func song_script_count() -> int:
	var n := 0
	for k in song_scripts:
		n += song_scripts[k].size()
	return n

func _err(mod_id: String, path: String, msg: String) -> void:
	last_errors.append({"mod_id": mod_id, "script_path": path, "error": msg})
	var line := "[gscripts] %s: %s — %s" % [mod_id, path, msg]
	print(line)
	Paths.crumb(line)
	var dc := get_node_or_null("/root/DebugConsole")
	if dc and dc.has_method("log_error"):
		dc.log_error(line)

func _info(msg: String) -> void:
	print("[gscripts] " + msg)
	Paths.crumb("[gscripts] " + msg)

func clear_all() -> void:
	for g in globals:
		var n = g["node"]
		if is_instance_valid(n):
			if n.has_method("_on_mod_unloaded"):
				n.call("_on_mod_unloaded")
			if n.get_parent():
				n.get_parent().remove_child(n)
			n.free()
	globals.clear()
	play_scripts.clear()
	song_scripts.clear()
	mod_dirs.clear()

## Recursive, sorted list of .gd files below dir.
func _list_gd(dir: String) -> Array:
	var out: Array = []
	if not DirAccess.dir_exists_absolute(dir):
		return out
	var files := Array(DirAccess.get_files_at(dir))
	files.sort()
	for f in files:
		if str(f).get_extension().to_lower() == "gd":
			out.append(dir.path_join(f))
	var dirs := Array(DirAccess.get_directories_at(dir))
	dirs.sort()
	for d in dirs:
		out.append_array(_list_gd(dir.path_join(d)))
	return out

func _compile(mod_id: String, path: String) -> GDScript:
	var code := FileAccess.get_file_as_string(path)
	if code == "" and FileAccess.get_open_error() != OK:
		_err(mod_id, path, "cannot read file (%s)" % error_string(FileAccess.get_open_error()))
		return null
	var s := GDScript.new()
	s.source_code = code
	s.resource_path = ""
	var e := s.reload()
	if e != OK:
		_err(mod_id, path, "compile failed (%s) — check the Godot log for the syntax error line" % error_string(e))
		return null
	if not s.can_instantiate():
		_err(mod_id, path, "script cannot be instantiated")
		return null
	var base := s.get_instance_base_type()
	if not ClassDB.is_parent_class(base, "Node"):
		_err(mod_id, path, "does not extend Node (extends %s), skipped" % base)
		return null
	return s

func _set_if(inst: Object, prop: String, v) -> void:
	for p in inst.get_property_list():
		if p["name"] == prop:
			inst.set(prop, v)
			return

func _instantiate(entry: Dictionary) -> Node:
	var inst = entry["script"].new()
	if inst == null or not (inst is Node):
		_err(entry["mod_id"], entry["script_path"], "new() did not return a Node, skipped")
		if inst is Object and not (inst is RefCounted):
			inst.free()
		return null
	_set_if(inst, "mod_id", entry["mod_id"])
	_set_if(inst, "mod_dir", entry["mod_dir"])
	return inst

func _unique_name(parent: Node, base: String, mod_id: String) -> String:
	var n := base.validate_node_name()
	if parent.get_node_or_null(NodePath(n)) == null:
		return n
	n = ("%s_%s" % [mod_id, base]).validate_node_name()
	var i := 2
	var cand := n
	while parent.get_node_or_null(NodePath(cand)) != null:
		cand = "%s_%d" % [n, i]
		i += 1
	return cand

## Unloads everything and loads gscripts of every enabled mod (in mod order). Returns counts + errors.
func reload_all() -> Dictionary:
	clear_all()
	last_errors.clear()
	reload_count += 1
	if globals_root == null:
		_ready()
	for m in Paths.mods:
		if not m.get("enabled", false):
			continue
		var mod_id := str(m["id"])
		var mod_dir := str(m["dir"])
		var gs := mod_dir.path_join("gscripts")
		if not DirAccess.dir_exists_absolute(gs):
			continue
		mod_dirs[mod_id] = mod_dir
		for p in _list_gd(gs.path_join("globals")):
			var s := _compile(mod_id, p)
			if s == null:
				continue
			var e := {"mod_id": mod_id, "mod_dir": mod_dir, "script_path": p, "script_name": p.get_file().get_basename(), "script": s}
			var inst := _instantiate(e)
			if inst == null:
				continue
			inst.name = _unique_name(globals_root, e["script_name"], mod_id)
			inst.set_meta("mod_id", mod_id)
			inst.set_meta("script_path", p)
			globals_root.add_child(inst)
			globals.append({"mod_id": mod_id, "script_path": p, "script_name": e["script_name"], "node": inst})
			if inst.has_method("_on_mod_loaded"):
				inst.call("_on_mod_loaded", mod_id, mod_dir)
		for p in _list_gd(gs.path_join("play")):
			var s := _compile(mod_id, p)
			if s:
				play_scripts.append({"mod_id": mod_id, "mod_dir": mod_dir, "script_path": p, "script_name": p.get_file().get_basename(), "script": s})
		var sd := gs.path_join("songs")
		if DirAccess.dir_exists_absolute(sd):
			var songs := Array(DirAccess.get_directories_at(sd))
			songs.sort()
			for sid in songs:
				for p in _list_gd(sd.path_join(sid)):
					var s := _compile(mod_id, p)
					if s:
						var k := str(sid).to_lower()
						if not song_scripts.has(k):
							song_scripts[k] = []
						song_scripts[k].append({"mod_id": mod_id, "mod_dir": mod_dir, "script_path": p, "script_name": p.get_file().get_basename(), "script": s})
	var res := {"globals": globals.size(), "play": play_scripts.size(), "songs": song_script_count(), "errors": last_errors.duplicate()}
	if res["globals"] + res["play"] + res["songs"] + last_errors.size() > 0:
		_info("loaded %d globals, %d play, %d song scripts, %d errors" % [res["globals"], res["play"], res["songs"], last_errors.size()])
	return res

## Called by PlayState: adds play/*.gd and songs/<song_id>/*.gd nodes under PlayState/GdModPlayScripts.
func attach_play_scripts(play_state: Node, song_id: String) -> Array:
	var list: Array = play_scripts.duplicate()
	list.append_array(song_scripts.get(song_id.to_lower(), []))
	var out: Array = []
	if list.is_empty():
		return out
	var holder := play_state.get_node_or_null("GdModPlayScripts")
	if holder == null:
		holder = Node.new()
		holder.name = "GdModPlayScripts"
		play_state.add_child(holder)
	for e in list:
		var inst := _instantiate(e)
		if inst == null:
			continue
		_set_if(inst, "play_state", play_state)
		_set_if(inst, "song_id", song_id)
		inst.name = _unique_name(holder, e["script_name"], e["mod_id"])
		inst.set_meta("mod_id", e["mod_id"])
		inst.set_meta("script_path", e["script_path"])
		holder.add_child(inst)
		if inst.has_method("_on_mod_loaded"):
			inst.call("_on_mod_loaded", e["mod_id"], e["mod_dir"])
		if inst.has_method("_on_play_ready"):
			inst.call("_on_play_ready", play_state)
		out.append(inst)
	return out

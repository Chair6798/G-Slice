@tool
extends EditorPlugin

const SOURCE := "res://addons/godot-vlc/godot_vlc.gdextension"
const DEFERRED := "res://addons/godot-vlc/godot_vlc_deferred.cfg"

class VLCExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "GSliceVLCExport"

	func _export_begin(features: PackedStringArray, is_debug: bool, _path: String, _flags: int) -> void:
		if not features.has("windows"):
			return
		var cfg := ConfigFile.new()
		var err := cfg.load(SOURCE)
		if err != OK:
			push_error("Cannot read VLC extension descriptor: " + SOURCE)
			return
		var libs: Dictionary = {}
		for key in cfg.get_section_keys("libraries"):
			if key.begins_with("windows."):
				libs[key] = cfg.get_value("libraries", key)
		var mode := "windows.debug." if is_debug else "windows.release."
		for key in libs:
			if str(key).begins_with(mode):
				add_shared_object(str(libs[key]), PackedStringArray(["windows", "x86_64"]), "")
		var deps: Dictionary = cfg.get_value("dependencies", "windows.x86_64", {})
		for path in deps:
			_add_dependency(str(path), str(deps[path]))
		add_file(DEFERRED, FileAccess.get_file_as_bytes(SOURCE), false)

	func _add_dependency(path: String, target: String) -> void:
		var abs_path := ProjectSettings.globalize_path(path)
		if DirAccess.dir_exists_absolute(abs_path):
			var dir := DirAccess.open(abs_path)
			if dir == null:
				push_error("Cannot read VLC dependency directory: " + path)
				return
			var nested_target := target.path_join(path.get_file())
			for name in dir.get_directories():
				_add_dependency(path.path_join(name), nested_target)
			for name in dir.get_files():
				add_shared_object(path.path_join(name), PackedStringArray(["windows", "x86_64"]), nested_target)
		elif FileAccess.file_exists(abs_path):
			add_shared_object(path, PackedStringArray(["windows", "x86_64"]), target)
		else:
			push_error("Missing VLC dependency: " + path)

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform.get_os_name() == "Windows"

var _exporter: VLCExport

func _enter_tree() -> void:
	_exporter = VLCExport.new()
	add_export_plugin(_exporter)

func _exit_tree() -> void:
	if _exporter != null:
		remove_export_plugin(_exporter)
		_exporter = null

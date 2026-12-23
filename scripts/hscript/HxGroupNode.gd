class_name HxGroupNode
extends Node2D
## Node for a FlxTypedSpriteGroup (HxShims.GroupShim). Members are its children; the stage applies the
## camera scroll to each member (Stage.apply_scroll). A script subclass gets update(elapsed) every frame.

var shim = null
var hx_inst = null

func _process(delta: float) -> void:
	if shim != null and shim.has_method("_on_process"):
		shim._on_process(delta)
	if hx_inst != null and HxInterp.find_method(hx_inst.cls, "update") != null:
		hx_inst.call_hx("update", [delta])

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if shim != null:
			shim.members.clear()
			shim.node = null
			shim = null
		hx_inst = null

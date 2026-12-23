class_name HxSpriteNode
extends FunkinSprite
## Sprite node hosting a script class that extends FunkinSprite / FlxSprite / FlxAtlasSprite
## (TankmanSprite, CasingSprite...). Each frame it runs the script's update(elapsed); the script's
## super.update(elapsed) advances the animation and motion (SpriteShim.update).

var hx_inst = null
var _has_update := -1

func _process(delta: float) -> void:
	# FlxBasic.kill(): exists = false -> the group no longer updates it. Without this a killed TankmanSprite
	# kept running update(), restarted deathFlicker() (ends visible) and flickered forever (Stress).
	if get_meta("hx_dead", false):
		return
	if hx_inst != null:
		if _has_update < 0:
			_has_update = 1 if HxInterp.find_method(hx_inst.cls, "update") != null else 0
		if _has_update == 1:
			hx_inst.call_hx("update", [delta])
			return
	advance(delta)
	apply_motion(delta)

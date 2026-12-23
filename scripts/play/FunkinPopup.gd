class_name FunkinPopup
extends FunkinSprite
## Rating / combo number popups (port of PopUpStuff): simple velocity + acceleration, then fade.

# velocity / acceleration are inherited from FunkinSprite (here they move `position`, popups live in the HUD)
var fade_delay := 0.0
var fade_time := 0.2
var fade_steps := 0   # EaseUtil.stepped(n) for pixel popups
var _t := 0.0

func _process(delta: float) -> void:
	advance(delta)
	velocity += acceleration * delta
	position += velocity * delta
	_t += delta
	if _t > fade_delay:
		var k := clampf((_t - fade_delay) / fade_time, 0.0, 1.0)
		if fade_steps > 0:
			k = floorf(k * fade_steps) / fade_steps
		modulate.a = 1.0 - k
		if modulate.a <= 0.0:
			queue_free()

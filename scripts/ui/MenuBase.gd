class_name MenuBase
extends Node2D
## Shared touch handling for menus (tap / swipe / Android back), modelled on V-Slice mobile menus
## (FunkinBackButton + swipe gestures + tap to select, tap again to confirm).

const SWIPE_DIST := 70.0

var back_button: FunkinSprite
var _touch_start := Vector2.ZERO
var _touch_last := Vector2.ZERO
var _touch_down := false
var _swiped := false
var input_locked := false

var _built_size := Vector2.ZERO
var _resize_pending := false

func vs() -> Vector2:
	return get_viewport_rect().size

## Left edge of a centered 1280-wide content frame (menus are designed for 1280x720 and the
## extra width of 18:9 / 20:9 phones is split evenly on both sides, like V-Slice on mobile).
func frame_x() -> float:
	return maxf(0.0, (vs().x - 1280.0) / 2.0)

## Display safe area (notch / rounded corners) converted to viewport coordinates.
## Debug: simulated safe-area insets in viewport px (left, top, right, bottom), set by Main.gd --safe-inset.
static var debug_safe_inset := Vector4.ZERO

var _safe_cache := Rect2()
var _safe_cache_size := Vector2(-1, -1)

## Cached: DisplayServer safe-area queries go through JNI on Android, so only recompute when the
## viewport size changes (menus call this from _process).
func safe_rect() -> Rect2:
	if _safe_cache_size == vs():
		return _safe_cache
	_safe_cache_size = vs()
	_safe_cache = _compute_safe_rect()
	return _safe_cache

func _compute_safe_rect() -> Rect2:
	var full := Rect2(Vector2.ZERO, vs())
	if debug_safe_inset != Vector4.ZERO:
		var d := debug_safe_inset
		return Rect2(full.position + Vector2(d.x, d.y), full.size - Vector2(d.x + d.z, d.y + d.w))
	var scr := Vector2(DisplayServer.screen_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if scr.x <= 0 or scr.y <= 0 or safe.size.x <= 0 or OS.get_name() != "Android":
		return full
	var k := vs() / scr
	return Rect2(safe.position * k, safe.size * k).intersection(full)

func _enter_tree() -> void:
	_built_size = vs()
	if not get_viewport().size_changed.is_connected(_on_viewport_resized):
		get_viewport().size_changed.connect(_on_viewport_resized)

## Android can rotate / enter immersive mode after the first frame, changing the viewport size.
## Menus lay themselves out once in _ready, so rebuild the state when the size really changed.
func _on_viewport_resized() -> void:
	if _resize_pending:
		return
	_resize_pending = true
	await get_tree().create_timer(0.25).timeout
	_resize_pending = false
	if not is_inside_tree() or vs().is_equal_approx(_built_size):
		return
	_built_size = vs()
	relayout()

## Virtual: default is to rebuild the whole state (menus keep their selection in static vars).
func relayout() -> void:
	if Transition.current == self:
		Transition.reload_current()

const BACK_BUTTON_SCALE := 0.55
## Transparent padding of backButton.xml frames (frame 297x270, art 227x207 at frameX/Y -35/-31).
const BACK_ART_OFFSET := Vector2(35, 31)
const BACK_ART_SIZE := Vector2(227, 207)

func add_back_button(layer: Node = null) -> void:
	if not Save.use_touch():
		return
	back_button = FunkinSprite.new()
	back_button.load_sparrow("backButton")
	back_button.add_by_prefix("idle", "back", 24, false, [0])
	back_button.add_by_prefix("confirm", "back", 24, false)
	back_button.play("idle")
	back_button.scale = Vector2(BACK_BUTTON_SCALE, BACK_BUTTON_SCALE)
	# Bottom-right corner of the safe area: the visible art ends 12px from the edges, so it stays
	# clear of the story-menu difficulty selector (y 480..570) and other menu content.
	var art_end := (BACK_ART_OFFSET + BACK_ART_SIZE) * BACK_BUTTON_SCALE
	back_button.position = safe_rect().end - Vector2(12, 12) - art_end
	back_button.z_index = 50
	(layer if layer else self).add_child(back_button)

## Touch target: the visible art plus a 14px margin (~150x140 px at 720p).
func _back_button_rect() -> Rect2:
	var art := Rect2(back_button.position + BACK_ART_OFFSET * BACK_BUTTON_SCALE, BACK_ART_SIZE * BACK_BUTTON_SCALE)
	return art.grow(14)

func _back_button_hit(pos: Vector2) -> bool:
	if back_button == null or not back_button.visible:
		return false
	return _back_button_rect().has_point(pos)

# ---- virtuals
func on_up() -> void: pass
func on_down() -> void: pass
func on_left() -> void: pass
func on_right() -> void: pass
func on_accept() -> void: pass
func on_back() -> void: pass
func on_tap(_pos: Vector2) -> void: pass

func _unhandled_input(event: InputEvent) -> void:
	if input_locked:
		return
	if event.is_action_pressed("menu_up"): on_up()
	elif event.is_action_pressed("menu_down"): on_down()
	elif event.is_action_pressed("menu_left"): on_left()
	elif event.is_action_pressed("menu_right"): on_right()
	elif event.is_action_pressed("accept"): on_accept()
	elif event.is_action_pressed("back"): _do_back()
	elif event is InputEventScreenTouch:
		if event.index != 0:
			return
		if event.pressed:
			_touch_down = true
			_swiped = false
			_touch_start = event.position
			_touch_last = event.position
		else:
			_touch_down = false
			if not _swiped:
				if _back_button_hit(event.position):
					_do_back()
				else:
					on_tap(event.position)
	elif event is InputEventScreenDrag and _touch_down and event.index == 0:
		var d: Vector2 = event.position - _touch_last
		if absf(d.y) > SWIPE_DIST and absf(d.y) > absf(d.x):
			_swiped = true
			_touch_last = event.position
			if d.y > 0: on_up()
			else: on_down()
		elif absf(d.x) > SWIPE_DIST * 1.5:
			_swiped = true
			_touch_last = event.position
			if d.x > 0: on_left()
			else: on_right()

func _do_back() -> void:
	if back_button:
		back_button.play("confirm", true)
	on_back()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not input_locked:
		_do_back()

static func make_label(text: String, size := 32, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Paths.font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 3)
	return l

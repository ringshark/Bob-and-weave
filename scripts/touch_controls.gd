class_name TouchControls
extends Control
## Two-thumb controls for iPhone (hold the phone sideways).
##   Left thumb: put it down anywhere on the left side and drag to step and
##   circle. The stick follows your thumb if it drifts too far.
##   Right thumb: touch the right side to punch. The punch comes out the
##   moment your thumb touches. Inner half = jab (left hand), outer half =
##   cross (right hand). High = head, low = body.
##   Cover up: hold the COVER pad at the bottom middle.
## Distances are measured in millimetres so the stick feels the same on
## every phone.

signal punch(hand: int, target: int)
signal any_tap

const STICK_RADIUS_MM := 10.0   # drag this far for full walking speed
const DEAD_ZONE := 0.15         # tiny drags (as a share of the radius) don't move him
const MOVE_RIGHT_EDGE := 0.40   # left thumb area: left 40% of the screen
const PUNCH_LEFT_EDGE := 0.58   # punch area: right 42% of the screen
const COVER_PAD_MM := 9.0       # radius of the cover pad

var move := Vector2.ZERO        # x right, y forward
var cover := false
var seen_touch := false

var _left_id := -1
var _left_origin := Vector2.ZERO
var _left_pos := Vector2.ZERO
var _cover_ids := {}            # touches currently holding the cover pad
var _flashes := []              # [position, seconds left] for tap feedback
var _px_per_mm := 4.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_update_scale()
	seen_touch = DisplayServer.is_touchscreen_available()
	get_viewport().size_changed.connect(_update_scale)


func _update_scale() -> void:
	var view := get_viewport_rect().size
	if OS.has_feature("web_ios") or OS.has_feature("web_android") or OS.has_feature("mobile"):
		# Phone browsers don't report screen density reliably. A phone held
		# sideways is about 65 mm tall, which is close enough.
		_px_per_mm = minf(view.x, view.y) / 65.0
	else:
		var dpi := float(DisplayServer.screen_get_dpi())
		var win := Vector2(DisplayServer.window_get_size())
		var ratio := win.y / maxf(view.y, 1.0)
		_px_per_mm = maxf(dpi / 25.4 / maxf(ratio, 0.01), 1.0)


func _cover_pad_center() -> Vector2:
	var view := get_viewport_rect().size
	return Vector2(view.x * 0.5, view.y - COVER_PAD_MM * _px_per_mm * 1.4)


func _on_cover_pad(pos: Vector2) -> bool:
	# A little bigger than it's drawn, so a near miss still counts.
	return pos.distance_to(_cover_pad_center()) < COVER_PAD_MM * _px_per_mm * 1.3


func _input(event: InputEvent) -> void:
	var view := get_viewport_rect().size
	if event is InputEventScreenTouch:
		seen_touch = true
		var t := event as InputEventScreenTouch
		if t.pressed:
			any_tap.emit()
			if _on_cover_pad(t.position):
				_cover_ids[t.index] = true
			elif t.position.x < view.x * MOVE_RIGHT_EDGE and _left_id == -1:
				_left_id = t.index
				_left_origin = t.position
				_left_pos = t.position
			elif t.position.x >= view.x * PUNCH_LEFT_EDGE:
				# Punch straight away, on the touch itself, not on lift-off.
				var inner_outer_split := view.x * (PUNCH_LEFT_EDGE + 1.0) * 0.5
				var hand := Boxer.Hand.LEFT if t.position.x < inner_outer_split else Boxer.Hand.RIGHT
				var target := Boxer.Target.HEAD if t.position.y < view.y * 0.55 else Boxer.Target.BODY
				punch.emit(hand, target)
				_flashes.append([t.position, 0.18])
		else:
			if t.index == _left_id:
				_left_id = -1
				move = Vector2.ZERO
			_cover_ids.erase(t.index)
		cover = not _cover_ids.is_empty()
		queue_redraw()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _left_id:
			_left_pos = d.position
			var r := STICK_RADIUS_MM * _px_per_mm
			var off := _left_pos - _left_origin
			# Let the stick's centre follow a thumb that drifts past the edge,
			# so turning around never needs a long drag back.
			if off.length() > r:
				_left_origin = _left_pos - off.normalized() * r
				off = _left_pos - _left_origin
			var v := off / r
			var amount := v.length()
			if amount < DEAD_ZONE:
				v = Vector2.ZERO
			else:
				# Ramp smoothly up from the dead zone instead of jumping.
				v = v.normalized() * ((amount - DEAD_ZONE) / (1.0 - DEAD_ZONE))
			move = Vector2(v.x, -v.y)
			queue_redraw()


func _process(delta: float) -> void:
	if _flashes.is_empty():
		return
	var dt := delta / maxf(Engine.time_scale, 0.0001)
	for f in _flashes:
		f[1] -= dt
	_flashes = _flashes.filter(func(f): return f[1] > 0.0)
	queue_redraw()


func _draw() -> void:
	if not seen_touch:
		return
	var view := get_viewport_rect().size
	var faint := Color(1, 1, 1, 0.10)
	var text := Color(1, 1, 1, 0.28)
	var font := get_theme_default_font()
	# Punch area guides, kept to the edges so the middle stays clear.
	var split := view.x * (PUNCH_LEFT_EDGE + 1.0) * 0.5
	draw_line(Vector2(split, view.y * 0.66), Vector2(split, view.y * 0.98), faint, 2.0)
	draw_line(Vector2(view.x * 0.92, view.y * 0.55), Vector2(view.x, view.y * 0.55), faint, 2.0)
	draw_string(font, Vector2(view.x * (PUNCH_LEFT_EDGE + 0.02), view.y * 0.95), "JAB", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, text)
	draw_string(font, Vector2(view.x * 0.89, view.y * 0.95), "CROSS", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, text)
	draw_string(font, Vector2(view.x * 0.93, view.y * 0.52), "HEAD", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, text)
	draw_string(font, Vector2(view.x * 0.93, view.y * 0.60), "BODY", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, text)
	# Cover pad.
	var pad := _cover_pad_center()
	var pr := COVER_PAD_MM * _px_per_mm
	draw_circle(pad, pr, Color(1, 1, 1, 0.3 if cover else 0.12))
	draw_arc(pad, pr, 0, TAU, 40, Color(1, 1, 1, 0.5), 3.0)
	draw_string(font, pad + Vector2(-pr, 7), "COVER", HORIZONTAL_ALIGNMENT_CENTER, pr * 2.0, 18, Color(1, 1, 1, 0.55))
	# A quick ring where a punch tap landed, so you know it registered.
	for f in _flashes:
		var a: float = f[1] / 0.18
		draw_arc(f[0], lerpf(70.0, 40.0, a), 0, TAU, 32, Color(1, 0.9, 0.5, 0.6 * a), 4.0)
	# Left stick, drawn where the thumb is.
	if _left_id != -1:
		var r := STICK_RADIUS_MM * _px_per_mm
		draw_arc(_left_origin, r, 0, TAU, 40, Color(1, 1, 1, 0.25), 3.0)
		var knob := _left_origin + (_left_pos - _left_origin).limit_length(r)
		draw_circle(knob, r * 0.35, Color(1, 1, 1, 0.25))
	else:
		draw_string(font, Vector2(view.x * 0.03, view.y * 0.95), "MOVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, text)

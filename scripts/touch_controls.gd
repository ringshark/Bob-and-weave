class_name TouchControls
extends Control
## Two-thumb controls for iPhone (hold the phone sideways).
##   Left thumb: put it down anywhere on the left side and drag to step and
##   circle. The stick follows your thumb if it drifts too far.
##   Right thumb: works like Fight Night Champion's right stick. Put it down
##   anywhere on the right side and flick: up = jab or cross, sideways = hook,
##   down = uppercut. Flick toward the left for the left hand, right for the
##   right hand. Lift off or slide back to throw the next one. A plain tap is
##   a jab. Start the flick high for the head, low for the body.
##   Cover up: hold the COVER pad in the bottom right corner. While it is
##   held, the left thumb leans him instead of walking.
## Distances are measured in millimetres so the stick feels the same on
## every phone.

signal punch(hand: int, target: int, kind: int)
signal any_tap
signal redirect(hand: int, target: int)     # change where that punch is going (see button_controls.gd)
signal slip(dir: Vector2)

const STICK_RADIUS_MM := 10.0   # drag this far for full walking speed
const DEAD_ZONE := 0.15         # tiny drags (as a share of the radius) don't move him
const MOVE_RIGHT_EDGE := 0.40   # left thumb area: left 40% of the screen
const PUNCH_LEFT_EDGE := 0.58   # punch area: right 42% of the screen
const FLICK_MM := 3.5           # the punch fires as soon as the thumb has moved this far
const SHORT_FLICK_MM := 1.5     # a shorter flick still counts when the thumb lifts
const TURN_MM := 2.0            # pulling back this far counts as winding up for the next flick
const REST_TIME := 0.12         # a thumb held still this long becomes the new centre
const BODY_LINE := 0.5          # halfway up the screen: flicks starting below this go to the body
const PUNCH_NAMES := [["JAB", "CROSS"], ["LEFT HOOK", "RIGHT HOOK"], ["LEFT UPPERCUT", "RIGHT UPPERCUT"]]
const COVER_PAD_MM := 9.0       # radius of the cover pad

var move := Vector2.ZERO        # x right, y forward
var cover := false
var seen_touch := false

var _left_id := -1
var _left_origin := Vector2.ZERO
var _left_pos := Vector2.ZERO
var _cover_ids := {}            # touches currently holding the cover pad
var _sticks := {}               # right-side touches: id -> {origin, pos, ready, still_at, still}
var _flashes := []              # [position, seconds left, punch name] for feedback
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
	return view - Vector2(1.7, 1.4) * COVER_PAD_MM * _px_per_mm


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
				_sticks[t.index] = {"origin": t.position, "pos": t.position, "ready": true,
					"start": t.position, "far": 0.0, "near": INF, "turn": t.position,
					"fired": false, "still_at": t.position, "still": 0.0}
		else:
			if t.index == _left_id:
				_left_id = -1
				move = Vector2.ZERO
			_cover_ids.erase(t.index)
			if _sticks.has(t.index):
				var st: Dictionary = _sticks[t.index]
				_sticks.erase(t.index)
				var off: Vector2 = t.position - st.origin
				if st.ready and off.length() > SHORT_FLICK_MM * _px_per_mm:
					_flick(st.start, off)
				elif not st.fired and not t.canceled:
					_flick(st.start, Vector2(-1, -1))   # a plain tap is a jab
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
		elif _sticks.has(d.index):
			var st: Dictionary = _sticks[d.index]
			st.pos = d.position
			var off: Vector2 = d.position - st.origin
			var full := FLICK_MM * _px_per_mm
			if st.ready and off.length() >= full:
				_flick(st.start, off)
				_spent(st, off.length())
			elif not st.ready and off.length() < full * 0.6:
				st.ready = true
			elif not st.ready:
				_check_turn(st, off.length(), full)
			queue_redraw()


## This flick has been used up; wait for the thumb to come back.
func _spent(st: Dictionary, distance: float) -> void:
	st.ready = false
	st.fired = true
	st.far = distance
	st.near = INF


## In a fast combination the thumb rarely gets all the way back to the middle.
## If it pulls back and then clearly heads out again, that's the next flick,
## measured from where it turned round.
func _check_turn(st: Dictionary, distance: float, full: float) -> void:
	st.far = maxf(st.far, distance)
	if st.far - distance >= TURN_MM * _px_per_mm and distance < st.near:
		st.near = distance
		st.turn = st.pos
	elif st.near < INF and distance > st.near and st.pos.distance_to(st.turn) >= full * 1.2:
		var off: Vector2 = st.pos - st.turn
		st.origin = st.turn
		_flick(st.start, off)
		_spent(st, off.length())


func _flick(origin: Vector2, off: Vector2) -> void:
	var p := PlayerController.stick_punch(Vector2(off.x, -off.y))
	var target := Boxer.Target.HEAD if origin.y < get_viewport_rect().size.y * BODY_LINE else Boxer.Target.BODY
	punch.emit(p[0], target, p[1])
	_flashes.append([origin, 0.35, PUNCH_NAMES[p[1]][p[0]]])


## A thumb that stops away from the centre makes that spot the new centre, so
## he can keep flicking without lifting or sliding back exactly.
func _update_resting_thumbs(dt: float) -> void:
	for st: Dictionary in _sticks.values():
		if st.pos.distance_to(st.still_at) > 1.0 * _px_per_mm:
			st.still_at = st.pos
			st.still = 0.0
			continue
		st.still += dt
		if st.still >= REST_TIME and not st.ready:
			st.origin = st.pos
			st.start = st.pos
			st.ready = true
			queue_redraw()


func _process(delta: float) -> void:
	var dt := delta / maxf(Engine.time_scale, 0.0001)
	_update_resting_thumbs(dt)
	if _flashes.is_empty():
		return
	for f in _flashes:
		f[1] -= dt
	_flashes = _flashes.filter(func(f): return f[1] > 0.0)
	queue_redraw()


## Words and rings get a dark edge so they show up on the white canvas too.
func _word(at: Vector2, text: String, align: HorizontalAlignment, width: float, size_px: int, col: Color) -> void:
	var font := get_theme_default_font()
	draw_string_outline(font, at, text, align, width, size_px, 6, Color(0, 0, 0, col.a * 0.8))
	draw_string(font, at, text, align, width, size_px, col)


func _ring(at: Vector2, r: float, col: Color, width: float) -> void:
	draw_arc(at, r, 0, TAU, 40, Color(0, 0, 0, col.a * 0.6), width + 4.0)
	draw_arc(at, r, 0, TAU, 40, col, width)


func _draw() -> void:
	if not seen_touch:
		return
	var view := get_viewport_rect().size
	var faint := Color(1, 1, 1, 0.35)
	var text := Color(1, 1, 1, 0.65)
	# Punch guide: which way to flick. Below the line goes to the body.
	draw_line(Vector2(view.x * 0.90, view.y * BODY_LINE), Vector2(view.x, view.y * BODY_LINE), faint, 2.0)
	_word(Vector2(view.x * 0.91, view.y * BODY_LINE - 8), "HEAD", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, text)
	_word(Vector2(view.x * 0.91, view.y * BODY_LINE + 22), "BODY", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, text)
	var ring := STICK_RADIUS_MM * _px_per_mm * 0.6
	if _sticks.is_empty():
		var c := Vector2(view.x * 0.79, view.y * 0.375)
		_ring(c, ring, faint, 3.0)
		for g in [["JAB", -1, -1], ["CROSS", 1, -1], ["HOOK", -1, 0], ["HOOK", 1, 0], ["UPPER", -1, 1], ["UPPER", 1, 1]]:
			var at := c + Vector2(g[1] * (ring + 42.0) * (1.0 if g[2] == 0 else 0.72), g[2] * (ring * 0.8 + 8.0) + 7.0)
			_word(at - Vector2(50, 0), g[0], HORIZONTAL_ALIGNMENT_CENTER, 100, 18, text)
	for st: Dictionary in _sticks.values():
		_ring(st.origin, ring, Color(1, 1, 1, 0.25), 3.0)
		draw_circle(st.origin + (st.pos - st.origin).limit_length(ring), ring * 0.4, Color(0, 0, 0, 0.35))
	# Cover pad.
	var pad := _cover_pad_center()
	var pr := COVER_PAD_MM * _px_per_mm
	draw_circle(pad, pr, Color(0, 0, 0, 0.45 if cover else 0.2))
	_ring(pad, pr, Color(1, 1, 1, 0.5), 3.0)
	_word(pad + Vector2(-pr, 7), "COVER", HORIZONTAL_ALIGNMENT_CENTER, pr * 2.0, 18, Color(1, 1, 1, 0.55))
	_draw_flashes(ring)
	_draw_left_stick("LEAN" if cover else "MOVE")


## The punch you threw, named for a moment so you know it registered.
func _draw_flashes(ring: float) -> void:
	for f in _flashes:
		var a: float = f[1] / 0.35
		_ring(f[0], lerpf(70.0, 40.0, a), Color(1, 0.9, 0.5, 0.6 * a), 4.0)
		_word(f[0] + Vector2(-110, -ring - 16), f[2], HORIZONTAL_ALIGNMENT_CENTER, 220, 22, Color(1, 0.9, 0.5, a))

## Left stick, drawn where the thumb is.
func _draw_left_stick(label: String) -> void:
	var view := get_viewport_rect().size
	if _left_id != -1:
		var r := STICK_RADIUS_MM * _px_per_mm
		_ring(_left_origin, r, Color(1, 1, 1, 0.25), 3.0)
		var knob := _left_origin + (_left_pos - _left_origin).limit_length(r)
		draw_circle(knob, r * 0.35, Color(0, 0, 0, 0.35))
	else:
		_word(Vector2(view.x * 0.03, view.y * 0.95), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 1, 0.65))

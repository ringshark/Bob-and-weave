class_name ButtonControls
extends TouchControls
## The button layout for iPhone, used in the animated test mode.
##   Right thumb: tap JAB or CROSS and the punch starts that instant. Swipe
##   down straight after touching and the same punch goes to the body.
##   Hold BLOCK to cover up; slide from BLOCK onto a punch to counter.
##   Left thumb: drag to move, as in TouchControls. Flick it and let go to slip
##   that way: left, right, up = duck, down = lean back.

# Where each button sits, in millimetres from the bottom right corner, and how big.
const PADS := {
	"jab": [Vector2(37, 24), 9.5],
	"cross": [Vector2(15, 33), 9.5],
	"block": [Vector2(18, 11), 8.5],
}
const LABEL := {"jab": "JAB", "cross": "CROSS", "block": "BLOCK"}
const REACH := 1.35             # a near miss this much bigger than the button still counts
const SWIPE_MM := 2.5           # swipe down this far ...
const SWIPE_TIME := 0.2         # ... this soon after touching, for the body
const SLIP_MM := 3.5            # the left thumb moved this far ...
const SLIP_TIME := 0.15         # ... in the last moment before it let go

var _held := {}                 # touch -> {pad, start, age}
var _lit := {}                  # pad -> seconds left glowing
var _trail := []                # where the left thumb has just been: [time, place]
var _time := 0.0


func pad_center(pad: String) -> Vector2:
	return get_viewport_rect().size - PADS[pad][0] * _px_per_mm


## The button under this spot, or "" if it isn't on one.
func _pad_at(pos: Vector2) -> String:
	var best := ""
	var nearest := REACH
	for pad in PADS:
		var d: float = pos.distance_to(pad_center(pad)) / (PADS[pad][1] * _px_per_mm)
		if d < nearest:
			nearest = d
			best = pad
	return best


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and t.position.x >= get_viewport_rect().size.x * MOVE_RIGHT_EDGE:
			seen_touch = true
			any_tap.emit()
			_press(t.index, t.position)
			queue_redraw()
			return
		if t.pressed:
			if _left_id == -1:
				_trail = [[_time, t.position]]
		elif _held.has(t.index):
			_held.erase(t.index)
			_cover_ids.erase(t.index)
		elif t.index == _left_id and not t.canceled:
			_check_slip(t.position)
		super(event)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if _held.has(d.index):
			_drag_button(d)
			return
		if d.index == _left_id:
			_trail.append([_time, d.position])
		super(event)


func _press(id: int, pos: Vector2) -> void:
	var pad := _pad_at(pos)
	if pad == "":
		return
	_held[id] = {"pad": pad, "start": pos, "age": 0.0, "body": false}
	_lit[pad] = 0.2
	if pad == "block":
		_cover_ids[id] = true
	else:
		_cover_ids.erase(id)
		punch.emit(_hand(pad), Boxer.Target.HEAD, Boxer.Punch.STRAIGHT)
	cover = not _cover_ids.is_empty()


func _drag_button(d: InputEventScreenDrag) -> void:
	var h: Dictionary = _held[d.index]
	if h.pad == "block":
		var onto := _pad_at(d.position)
		if onto != "" and onto != "block":
			_press(d.index, d.position)
			queue_redraw()
		return
	var off: Vector2 = d.position - h.start
	if not h.body and h.age < SWIPE_TIME and off.y > SWIPE_MM * _px_per_mm and off.y > absf(off.x):
		h.body = true
		redirect.emit(_hand(h.pad), Boxer.Target.BODY)
		_flashes.append([pad_center(h.pad), 0.35, "BODY"])


func _hand(pad: String) -> int:
	return Boxer.Hand.LEFT if pad == "jab" else Boxer.Hand.RIGHT


## A quick flick that leaves the glass is a slip. A slow drag, or a thumb that
## stops before lifting, is just walking.
func _check_slip(pos: Vector2) -> void:
	var from := pos
	for p in _trail:
		if _time - p[0] <= SLIP_TIME:
			from = p[1]
			break
	var off := pos - from
	if off.length() < SLIP_MM * _px_per_mm:
		return
	# Snap to the nearest of left, right, duck and back.
	var dir := Vector2(signf(off.x), 0) if absf(off.x) > absf(off.y) else Vector2(0, -signf(off.y))
	slip.emit(dir)
	_flashes.append([_left_origin, 0.35, "SLIP" if dir.x != 0.0 else ("DUCK" if dir.y > 0.0 else "LEAN BACK")])


func _process(delta: float) -> void:
	var dt := delta / maxf(Engine.time_scale, 0.0001)
	_time += dt
	while _trail.size() > 1 and _time - _trail[0][0] > SLIP_TIME:
		_trail.pop_front()
	for h in _held.values():
		h.age += dt
	for pad in _lit.keys():
		_lit[pad] -= dt
		if _lit[pad] <= 0.0:
			_lit.erase(pad)
		queue_redraw()
	super(delta)


func _draw() -> void:
	if not seen_touch:
		return
	for pad in PADS:
		var at := pad_center(pad)
		var r: float = PADS[pad][1] * _px_per_mm
		var down: bool = _lit.has(pad) or _held.values().any(func(h): return h.pad == pad)
		draw_circle(at, r, Color(1, 0.85, 0.4, 0.45) if down else Color(0, 0, 0, 0.28))
		_ring(at, r, Color(1, 1, 1, 0.6), 3.0)
		_word(at + Vector2(-r, 8), LABEL[pad], HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 24, Color(1, 1, 1, 0.85))
		if pad != "block":
			_word(at + Vector2(-r, 34), "swipe: body", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 15, Color(1, 1, 1, 0.55))
	_draw_flashes(60.0)
	_draw_left_stick("LEAN" if cover else "MOVE  (flick: slip)")

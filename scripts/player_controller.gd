class_name PlayerController
extends Node
## Turns your keyboard or thumbs into what your boxer wants to do.
##
## Keyboard (for testing on your PC):
##   W A S D or arrow keys: step in, out and circle
##   J: jab   K: cross   U / I: left / right hook   N / M: left / right uppercut
##   hold Shift with a punch: to the body      hold Space: cover up
##   while covering, the move keys (or stick) lean instead of walking
## Game controller, laid out like Fight Night Champion:
##   left stick: move      right stick: flick to punch (see stick_punch below)
##   left trigger: punch to the body      right trigger: block
##   X / Y / A / B: jab / cross / left hook / right hook
## iPhone: see touch_controls.gd

var boxer: Boxer
var touch: TouchControls

const FLICK_ON := 0.6           # how far the right stick must be pushed to punch
const FLICK_OFF := 0.35         # and how far back it must come before the next one

var _stick_ready := true
var _held_cover := false
var _since_throw := 9.0
var _queue := []                # flicks waiting their turn, oldest first: [hand, target, kind, age]

var _slip_dir := Vector2.ZERO
var _slip_left := 0.0           # seconds of this slip still to go
var _slip_wait := 0.0           # gives up if he can't slip this soon

const SLIP_TIME := 0.36         # how long one flick of the left thumb leans him

const QUEUE_SIZE := 3           # how many flicks he remembers while busy
const BEAT := 0.12              # shortest time between two punches of a combination
const QUEUE_TIME := 0.7         # and for how many seconds


func setup(b: Boxer, t: TouchControls) -> void:
	boxer = b
	touch = t
	touch.punch.connect(_queue_punch)
	touch.any_tap.connect(_on_any_tap)
	touch.redirect.connect(_redirect)
	touch.slip.connect(_start_slip)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		var target := Boxer.Target.BODY if k.shift_pressed else Boxer.Target.HEAD
		match k.physical_keycode:
			KEY_J:
				_queue_punch(Boxer.Hand.LEFT, target, Boxer.Punch.STRAIGHT)
			KEY_K:
				_queue_punch(Boxer.Hand.RIGHT, target, Boxer.Punch.STRAIGHT)
			KEY_U:
				_queue_punch(Boxer.Hand.LEFT, target, Boxer.Punch.HOOK)
			KEY_I:
				_queue_punch(Boxer.Hand.RIGHT, target, Boxer.Punch.HOOK)
			KEY_N:
				_queue_punch(Boxer.Hand.LEFT, target, Boxer.Punch.UPPERCUT)
			KEY_M:
				_queue_punch(Boxer.Hand.RIGHT, target, Boxer.Punch.UPPERCUT)
		_on_any_tap()
	elif event is InputEventJoypadButton and event.pressed:
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_X:
				_queue_punch(Boxer.Hand.LEFT, _pad_target(), Boxer.Punch.STRAIGHT)
			JOY_BUTTON_Y:
				_queue_punch(Boxer.Hand.RIGHT, _pad_target(), Boxer.Punch.STRAIGHT)
			JOY_BUTTON_A:
				_queue_punch(Boxer.Hand.LEFT, _pad_target(), Boxer.Punch.HOOK)
			JOY_BUTTON_B:
				_queue_punch(Boxer.Hand.RIGHT, _pad_target(), Boxer.Punch.HOOK)
		_on_any_tap()


## Which punch a flick means, as [hand, kind]. `dir` is x right, y up.
## Up = straight, sideways = hook, down = uppercut; the left half throws the
## left hand and the right half the right hand, as in Fight Night Champion.
static func stick_punch(dir: Vector2) -> Array:
	var hand := Boxer.Hand.LEFT if dir.x <= 0.0 else Boxer.Hand.RIGHT
	var up := rad_to_deg(atan2(dir.y, absf(dir.x)))
	var kind := Boxer.Punch.HOOK
	if up > 25.0:
		kind = Boxer.Punch.STRAIGHT
	elif up < -25.0:
		kind = Boxer.Punch.UPPERCUT
	return [hand, kind]


func _pad_target() -> int:
	return Boxer.Target.BODY if Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT) > 0.4 else Boxer.Target.HEAD


func _read_pad_flick() -> void:
	var s := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), -Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if _stick_ready and s.length() > FLICK_ON:
		_stick_ready = false
		var p := stick_punch(s)
		_queue_punch(p[0], _pad_target(), p[1])
		_on_any_tap()
	elif s.length() < FLICK_OFF:
		_stick_ready = true


func _on_any_tap() -> void:
	if boxer and boxer.is_down:
		boxer.help_get_up()


func _queue_punch(hand: int, target: int, kind: int) -> void:
	if boxer == null:
		return
	if _queue.size() < QUEUE_SIZE:
		_queue.append([hand, target, kind, 0.0])
	_throw_next()


## The thumb swiped down just after touching: send that punch to the body.
func _redirect(hand: int, target: int) -> void:
	for i in range(_queue.size() - 1, -1, -1):
		if _queue[i][0] == hand:
			_queue[i][1] = target
			return
	if boxer is ArcadeBoxer:
		(boxer as ArcadeBoxer).redirect(hand, target)


func _start_slip(dir: Vector2) -> void:
	_slip_dir = dir
	_slip_left = SLIP_TIME
	_slip_wait = 0.35


## Combinations: flicks come out in the order you made them, each one starting
## as the punch before it lands, so one flows into the next.
func _throw_next() -> void:
	if _queue.is_empty() or boxer.is_mid_punch() or _since_throw < BEAT:
		return
	var p: Array = _queue[0]
	if boxer.throw_punch(p[0], p[1], p[2]):
		_queue.pop_front()
		_since_throw = 0.0
		_slip_left = 0.0            # countering ends the slip


func _physics_process(delta: float) -> void:
	if boxer == null:
		return
	var key_move := Vector2(
		_axis(KEY_D, KEY_RIGHT) - _axis(KEY_A, KEY_LEFT),
		_axis(KEY_W, KEY_UP) - _axis(KEY_S, KEY_DOWN))
	_read_pad_flick()
	var pad_move := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), -Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	var m := key_move if key_move != Vector2.ZERO else touch.move
	if m == Vector2.ZERO and pad_move.length() > 0.2:
		m = pad_move
	var was_covering := _held_cover
	boxer.cover_input = Input.is_physical_key_pressed(KEY_SPACE) or touch.cover or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > 0.4
	# Holding cover turns the move stick into a lean stick, like Fight Night.
	m = m.limit_length(1.0)
	boxer.move_input = Vector2.ZERO if boxer.cover_input else m
	boxer.lean_input = m if boxer.cover_input else Vector2.ZERO
	if _slip_left > 0.0:
		boxer.cover_input = true
		boxer.move_input = Vector2.ZERO
		boxer.lean_input = _slip_dir
		if boxer.is_covering:
			_slip_left -= delta
		else:
			_slip_wait -= delta     # his hands are still on the way home
			if _slip_wait <= 0.0:
				_slip_left = 0.0
	# Reaching for COVER calls off whatever was still to come.
	_held_cover = boxer.cover_input and _slip_left <= 0.0
	if (_held_cover and not was_covering) or boxer.is_down or not boxer.controls_enabled:
		_queue.clear()
	_since_throw += delta
	for p in _queue:
		p[3] += delta
	_queue = _queue.filter(func(p): return p[3] < QUEUE_TIME)
	_throw_next()


func _axis(a: Key, b: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b) else 0.0

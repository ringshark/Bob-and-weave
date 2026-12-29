class_name PlayerController
extends Node
## Turns your keyboard or thumbs into what your boxer wants to do.
##
## Keyboard (for testing on your PC):
##   W A S D or arrow keys: step in, out and circle
##   J: jab        K: cross        hold Shift with J or K: to the body
##   hold Space: cover up
## iPhone: see touch_controls.gd

var boxer: Boxer
var touch: TouchControls

var _buffer := []               # punches pressed while the hand was busy
var _buffer_age := 0.0


func setup(b: Boxer, t: TouchControls) -> void:
	boxer = b
	touch = t
	touch.punch.connect(_queue_punch)
	touch.any_tap.connect(_on_any_tap)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		var target := Boxer.Target.BODY if k.shift_pressed else Boxer.Target.HEAD
		match k.physical_keycode:
			KEY_J:
				_queue_punch(Boxer.Hand.LEFT, target)
			KEY_K:
				_queue_punch(Boxer.Hand.RIGHT, target)
		_on_any_tap()


func _on_any_tap() -> void:
	if boxer and boxer.is_down:
		boxer.help_get_up()


func _queue_punch(hand: int, target: int) -> void:
	if boxer == null:
		return
	if not boxer.throw_punch(hand, target):
		_buffer = [hand, target]
		_buffer_age = 0.0


func _physics_process(delta: float) -> void:
	if boxer == null:
		return
	var key_move := Vector2(
		_axis(KEY_D, KEY_RIGHT) - _axis(KEY_A, KEY_LEFT),
		_axis(KEY_W, KEY_UP) - _axis(KEY_S, KEY_DOWN))
	var m := key_move if key_move != Vector2.ZERO else touch.move
	boxer.move_input = m.limit_length(1.0)
	boxer.cover_input = Input.is_physical_key_pressed(KEY_SPACE) or touch.cover
	# A punch pressed a moment too early still comes out (input buffering).
	if not _buffer.is_empty():
		_buffer_age += delta
		if boxer.throw_punch(_buffer[0], _buffer[1]) or _buffer_age > 0.18:
			_buffer = []


func _axis(a: Key, b: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b) else 0.0

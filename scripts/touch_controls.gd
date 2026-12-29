class_name TouchControls
extends Control
## Two-thumb controls for iPhone.
##   Left thumb: drag anywhere on the left side to step and circle.
##   Right thumb: tap the right side to punch. Tap the inner half for a jab
##   (left hand), the outer half for a cross (right hand). Tap high for the
##   head, low for the body. Hold your right thumb still to cover up.
## Taps are told apart from holds by how far and how long the finger moved,
## measured in millimetres so it feels the same on every phone.

signal punch(hand: int, target: int)
signal any_tap

const HOLD_TIME := 0.2          # seconds a right-thumb touch must stay down to cover up
const TAP_MOVE_MM := 7.0        # a touch that moves further than this isn't a tap
const STICK_RADIUS_MM := 11.0   # drag this far for full walking speed

var move := Vector2.ZERO        # x right, y forward
var cover := false
var seen_touch := false

var _left_id := -1
var _left_origin := Vector2.ZERO
var _left_pos := Vector2.ZERO
var _right := {}                # touch index -> {start, pos, time, moved}
var _px_per_mm := 4.0
var _clock := 0.0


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


func _input(event: InputEvent) -> void:
	var view := get_viewport_rect().size
	if event is InputEventScreenTouch:
		seen_touch = true
		var t := event as InputEventScreenTouch
		if t.pressed:
			any_tap.emit()
			if t.position.x < view.x * 0.42 and _left_id == -1:
				_left_id = t.index
				_left_origin = t.position
				_left_pos = t.position
			elif t.position.x >= view.x * 0.5:
				_right[t.index] = {"start": t.position, "pos": t.position, "time": _clock, "moved": 0.0, "held": false}
		else:
			if t.index == _left_id:
				_left_id = -1
				move = Vector2.ZERO
			elif _right.has(t.index):
				var r: Dictionary = _right[t.index]
				var dur: float = _clock - r.time
				if not r.held and dur < 0.35 and r.moved < TAP_MOVE_MM:
					_emit_punch(r.start, view)
				_right.erase(t.index)
		queue_redraw()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _left_id:
			_left_pos = d.position
			var v := (_left_pos - _left_origin) / (STICK_RADIUS_MM * _px_per_mm)
			v = v.limit_length(1.0)
			if v.length() < 0.12:
				v = Vector2.ZERO
			move = Vector2(v.x, -v.y)
			queue_redraw()
		elif _right.has(d.index):
			var r: Dictionary = _right[d.index]
			r.pos = d.position
			r.moved = maxf(r.moved, (d.position - r.start).length() / _px_per_mm)


func _emit_punch(pos: Vector2, view: Vector2) -> void:
	var hand := Boxer.Hand.LEFT if pos.x < view.x * 0.75 else Boxer.Hand.RIGHT
	var target := Boxer.Target.HEAD if pos.y < view.y * 0.55 else Boxer.Target.BODY
	punch.emit(hand, target)


func _process(delta: float) -> void:
	_clock += delta / maxf(Engine.time_scale, 0.0001)
	var covering := false
	for r in _right.values():
		if _clock - r.time >= HOLD_TIME and r.moved < TAP_MOVE_MM:
			r.held = true
		if r.held:
			covering = true
	if covering != cover:
		cover = covering
		queue_redraw()


func _draw() -> void:
	if not seen_touch:
		return
	var view := get_viewport_rect().size
	var faint := Color(1, 1, 1, 0.10)
	var text := Color(1, 1, 1, 0.28)
	var font := get_theme_default_font()
	# Right zone guides, kept to the edges so the middle stays clear.
	var x_mid := view.x * 0.75
	draw_line(Vector2(x_mid, view.y * 0.62), Vector2(x_mid, view.y * 0.98), faint, 2.0)
	draw_line(Vector2(view.x * 0.52, view.y * 0.55), Vector2(view.x * 0.6, view.y * 0.55), faint, 2.0)
	draw_line(Vector2(view.x * 0.92, view.y * 0.55), Vector2(view.x, view.y * 0.55), faint, 2.0)
	draw_string(font, Vector2(view.x * 0.53, view.y * 0.95), "JAB", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, text)
	draw_string(font, Vector2(view.x * 0.90, view.y * 0.95), "CROSS", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, text)
	draw_string(font, Vector2(view.x * 0.93, view.y * 0.52), "HEAD", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, text)
	draw_string(font, Vector2(view.x * 0.93, view.y * 0.60), "BODY", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, text)
	if cover:
		draw_string(font, Vector2(view.x * 0.53, view.y * 0.12), "COVERING UP", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, 0.5))
	# Left stick, drawn where the thumb went down.
	if _left_id != -1:
		var r := STICK_RADIUS_MM * _px_per_mm
		draw_arc(_left_origin, r, 0, TAU, 40, Color(1, 1, 1, 0.25), 3.0)
		var knob := _left_origin + (_left_pos - _left_origin).limit_length(r)
		draw_circle(knob, r * 0.35, Color(1, 1, 1, 0.25))
	else:
		draw_string(font, Vector2(view.x * 0.03, view.y * 0.95), "MOVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, text)

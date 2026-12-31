class_name AiBoxer
extends Node
## A simple computer boxer: it steps into range, jabs, throws the odd cross,
## covers up when you punch (sometimes) and when it's hurt.

var boxer: Boxer
var foe: Node3D
var skill := 0.5                # 0 = easy, 1 = hard
var jab_share := 0.65           # how often a punch is a jab rather than a cross
var body_share := 0.25          # how often he goes to the body
var power_share := 0.25         # how often a right hand (or follow-up) is a hook or uppercut
var work_rate := 1.0            # higher = punches more often

var _punch_timer := 1.0
var _cover_timer := 0.0
var _retreat_timer := 0.0
var _combo := []                # [delay, hand, target, kind]
var _seen_foe_punches := 0
var _react_delay := -1.0
var _circle_dir := 1.0
var _circle_timer := 2.0
var _t := 0.0


func setup(b: Boxer, f: Node3D, s: float) -> void:
	boxer = b
	foe = f
	skill = s
	_t = randf() * 10.0


func _physics_process(delta: float) -> void:
	if boxer == null or foe == null:
		return
	_t += delta
	if not boxer.controls_enabled or boxer.is_down:
		boxer.move_input = Vector2.ZERO
		boxer.cover_input = false
		return

	var fc: Vector3 = foe.get_center()
	var dist := Vector2(fc.x - boxer.get_center().x, fc.z - boxer.get_center().z).length()
	var hurt := boxer.daze > 35.0
	var tired := boxer.stamina < 25.0

	# React to the opponent starting a punch.
	if foe is Boxer:
		var fb := foe as Boxer
		if fb.punches_thrown != _seen_foe_punches:
			_seen_foe_punches = fb.punches_thrown
			var chance := 0.2 + 0.35 * skill + (0.25 if hurt else 0.0)
			if randf() < chance and dist < 1.35 + boxer.extra_reach:
				_react_delay = randf_range(0.03, 0.12) * (1.4 - skill)
	if _react_delay >= 0.0:
		_react_delay -= delta
		if _react_delay < 0.0:
			_cover_timer = randf_range(0.35, 0.7)

	if hurt and _retreat_timer <= 0.0 and randf() < delta * 1.5:
		_retreat_timer = randf_range(0.8, 1.6)
		_cover_timer = maxf(_cover_timer, _retreat_timer)

	_cover_timer -= delta
	_retreat_timer -= delta
	boxer.cover_input = _cover_timer > 0.0

	# Footwork: hold a distance just inside jab range and circle a little.
	var ideal := (1.02 if not tired else 1.25) + boxer.extra_reach
	var mv := Vector2.ZERO
	mv.y = clampf((dist - ideal) * 3.0, -1.0, 1.0)
	_circle_timer -= delta
	if _circle_timer <= 0.0:
		_circle_timer = randf_range(1.5, 3.5)
		_circle_dir = -_circle_dir if randf() < 0.6 else _circle_dir
	mv.x = _circle_dir * 0.35
	if _retreat_timer > 0.0:
		mv = Vector2(_circle_dir * 0.6, -0.9)
	boxer.move_input = mv

	# Punching.
	if not _combo.is_empty():
		_combo[0] -= delta
		if _combo[0] <= 0.0 and not (boxer is ArcadeBoxer and boxer.is_mid_punch()):
			boxer.throw_punch(_combo[1], _combo[2], _combo[3])
			_combo = []
		return
	_punch_timer -= delta
	if _punch_timer <= 0.0 and dist < 1.2 + boxer.extra_reach and _cover_timer <= 0.0:
		var target := Boxer.Target.BODY if randf() < body_share else Boxer.Target.HEAD
		if randf() < jab_share:
			boxer.throw_punch(Boxer.Hand.LEFT, target)
			if randf() < 0.3 + 0.2 * skill:
				_combo = [0.2, Boxer.Hand.RIGHT, Boxer.Target.HEAD, _pick_kind()]
		else:
			var kind := _pick_kind()
			# Straight power punches are always the right; hooks can be either.
			var hand := Boxer.Hand.LEFT if kind != Boxer.Punch.STRAIGHT and randf() < 0.5 else Boxer.Hand.RIGHT
			boxer.throw_punch(hand, target, kind)
		_punch_timer = randf_range(0.5, 1.4) / (0.6 + skill) / work_rate
		if tired:
			_punch_timer *= 2.0


func _pick_kind() -> int:
	if randf() >= power_share:
		return Boxer.Punch.STRAIGHT
	return Boxer.Punch.HOOK if randf() < 0.65 else Boxer.Punch.UPPERCUT

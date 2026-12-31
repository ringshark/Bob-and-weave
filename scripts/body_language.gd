class_name BodyLanguage
extends RefCounted
## How a boxer carries himself: his rhythm between punches, how his hips and
## shoulders wind up and turn over in each punch, and how he reels when hit.
##
## Like the character model, this is only for show. It works out how far the
## body you see should differ from the plain physics body. Where the gloves
## meet the other man is worked out in boxer_skin.gd.
##
## Angles are degrees: x = pitch (minus = forward), y = turn (plus = to his
## left), z = tilt (plus = to his left). Offsets are metres: x = right,
## y = up, z = back. Punches are written for the RIGHT hand and mirrored for
## the left (the jab has its own entry).

# How he stands: side-on, left shoulder leading, hunched, chin down.
const STAND := {
	"hips": Vector3(-4, -24, 0), "chest": Vector3(-9, -26, 0), "head": Vector3(-5, -6, 0),
	"shift": Vector3(0, -0.03, 0.0),
	"toes": Vector2.ZERO, "heels": Vector2.ZERO, "step": Vector3.ZERO,
}

# What the body adds in each stage of a punch.
const PUNCHES := {
	# Jab: a long, quick poke behind a small step in.
	"jab": {
		"load": {"chest": Vector3(0, 8, 0), "shift": Vector3(0, -0.01, 0.02)},
		"hit": {"hips": Vector3(0, -12, 0), "chest": Vector3(2, -30, 4), "head": Vector3(-3, -8, 0), "shift": Vector3(0.02, -0.02, 0.0), "step": Vector3(0, 0, -0.13)},
		"follow": {"hips": Vector3(0, -10, 0), "chest": Vector3(2, -26, 4), "head": Vector3(-3, -6, 0), "shift": Vector3(0.02, -0.02, 0.0), "step": Vector3(0, 0, -0.13)},
	},
	# Cross: the back hip and shoulder drive all the way through.
	"cross": {
		"load": {"hips": Vector3(0, -4, 0), "chest": Vector3(0, -7, -2), "shift": Vector3(0.01, -0.02, 0.01)},
		"hit": {"hips": Vector3(-3, 44, 0), "chest": Vector3(-6, 42, 4), "head": Vector3(-4, 8, 3), "shift": Vector3(-0.03, -0.04, -0.04), "step": Vector3(0, 0, -0.07), "toes": Vector2(0, 38), "heels": Vector2(0, 32)},
		"follow": {"hips": Vector3(-3, 46, 0), "chest": Vector3(-8, 45, 5), "head": Vector3(-4, 10, 4), "shift": Vector3(-0.04, -0.04, -0.05), "step": Vector3(0, 0, -0.07), "toes": Vector2(0, 40), "heels": Vector2(0, 34)},
	},
	# Hook: a short coil, then the whole body turns as one with the elbow up.
	"hook": {
		"load": {"hips": Vector3(0, -12, 0), "chest": Vector3(-4, -18, -8), "head": Vector3(0, -2, -3), "shift": Vector3(0.04, -0.05, 0.01), "heels": Vector2(8, 0)},
		"hit": {"hips": Vector3(0, 40, 0), "chest": Vector3(-2, 38, 3), "head": Vector3(0, 8, 2), "shift": Vector3(-0.01, -0.04, 0.0), "toes": Vector2(0, 46), "heels": Vector2(0, 34)},
		"follow": {"hips": Vector3(0, 46, 0), "chest": Vector3(-3, 48, 5), "head": Vector3(-2, 12, 3), "shift": Vector3(-0.03, -0.04, 0.0), "toes": Vector2(0, 50), "heels": Vector2(0, 36)},
	},
	# Uppercut: a short dip of the knees and shoulder, then drive up.
	"uppercut": {
		"load": {"hips": Vector3(-4, -8, -3), "chest": Vector3(-14, -14, -14), "head": Vector3(6, -2, -5), "shift": Vector3(0.04, -0.12, 0.0)},
		"hit": {"hips": Vector3(4, 28, 0), "chest": Vector3(8, 28, 7), "head": Vector3(0, 5, 3), "shift": Vector3(0.0, 0.01, 0.01), "toes": Vector2(0, 30), "heels": Vector2(4, 32)},
		"follow": {"hips": Vector3(5, 32, 0), "chest": Vector3(12, 32, 10), "head": Vector3(2, 6, 4), "shift": Vector3(-0.01, 0.03, 0.02), "toes": Vector2(0, 33), "heels": Vector2(8, 38)},
	},
}
## Going to the body: he bends his knees and gets down there.
const LOW := {"chest": Vector3(-12, 0, 0), "head": Vector3(8, 0, 0), "shift": Vector3(0, -0.10, 0.02)}

## Where the fist goes compared with the physics glove while winding up, and
## where it carries on to after landing.
const WIND_UP := {"jab": Vector3(0, 0, 0.01), "cross": Vector3(0.0, -0.01, 0.04), "hook": Vector3(-0.10, -0.03, 0.04), "uppercut": Vector3(-0.02, -0.10, 0.05)}
const CARRY_ON := {"jab": Vector3(0, 0, 0), "cross": Vector3(-0.01, -0.01, 0), "hook": Vector3(-0.10, 0.0, 0.03), "uppercut": Vector3(-0.02, 0.13, 0.03)}
## A punch starts in the floor: feet and hips go first, then the shoulders,
## and the head comes along last. How fast each part moves (1 = normal) ...
const CHAIN := {"toes": 1.2, "heels": 1.2, "hips": 1.1, "shift": 0.9, "chest": 0.95, "head": 0.6, "step": 1.0}
## ... how quickly each settles afterwards ...
const SETTLE := {"toes": 8.0, "heels": 8.0, "hips": 11.0, "shift": 8.0, "chest": 13.0, "head": 9.0, "step": 9.0}
## ... and how many seconds ahead of the fist the lower body is.
const LEAD := 0.045

const FOLLOW_TIME := {"jab": 0.04, "cross": 0.07, "hook": 0.09, "uppercut": 0.10}

var hips := Vector3.ZERO
var chest := Vector3.ZERO
var head := Vector3.ZERO
var shift := Vector3.ZERO       # moves the whole upper body (feet stay put)
var toes := Vector2.ZERO        # extra turn of [left, right] foot
var heels := Vector2.ZERO       # extra lift of each heel
var step := Vector3.ZERO        # the front foot has stepped this far, and stays a while
var stumble := Vector3.ZERO     # both feet: knocked this way by a punch
var shuffle := Vector3.ZERO     # both feet: restless little adjustments
var elbow := [0.0, 0.0]         # 1 = elbow lifted level with the fist (hooks)

var _b: Boxer
var _now := {}
var _vel := {}
var _glove: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _glove_vel: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _held: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   # where the fist landed
var _hold := [0.0, 0.0]         # 1 = fist stays out there, 0 = back with physics
var just_landed := [false, false]   # this punch has just ended and needs placing
var hit_zone := ["", ""]        # what it hit ("" = nothing)
var _stage := ["", ""]
var _stage_time := [0.0, 0.0]
var _last_hand := 0
var _flavour := Vector3.ONE     # no two punches are quite the same: [size, tilt, dip]
var _rattled := 0.0             # 1 = just been hit, so his own punch falls apart
var _reel := {"head": Vector3.ZERO, "chest": Vector3.ZERO, "shift": Vector3.ZERO}
var _reel_vel := {"head": Vector3.ZERO, "chest": Vector3.ZERO, "shift": Vector3.ZERO}
# His own dice, so looks never change how a fight plays out.
var _dice := RandomNumberGenerator.new()
var _t := _dice.randf() * 20.0
var _tempo := _dice.randf_range(0.9, 1.15)
var _next_shuffle := 1.0
var _rest := 1.0                # 1 = relaxed on his feet, 0 = shelled up in cover


func setup(b: Boxer) -> void:
	_b = b
	for k in STAND:
		_now[k] = STAND[k]
		_vel[k] = STAND[k] * 0.0
	b.got_hit.connect(_on_hit)
	b.landed_hit.connect(_on_landed)


func update(delta: float) -> void:
	_t += delta * _tempo
	var facing := _b.get_facing_basis()
	for hand in 2:
		_update_stage(hand, delta)
	var want := _wanted(facing)
	# Snap into punches, ease out of them.
	var stage: String = _stage[_last_hand]
	var omega: float = {"load": 34.0, "hit": 36.0, "follow": 26.0}.get(stage, 15.0)
	omega *= 1.0 - 0.45 * _rattled
	_rattled = move_toward(_rattled, 0.0, delta * 3.5)
	stumble *= exp(-1.6 * delta)
	var steps := clampi(ceili(delta * 120.0), 1, 12)
	var dt := minf(delta, 0.1) / steps
	for n in steps:
		for k in _now:
			var w: float = omega * CHAIN[k] if stage != "" else SETTLE[k]
			_vel[k] += ((want[k] - _now[k]) * w * w - _vel[k] * (1.3 if k == "head" else 1.5) * w) * dt
			_now[k] += _vel[k] * dt
		for hand in 2:
			var w: float = 45.0 if _stage[hand] in ["load", "hit"] else 22.0
			_glove_vel[hand] += ((_wanted_glove(hand) - _glove[hand]) * w * w - _glove_vel[hand] * 1.7 * w) * dt
			_glove[hand] += _glove_vel[hand] * dt
		for k in _reel:
			_reel_vel[k] += (-_reel[k] * 169.0 - _reel_vel[k] * 14.0) * dt
			_reel[k] += _reel_vel[k] * dt
	hips = _now.hips + _reel.chest * 0.4
	chest = _now.chest + _reel.chest
	head = _now.head + _reel.head
	shift = _now.shift + _reel.shift
	toes = _now.toes
	heels = _now.heels
	# A foot that has stepped in stays there until he resets, instead of
	# hopping straight back.
	if want.step.length() > 0.01:
		step = want.step
	else:
		step = step.move_toward(Vector3.ZERO, 0.16 * delta)


## Where the fist you see should be, given where the physics glove is.
func fist(hand: int, glove: Vector3) -> Vector3:
	var frame := Transform3D(_b.get_facing_basis(), _b.get_center())
	var at := frame.affine_inverse() * glove
	return frame * (at.lerp(_held[hand], _hold[hand]) + _glove[hand])


## The punch has arrived: keep the fist you see right here for a moment.
func land(hand: int, at: Vector3) -> void:
	_held[hand] = Transform3D(_b.get_facing_basis(), _b.get_center()).affine_inverse() * at
	_hold[hand] = 1.0
	_glove[hand] = Vector3.ZERO
	# The glove bounces back a touch off whatever it hit.
	var bounce: float = {"": 0.0, "guard": 1.1}.get(hit_zone[hand], 0.6)
	_glove_vel[hand] = Vector3(0, -0.15, 1.0) * bounce
	just_landed[hand] = false


## Is this fist on its way out, landing or coming back?
func is_busy(hand: int) -> bool:
	return _stage[hand] != "" or _hold[hand] > 0.05


## 0 = just thrown, 1 = about to land: how far to trust the eye over physics.
func homing(hand: int) -> float:
	if not _b.arm_is_extending(hand):
		return 0.0
	return smoothstep(0.3, 0.75, _b._arm_time[hand] / _b._arm_extend_len[hand])


func _name_of(hand: int) -> String:
	match _b._arm_kind[hand]:
		Boxer.Punch.HOOK: return "hook"
		Boxer.Punch.UPPERCUT: return "uppercut"
	return "jab" if hand == Boxer.Hand.LEFT else "cross"


func _update_stage(hand: int, delta: float) -> void:
	var was: String = _stage[hand]
	_stage_time[hand] += delta
	if _b.is_down:
		_stage[hand] = ""
	elif _b.arm_is_extending(hand):
		var share: float = _b._arm_time[hand] / _b._arm_extend_len[hand]
		_stage[hand] = "load" if share < (0.2 if _b._arm_kind[hand] == Boxer.Punch.STRAIGHT else 0.4) else "hit"
		if was in ["", "follow"]:
			_last_hand = hand
			hit_zone[hand] = ""
			_flavour = Vector3(_dice.randf_range(0.85, 1.12), _dice.randf_range(-5.0, 5.0), _dice.randf_range(-0.02, 0.012))
	elif was in ["load", "hit"]:
		_stage[hand] = "follow"
		_stage_time[hand] = 0.0
		just_landed[hand] = true
	elif was == "follow" and _stage_time[hand] > FOLLOW_TIME[_name_of(hand)]:
		_stage[hand] = ""
	if _stage[hand] != "follow":
		_hold[hand] *= exp(-(40.0 if _stage[hand] != "" else 20.0) * delta)
	var lift := 1.0 if _stage[hand] != "" and _b._arm_kind[hand] == Boxer.Punch.HOOK else 0.0
	elbow[hand] = lerpf(elbow[hand], lift, 1.0 - exp(-(30.0 if lift > 0.0 else 16.0) * delta))


func _wanted(facing: Basis) -> Dictionary:
	var want := STAND.duplicate()
	_rest = 0.35 if _b.is_covering else 1.0
	want.hips *= lerpf(0.6, 1.0, _rest)
	want.chest = Vector3(want.chest.x, want.chest.y * _rest, 0)
	var tired := 1.0 - _b.stamina / 100.0

	# Never still: weight rocks from foot to foot, the head weaves, the
	# shoulders roll, and he breathes harder as he tires.
	var sway := sin(_t * 3.1) + 0.45 * sin(_t * 1.9 + 1.0)
	var rock := sin(_t * 2.3 + 0.7) + 0.4 * sin(_t * 4.1)
	var beat := sin(_t * 9.5)
	var breath := sin(_t * lerpf(3.0, 7.0, tired))
	want.shift += Vector3(0.055 * sway, 0.014 * beat - 0.025 * absf(sway), 0.035 * rock) * _rest
	want.hips += Vector3(0, 4.0 * rock, 3.0 * sway) * _rest
	want.chest += Vector3(2.0 * rock + lerpf(0.8, 3.0, tired) * breath - 7.0 * tired, 9.0 * sin(_t * 3.1 + 0.6), -6.0 * sway) * _rest
	want.head += Vector3(1.5 * beat, 0, -2.5 * sway) * _rest

	# Lean into the direction he is moving.
	var v: Vector3 = facing.inverse() * _b.parts["pelvis"].linear_velocity
	want.chest += Vector3(v.z * 5.0, 0, -v.x * 4.0).limit_length(9.0)

	# Every second or two he resets his feet.
	if _t > _next_shuffle and not _b.is_punching():
		_next_shuffle = _t + _dice.randf_range(0.7, 1.8)
		shuffle = Vector3(_dice.randf_range(-0.06, 0.06), 0, _dice.randf_range(-0.09, 0.07))
	want.shift += shuffle * 0.45 * _rest + stumble * 0.5

	var stage: String = _stage[_last_hand]
	if stage != "":
		var punch := _name_of(_last_hand)
		var mirror := _last_hand == Boxer.Hand.LEFT and punch != "jab"
		# Hit in the middle of his own punch, he loses most of it.
		var size := _flavour.x * (1.0 - 0.7 * _rattled)
		var pose: Dictionary = PUNCHES[punch][stage]
		var below := _lower_stage(stage)
		for k in pose:
			if not k in LOWER:
				_add(want, {k: pose[k]}, mirror, size)
		for k in LOWER:
			if PUNCHES[punch][below].has(k):
				_add(want, {k: PUNCHES[punch][below][k]}, mirror, size)
		want.chest.z += _flavour.y
		want.shift.y += _flavour.z
		if mirror:
			# From a side-on stance the left hand has further to coil and less to turn.
			want.hips.y += 14.0
			want.chest.y += 16.0
		if _b._arm_target[_last_hand] == Boxer.Target.BODY:
			_add(want, LOW, false, 1.0 - 0.5 * _rattled)
	# His weight goes with the front foot.
	want.shift += step * 0.35
	return want


const LOWER := ["hips", "toes", "heels", "step"]

## The hips and feet are a moment ahead of the fist.
func _lower_stage(stage: String) -> String:
	if stage == "load":
		var kind: int = _b._arm_kind[_last_hand]
		var loaded: float = _b._arm_extend_len[_last_hand] * (0.2 if kind == Boxer.Punch.STRAIGHT else 0.4)
		if _b._arm_time[_last_hand] > loaded - LEAD:
			return "hit"
	return stage


func _add(want: Dictionary, extra: Dictionary, mirror: bool, size := 1.0) -> void:
	for k in extra:
		var e = extra[k]
		if mirror:
			match k:
				"hips", "chest", "head": e = Vector3(e.x, -e.y, -e.z)
				"shift", "step": e = Vector3(-e.x, e.y, e.z)
				"toes": e = Vector2(-e.y, -e.x)
				"heels": e = Vector2(e.y, e.x)
		want[k] += e * size


func _wanted_glove(hand: int) -> Vector3:
	var side := -1.0 if hand == Boxer.Hand.LEFT else 1.0
	var out := Vector3(side, 1, 1)
	match _stage[hand]:
		"load": return WIND_UP[_name_of(hand)] * out
		"hit":
			# Hooks stay tight to him until the last moment, then meet the target.
			if _name_of(hand) == "hook" and _b._arm_time[hand] < _b._arm_extend_len[hand] * 0.6:
				return Vector3(-side * 0.14, 0, 0.02)
			return Vector3.ZERO
		"follow": return CARRY_ON[_name_of(hand)] * out
	if _b.is_covering or _b.is_down:
		return Vector3.ZERO
	# The free hand stays home by the chin while the other one works.
	if _stage[1 - hand] != "":
		return Vector3(-side * 0.05, 0.03, 0.05)
	# Hands never still: the lead hand floats out front, the back hand by the chin.
	var tired := 1.0 - _b.stamina / 100.0
	var float_by := Vector3(0.025 * sin(_t * 4.3 + hand * 2.0), 0.035 * sin(_t * 5.3 + hand * 1.4), 0.04 * sin(_t * 3.7 + hand * 2.6))
	var home := Vector3(0.04, -0.02, -0.06) if hand == Boxer.Hand.LEFT else Vector3(-0.05, 0.0, 0.04)
	return home + float_by - Vector3(0, 0.07 * tired, 0)


## Feel his own punch land: the shock comes back up the arm, stops the
## shoulders and settles him onto his feet.
func _on_landed(info: Dictionary) -> void:
	hit_zone[info.hand] = info.zone
	var hard := clampf(info.raw / 14.0, 0.2, 1.3)
	var turning := -1.0 if info.hand == Boxer.Hand.LEFT else 1.0
	_reel_vel.chest += Vector3(70.0, -210.0 * turning, 40.0 * turning) * hard
	_reel_vel.head += Vector3(-90.0, -60.0 * turning, 0.0) * hard
	_reel_vel.shift += Vector3(0.0, -0.35, 0.30) * hard


## Reel from a punch in the direction it was travelling.
func _on_hit(info: Dictionary) -> void:
	var d: Vector3 = _b.get_facing_basis().inverse() * info.dir
	var hard := clampf(info.raw / 14.0, 0.25, 1.6)
	if info.zone != "guard":
		_rattled = maxf(_rattled, clampf(hard * 0.8, 0.3, 1.0))
	# A good shot makes him give ground: his feet have to catch up.
	var push := Vector3(d.x, 0.0, maxf(d.z, 0.0)) * hard * (0.05 if info.zone == "guard" else 0.12)
	stumble = (stumble + push).limit_length(0.18)
	match info.zone:
		"head":
			_reel_vel.head += Vector3(d.z * 420.0 + maxf(d.y, 0.0) * 520.0, -d.x * 700.0, -d.x * 380.0) * hard
			_reel_vel.chest += Vector3(d.z * 170.0 + maxf(d.y, 0.0) * 160.0, -d.x * 260.0, -d.x * 200.0) * hard
			_reel_vel.shift += Vector3(d.x * 1.1, 0.0, maxf(d.z, 0.0) * 1.3) * hard
		"body":
			_reel_vel.chest += Vector3(-430.0, -d.x * 240.0, d.x * 200.0) * hard
			_reel_vel.head += Vector3(-160.0, 0, 0) * hard
			_reel_vel.shift += Vector3(d.x * 0.6, -1.3, maxf(d.z, 0.0) * 0.9) * hard
		_:
			_reel_vel.chest += Vector3(d.z * 90.0, -d.x * 160.0, -d.x * 90.0) * hard
			_reel_vel.shift += Vector3(d.x * 0.5, -0.2, maxf(d.z, 0.0) * 0.8) * hard

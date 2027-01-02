class_name ArcadeSkin
extends BoxerSkin
## Plays recorded boxing moves on the character, then adjusts them to the
## fight: feet stay planted on the canvas, fists meet the face they are aimed
## at, and he reels when he is hit. Once he is knocked down the physics body
## takes over, exactly as in the normal game.

const MOVES := preload("res://art/boxing_moves.res")

# Which part of each recording is used, in seconds: the punch starts, lands,
# (a skip here, because the recording leaves the arm hanging out) starts to
# come home, and is back on guard.
const JAB := [0.20, 0.46, 1.00, 1.25]
const CROSS := [0.30, 0.60, 0.86, 1.20]
const STICK := 0.05                 # how long the glove stays on the target (seconds)
const REEL := {"head": 2.6, "chest": 1.7, "shift": 1.5}     # how much a hit throws him about
const STANCE_LOOP := [1.233, 1.80]  # end of the cross: bouncing on his feet
const STANCE_SPEED := 0.85
const BACK_SPEED := 1.5             # how fast the hands come home after landing
const STAND_AT := Vector3(0.05, 0, -0.07)   # where the hips are in the recorded stance
# The recordings are very hunched. This stands him up: degrees to lean back at
# the hips and through the spine, and the head tips down to keep his eyes level.
const UPRIGHT := {"hips": 6.0, "chest": 9.0, "head": -3.0}
const HANDS_DOWN := 0.05            # standing up lifts his gloves; this brings them back to his chin
const TALLER := 0.03                # and his knees bend this much less (metres)
const SQUARE_UP := 9.0              # turned this much to his left, so punches point at the other man
const LUNGE_SHARE := 0.3            # how much of the recorded lunge to keep (physics does the rest)

const TORSO := ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"]
const ARMS := ["LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand", "RightShoulder", "RightArm", "RightForeArm", "RightHand"]
const PARENT := {
	"Spine": "Hips", "Spine1": "Spine", "Spine2": "Spine1", "Neck": "Spine2", "Head": "Neck",
	"LeftShoulder": "Spine2", "LeftArm": "LeftShoulder", "LeftForeArm": "LeftArm", "LeftHand": "LeftForeArm",
	"RightShoulder": "Spine2", "RightArm": "RightShoulder", "RightForeArm": "RightArm", "RightHand": "RightForeArm",
}

var _tracks := {}                   # clip -> {bone: track number}
var _now := {}                      # bone -> turn compared with its parent, this frame
var _hip_at := Vector3(0, 0.92, 0)
var _was := {}                      # the pose he is blending away from
var _was_hip := Vector3.ZERO
var _fade := 0.0                    # 1 = all old pose, 0 = all new
var _fade_time := 0.1
var _punch := -1                    # hand of the punch being played, -1 = none
var _punch_t := 0.0                 # where we are in its recording
var _landed_for := 0.0              # seconds since that punch landed
var _bending := false
var _stance_t := 0.0
var _walk := 0.0                    # how much of the stepping move to mix in
var _walk_t := 0.45
var _cover := 0.0
var _low := 0.0                     # bending down for a body punch
var _clock := 0.0
var _fix: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   # nudge from the recorded fist to the real target
var _aim: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _glove_in_hand: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]


func setup(b: Boxer) -> void:
	for clip in MOVES.get_animation_list():
		_tracks[clip] = {}
		var a := MOVES.get_animation(clip)
		for t in a.get_track_count():
			var bone := String(a.track_get_path(t).get_concatenated_subnames())
			_tracks[clip][bone + "@" if a.track_get_type(t) == Animation.TYPE_POSITION_3D else bone] = t
	_stance_t = randf() * 0.5
	_clock = _stance_t * 20.0
	super(b)


func begin_punch(hand: int) -> void:
	_punch = hand
	_punch_t = _clip(hand)[0]
	_landed_for = 0.0
	_bending = false
	_blend_from_here(0.09)
	_aim[hand] = _target_of(hand)


## The punch changed target on the way: swing over to it instead of jumping.
func bend_punch() -> void:
	_bending = true


func _clip(hand: int) -> Array:
	return JAB if hand == 0 else CROSS


func _blend_from_here(seconds: float) -> void:
	_was = _now.duplicate()
	_was_hip = _hip_at
	_fade = 1.0
	_fade_time = seconds


# ------------------------------------------------------------ playing the moves

func _read(clip: String, t: float) -> Dictionary:
	var a := MOVES.get_animation(clip)
	var tr: Dictionary = _tracks[clip]
	var out := {"at": a.position_track_interpolate(tr["Hips@"], t)}
	for bone in TORSO + ARMS:
		# A bone that never moves in a recording isn't stored: it stays at rest.
		out[bone] = a.rotation_track_interpolate(tr[bone], t) if tr.has(bone) else _still(bone)
	return out


func _still(bone: String) -> Quaternion:
	return _local(PARENT[bone], bone).basis.get_rotation_quaternion()


func _mix(a: Dictionary, b: Dictionary, amount: float) -> Dictionary:
	if amount <= 0.001:
		return a
	for k in a:
		a[k] = a[k].lerp(b[k], amount) if k == "at" else a[k].slerp(b[k], amount)
	return a


## The stance bounce, going round and round. The last moment blends into the
## first so you can't see the join.
func _stance() -> Dictionary:
	var length: float = STANCE_LOOP[1] - STANCE_LOOP[0]
	var t := fmod(_stance_t, length)
	var p := _read("cross", STANCE_LOOP[0] + t)
	var join := 0.15
	if t > length - join:
		p = _mix(p, _read("cross", STANCE_LOOP[0] + t - length), (t - length + join) / join)
	return p


func _play(delta: float) -> void:
	_clock += delta
	var tired := 1.0 - _boxer.stamina / 100.0
	_stance_t += delta * STANCE_SPEED * lerpf(1.0, 0.75, tired)
	var p: Dictionary
	if _punch >= 0:
		var c := _clip(_punch)
		if _boxer.arm_is_extending(_punch):
			_punch_t = lerpf(c[0], c[1], clampf(_boxer._arm_time[_punch] / _boxer._arm_extend_len[_punch], 0.0, 1.0))
		else:
			if _landed_for == 0.0 and _punch_t > lerpf(c[0], c[1], 0.7):
				_punch_t = c[1]
			_landed_for += delta
			if _landed_for > STICK:
				if _punch_t < c[2]:
					_punch_t = c[2]
					_blend_from_here(0.16)
				_punch_t += delta * BACK_SPEED
		p = _read("jab" if _punch == 0 else "cross", _punch_t)
		if _punch_t >= c[3] or _boxer.is_down:
			_punch = -1
			_stance_t = 0.0
			_blend_from_here(0.2)
	else:
		p = _stance()

	# Walking: the recorded step, kept in time with whichever foot is moving.
	var v: Vector3 = _boxer.get_facing_basis().inverse() * _boxer.parts["pelvis"].linear_velocity
	var pace := clampf(Vector2(v.x, v.z).length() / 1.0, 0.0, 1.0) if _punch < 0 else 0.0
	_walk = lerpf(_walk, pace * 0.8, 1.0 - exp(-8.0 * delta))
	for i in 2:
		if _feet[i].t < 1.0:
			var span := [0.10, 0.50] if i == 1 else [0.50, 0.85]
			var share: float = _feet[i].t if v.z > 0.0 else 1.0 - _feet[i].t
			_walk_t = lerpf(_walk_t, lerpf(span[0], span[1], share), 1.0 - exp(-14.0 * delta))
	if _walk > 0.01:
		var s := _read("step_back", _walk_t)
		s.at = Vector3(p.at.x, s.at.y, p.at.z)   # physics moves him across the ring
		p = _mix(p, s, _walk)

	var home := Vector3(STAND_AT.x, 0, STAND_AT.z)
	var hip: Vector3 = (p.at - home) * Vector3(LUNGE_SHARE, 1, LUNGE_SHARE)
	p.erase("at")
	if _punch >= 0:
		# The recorded jab sinks low; half of that keeps his fist at head height.
		hip.y = lerpf(hip.y, 0.92, 0.5)
		hip.z *= clampf((_boxer._gap() - 1.05) / 0.2, 0.0, 1.0)   # no room, no lunge
	_fade = maxf(_fade - delta / _fade_time, 0.0)
	if _fade > 0.0 and not _was.is_empty():
		var old := smoothstep(0.0, 1.0, _fade)
		for k in p:
			p[k] = p[k].slerp(_was[k], old)
		hip = hip.lerp(_was_hip, old)
	_now = p
	_hip_at = hip

	_cover = lerpf(_cover, 1.0 if _boxer.is_covering and not _boxer.is_leaning() else 0.0, 1.0 - exp(-16.0 * delta))
	var low: bool = _punch >= 0 and _boxer._arm_target[_punch] == Boxer.Target.BODY and _punch_t <= _clip(_punch)[1]
	_low = lerpf(_low, 1.0 if low else 0.0, 1.0 - exp(-(18.0 if low else 8.0) * delta))


func _follow() -> void:
	_play(get_process_delta_time())
	var loose := {}
	if _planted < 0.999:
		super()                     # falling or getting up: what physics is doing
		loose = _pose.duplicate()
	var pelvis := _part("pelvis")
	global_transform = Transform3D(Basis(), pelvis.origin)
	var facing := _boxer.get_facing_basis()
	var turn := facing * Basis(Vector3.UP, PI + deg_to_rad(SQUARE_UP))

	# Extra bend on top of the recording: leaning, covering, reeling, tiredness.
	var lean: Vector2 = _boxer._lean
	var pitch := (-16.0 if lean.y > 0.0 else -20.0) * lean.y
	var tired := 1.0 - _boxer.stamina / 100.0
	var rocked := clampf((_boxer.daze - 40.0) / 60.0, 0.0, 1.0)
	var drunk := Vector3(5.0 * sin(_clock * 3.1), 0, 8.0 * sin(_clock * 2.3)) * rocked
	var reel: Dictionary = _style._reel
	var hips: Vector3 = Vector3(UPRIGHT.hips + pitch * 0.35 - 6.0 * _low, 0, -14.0 * lean.x) + reel.chest * 0.4 * REEL.chest + drunk * 0.5
	var chest: Vector3 = Vector3(UPRIGHT.chest + pitch - 7.0 * _cover - 15.0 * _low - 5.0 * tired + 1.5 * tired * sin(_clock * 7.0), 0, -23.0 * lean.x) + reel.chest * REEL.chest + drunk
	var head: Vector3 = Vector3(UPRIGHT.head - pitch * 0.7 + 2.0 * _cover + 12.0 * _low, 0, 10.0 * lean.x) + reel.head * REEL.head - drunk * 0.5
	var bend := {
		"Hips": _styled(facing, hips),
		"Spine": _styled(facing, chest / 3.0), "Spine1": _styled(facing, chest / 3.0), "Spine2": _styled(facing, chest / 3.0),
		"Neck": _styled(facing, head * 0.5), "Head": _styled(facing, head * 0.5),
	}
	var drop := -TALLER + 0.30 * maxf(lean.y, 0.0) + 0.05 * absf(lean.x) + 0.04 * _cover + 0.14 * _low + 0.03 * rocked
	var at: Vector3 = Vector3(pelvis.origin.x, 0, pelvis.origin.z) + turn * _hip_at + facing * (reel.shift * REEL.shift + _style.stumble * 0.5) - Vector3(0, drop, 0)
	for bone in TORSO + ARMS:
		var here: Transform3D
		if bone == "Hips":
			here = Transform3D(bend[bone] * turn * Basis(_now[bone]), at)
		else:
			var up: String = PARENT[bone]
			var parent: Transform3D = _pose[up]
			here = Transform3D(parent.basis.orthonormalized() * Basis(_now[bone]), parent * _local(up, bone).origin)
			if bend.has(bone):
				here.basis = bend[bone] * here.basis
		_pose[bone] = here
	for bone in TORSO:
		if not loose.is_empty():
			_pose[bone] = (loose[bone] as Transform3D).orthonormalized().interpolate_with(_pose[bone].orthonormalized(), _planted)
		_place(bone, _pose[bone])
	_chest = _pose["Spine2"].basis * _rest["Spine2"].basis.inverse()
	if _glove_in_hand[0] == Vector3.ZERO:
		for i in 2:
			var c := Vector3(-GLOVE_CENTER.x if i == 0 else GLOVE_CENTER.x, GLOVE_CENTER.y, -GLOVE_CENTER.z)
			_glove_in_hand[i] = _rest[_side(i) + "Hand"].affine_inverse() * c
	for left in [true, false]:
		_leg(left)


# ------------------------------------------------------------ fists and arms

func _side(hand: int) -> String:
	return "Left" if hand == 0 else "Right"


func _played_fist(hand: int) -> Vector3:
	return _pose[_side(hand) + "Hand"] * _glove_in_hand[hand]


## The spot he is punching at. If the other man leans, the punch goes where he was.
func _target_of(hand: int) -> Vector3:
	var foe := _foe()
	if foe == null or foe._pose.is_empty():
		return Vector3.ZERO
	return foe.surface("head" if _boxer._arm_target[hand] == Boxer.Target.HEAD else "body") - foe._boxer.get_center()


func _aim_fist(hand: int) -> void:
	var foe := _foe()
	var facing := _boxer.get_facing_basis()
	var fist := _played_fist(hand)
	var delta := get_process_delta_time()
	# Hands up in front of the face when covering.
	var skull := _shape("head")
	var shell := skull.origin + facing * Vector3(-0.085 if hand == 0 else 0.085, -0.03, -0.20)
	if not _boxer.arm_is_extending(hand):
		fist.y -= HANDS_DOWN
	fist = fist.lerp(shell, _cover)
	if foe and _boxer.arm_is_extending(hand):
		if not foe._boxer.is_leaning():
			_aim[hand] = _aim[hand].lerp(_target_of(hand), 1.0 - exp(-35.0 * delta)) if _bending else _target_of(hand)
		# Ease from the recorded path onto the real target, stopping at the skin.
		var share: float = _boxer._arm_time[hand] / _boxer._arm_extend_len[hand]
		var goal: Vector3 = foe._boxer.get_center() + _aim[hand] - facing * Vector3(0, 0, -1) * (GLOVE_TIP - SQUASH)
		_fix[hand] = facing.inverse() * (goal - fist).limit_length(0.45) * smoothstep(0.25, 0.95, share)
	else:
		_fix[hand] *= exp(-9.0 * delta)
	fist += facing * _fix[hand]
	if _style.just_landed[hand]:
		match _style.hit_zone[hand]:
			"head", "body":
				fist = _touch(fist, hand, _style.hit_zone[hand], true)
			"guard":
				if foe:
					fist = foe._touch_guard(fist)
		_style.land(hand, fist)
	if _style.is_busy(hand) and foe:
		if foe._boxer.is_covering and not _got_through(hand):
			for other in 2:
				fist = _apart(fist, foe._fist[other], GLOVE_SIDE * 2.0 - SQUASH)
		for other in 2:
			if foe._style.is_busy(other):
				fist = _apart(fist, foe._fist[other], GLOVE_SIDE * 2.0 - SQUASH)
		for n in 2:
			fist = _touch(_touch(fist, hand, "body", false), hand, "head", false)
	_fist[hand] = fist


func _knuckles(hand: int) -> Vector3:
	var elbow: Vector3 = _pose[_side(hand) + "ForeArm"].origin
	return (_played_fist(hand) - elbow).normalized()


func _shoulder_at(hand: int) -> Vector3:
	return _pose[_side(hand) + "Arm"].origin


func _upper_arm_at(hand: int) -> Vector3:
	return _pose[_side(hand) + "Arm"].origin


## Keep the recorded arm, and swing it just enough to put the glove where
## _aim_fist decided.
func _arm(left: bool, chest: Basis) -> void:
	var s := "Left" if left else "Right"
	var hand := 0 if left else 1
	var played := {}
	for b in ["Shoulder", "Arm", "ForeArm", "Hand"]:
		played[b] = _pose[s + b]
	var shoulder: Vector3 = played.Arm.origin
	var elbow: Vector3 = played.ForeArm.origin
	var glove: Vector3 = played.Hand * _glove_in_hand[hand]
	var a := shoulder.distance_to(elbow)
	var c := elbow.distance_to(glove)
	var to := _fist[hand] - shoulder
	var d := clampf(to.length(), absf(a - c) + 0.01, a + c - 0.001)
	var dir := to.normalized()
	var out := -1.0 if left else 1.0
	# The elbow stays on the side the recording had it, or tucked in and down.
	var pole := (elbow - shoulder).slide((glove - shoulder).normalized()) * 4.0
	pole += _boxer.get_facing_basis() * Vector3(out * 0.05, -0.25, 0.0)
	pole = pole.slide(dir).normalized()
	var ang := acos(clampf((a * a + d * d - c * c) / (2.0 * a * d), -1.0, 1.0))
	var new_elbow := shoulder + (dir * cos(ang) + pole * sin(ang)) * a
	var one := _swing(elbow - shoulder, new_elbow - shoulder)
	var two := _swing(one * (glove - elbow), shoulder + dir * d - new_elbow) * one
	played.Arm.basis = one * played.Arm.basis
	played.ForeArm = Transform3D(two * played.ForeArm.basis, new_elbow)
	played.Hand = Transform3D(two * played.Hand.basis, new_elbow + two * (_pose[s + "Hand"].origin - elbow))
	if _planted < 0.999:
		super(left, chest)          # part way to the physics arm
		for b in played:
			played[b] = (_pose[s + b] as Transform3D).orthonormalized().interpolate_with(played[b].orthonormalized(), _planted)
	for b in ["Shoulder", "Arm", "ForeArm", "Hand"]:
		_place(s + b, played[b])


func _swing(from: Vector3, to: Vector3) -> Basis:
	return Basis(Quaternion(from.normalized(), to.normalized()))

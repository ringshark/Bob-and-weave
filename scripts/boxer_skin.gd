class_name BoxerSkin
extends Node3D
## The character you see. The physics body (boxer.gd) is invisible; this wraps
## the 3D model from art/ around it, bending the model's skeleton every frame
## to match where physics has put the hips, chest, head, arms and legs.
## On top of that it adds rhythm, wind-ups and follow-through from
## body_language.gd. It never pushes back on the physics, so looks can change
## without changing how the game plays.

const MODEL := preload("res://art/boxer.glb")
const COLOR_TEX := preload("res://art/boxer_color.jpg")
const NORMAL_TEX := preload("res://art/boxer_normal.jpg")
const MASK_TEX := preload("res://art/boxer_mask.png")   # red = trunks, green = gloves, blue = skin

const SHADER := "shader_type spatial;
uniform sampler2D color_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D mask_tex : filter_linear_mipmap;
uniform vec3 trunks : source_color;
uniform vec3 gloves : source_color;
uniform vec3 skin : source_color;
uniform vec3 model_skin : source_color;
void fragment() {
	vec3 c = texture(color_tex, UV).rgb;
	vec3 m = texture(mask_tex, UV).rgb;
	c = mix(c, c * trunks, m.r);
	c = mix(c, c * gloves, m.g);
	c = mix(c, c * skin / model_skin, m.b);
	ALBEDO = c;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	ROUGHNESS = mix(0.75, 0.35, m.g);
	SPECULAR = 0.35;
}"

## The model's own average skin colour, so tinting lands on the colour asked for.
const MODEL_SKIN := Color(0.60, 0.43, 0.36)
## Middle of the left glove in the model file (metres, facing +Z).
const GLOVE_CENTER := Vector3(0.662, 1.015, 0.095)

# Sizes of what you can see, measured from the model, so gloves can stop at
# the skin. Half-widths in metres: x = side, y = up, z = front to back.
const HEAD_MID := Vector3(0, 0.111, -0.034)     # from the head bone
const HEAD_SIZE := Vector3(0.096, 0.128, 0.117)
const BODY_MID := Vector3(0, 0.06, 0.0)         # from the middle of the spine
const BODY_SIZE := Vector3(0.18, 0.30, 0.146)
const GLOVE_SIDE := 0.092       # glove thickness from its middle to its side
const GLOVE_TIP := 0.132        # and from its middle to the knuckles
const SQUASH := 0.010           # leather and skin give this much
const BONE := "mixamorig_"

# Footwork. The feet you see plant on the canvas and step one at a time to
# keep up with the hips. Numbers are metres and seconds, for [left, right].
const STANCE := [Vector3(-0.18, 0, -0.20), Vector3(0.20, 0, 0.20)]  # left foot leads
const TOES := [-12.0, -42.0]    # which way the toes point (degrees, minus = to his right)
const HEEL := [0.0, 8.0]       # the back heel is a little off the floor
const CROUCH := 0.07            # hips sit this much lower so the knees stay bent
const STEP_TRIGGER := 0.15      # a foot this far out of place takes a step
const STEP_TIME := 0.24
const STEP_TIME_FAST := 0.14    # when he is really moving

var _boxer: Boxer
var _style := BodyLanguage.new()
var _chest := Basis()
var _drawn := -1                # last frame the body was placed
var _fist: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _nudge: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _skel: Skeleton3D
var _rest := {}                 # bone name -> resting place, turned to face our way
var _id := {}
var _pose := {}                 # bone name -> where it is this frame
var _feet: Array[Dictionary] = []
var _planted := 1.0             # 1 = standing on planted feet, 0 = legs loose (knocked down)


func setup(b: Boxer) -> void:
	_boxer = b
	top_level = true
	_style.setup(b)
	var model := MODEL.instantiate()
	add_child(model)
	_skel = model.find_children("*", "Skeleton3D", true, false)[0]
	var turn := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	for i in _skel.get_bone_count():
		var n := _skel.get_bone_name(i).trim_prefix(BONE)
		_id[n] = i
		_rest[n] = turn * _skel.get_bone_global_rest(i)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = SHADER
	mat.set_shader_parameter("color_tex", COLOR_TEX)
	mat.set_shader_parameter("normal_tex", NORMAL_TEX)
	mat.set_shader_parameter("mask_tex", MASK_TEX)
	mat.set_shader_parameter("trunks", b.trunks_color)
	mat.set_shader_parameter("gloves", b.glove_color)
	mat.set_shader_parameter("skin", b.skin_color.darkened(0.15))   # the ring lights are bright
	mat.set_shader_parameter("model_skin", MODEL_SKIN)
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		m.material_override = mat
		m.extra_cull_margin = 2.0
	for i in 2:
		_feet.append({"at": _foot_home(i), "yaw": b.get_facing_basis().get_euler().y, "t": 1.0, "goal": Vector3.ZERO, "from": Vector3.ZERO, "from_yaw": 0.0})
	_follow()
	_place_arms([self])


func _process(delta: float) -> void:
	_style.update(delta)
	_step_feet(delta)
	_follow()
	_drawn = Engine.get_process_frames()
	# Gloves go last, once both bodies are where they will be drawn this
	# frame, so a punch meets the face you see and not where it just was.
	var foe := _foe()
	if foe == null:
		_place_arms([self])
	elif foe._drawn == _drawn:
		_place_arms([foe, self])


func _foe() -> BoxerSkin:
	return (_boxer.opponent as Boxer).skin if _boxer.opponent is Boxer else null


## Where a foot wants to be, on the floor.
func _foot_home(i: int) -> Vector3:
	var at: Vector3 = _boxer.get_center() + _boxer.get_facing_basis() * (STANCE[i] + _style.shuffle + _style.stumble + (_style.step if i == 0 else Vector3.ZERO))
	at.y = 0.0
	return at


func _step_feet(delta: float) -> void:
	_planted = move_toward(_planted, 0.0 if _boxer.is_down else 1.0, delta * (8.0 if _boxer.is_down else 1.2))
	var facing := _boxer.get_facing_basis().get_euler().y
	var vel: Vector3 = _boxer.parts["pelvis"].linear_velocity
	vel.y = 0.0
	var pace := clampf(vel.length() / Boxer.MOVE_SPEED, 0.0, 1.0)
	var step_time := lerpf(STEP_TIME, STEP_TIME_FAST, clampf(pace * 1.4, 0.0, 1.0))
	for i in _feet.size():
		var f := _feet[i]
		var home := _foot_home(i)
		if _boxer.is_down or f.at.distance_to(home) > 0.9:
			f.at = home
			f.yaw = facing
			f.t = 1.0
		elif f.t < 1.0:
			f.t = minf(f.t + delta / step_time, 1.0)
			# Land a little ahead of the hips, so they pass over the foot.
			# If the plan changes mid-step the foot bends its path, it doesn't jump.
			f.goal = f.goal.lerp(home + vel * step_time * 0.9, 1.0 - exp(-12.0 * delta))
			var goal: Vector3 = f.goal
			var e := smoothstep(0.0, 1.0, f.t)
			f.at = f.from.lerp(goal, e)
			f.yaw = lerp_angle(f.from_yaw, facing, e)
	# Only one foot leaves the floor at a time: the one most out of place.
	# Mid-punch his feet stay down and push, unless he is badly out of place
	# or this punch steps in.
	var driving: bool = _boxer.is_mid_punch() and _style.step.length() < 0.01
	var trigger := 0.24 if driving else lerpf(0.09, STEP_TRIGGER, clampf(pace * 3.0, 0.0, 1.0))
	var worst := -1
	var worst_by := 1.0
	for i in _feet.size():
		var f := _feet[i]
		if f.t < 0.85:
			return
		var by: float = f.at.distance_to(_foot_home(i)) / trigger + absf(angle_difference(f.yaw, facing)) / 0.5
		if f.t >= 1.0 and by > worst_by:
			worst = i
			worst_by = by
	if worst >= 0:
		var f := _feet[worst]
		f.from = f.at
		f.from_yaw = f.yaw
		f.goal = _foot_home(worst) + vel * step_time * 0.9
		f.t = 0.0


func _follow() -> void:
	var pelvis := _part("pelvis")
	var chest := _part("chest")
	var head := _part("head")
	global_transform = Transform3D(Basis(), pelvis.origin)
	var facing := _boxer.get_facing_basis()
	pelvis.basis = _styled(facing, _style.hips) * pelvis.basis
	chest.basis = _styled(facing, _style.chest) * chest.basis
	head.basis = _styled(facing, _style.head) * head.basis

	# Work out the torso once, see where the head ends up, then slide the hips
	# so the head is where physics (and so the other man's punches) has it,
	# give or take a little bobbing. The legs bend to suit.
	var hips: Transform3D = _rest["Hips"]
	var at := pelvis.origin + pelvis.basis * (hips.origin - Vector3(0, 1.0, 0)) - Vector3(0, CROUCH * _planted, 0)
	_torso(at, pelvis.basis, chest.basis, head.basis)
	var skull: Vector3 = _pose["Head"] * Vector3(0, 0.10, 0)
	var off := head.origin + facing * _style.shift - skull
	# With one foot in the air his weight goes over the other one.
	for i in 2:
		if _feet[i].t < 1.0:
			var other: Vector3 = _feet[1 - i].at - pelvis.origin
			off += Vector3(other.x, -0.05, other.z) * 0.14 * sin(PI * _feet[i].t)
	off.y = clampf(off.y, -0.22, 0.05)
	_torso(at + off * _planted, pelvis.basis, chest.basis, head.basis)

	_chest = chest.basis
	for left in [true, false]:
		_leg(left)


## A turn given in degrees, seen from the way he faces.
func _styled(facing: Basis, deg: Vector3) -> Basis:
	return facing * Poses.basis_from(deg * _planted) * facing.inverse()


## Torso: the spine shares out the bend between hips and chest, and the neck
## shares the bend between chest and head.
func _torso(at: Vector3, pelvis: Basis, chest: Basis, head: Basis) -> void:
	_place("Hips", Transform3D(pelvis * _rest["Hips"].basis, at))
	# The waist makes up for the crouch, so chest and head stay where hits land.
	var waist := CROUCH * _planted / 3.0
	_turn("Spine", "Hips", _between(pelvis, chest, 0.33), waist)
	_turn("Spine1", "Spine", _between(pelvis, chest, 0.67), waist)
	_turn("Spine2", "Spine1", chest, waist)
	_turn("Neck", "Spine2", _between(chest, head, 0.5))
	_turn("Head", "Neck", head)


# ------------------------------------------------------------ where gloves go

## Works out all the fists together, then bends the arms to them.
static func _place_arms(skins: Array) -> void:
	# Resting hands first, so a punch knows where the guard is.
	for busy in [false, true]:
		for s: BoxerSkin in skins:
			for hand in 2:
				if s._style.is_busy(hand) == busy:
					s._aim_fist(hand)
	for s: BoxerSkin in skins:
		for hand in 2:
			if not s._style.is_busy(hand):
				s._clear_guard(hand)
	for s: BoxerSkin in skins:
		s._arm(true, s._chest)
		s._arm(false, s._chest)


func _aim_fist(hand: int) -> void:
	var glove: Vector3 = _part("forearm_l" if hand == 0 else "forearm_r") * Boxer.GLOVE_OFFSET
	var foe := _foe()
	var to_head: bool = _boxer._arm_target[hand] == Boxer.Target.HEAD
	if foe:
		# The body you see bobs and reels a little away from the physics one.
		# Steer the punch to the one you see.
		var seen: Vector3 = foe._shape("head").origin - foe._boxer.get_head_position() - foe._boxer.get_facing_basis() * Vector3(0, 0, -0.01)
		if not to_head:
			seen = foe._shape("body").origin - foe._part("chest") * Vector3(0, -0.02, 0)
		glove += seen.limit_length(0.2) * _style.homing(hand)
	var fist := _style.fist(hand, glove)
	if _style.just_landed[hand]:
		match _style.hit_zone[hand]:
			"head", "body", "bag":
				fist = _touch(fist, hand, _style.hit_zone[hand], true)
			"guard":
				if foe:
					fist = foe._touch_guard(fist)
		_style.land(hand, fist)
	if _style.is_busy(hand):
		if foe:
			if foe._boxer.is_covering and not _got_through(hand):
				for other in 2:
					fist = _apart(fist, foe._fist[other], GLOVE_SIDE * 2.0 - SQUASH)
			for other in 2:
				if foe._style.is_busy(other):   # two punches meeting in the middle
					fist = _apart(fist, foe._fist[other], GLOVE_SIDE * 2.0 - SQUASH)
			# Twice, because leaving the body can put it in the head.
			for n in 2:
				fist = _touch(_touch(fist, hand, "body", false), hand, "head", false)
		elif _boxer.opponent is HeavyBag:
			fist = _touch(fist, hand, "bag", false)
	_fist[hand] = fist


## A resting hand gets out of the way: knocked aside by a punch coming
## through, and never inside his own face, chest or other glove.
func _clear_guard(hand: int) -> void:
	var at := _fist[hand]
	var foe := _foe()
	var want := Vector3.ZERO
	if foe:
		for other in 2:
			if foe._style.is_busy(other) and (not _boxer.is_covering or foe._got_through(other)):
				# Clear the glove, and the forearm behind it.
				var tip: Vector3 = foe._fist[other]
				var back: Vector3 = (foe._upper_arm_at(other) - tip).limit_length(0.32)
				var near := Geometry3D.get_closest_point_to_segment(at + want, tip, tip + back)
				var room := lerpf(GLOVE_SIDE * 2.0, GLOVE_SIDE + 0.05, clampf(near.distance_to(tip) / 0.15, 0.0, 1.0))
				want += _apart(at + want, near, room) - (at + want)
	# Quick to be knocked away, slower to drift back.
	var k := 1.0 if want.length() > _nudge[hand].length() else 1.0 - exp(-14.0 * get_process_delta_time())
	_nudge[hand] = _nudge[hand].lerp(want, k)
	at += _nudge[hand]
	at = _apart(at, _fist[1 - hand], GLOVE_SIDE * 1.9)
	_fist[hand] = _outside(at, _shape("head"), HEAD_SIZE, GLOVE_SIDE, false, false)


## Did this punch land clean (rather than on his guard)?
func _got_through(hand: int) -> bool:
	return _style.hit_zone[hand] in ["head", "body"]


## Moves a fist to the surface of what it hit. `exact` also closes any gap,
## for the moment of landing; otherwise it only stops it sinking in.
func _touch(fist: Vector3, hand: int, zone: String, exact: bool) -> Vector3:
	var shape: Transform3D
	var size := HEAD_SIZE
	if zone == "bag":
		if not (_boxer.opponent is HeavyBag):
			return fist
		shape = _boxer.opponent.bag.global_transform
		size = Vector3(0.2, 0.5, 0.2)
	else:
		var foe := _foe()
		if foe == null:
			return fist
		shape = foe._shape(zone)
		if zone == "body":
			size = BODY_SIZE
	# The glove is longer than it is wide, so it depends which way it points.
	var knuckles := _knuckles(hand)
	var facing_it := maxf(knuckles.dot((shape.origin - fist).normalized()), 0.0)
	# A punch that carries past the middle still stops on the near side: the far
	# side is out of reach, and the glove would be left inside him.
	if zone != "bag" or exact:
		var shoulder := _shoulder_at(hand)
		var near := (shoulder - shape.origin).normalized()
		var past := (fist - shape.origin).dot(near)
		if past < 0.02 and (exact or fist.distance_to(shape.origin) < size.y + GLOVE_TIP):
			fist += near * (0.02 - past)
	return _outside(fist, shape, size, lerpf(GLOVE_SIDE, GLOVE_TIP, facing_it * facing_it) - SQUASH, exact, zone == "bag")


## Pushes a ball of size `r` out of a rounded shape (or, if `exact`, onto it).
static func _outside(at: Vector3, shape: Transform3D, size: Vector3, r: float, exact: bool, upright: bool) -> Vector3:
	var q := shape.affine_inverse() * at
	var full := size + Vector3.ONE * r
	var flat := q / full
	if upright:
		if absf(q.y) > full.y:
			return at
		flat.y = 0.0
	var k := flat.length()
	if k < 0.001 or (k >= 1.0 and not exact):
		return at
	flat /= k
	return shape * Vector3(flat.x * full.x, q.y if upright else flat.y * full.y, flat.z * full.z)


static func _apart(at: Vector3, from: Vector3, room: float) -> Vector3:
	var gap := at - from
	if gap.length() >= room or gap.length() < 0.001:
		return at
	return from + gap.normalized() * room


## A blocked punch stops on the nearer of his gloves.
func _touch_guard(fist: Vector3) -> Vector3:
	var near: Vector3 = _fist[0] if fist.distance_to(_fist[0]) < fist.distance_to(_fist[1]) else _fist[1]
	return near + (fist - near).normalized() * (GLOVE_SIDE * 2.0 - SQUASH)


func _knuckles(hand: int) -> Vector3:
	return -_part("forearm_l" if hand == 0 else "forearm_r").basis.y


func _shoulder_at(hand: int) -> Vector3:
	return _part("chest") * _boxer._shoulder_in_chest[hand]


func _upper_arm_at(hand: int) -> Vector3:
	return _part("upper_arm_l" if hand == 0 else "upper_arm_r").origin


## The front of the face, body or guard you see: where a straight punch lands.
func surface(zone: String) -> Vector3:
	var front := _boxer.get_facing_basis() * Vector3(0, 0, -1)
	if zone == "guard":
		return (_fist[0] + _fist[1]) * 0.5 + front * GLOVE_SIDE
	var s := _shape(zone)
	return s.origin + front * (HEAD_SIZE.z if zone == "head" else BODY_SIZE.z)


## Middle of the visible head or body, turned the way it is turned.
func _shape(zone: String) -> Transform3D:
	var bone := "Head" if zone == "head" else "Spine1"
	var b: Basis = ((_pose[bone] as Transform3D).basis * _rest[bone].basis.inverse()).orthonormalized()
	return Transform3D(b, _pose[bone].origin + b * (HEAD_MID if zone == "head" else BODY_MID))


func _arm(left: bool, chest: Basis) -> void:
	var s := "Left" if left else "Right"
	var p := "_l" if left else "_r"
	var upper := _part("upper_arm" + p)
	var fore := _part("forearm" + p)
	_turn(s + "Shoulder", "Spine2", chest)
	# His arms are a little longer than the physics arms, so instead of copying
	# angles we put his glove where _aim_fist decided and bend the elbow to suit.
	var shoulder: Vector3 = _pose[s + "Shoulder"] * _local(s + "Shoulder", s + "Arm").origin
	var glove := (fore * Boxer.GLOVE_OFFSET).lerp(_fist[0 if left else 1], _planted)
	var rest_shoulder: Vector3 = _rest[s + "Arm"].origin
	var rest_elbow: Vector3 = _rest[s + "ForeArm"].origin
	var rest_glove := Vector3(-GLOVE_CENTER.x if left else GLOVE_CENTER.x, GLOVE_CENTER.y, -GLOVE_CENTER.z)
	var a := rest_shoulder.distance_to(rest_elbow)
	var c := rest_elbow.distance_to(rest_glove)
	var to_glove := glove - shoulder
	var d := clampf(to_glove.length(), absf(a - c) + 0.01, a + c - 0.001)
	var dir := to_glove.normalized()
	# Elbows hang down and tucked in, except when a hook lifts the arm.
	var out := -1.0 if left else 1.0
	# With the gloves up high the elbows point forward, in front of the ribs.
	var high := smoothstep(0.1, 0.6, dir.y)
	var tucked := (chest * Vector3(out * 0.15, -1.0, lerpf(0.35, -0.6, high))).normalized()
	var phys := (upper * Vector3(0, -0.14, 0) - shoulder).normalized()
	var level := (_boxer.get_facing_basis() * Vector3(out, 0.25, 0.5)).normalized()
	var hint := tucked.lerp(level, _style.elbow[0 if left else 1]).lerp(phys, 1.0 - _planted)
	var side := (hint - dir * hint.dot(dir)).normalized()
	var ang := acos(clampf((a * a + d * d - c * c) / (2.0 * a * d), -1.0, 1.0))
	var elbow := shoulder + (dir * cos(ang) + side * sin(ang)) * a
	# The elbow is a hinge: in the model it folds forward, so line that fold up
	# with the way the arm is really bending.
	_hinge(s + "Arm", shoulder, rest_elbow - rest_shoulder, Vector3.FORWARD, elbow - shoulder, -side)
	_hinge(s + "ForeArm", elbow, rest_glove - rest_elbow, Vector3.FORWARD, glove - elbow, -side)
	# As the arm straightens the fist rolls over, palm down, like a real punch.
	var straight := smoothstep(0.75, 0.98, d / (a + c))
	var roll := Basis((glove - elbow).normalized(), straight * deg_to_rad(60.0) * -out)
	var hand: Transform3D = _pose[s + "ForeArm"] * _local(s + "ForeArm", s + "Hand")
	_place(s + "Hand", Transform3D(roll * hand.basis, hand.origin))


func _leg(left: bool) -> void:
	var s := "Left" if left else "Right"
	var p := "_l" if left else "_r"
	var i := 0 if left else 1
	var f := _feet[i]
	var thigh := _part("thigh" + p)
	var shin := _part("shin" + p)
	var hip: Vector3 = _pose["Hips"] * _local("Hips", s + "UpLeg").origin
	var rest_hip: Vector3 = _rest[s + "UpLeg"].origin
	var rest_knee: Vector3 = _rest[s + "Leg"].origin
	var rest_ankle: Vector3 = _rest[s + "Foot"].origin
	var a := rest_hip.distance_to(rest_knee)
	var c := rest_knee.distance_to(rest_ankle)

	# Planted leg: ankle over the planted foot, knee bent over the toes.
	# A step peels off the heel, skims the canvas and settles on the ball of
	# the foot. Longer steps come up a little higher.
	var lift: float = sin(PI * f.t) if f.t < 1.0 else 0.0
	var peel: float = sin(PI * minf(f.t * 1.25, 1.0)) if f.t < 1.0 else 0.0
	var reach: float = clampf(f.from.distance_to(f.at) if f.t < 1.0 else 0.0, 0.0, 0.3)
	var flat := Basis(Vector3.UP, f.yaw + deg_to_rad(TOES[i]))
	var toes := flat.rotated(Vector3.UP, deg_to_rad(_style.toes[i]))
	var heel := deg_to_rad(maxf(HEEL[i] + peel * 16.0 + _style.heels[i], 0.0))
	var foot_turn := toes * Basis(Vector3.RIGHT, -heel)
	# He pivots on the ball of the foot, so the heel swings round it.
	var ankle: Vector3 = f.at + flat * Vector3(0, 0, -0.13) + toes * Vector3(0, 0, 0.13 * cos(heel))
	ankle.y = rest_ankle.y + sin(heel) * 0.13 + lift * (0.012 + reach * 0.08)
	var to_ankle := ankle - hip
	var d := clampf(to_ankle.length(), 0.3, a + c - 0.002)
	var dir := to_ankle.normalized()
	var ahead := toes * Vector3(-0.1 if left else 0.1, 0, -1)
	var bend := (ahead - dir * ahead.dot(dir)).normalized()
	var ang := acos(clampf((a * a + d * d - c * c) / (2.0 * a * d), -1.0, 1.0))
	var knee := hip + (dir * cos(ang) + bend * sin(ang)) * a
	ankle = hip + dir * d

	# Loose leg: whatever the physics leg is doing (knocked down).
	var loose_knee := hip - thigh.basis.y * a
	var loose_ankle := loose_knee - shin.basis.y * c
	knee = loose_knee.lerp(knee, _planted)
	ankle = loose_ankle.lerp(ankle, _planted)
	var front := (-thigh.basis.z).lerp(bend, _planted).normalized()
	var shin_front := (-shin.basis.z).lerp(bend, _planted).normalized()
	_hinge(s + "UpLeg", hip, rest_knee - rest_hip, Vector3.FORWARD, knee - hip, front)
	knee = _pose[s + "UpLeg"] * _local(s + "UpLeg", s + "Leg").origin
	_hinge(s + "Leg", knee, rest_ankle - rest_knee, Vector3.FORWARD, ankle - knee, shin_front)
	_turn(s + "Foot", s + "Leg", _between(shin.basis, foot_turn, _planted))


func _part(part_name: String) -> Transform3D:
	var b: RigidBody3D = _boxer.parts[part_name]
	return Transform3D(b.global_basis.orthonormalized(), b.global_position)


func _between(a: Basis, b: Basis, amount: float) -> Basis:
	return Basis(Quaternion(a).slerp(Quaternion(b), amount))


## Where `bone` sits compared with its parent when the model is at rest.
func _local(parent: String, bone: String) -> Transform3D:
	return _rest[parent].affine_inverse() * _rest[bone]


## Hang a bone on its parent, turned by `b` away from its resting angle.
## `longer` stretches the gap between the two a little.
func _turn(bone: String, parent: String, b: Basis, longer := 0.0) -> void:
	var gap := _local(parent, bone).origin
	_place(bone, Transform3D(b * _rest[bone].basis, _pose[parent] * (gap * (1.0 + longer / gap.length()))))


## Point a limb along `want`, rolled so its front faces `front`. `rest_dir` and
## `rest_front` are the same two directions in the resting model.
func _hinge(bone: String, at: Vector3, rest_dir: Vector3, rest_front: Vector3, want: Vector3, front: Vector3) -> void:
	_place(bone, Transform3D(_frame(want, front) * _frame(rest_dir, rest_front).inverse() * _rest[bone].basis, at))


func _frame(along: Vector3, front: Vector3) -> Basis:
	var y := along.normalized()
	var x := y.cross(front).normalized()
	return Basis(x, y, x.cross(y))


func _place(bone: String, world: Transform3D) -> void:
	_pose[bone] = world
	var here := Transform3D(world.basis, world.origin - global_position)
	var id: int = _id[bone]
	var parent := _skel.get_bone_parent(id)
	if parent >= 0:
		var pw: Transform3D = _pose[_skel.get_bone_name(parent).trim_prefix(BONE)]
		here = pw.affine_inverse() * world
	_skel.set_bone_pose(id, here)

class_name Boxer
extends Node3D
## One boxer, built as an "active ragdoll".
##
## Every body part (hips, chest, head, arms, legs) is a real physics body,
## joined to its neighbour by a joint. A hidden "ghost pose" says which angle
## each part should be at (guard, jab, cover up and so on), and a spring on
## every joint twists the part toward that angle. Strong springs = a sharp,
## fresh boxer. Weak springs = a tired or hurt boxer. Almost no springs = he
## falls down for real.
##
## The player script and the computer boxer script never move body parts
## themselves. They only set `move_input` and `cover_input` and call
## `throw_punch()`, and physics does the rest.

signal landed_hit(info: Dictionary)
signal got_hit(info: Dictionary)
signal slipped                  # leaned out of the way of a punch
signal knocked_down
signal got_up

enum Hand { LEFT, RIGHT }      # left = jab (lead hand), right = cross (rear hand)
enum Target { HEAD, BODY }
enum Punch { STRAIGHT, HOOK, UPPERCUT }   # a left straight is the jab, a right one the cross
enum ArmPhase { IDLE, EXTEND, RETRACT }

# --- Physics layers. World (floor, ropes) is layer 1. Each boxer gets its own
# layer so a boxer's parts never bump into each other, only into the world and
# the other boxer.
const LAYER_WORLD := 1
const LAYER_TEAM := [2, 4]     # bit values for team 0 and team 1

# --- Tuning: the main numbers to play with.
const STAND_HEIGHT := 0.99      # hip height when standing (metres)
const MOVE_SPEED := 1.7         # walking speed (metres per second)
const PUNCH_EXTEND_TIME := 0.19 # seconds for a fresh punch to reach full length
const PUNCH_RETRACT_TIME := 0.18
const DAMAGE_SPEED_FLOOR := 3.5 # glove speeds below this (m/s) do no damage
const DAMAGE_PER_SPEED := 1.75   # damage per m/s above the floor
const DOUBLE_UP := 0.55         # how far back the hand must be to throw the same straight again
const LOAD_UP := 0.35           # share of a hook or uppercut spent winding up
const HOOK_WEIGHT := 0.9        # weights to balance the punches against each other:
const UPPERCUT_WEIGHT := 1.5    # hooks swing fastest, uppercuts travel the shortest way

const JAB_COST := 4.0
const CROSS_COST := 7.0
const HOOK_COST := 7.0
const UPPERCUT_COST := 8.0
const COVER_COST_PER_SEC := 3.0

# Distance, in metres between the two men's hips.
const SPACE := 1.02             # they drift apart to this when nobody is pressing
const CROWD := 0.82             # as close as he can get by walking in
const STEP_SHARE := 0.45        # the step is done by this share of the punch
const LAND_AT := [0.86, 0.83, 0.80]     # best distance to land a straight, hook, uppercut
const STEP_IN := [0.26, 0.22, 0.20]     # and how far each one can step in to get there

# Leaning and counters.
const LEAN_SPEED := 12.0        # how quickly he leans over and comes back
const READ_SPEED := 3.0         # how quickly the other man re-aims at a head that moved
const COUNTER_WINDOW := 0.6     # seconds to hit back after a block or a slip
const COUNTER_BLOCK := 1.35     # extra damage when countering off a block
const COUNTER_SLIP := 1.6       # and off a slip, which is harder to do

@export var team := 0
@export var display_name := "Boxer"
@export var skin_color := Color(0.80, 0.60, 0.46)
@export var trunks_color := Color(0.15, 0.25, 0.75)
@export var glove_color := Color(0.80, 0.08, 0.08)

## Off = show the simple physics shapes instead of the character model.
var show_character := true
var skin: BoxerSkin

## How much further apart than normal he likes to fight (metres).
var extra_reach := 0.0

## Fight stats, trained in career mode (see career.gd). 1.0 = average.
var power := 1.0
var hand_speed := 1.0
var cardio := 1.0
var chin := 1.0

## What the controller (player or computer) wants this frame.
var move_input := Vector2.ZERO   # x = step right(+)/left(-), y = step in(+)/out(-)
var cover_input := false
var lean_input := Vector2.ZERO   # while covering: x = lean right(+)/left(-), y = duck forward(+)/lean back(-)
var controls_enabled := true
## While the other boxer is down, back away from him (to a neutral spot).
var retreat_from: Node3D = null

## Who we face: another Boxer or the heavy bag (anything with get_center()).
var opponent: Node3D

# --- Fight state, read by the HUD and the fight manager.
var stamina := 100.0            # short-term: drains on every punch, refills fast
var stamina_long := 100.0       # long-term: drains slowly, caps short-term
var daze := 0.0                 # how rocked he is right now; 100 = knockdown
var head_damage := 0.0          # builds all fight, makes him easier to rock
var body_damage := 0.0
var knockdowns := 0
var is_down := false
var is_covering := false
var cover_time := 0.0
var points := 0.0               # damage landed, used for a decision
var punches_thrown := 0
var punches_landed := 0

var parts := {}                 # part name -> RigidBody3D
var _bones: Array = []          # one Dictionary per joint, see _add_bone()
var _total_mass := 0.0
var _facing := Basis()
var _spawn_basis := Basis()
var _spawn_xf := Transform3D()
var _target_xz := Vector2.ZERO
var _arm_phase := [ArmPhase.IDLE, ArmPhase.IDLE]
var _arm_time := [0.0, 0.0]
var _arm_target := [Target.HEAD, Target.HEAD]
var _lean := Vector2.ZERO        # how far he is leaning right now
var _seen_offset := [Vector3.ZERO, Vector3.ZERO]   # where others think his head and chest are
var _arm_aim_offset := [Vector3.ZERO, Vector3.ZERO]
var _arm_counter := [1.0, 1.0]
var _counter_time := 0.0
var _counter_bonus := 1.0
var _glove_sensor: Array[Area3D] = []
var _arm_kind := [Punch.STRAIGHT, Punch.STRAIGHT]
var _arm_extend_len := [PUNCH_EXTEND_TIME, PUNCH_EXTEND_TIME]
var _step_in := 0.0             # how fast this punch is stepping in (m/s)
var _step_left := 0.0           # and for how many more seconds
var _arm_hit_done := [false, false]
var _arm_doubled := [false, false]   # thrown again before the hand got home
var _glove_vel := [Vector3.ZERO, Vector3.ZERO]
var _glove_peak := [0.0, 0.0]
var _last_punch_end := 0.0
var _clock := 0.0
var _step_phase := 0.0
var _strength := 1.0            # overall spring strength (1 = fresh)
var _getup_timer := 0.0
var _getup_ramp := 1.0          # 0..1 while getting back up
var _down_time := 0.0
var _sway_seed := 0.0
var _materials := {}
var _last_pose := {}
var _shoulder_in_chest: Array[Vector3] = []
var _punch_start: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
# After a hit, the part that was hit goes loose for a moment so the snap shows.
var _relax := {"head": 0.0, "torso": 0.0, "arms": 0.0}

const GLOVE_OFFSET := Vector3(0, -0.21, 0)   # glove centre, in forearm space


func setup(spawn_position: Vector3, face_toward: Vector3) -> void:
	var dir := face_toward - spawn_position
	dir.y = 0
	var yaw := atan2(-dir.x, -dir.z)
	_spawn_basis = Basis(Vector3.UP, yaw)
	_facing = _spawn_basis
	_target_xz = Vector2(spawn_position.x, spawn_position.z)
	_sway_seed = randf() * 100.0
	_spawn_xf = Transform3D(_spawn_basis, spawn_position)
	_build_body(_spawn_xf)
	if show_character:
		for body: RigidBody3D in parts.values():
			for m in body.find_children("*", "MeshInstance3D", true, false):
				m.queue_free()
		skin = _make_skin()
		add_child(skin)
		skin.setup(self)


func _make_skin() -> BoxerSkin:
	return BoxerSkin.new()


func get_center() -> Vector3:
	return parts["pelvis"].global_position


func get_head_position() -> Vector3:
	return parts["head"].global_position


func get_glove_position(hand: int) -> Vector3:
	var fa: RigidBody3D = parts["forearm_l" if hand == Hand.LEFT else "forearm_r"]
	return fa.global_transform * GLOVE_OFFSET


func get_facing_basis() -> Basis:
	return _facing


func is_punching() -> bool:
	return _arm_phase[0] != ArmPhase.IDLE or _arm_phase[1] != ArmPhase.IDLE


func arm_is_extending(hand: int) -> bool:
	return _arm_phase[hand] == ArmPhase.EXTEND


## Is a punch still on its way out? (Once it lands or is nearly at full
## reach, the next punch of a combination can start.)
func is_mid_punch() -> bool:
	for hand in 2:
		if _arm_phase[hand] == ArmPhase.EXTEND and _arm_time[hand] < _arm_extend_len[hand] * 0.8:
			return true
	return false


func is_wobbly() -> bool:
	return daze > 40.0 and not is_down


func last_glove_peak_speed(hand: int) -> float:
	return _glove_peak[hand]


## Throws a punch. Returns false if that hand is busy or he can't punch now.
func throw_punch(hand: int, target: int, kind: int = Punch.STRAIGHT) -> bool:
	if is_down or not controls_enabled or _getup_ramp < 1.0:
		return false
	if _arm_phase[hand] == ArmPhase.EXTEND:
		return false
	if _arm_phase[hand] == ArmPhase.RETRACT:
		# A jab or cross can be doubled up from half way back. Hooks and
		# uppercuts need the hand home first.
		if kind != Punch.STRAIGHT or _arm_kind[hand] != Punch.STRAIGHT or _arm_time[hand] < PUNCH_RETRACT_TIME * DOUBLE_UP:
			return false
	_arm_doubled[hand] = _arm_phase[hand] == ArmPhase.RETRACT
	var cost := JAB_COST if hand == Hand.LEFT else CROSS_COST
	var time_factor := 0.85 if hand == Hand.LEFT else 1.05
	var turn := 1.6 if hand == Hand.LEFT else -3.2
	match kind:
		Punch.HOOK:
			cost = HOOK_COST
			time_factor = 1.15
			turn = 3.0 if hand == Hand.LEFT else -3.2
		Punch.UPPERCUT:
			cost = UPPERCUT_COST
			time_factor = 1.25
			turn = 2.2 if hand == Hand.LEFT else -2.4
	if target == Target.BODY:
		cost += 2.0
	# Tired boxers punch slower; hand speed stat makes punches faster.
	var speed_factor := lerpf(0.6, 1.0, stamina / 100.0) * hand_speed
	var base_time := PUNCH_EXTEND_TIME * time_factor
	_arm_extend_len[hand] = base_time / maxf(speed_factor, 0.3)
	_arm_phase[hand] = ArmPhase.EXTEND
	_arm_time[hand] = 0.0
	_arm_target[hand] = target
	_arm_kind[hand] = kind
	_arm_hit_done[hand] = false
	_glove_peak[hand] = 0.0
	# Commit to where his head (or body) seems to be. If he leans away after
	# this, the punch sails past.
	if opponent is Boxer:
		_arm_aim_offset[hand] = (opponent as Boxer)._seen_offset[target]
	_arm_counter[hand] = _counter_bonus if _counter_time > 0.0 else 1.0
	_counter_time = 0.0
	# Step in just enough to land, if he is a little out of range.
	var gap := _gap()
	var need := clampf(gap - LAND_AT[kind] - (0.0 if opponent is Boxer else 0.05), 0.0, STEP_IN[kind])
	_step_in = need / (_arm_extend_len[hand] * STEP_SHARE) if gap < LAND_AT[kind] + STEP_IN[kind] + 0.25 else 0.0
	_step_left = _arm_extend_len[hand] * STEP_SHARE
	var chest_xf := Transform3D(parts["chest"].global_basis.orthonormalized(), parts["chest"].global_position)
	_punch_start[hand] = chest_xf.affine_inverse() * get_glove_position(hand)
	stamina = maxf(stamina - cost / cardio, 0.0)
	stamina_long = maxf(stamina_long - cost * 0.12 / cardio, 20.0)
	punches_thrown += 1
	cover_input = false
	# Power from the hips: a small turn of the chest and hips into the punch.
	var chest: RigidBody3D = parts["chest"]
	chest.apply_torque_impulse(Vector3.UP * -turn * power)
	parts["pelvis"].apply_torque_impulse(Vector3.UP * -turn * 0.5 * power)
	return true


# ---------------------------------------------------------------- building

func _build_body(xf: Transform3D) -> void:
	_mat("skin", skin_color)
	_mat("trunks", trunks_color)
	_mat("glove", glove_color)
	_mat("shoe", Color(0.08, 0.08, 0.09))
	_mat("dark", Color(0.12, 0.08, 0.06))

	var p := _make_part("pelvis", xf, Vector3(0, 1.0, 0), 12.0, "body")
	# Heavier-feeling hips and chest keep the balance springs steady.
	p.inertia = Vector3(2.0, 2.0, 2.0)
	_add_box(p, Vector3(0.30, 0.18, 0.20), Vector3.ZERO, "trunks")

	var c := _make_part("chest", xf, Vector3(0, 1.30, 0), 22.0, "body")
	c.inertia = Vector3(1.0, 1.0, 1.0)
	_add_box(c, Vector3(0.38, 0.40, 0.22), Vector3.ZERO, "skin")
	_add_box(c, Vector3(0.39, 0.06, 0.225), Vector3(0, -0.17, 0), "trunks", false)

	var h := _make_part("head", xf, Vector3(0, 1.69, 0), 5.0, "head")
	_add_sphere(h, 0.115, Vector3.ZERO, "skin")
	_add_box(h, Vector3(0.035, 0.045, 0.04), Vector3(0, -0.01, -0.115), "skin", false)  # nose
	var hair := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.122
	hm.height = 0.122
	hm.is_hemisphere = true
	hair.mesh = hm
	hair.position = Vector3(0, 0.01, 0.012)
	hair.material_override = _materials["dark"]
	h.add_child(hair)

	for side in ["l", "r"]:
		var sx := -1.0 if side == "l" else 1.0
		var ua := _make_part("upper_arm_" + side, xf, Vector3(0.23 * sx, 1.31, 0), 2.5, "guard")
		_add_capsule(ua, 0.05, 0.32, Vector3.ZERO, "skin")
		var fa := _make_part("forearm_" + side, xf, Vector3(0.23 * sx, 1.04, 0), 2.0, "guard")
		_add_capsule(fa, 0.045, 0.27, Vector3(0, 0.005, 0), "skin")
		_add_sphere(fa, 0.072, GLOVE_OFFSET, "glove")
		var th := _make_part("thigh_" + side, xf, Vector3(0.1 * sx, 0.71, 0), 8.0, "legs")
		_add_capsule(th, 0.07, 0.44, Vector3.ZERO, "trunks")
		var sh := _make_part("shin_" + side, xf, Vector3(0.1 * sx, 0.29, 0), 4.0, "legs")
		_add_capsule(sh, 0.055, 0.40, Vector3(0, 0.01, 0), "skin")
		_add_box(sh, Vector3(0.10, 0.06, 0.24), Vector3(0, -0.26, -0.05), "shoe")
		_add_glove_sensor(fa, 0 if side == "l" else 1)

	# Joints: pivot point in boxer space, angular limits in degrees
	# (x = bend forward/back, y = twist, z = side to side). null = no limit.
	_add_bone("chest", "pelvis", Vector3(0, 1.10, 0), [-45, 30], [-50, 50], [-25, 25], "torso")
	_add_bone("head", "chest", Vector3(0, 1.55, 0), [-40, 45], [-60, 60], [-30, 30], "head")
	for side in ["l", "r"]:
		var sx := -1.0 if side == "l" else 1.0
		_add_bone("upper_arm_" + side, "chest", Vector3(0.23 * sx, 1.46, 0), null, null, null, "arm_" + side)
		_add_bone("forearm_" + side, "upper_arm_" + side, Vector3(0.23 * sx, 1.16, 0), [-5, 160], [-50, 50], [-10, 10], "arm_" + side)
		_add_bone("thigh_" + side, "pelvis", Vector3(0.1 * sx, 0.92, 0), [-60, 100], [-40, 40], [-45, 45], "legs")
		_add_bone("shin_" + side, "thigh_" + side, Vector3(0.1 * sx, 0.50, 0), [-150, 5], [-10, 10], [-10, 10], "legs")

	for side in ["l", "r"]:
		var sx := -1.0 if side == "l" else 1.0
		_shoulder_in_chest.append(parts["chest"].global_transform.affine_inverse() * (xf * Vector3(0.23 * sx, 1.46, 0)))
	for body in parts.values():
		_total_mass += body.mass


func _mat(key: String, col: Color) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.75 if key != "glove" else 0.35
	_materials[key] = m


func _make_part(part_name: String, xf: Transform3D, local_pos: Vector3, mass_kg: float, zone: String) -> RigidBody3D:
	var b := RigidBody3D.new()
	b.name = part_name
	b.mass = mass_kg
	b.collision_layer = LAYER_TEAM[team]
	b.collision_mask = LAYER_WORLD | LAYER_TEAM[1 - team]
	b.linear_damp = 0.05
	b.angular_damp = 0.8
	b.can_sleep = false
	b.continuous_cd = part_name.begins_with("forearm")
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	pm.bounce = 0.0
	b.physics_material_override = pm
	b.set_meta("zone", zone)
	b.set_meta("boxer", self)
	b.transform = xf * Transform3D(Basis(), local_pos)
	add_child(b)
	parts[part_name] = b
	return b


func _add_shape(b: RigidBody3D, shape: Shape3D, mesh: Mesh, offset: Vector3, mat_key: String, collide := true) -> void:
	if collide:
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = offset
		b.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = offset
	mi.material_override = _materials[mat_key]
	b.add_child(mi)


func _add_box(b: RigidBody3D, size: Vector3, offset: Vector3, mat_key: String, collide := true) -> void:
	var s := BoxShape3D.new()
	s.size = size
	var m := BoxMesh.new()
	m.size = size
	_add_shape(b, s, m, offset, mat_key, collide)


func _add_sphere(b: RigidBody3D, r: float, offset: Vector3, mat_key: String) -> void:
	var s := SphereShape3D.new()
	s.radius = r
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 20
	m.rings = 10
	_add_shape(b, s, m, offset, mat_key)


func _add_capsule(b: RigidBody3D, r: float, height: float, offset: Vector3, mat_key: String) -> void:
	var s := CapsuleShape3D.new()
	s.radius = r
	s.height = height
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = height
	m.radial_segments = 14
	m.rings = 6
	_add_shape(b, s, m, offset, mat_key)


func _add_glove_sensor(forearm: RigidBody3D, hand: int) -> void:
	# A slightly bigger invisible ball around the glove. When it touches the
	# other boxer, we measure how fast the glove was moving: that's the damage.
	var a := Area3D.new()
	a.collision_layer = 0
	a.collision_mask = LAYER_TEAM[1 - team]
	a.monitorable = false
	var cs := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.08
	cs.shape = s
	cs.position = GLOVE_OFFSET
	a.add_child(cs)
	forearm.add_child(a)
	_glove_sensor.append(a)
	a.body_entered.connect(_on_glove_touch.bind(hand))


func _add_bone(child: String, parent: String, pivot_local: Vector3, lim_x, lim_y, lim_z, group: String) -> void:
	var cb: RigidBody3D = parts[child]
	var pb: RigidBody3D = parts[parent]
	var j := Generic6DOFJoint3D.new()
	j.name = "joint_" + child
	var pivot_world := _spawn_xf * pivot_local
	j.transform = Transform3D(_spawn_basis, pivot_world)
	var lims := [lim_x, lim_y, lim_z]
	for axis in 3:
		var lim = lims[axis]
		var flag_on: bool = lim != null
		_set_joint_flag(j, axis, Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, flag_on)
		if flag_on:
			# The joint counts angles the opposite way round to our poses.
			_set_joint_param(j, axis, Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(-lim[1]))
			_set_joint_param(j, axis, Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(-lim[0]))
	add_child(j)
	j.node_a = j.get_path_to(pb)
	j.node_b = j.get_path_to(cb)
	_bones.append({
		"name": child, "body": cb, "parent": pb, "group": group,
		"pivot_child": cb.global_transform.affine_inverse() * pivot_world,
	})


func _set_joint_flag(j: Generic6DOFJoint3D, axis: int, flag: int, on: bool) -> void:
	match axis:
		0: j.set_flag_x(flag, on)
		1: j.set_flag_y(flag, on)
		2: j.set_flag_z(flag, on)


func _set_joint_param(j: Generic6DOFJoint3D, axis: int, param: int, v: float) -> void:
	match axis:
		0: j.set_param_x(param, v)
		1: j.set_param_y(param, v)
		2: j.set_param_z(param, v)


# ---------------------------------------------------------------- every frame

func _physics_process(delta: float) -> void:
	if parts.is_empty():
		return
	_clock += delta
	for k in _relax:
		_relax[k] = maxf(_relax[k] - delta, 0.0)
	_update_facing()
	_update_stamina(delta)
	_update_lean(delta)
	_update_daze(delta)
	_update_arms(delta)
	var pose := _current_pose(delta)
	_last_pose = pose
	_drive_root(delta, pose)
	_drive_joints(pose, delta)
	_store_glove_velocity()


func _update_facing() -> void:
	if opponent == null or is_down:
		return
	var to: Vector3 = opponent.get_center() - get_center()
	to.y = 0
	if to.length() > 0.05:
		_facing = Basis(Vector3.UP, atan2(-to.x, -to.z))


func _update_stamina(delta: float) -> void:
	is_covering = cover_input and not is_down and controls_enabled and not is_punching() and _getup_ramp >= 1.0
	if is_covering:
		cover_time += delta
		stamina = maxf(stamina - COVER_COST_PER_SEC * delta / cardio, 0.0)
	else:
		cover_time = maxf(cover_time - delta * 2.0, 0.0)
	if not is_punching():
		_last_punch_end = minf(_last_punch_end + delta, 10.0)
	else:
		_last_punch_end = 0.0
	if _last_punch_end > 0.35 and not is_covering:
		var regen := 20.0 * cardio * lerpf(0.4, 1.0, stamina_long / 100.0)
		stamina = minf(stamina + regen * delta, stamina_long)
	stamina = minf(stamina, stamina_long)
	# Fresh = full spring strength; tired = weaker, slower everything.
	_strength = lerpf(0.62, 1.0, stamina / 100.0)


func _update_lean(delta: float) -> void:
	_counter_time = maxf(_counter_time - delta, 0.0)
	var want := lean_input.limit_length(1.0) if is_covering else Vector2.ZERO
	_lean = _lean.lerp(want, 1.0 - exp(-LEAN_SPEED * delta))
	for target in 2:
		var real := get_aim_point(target) - get_center()
		_seen_offset[target] = real if _clock < 0.5 else _seen_offset[target].lerp(real, 1.0 - exp(-READ_SPEED * delta))


func is_leaning() -> bool:
	return _lean.length() > 0.45


func _open_counter(bonus: float) -> void:
	_counter_time = COUNTER_WINDOW
	_counter_bonus = bonus


## A punch finished without touching anyone. If he was leaning out of its way,
## that's a slip, and he has a moment to make the other man pay.
func _punch_missed() -> void:
	if not (opponent is Boxer):
		return
	var o := opponent as Boxer
	if o.is_leaning() and not o.is_down and get_center().distance_to(o.get_center()) < 1.35:
		o._open_counter(COUNTER_SLIP)
		o.slipped.emit()


func _update_daze(delta: float) -> void:
	if is_down:
		_down_time += delta
		_getup_timer -= delta
		if _getup_timer <= 0.0 and _getup_timer > -100.0:
			_start_getup()
		return
	daze = maxf(daze - delta * (3.0 if daze < 40.0 else 2.2) * chin, 0.0)
	if _getup_ramp < 1.0:
		_getup_ramp = minf(_getup_ramp + delta / 1.4, 1.0)
		if _getup_ramp >= 1.0:
			got_up.emit()


func _update_arms(delta: float) -> void:
	for hand in 2:
		match _arm_phase[hand]:
			ArmPhase.EXTEND:
				_arm_time[hand] += delta
				_check_curved_contact(hand)
				if _arm_phase[hand] == ArmPhase.EXTEND and _arm_time[hand] >= _arm_extend_len[hand]:
					if not _arm_hit_done[hand]:
						_punch_missed()
					_arm_phase[hand] = ArmPhase.RETRACT
					_arm_time[hand] = 0.0
			ArmPhase.RETRACT:
				_arm_time[hand] += delta
				if _arm_time[hand] >= PUNCH_RETRACT_TIME:
					_arm_phase[hand] = ArmPhase.IDLE


func _current_pose(delta: float) -> Dictionary:
	var pose := Poses.stance()
	var guard_name := "guard"
	if is_covering:
		guard_name = "cover"
	Poses.apply(pose, Poses.arms(guard_name))
	Poses.add_lean(pose, _lean)
	if is_covering and not is_leaning():   # leaning drops the gloves out of the way
		_raise_guard(pose)
	var dip := 0.0
	var chest_yaw := 0.0
	for hand in 2:
		if _arm_phase[hand] == ArmPhase.EXTEND:
			var kind: int = _arm_kind[hand]
			var key := ("jab" if hand == Hand.LEFT else "cross") + ("_head" if _arm_target[hand] == Target.HEAD else "_body")
			Poses.apply(pose, Poses.punch(key))
			if kind != Punch.STRAIGHT:
				Poses.apply(pose, Poses.power_turn(hand == Hand.LEFT, kind == Punch.HOOK, _arm_target[hand] == Target.BODY))
			_aim_arm(pose, hand)
			if _arm_target[hand] == Target.BODY:
				dip = 0.08
			elif kind == Punch.UPPERCUT and _arm_time[hand] < _arm_extend_len[hand] * 0.45:
				dip = 0.06   # sink first, then drive up through the punch
	# Walking: swing the legs while moving.
	var speed := Vector2(parts["pelvis"].linear_velocity.x, parts["pelvis"].linear_velocity.z).length()
	if speed > 0.15 and not is_down:
		_step_phase += delta * (6.0 + speed * 5.0)
		Poses.add_walk(pose, _step_phase, clampf(speed / MOVE_SPEED, 0.0, 1.0), move_input)
	pose["_dip"] = dip + 0.30 * maxf(_lean.y, 0.0) + 0.05 * absf(_lean.x)
	return pose


## Covering up: hold both gloves right in front of the face, close enough
## together that a glove can't get between them, wherever the head is.
func _raise_guard(pose: Dictionary) -> void:
	var chest: RigidBody3D = parts["chest"]
	var to_chest := Transform3D(chest.global_basis.orthonormalized(), chest.global_position).affine_inverse()
	for hand in 2:
		var out := -1.0 if hand == Hand.LEFT else 1.0
		var glove := get_head_position() + _facing * Vector3(out * 0.12, 0.0, -0.11)
		var bases := _arm_ik(_shoulder_in_chest[hand], to_chest * glove, Vector3(out * 0.35, -1.0, -0.2))
		var side := "_l" if hand == Hand.LEFT else "_r"
		pose["upper_arm" + side] = bases[0]
		pose["forearm" + side] = bases[1]


## Straight punches: the fist travels along a straight line from the chin to
## the target (and a little through it), like a real jab or cross. Each frame
## we work out where the fist should be on that line, then bend the shoulder
## and elbow to put it there (this is called "IK"), with the elbow kept
## down and in. Whether the punch lands is still up to physics.
const AIM_AHEAD := 0.022        # seconds
const PUNCH_THROUGH := 0.15     # aim this far past the target (metres)
const PULL_SHORT := 0.17        # and this much shorter when he leans right back
const UPPER_ARM_LEN := 0.30     # together these match the arms you see
const FOREARM_LEN := 0.33       # elbow to the middle of the glove


func _aim_arm(pose: Dictionary, hand: int) -> void:
	if opponent == null or not opponent.has_method("get_aim_point"):
		return
	var chest: RigidBody3D = parts["chest"]
	# The arm trails a moment behind, so aim from where the turning chest is
	# about to be. Otherwise the shoulders drag the fist off line.
	var spin := chest.angular_velocity * AIM_AHEAD
	var turned := chest.global_basis.orthonormalized()
	if spin.length() > 0.001:
		turned = turned.rotated(spin.normalized(), spin.length())
	var to_chest: Transform3D = Transform3D(turned, chest.global_position).affine_inverse()
	var aim: Vector3 = to_chest * _aim_world(hand)
	var shoulder: Vector3 = _shoulder_in_chest[hand]
	var start: Vector3 = _punch_start[hand]
	# Punch through him, unless he pulls back: then it falls short.
	var through := PUNCH_THROUGH
	if opponent is Boxer:
		through -= PULL_SHORT * clampf(-(opponent as Boxer)._lean.y, 0.0, 1.0)
	var end := aim + (aim - start).normalized() * through
	# Fast off the chin and still driving when it lands.
	var t := clampf(_arm_time[hand] / _arm_extend_len[hand] * 1.4, 0.0, 1.0)
	var fist := start.lerp(end, 1.0 - pow(1.0 - t, 1.6))
	var out := -1.0 if hand == Hand.LEFT else 1.0
	var pole := Vector3(out * 0.5, -1.0, 0.3)
	if _arm_kind[hand] != Punch.STRAIGHT:
		fist = to_chest * _curved_fist(chest, hand)
		if _arm_kind[hand] == Punch.HOOK:
			pole = Vector3(out, 0.0, 0.2)
		else:
			pole = Vector3(out * 0.25, -1.0, 0.6)
	var bases := _arm_ik(shoulder, fist, pole)
	var side := "_l" if hand == Hand.LEFT else "_r"
	pose["upper_arm" + side] = bases[0]
	pose["forearm" + side] = bases[1]


## Where the fist of a hook or uppercut should be right now (world space).
## First it loads up (out to the side, or down low), then it whips along a
## curve into the target. Drawn relative to the way he faces, not his chest,
## because the chest is turning into the punch at the same time.
func _curved_fist(chest: RigidBody3D, hand: int) -> Vector3:
	var frame := Transform3D(_facing, get_center())
	var inv := frame.affine_inverse()
	var aim: Vector3 = inv * _aim_world(hand)
	var start: Vector3 = inv * (Transform3D(chest.global_basis.orthonormalized(), chest.global_position) * _punch_start[hand])
	var out := -1.0 if hand == Hand.LEFT else 1.0
	var load_point: Vector3
	var bend: Vector3
	var end: Vector3
	if _arm_kind[hand] == Punch.HOOK:
		load_point = Vector3(out * 0.46, aim.y - 0.04, start.z - 0.04)
		bend = Vector3(out * 0.44, aim.y + 0.02, aim.z - 0.02)
		end = aim + Vector3(-out * 0.22, 0.0, 0.0)
	else:
		load_point = Vector3(out * 0.12, aim.y - 0.40, start.z - 0.10)
		bend = Vector3(out * 0.04, aim.y - 0.04, aim.z + 0.34)
		end = aim + Vector3(0.0, 0.08, -0.04)
	var t: float = clampf(_arm_time[hand] / _arm_extend_len[hand], 0.0, 1.0)
	if t < LOAD_UP:
		return frame * start.lerp(load_point, t / LOAD_UP)
	var s := minf((t - LOAD_UP) / 0.35, 1.0)
	return frame * load_point.lerp(bend, s).lerp(bend.lerp(end, s), s)


## Two-bone IK. Returns [upper arm basis relative to the chest, forearm basis
## relative to the upper arm], for a fist at `target` (chest space).
func _arm_ik(shoulder: Vector3, target: Vector3, pole: Vector3) -> Array:
	var to_t := target - shoulder
	var d := clampf(to_t.length(), 0.12, UPPER_ARM_LEN + FOREARM_LEN - 0.005)
	var dir := to_t.normalized()
	var a := UPPER_ARM_LEN
	var c := FOREARM_LEN
	var shoulder_angle := acos(clampf((a * a + d * d - c * c) / (2.0 * a * d), -1.0, 1.0))
	var elbow_inside := acos(clampf((a * a + c * c - d * d) / (2.0 * a * c), -1.0, 1.0))
	var pole_perp := (pole - dir * pole.dot(dir)).normalized()
	var u := (dir * cos(shoulder_angle) + pole_perp * sin(shoulder_angle)).normalized()
	var elbow := shoulder + u * a
	var f := (shoulder + dir * d - elbow).normalized()
	var bend := f - u * f.dot(u)
	if bend.length() < 0.001:
		bend = -pole_perp
	bend = bend.normalized()
	var y_axis := -u
	var z_axis := -bend
	var x_axis := y_axis.cross(z_axis).normalized()
	var upper := Basis(x_axis, y_axis, z_axis).orthonormalized()
	var fore := Basis(Vector3.RIGHT, PI - elbow_inside)
	return [upper, fore]


## Where this punch is going: it follows him if he walks, but not if he leans.
func _aim_world(hand: int) -> Vector3:
	if opponent is Boxer:
		return opponent.get_center() + _arm_aim_offset[hand]
	return opponent.get_aim_point(_arm_target[hand])


func get_aim_point(target: int) -> Vector3:
	if target == Target.HEAD:
		return parts["head"].global_position + Vector3(0, 0.03, 0)
	return parts["chest"].global_position + Vector3(0, -0.06, 0)


func _drive_root(delta: float, pose: Dictionary) -> void:
	# The hips are held up and steered by a "hand of god" spring, like most
	# physics fighting games do. Weaken it and the boxer sags and stumbles.
	var pelvis: RigidBody3D = parts["pelvis"]
	var support := _support_strength()
	var m := _total_mass
	var p := pelvis.global_position
	var v := pelvis.linear_velocity

	var height: float = STAND_HEIGHT - float(pose.get("_dip", 0.0))
	if is_covering:
		height -= 0.03
	if is_wobbly():
		height -= 0.06 * clampf((daze - 40.0) / 60.0, 0.0, 1.0)
	var weight := 0.0
	for part: RigidBody3D in parts.values():
		weight += part.mass * part.gravity_scale * 9.8
	var fy: float = weight * support + m * (40.0 * (height - p.y) - 12.0 * v.y) * support
	if p.y > height + 0.03:
		fy = minf(fy, weight * support)   # never yank him upward past standing

	# Walking: steer the hips toward the wanted velocity.
	var want := Vector3.ZERO
	if controls_enabled and not is_down and _getup_ramp >= 1.0:
		var mi := move_input.limit_length(1.0)
		var speed := MOVE_SPEED
		if is_covering:
			speed *= 0.35
		elif is_punching():
			speed *= 0.55
		if is_wobbly():
			speed *= 0.6
		var right := _facing.x
		var fwd := -_facing.z
		want = (right * mi.x + fwd * mi.y) * speed
		want += fwd * _spacing(mi.y)
		want = _keep_inside_ring(p, want)
	elif retreat_from != null and not is_down:
		var away: Vector3 = p - retreat_from.get_center()
		away.y = 0.0
		if away.length() < 2.0:
			want = _keep_inside_ring(p, away.normalized() * MOVE_SPEED * 0.6)
	var push := 9.0
	_step_left -= delta
	if _step_left > 0.0 and _step_in > 0.0 and not is_down:
		want = -_facing.z * _step_in
		push = 45.0
	var horiz := Vector3(want.x - v.x, 0, want.z - v.z) * m * push * support
	# Rocked boxers stagger a little.
	if is_wobbly():
		var t := _clock * 2.3 + _sway_seed
		var sway := Vector3(sin(t * 1.7), 0, cos(t * 1.3)) * m * 1.6 * clampf((daze - 40.0) / 60.0, 0.0, 1.0)
		horiz += sway
	pelvis.apply_central_force(Vector3(horiz.x, fy, horiz.z))

	# Keep the hips upright and turned toward the opponent.
	var target_basis: Basis = _facing * Poses.basis_from(pose["pelvis"])
	_turn_toward(pelvis, null, target_basis, 12.0, 45.0 * support, 10.0, delta)


func _gap() -> float:
	if opponent == null:
		return SPACE
	var to: Vector3 = opponent.get_center() - get_center()
	return Vector2(to.x, to.z).length()


## Boxers don't stand chest to chest: ease back out to punching distance
## unless he is walking in, and never quite on top of each other. Returns
## metres per second, minus = backwards.
func _spacing(pressing: float) -> float:
	if not (opponent is Boxer) or (opponent as Boxer).is_down or is_mid_punch():
		return 0.0
	var room := lerpf(SPACE, CROWD, clampf(pressing * 1.5, 0.0, 1.0))
	return -clampf((room - _gap()) * 4.0, 0.0, 1.0)


func _support_strength() -> float:
	if is_down:
		return 0.0
	var s := 1.0
	if is_wobbly():
		s = lerpf(1.0, 0.8, clampf((daze - 40.0) / 60.0, 0.0, 1.0))
	return s * _getup_ramp


func _keep_inside_ring(p: Vector3, want: Vector3) -> Vector3:
	var limit := Ring.INSIDE_HALF - 0.45
	if absf(p.x) > limit and signf(want.x) == signf(p.x):
		want.x = 0.0
	if absf(p.z) > limit and signf(want.z) == signf(p.z):
		want.z = 0.0
	return want


func _drive_joints(pose: Dictionary, delta: float) -> void:
	for b in _bones:
		var group: String = b.group
		var omega := 20.0          # how quickly the part swings to its pose
		var grip := 70.0           # how firmly it holds there (higher = stiffer)
		var max_speed := 20.0      # fastest it may swing (radians per second)
		var mult := _strength
		match group:
			"torso":
				omega = 18.0
				grip = 80.0
			"head":
				omega = 18.0
				grip = 55.0        # a touch looser, so big punches still snap the head
			"legs":
				omega = 20.0
				grip = 80.0
				mult *= _support_strength() if not is_down else 1.0
			"arm_l", "arm_r":
				var hand := Hand.LEFT if group == "arm_l" else Hand.RIGHT
				omega = 22.0
				grip = 70.0
				if _arm_phase[hand] == ArmPhase.EXTEND:
					omega = 55.0
					grip = 160.0 if b.name.begins_with("forearm") else 110.0
					max_speed = (28.0 if hand == Hand.LEFT and _arm_kind[hand] == Punch.STRAIGHT else 34.0) * lerpf(0.7, 1.0, stamina / 100.0) * hand_speed
				elif _arm_phase[hand] == ArmPhase.RETRACT:
					omega = 30.0
					grip = 90.0
					max_speed = 26.0
				elif is_covering:
					# A guard held too long sags: the springs tire.
					mult *= maxf(0.45, 1.0 - cover_time * 0.07)
		if group == "head" and _relax.head > 0.0:
			mult *= 0.1
		elif group == "torso" and _relax.torso > 0.0:
			mult *= 0.25
		elif (group == "arm_l" or group == "arm_r") and _relax.arms > 0.0:
			mult *= 0.3
		if is_wobbly() and group != "arm_l" and group != "arm_r":
			mult *= lerpf(1.0, 0.5, clampf((daze - 40.0) / 60.0, 0.0, 1.0))
		if is_down:
			mult = 0.04
		mult *= lerpf(0.04, 1.0, _getup_ramp)
		var rel: Basis = Poses.to_basis(pose.get(b.name, Vector3.ZERO))
		var target_world: Basis = b.parent.global_basis.orthonormalized() * rel
		_turn_toward(b.body, b.parent, target_world, omega, grip * mult, max_speed, delta)
		_swing_about_joint(b, grip * mult, delta)
		# A conscious boxer holds his own arms and head up; a knocked-down one
		# gets full gravity so he really drops.
		if group != "legs":
			b.body.gravity_scale = lerpf(1.0, 0.25, clampf(mult, 0.0, 1.0))


## The core "spring": swing `body` toward the `target` angle.
## Each physics step we work out the spin that would reach the pose, and
## blend the part's real spin toward it. `grip` sets how hard the blend is,
## so a weak grip lets hits and gravity push the part around.
func _turn_toward(body: RigidBody3D, parent: RigidBody3D, target: Basis, omega: float, grip: float, max_speed: float, delta: float) -> void:
	var cur := body.global_basis.orthonormalized()
	var q := Quaternion(target * cur.inverse())
	if q.w < 0.0:
		q = -q
	var vec := Vector3(q.x, q.y, q.z)
	var s := vec.length()
	var err := Vector3.ZERO
	if s > 1e-6:
		err = vec / s * (2.0 * atan2(s, q.w))
	var want := (err * omega).limit_length(max_speed)
	if parent:
		want += parent.angular_velocity
	var k := 1.0 - exp(-grip * delta)
	body.angular_velocity = body.angular_velocity.lerp(want, k)


## A part that turns around its joint also has to move: an arm swinging at
## the shoulder carries its far end along. Matching that movement means the
## joint doesn't have to drag the part around, so swings come out fast and
## clean instead of sluggish and rubbery.
func _swing_about_joint(b: Dictionary, grip: float, delta: float) -> void:
	var body: RigidBody3D = b.body
	var parent: RigidBody3D = b.parent
	var pivot: Vector3 = body.global_transform * (b.pivot_child as Vector3)
	var pivot_vel := parent.linear_velocity + parent.angular_velocity.cross(pivot - parent.global_position)
	var want := pivot_vel + body.angular_velocity.cross(body.global_position - pivot)
	var k := 1.0 - exp(-grip * delta)
	body.linear_velocity = body.linear_velocity.lerp(want, k)


func _store_glove_velocity() -> void:
	for hand in 2:
		var fa: RigidBody3D = parts["forearm_l" if hand == Hand.LEFT else "forearm_r"]
		var r := fa.global_basis * GLOVE_OFFSET
		_glove_vel[hand] = fa.linear_velocity + fa.angular_velocity.cross(r)
		if _arm_phase[hand] == ArmPhase.EXTEND:
			_glove_peak[hand] = maxf(_glove_peak[hand], _glove_vel[hand].length())


# ---------------------------------------------------------------- hitting

## Punches that begin with the glove near him: hooks, uppercuts and doubled jabs.
func _starts_close(hand: int) -> bool:
	return _arm_kind[hand] != Punch.STRAIGHT or _arm_doubled[hand]


## A glove that was already touching him when the swing starts never "enters"
## again, so hooks and uppercuts check what they touch on every step.
func _check_curved_contact(hand: int) -> void:
	if not _starts_close(hand) or _arm_hit_done[hand] or _arm_time[hand] < _arm_extend_len[hand] * LOAD_UP:
		return
	for body in _glove_sensor[hand].get_overlapping_bodies():
		_on_glove_touch(body, hand)


func _on_glove_touch(other: Node, hand: int) -> void:
	if _arm_hit_done[hand] or _arm_phase[hand] == ArmPhase.IDLE:
		return
	if not other.has_meta("zone"):
		return
	var zone: String = other.get_meta("zone")
	if zone == "legs":
		return
	var target_node = other.get_meta("boxer") if other.has_meta("boxer") else null
	if target_node == self:
		return
	var other_vel := Vector3.ZERO
	if other is RigidBody3D:
		other_vel = (other as RigidBody3D).linear_velocity
	var rel_v: Vector3 = _glove_vel[hand] - other_vel
	var speed := rel_v.length()
	# Brushing his guard while winding up a hook or uppercut isn't the punch
	# landing: keep swinging (see _check_curved_contact).
	if _starts_close(hand) and _arm_phase[hand] == ArmPhase.EXTEND:
		if _arm_time[hand] < _arm_extend_len[hand] * LOAD_UP or speed <= DAMAGE_SPEED_FLOOR:
			return
	var raw := maxf(speed - DAMAGE_SPEED_FLOOR, 0.0) * DAMAGE_PER_SPEED * power
	if _arm_kind[hand] == Punch.HOOK:
		raw *= HOOK_WEIGHT
	elif _arm_kind[hand] == Punch.UPPERCUT:
		raw *= UPPERCUT_WEIGHT
	raw *= _arm_counter[hand]
	# Once the glove meets something, the punch is over: snap the hand back
	# instead of letting the arm fold up against what it hit.
	_arm_hit_done[hand] = true
	if raw <= 0.0 and target_node == opponent:
		_punch_missed()   # only brushed him: if he was leaning away, he slipped it
	if _arm_phase[hand] == ArmPhase.EXTEND:
		_arm_phase[hand] = ArmPhase.RETRACT
		_arm_time[hand] = 0.0
	if raw <= 0.0:
		return
	var info := {
		"attacker": self, "hand": hand, "kind": _arm_kind[hand], "zone": zone, "speed": speed,
		"raw": raw, "dir": rel_v.normalized(), "body": other,
		"point": get_glove_position(hand), "counter": _arm_counter[hand] > 1.0,
	}
	if target_node and target_node.has_method("receive_hit"):
		target_node.receive_hit(info)
	if info.get("damage", 0.0) > 0.0 and zone != "guard":
		punches_landed += 1
		points += info.get("damage", 0.0)
	landed_hit.emit(info)


## Called by the other boxer's glove when it lands on us.
func receive_hit(info: Dictionary) -> void:
	var zone: String = info.zone
	var raw: float = info.raw
	# Punches that clip the arms only count as blocked if he's covering up
	# (as in Fight Night). Otherwise they partly get through to where they
	# were aimed.
	if zone == "guard" and not is_covering:
		var attacker: Boxer = info.attacker
		zone = "head" if attacker._arm_target[info.hand] == Target.HEAD else "body"
		raw *= 0.85
		info["zone"] = zone
		info["through_guard"] = true
	var dmg := raw
	match zone:
		"guard":
			dmg = raw * 0.08
			_open_counter(COUNTER_BLOCK)
			stamina = maxf(stamina - raw * 0.25, 0.0)
		"head":
			dmg = raw * 1.3
		"body":
			dmg = raw * 0.8
	info["damage"] = dmg
	info["victim"] = self
	if is_down:
		info["damage"] = 0.0
		return
	var body: RigidBody3D = info.body
	# The punch pushes the part it hit, and that part goes loose for a moment,
	# so a clean shot visibly snaps the head back or folds the body.
	var push := clampf(raw, 0.0, 40.0) * 0.09 + 0.4
	var loose := clampf(0.08 + dmg / 60.0, 0.08, 0.35)
	match zone:
		"head":
			var head: RigidBody3D = parts["head"]
			head.apply_impulse(info.dir * push * 1.3, info.point - head.global_position)
			_relax.head = loose
			_relax.torso = loose * 0.6
		"body":
			body.apply_impulse(info.dir * push, info.point - body.global_position)
			_relax.torso = loose
		_:
			# Blocked: the gloves get knocked back into his face.
			body.apply_impulse(info.dir * push * 0.8, info.point - body.global_position)
			_relax.arms = 0.12
	match zone:
		"head":
			var gain := (1.0 + head_damage / 120.0) / chin
			gain *= 1.2 if info.get("through_guard", false) else 1.5
			daze += dmg * gain
			head_damage += dmg * 0.5
		"body":
			body_damage += dmg
			stamina = maxf(stamina - dmg * 0.6, 0.0)
			stamina_long = maxf(stamina_long - dmg * 0.25, 20.0)
			daze += dmg * 0.25
	info["wobbled"] = is_wobbly()
	got_hit.emit(info)
	if daze >= 100.0:
		_knock_down()


func _knock_down() -> void:
	is_down = true
	knockdowns += 1
	_down_time = 0.0
	daze = 100.0
	_arm_phase = [ArmPhase.IDLE, ArmPhase.IDLE]
	cover_input = false
	# How long he stays down depends on the damage built up and earlier knockdowns.
	_getup_timer = 3.0 + head_damage * 0.035 + (knockdowns - 1) * 1.8 + randf() * 2.0
	_getup_timer /= chin
	knocked_down.emit()


## Seconds until he would get up on his own (the fight manager compares this
## with the referee's count).
func seconds_until_up() -> float:
	return maxf(_getup_timer, 0.0) + 1.4


## Each tap during the get-up shaves a little time off (player only).
func help_get_up() -> void:
	if is_down:
		_getup_timer = maxf(_getup_timer - 0.12, 1.5 - _down_time)


func stay_down() -> void:
	_getup_timer = -1000.0


func _start_getup() -> void:
	is_down = false
	_getup_ramp = 0.0
	daze = 55.0
	_getup_timer = -1000.0
	var p := get_center()
	_target_xz = Vector2(p.x, p.z)


## Between rounds or at the start: refill and stand tall instantly.
func reset_for_round(full: bool) -> void:
	if full:
		stamina_long = 100.0
	else:
		stamina_long = minf(100.0, stamina_long + 25.0 * cardio)
	stamina = stamina_long
	daze = 0.0
	cover_time = 0.0
	is_down = false
	_getup_ramp = 1.0


func is_resting_on_floor() -> bool:
	return parts["pelvis"].global_position.y < 0.45


## For testing: how far (degrees) each part is from its ghost pose right now.
func debug_pose_errors() -> Dictionary:
	var out := {}
	var pt: Basis = _facing * Poses.basis_from(_last_pose.get("pelvis", Vector3.ZERO))
	out["pelvis"] = rad_to_deg(Quaternion(pt * parts["pelvis"].global_basis.orthonormalized().inverse()).get_angle())
	out["pw"] = parts["pelvis"].angular_velocity.length()
	for b in _bones:
		var rel: Basis = Poses.to_basis(_last_pose.get(b.name, Vector3.ZERO))
		var target: Basis = b.parent.global_basis.orthonormalized() * rel
		var q := Quaternion(target * b.body.global_basis.orthonormalized().inverse())
		out[b.name] = rad_to_deg(q.get_angle()) if q.w >= 0 else rad_to_deg(TAU - q.get_angle())
	return out


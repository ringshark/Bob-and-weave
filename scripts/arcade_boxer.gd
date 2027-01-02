class_name ArcadeBoxer
extends Boxer
## The "animated" test version of a boxer. His body plays recorded boxing
## moves (see arcade_skin.gd), and whether a punch lands is decided by timing
## and distance, not by what the physics gloves happen to touch. Physics still
## moves him around the ring and takes over completely when he is knocked down.
## For now he only has a jab and a cross: other punches turn into those.

# For [jab, cross]:
const LAND_TIME := [0.19, 0.25]     # seconds from the flick to the punch landing
const RECOVER_TIME := [0.26, 0.32]  # and until that hand can go again
const RAW := [5.5, 11.0]            # how hard it lands, before his stats and tiredness
const REACH := 1.40                 # lands if the other man's hips are this close (metres)
const BEST_RANGE := 1.20            # he steps in to get this close ...
const LUNGE := 0.30                 # ... but no further than this

const ROOM := 1.27                  # they drift apart to this when nobody is pressing
const CLOSEST := 1.07               # as close as he can get by walking in
const DODGED := 0.13                # head this far from where it was aimed at = a miss
const BREAKS := 7.0                 # a clean shot at least this hard stops his own punch

var _arms_free := false
var _lunge_left := 0.0              # how much further this punch may step in


func setup(spawn_position: Vector3, face_toward: Vector3) -> void:
	extra_reach = 0.25
	super(spawn_position, face_toward)


func _make_skin() -> BoxerSkin:
	return ArcadeSkin.new()


## The physics arms are only used for falling over, so they must not bump the
## other man while the recorded moves are doing the punching.
func _free_arms() -> void:
	_arms_free = true
	for n in ["upper_arm_l", "upper_arm_r", "forearm_l", "forearm_r"]:
		for other: RigidBody3D in (opponent as Boxer).parts.values():
			parts[n].add_collision_exception_with(other)


func _physics_process(delta: float) -> void:
	if not _arms_free and opponent is Boxer and not (opponent as Boxer).parts.is_empty():
		_free_arms()
	if is_mid_punch():
		_judge_distance(delta)
	super(delta)


## While a punch is on its way he steps in to the right distance, or gives a
## little ground if the other man is coming in too.
func _judge_distance(delta: float) -> void:
	var foe := opponent as Boxer
	var best := BEST_RANGE + (0.10 if foe.is_mid_punch() else 0.0)
	_step_in = clampf((_gap() - best) * 12.0, -1.6, 2.2)
	if _step_in > 0.0:
		_step_in = minf(_step_in, _lunge_left / delta)
		_lunge_left -= _step_in * delta
	_step_left = delta * 2.0


## One punch at a time: the next starts the moment this one has landed.
func is_mid_punch() -> bool:
	return arm_is_extending(0) or arm_is_extending(1)


func throw_punch(hand: int, target: int, _kind: int = Punch.STRAIGHT) -> bool:
	if is_down or not controls_enabled or _getup_ramp < 1.0 or is_mid_punch():
		return false
	if _arm_phase[hand] == ArmPhase.RETRACT and _arm_time[hand] < RECOVER_TIME[hand] * DOUBLE_UP:
		return false
	var cost := (JAB_COST if hand == Hand.LEFT else CROSS_COST) + (2.0 if target == Target.BODY else 0.0)
	var quick := lerpf(0.7, 1.0, stamina / 100.0) * hand_speed
	_arm_extend_len[hand] = LAND_TIME[hand] / maxf(quick, 0.4)
	_arm_phase[hand] = ArmPhase.EXTEND
	_arm_time[hand] = 0.0
	_arm_target[hand] = target
	_arm_kind[hand] = Punch.STRAIGHT
	_arm_hit_done[hand] = false
	# Commit to where his head (or body) seems to be right now.
	_arm_aim_offset[hand] = (opponent as Boxer)._seen_offset[target]
	_arm_counter[hand] = _counter_bonus if _counter_time > 0.0 else 1.0
	_counter_time = 0.0
	_lunge_left = LUNGE if _gap() < REACH + LUNGE + 0.2 else 0.0
	stamina = maxf(stamina - cost / cardio, 0.0)
	stamina_long = maxf(stamina_long - cost * 0.12 / cardio, 20.0)
	punches_thrown += 1
	cover_input = false
	if skin:
		(skin as ArcadeSkin).begin_punch(hand)
	return true


## Change a punch that has only just started from the head to the body. It
## takes a touch longer to get there, so the fist can bend its path.
func redirect(hand: int, target: int) -> void:
	if _arm_phase[hand] != ArmPhase.EXTEND or _arm_target[hand] == target:
		return
	if _arm_time[hand] > _arm_extend_len[hand] * 0.85:
		return
	_arm_target[hand] = target
	_arm_aim_offset[hand] = (opponent as Boxer)._seen_offset[target]
	_arm_time[hand] *= 1.35
	_arm_extend_len[hand] *= 1.35
	stamina = maxf(stamina - 2.0 / cardio, 0.0)
	if skin:
		(skin as ArcadeSkin).bend_punch()


func _update_arms(delta: float) -> void:
	for hand in 2:
		if _arm_phase[hand] == ArmPhase.IDLE:
			continue
		_arm_time[hand] += delta
		if _arm_phase[hand] == ArmPhase.EXTEND:
			if _arm_time[hand] >= _arm_extend_len[hand]:
				_arm_phase[hand] = ArmPhase.RETRACT
				_arm_time[hand] = 0.0
				_land(hand)
		elif _arm_time[hand] >= RECOVER_TIME[hand]:
			_arm_phase[hand] = ArmPhase.IDLE


## The punch is at full reach: did it land, and on what?
func _land(hand: int) -> void:
	var foe := opponent as Boxer
	if foe.is_down or _gap() > REACH:
		return
	var target: int = _arm_target[hand]
	var moved: Vector3 = foe.get_aim_point(target) - foe.get_center() - _arm_aim_offset[hand]
	if foe.is_leaning() and moved.length() > DODGED:
		foe._open_counter(COUNTER_SLIP)
		foe.slipped.emit()
		return
	var zone := "head" if target == Target.HEAD else "body"
	if foe.is_covering and not foe.is_leaning():
		zone = "guard"
	var raw: float = RAW[hand] * power * lerpf(0.55, 1.0, stamina / 100.0) * randf_range(0.8, 1.2) * _arm_counter[hand]
	var at := foe.get_aim_point(target) + foe.get_facing_basis() * Vector3(0, 0, -0.12)
	if foe.skin:
		at = foe.skin.surface(zone)
	var side := 0.25 if hand == Hand.LEFT else -0.25
	var body: String = {"head": "head", "body": "chest", "guard": "forearm_r" if hand == Hand.LEFT else "forearm_l"}[zone]
	var info := {
		"attacker": self, "hand": hand, "kind": Punch.STRAIGHT, "zone": zone, "speed": 9.0,
		"raw": raw, "dir": (_facing * Vector3(side, 0.12, -1.0)).normalized(), "body": foe.parts[body],
		"point": at, "counter": _arm_counter[hand] > 1.0,
	}
	_arm_hit_done[hand] = true
	foe.receive_hit(info)
	if info.get("damage", 0.0) > 0.0 and zone != "guard":
		punches_landed += 1
		points += info.damage
	landed_hit.emit(info)


## A clean, solid shot stops whatever he was throwing.
func receive_hit(info: Dictionary) -> void:
	super(info)
	if info.zone == "guard" or info.raw < BREAKS:
		return
	for hand in 2:
		if _arm_phase[hand] == ArmPhase.EXTEND:
			_arm_phase[hand] = ArmPhase.RETRACT
			_arm_time[hand] = 0.0


## What the physics gloves touch doesn't matter here.
func _on_glove_touch(_other: Node, _hand: int) -> void:
	pass


func _spacing(pressing: float) -> float:
	if (opponent as Boxer).is_down or is_mid_punch():
		return 0.0
	var room := lerpf(ROOM, CLOSEST, clampf(pressing * 1.5, 0.0, 1.0))
	return -clampf((room - _gap()) * 6.0, 0.0, 1.3)

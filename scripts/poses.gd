class_name Poses
extends RefCounted
## The "ghost poses": target angles for each body part, in degrees.
##
## Each entry is Vector3(bend forward, twist, lean sideways) of a part
## relative to the part it hangs from. Arms hang straight down at 0,0,0;
## a positive first number swings an arm forward. The boxer's springs pull
## the real body toward these angles, so editing a number here changes how
## he stands or punches. Right-arm poses are the left-arm poses mirrored.


static func stance() -> Dictionary:
	return {
		"pelvis": Vector3(0, 0, 0),
		"chest": Vector3(-8, 0, 0),
		"head": Vector3(6, 0, 0),
		"thigh_l": Vector3(20, 0, -5),
		"shin_l": Vector3(-30, 0, 0),
		"thigh_r": Vector3(0, 0, 5),
		"shin_r": Vector3(-25, 0, 0),
	}


static func arms(kind: String) -> Dictionary:
	match kind:
		"cover":
			# High guard: gloves up by the temples, forearms in front of the face.
			var d := _both_arms(Vector3(34, 0, 26), Vector3(158, 0, 0))
			d["chest"] = Vector3(-14, 0, 0)
			d["head"] = Vector3(14, 0, 0)
			return d
		_:
			# Normal guard: gloves up by the cheeks, a little apart, elbows in.
			# Straight punches can split it; covering up closes the gap.
			return _both_arms(Vector3(38, 0, 12), Vector3(142, 0, 0))


static func punch(kind: String) -> Dictionary:
	match kind:
		"jab_head":
			return {"upper_arm_l": Vector3(93, 0, 10), "forearm_l": Vector3(4, 0, 0),
				"chest": Vector3(-13, -36, 0), "pelvis": Vector3(-4, -12, 0), "head": Vector3(10, 20, 0)}
		"jab_body":
			return {"upper_arm_l": Vector3(72, 0, 12), "forearm_l": Vector3(12, 0, 0),
				"chest": Vector3(-26, -34, 0), "pelvis": Vector3(-6, -12, 0), "head": Vector3(18, 20, 0)}
		"cross_head":
			return {"upper_arm_r": Vector3(93, 0, -5), "forearm_r": Vector3(4, 0, 0),
				"chest": Vector3(-14, 38, 0), "pelvis": Vector3(-4, 16, 0), "head": Vector3(10, -20, 0)}
		"cross_body":
			return {"upper_arm_r": Vector3(72, 0, -6), "forearm_r": Vector3(12, 0, 0),
				"chest": Vector3(-28, 36, 0), "pelvis": Vector3(-6, 16, 0), "head": Vector3(18, -20, 0)}
	return {}


## Hooks and uppercuts: the hips and chest turn hard into the punch.
static func power_turn(left: bool, hook: bool, body: bool) -> Dictionary:
	var dir := -1.0 if left else 1.0
	var turn := 34.0 if hook else 24.0
	var out := {"chest": Vector3(-16.0 if body else -6.0, turn * dir, 0), "pelvis": Vector3(0, 12.0 * dir, 0)}
	if body:
		out["head"] = Vector3(12, 0, 0)
	return out


## Leaning while covered up: sideways to slip, forward to duck, or back.
static func add_lean(pose: Dictionary, lean: Vector2) -> void:
	var pitch := (-16.0 if lean.y > 0.0 else -20.0) * lean.y
	pose["chest"] += Vector3(pitch, 0, -23.0 * lean.x)
	pose["pelvis"] += Vector3(pitch * 0.35, 0, -14.0 * lean.x)
	pose["head"] += Vector3(-pitch * 0.7, 0, 10.0 * lean.x)


static func add_walk(pose: Dictionary, phase: float, amount: float, move: Vector2) -> void:
	# Swing the legs in turn so the boxer steps instead of gliding.
	var swing := 20.0 * amount
	var s := sin(phase)
	var c := cos(phase)
	var side := clampf(move.x, -1.0, 1.0)
	pose["thigh_l"] += Vector3(s * swing, 0, s * swing * 0.5 * side)
	pose["thigh_r"] += Vector3(-s * swing, 0, -s * swing * 0.5 * side)
	pose["shin_l"] += Vector3(-maxf(c, 0.0) * 28.0 * amount, 0, 0)
	pose["shin_r"] += Vector3(-maxf(-c, 0.0) * 28.0 * amount, 0, 0)


static func apply(pose: Dictionary, extra: Dictionary) -> void:
	for k in extra:
		pose[k] = extra[k]


## A pose entry is either angles in degrees or a ready-made rotation (Basis).
static func to_basis(v) -> Basis:
	if v is Basis:
		return v
	return basis_from(v)


static func basis_from(deg: Vector3) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(deg.x), deg_to_rad(deg.y), deg_to_rad(deg.z)))


static func _both_arms(upper_left: Vector3, fore_left: Vector3) -> Dictionary:
	return {
		"upper_arm_l": upper_left, "forearm_l": fore_left,
		"upper_arm_r": Vector3(upper_left.x, -upper_left.y, -upper_left.z),
		"forearm_r": Vector3(fore_left.x, -fore_left.y, -fore_left.z),
	}

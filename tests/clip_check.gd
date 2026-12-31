extends Node
## Measures how cleanly the visible gloves land, using the real model mesh.
## Run with --clip. For every drawn frame it finds how deep any point of a
## glove is inside the other man's head or body, and for every clean hit how
## far the glove is from the skin at the moment of impact.

# The visible head, measured from the model: middle (from the head bone) and size.
const HEAD_MID := Vector3(0, 0.111, -0.034)
const HEAD_SIZE := Vector3(0.096, 0.128, 0.117)
const BODY_SIZE := Vector3(0.18, 0.30, 0.146)

var skins := []
var verts := []                 # per hand: [[bone, point in bone space], ...]
var head_in := []
var body_in := []
var glove_in := []
var gaps := []
var pending := []
var timing := []
var foot_was := {}
var foot_jump := []             # how far a drawn foot moves per frame (cm)
var foot_steps := 0
var foot_quick := 0             # steps begun within 0.1 s of that foot landing
var frames := 0


func setup(boxers: Array) -> void:
	process_priority = 100
	for b in boxers:
		var s: BoxerSkin = b.find_children("*", "BoxerSkin", true, false)[0]
		skins.append(s)
		b.landed_hit.connect(func(i): if i.zone in ["head", "body", "guard"]: pending.append([boxers.find(b), i.hand, i.zone]))
		b.landed_hit.connect(func(i): _note_timing(b, i))
	var mi: MeshInstance3D = skins[0].find_children("*", "MeshInstance3D", true, false)[0]
	verts = [[], []]
	for si in mi.mesh.get_surface_count():
		var a := mi.mesh.surface_get_arrays(si)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: int = a[Mesh.ARRAY_BONES].size() / v.size()
		for i in range(0, v.size(), 2):
			var k := 0
			for j in n:
				if a[Mesh.ARRAY_WEIGHTS][i * n + j] > a[Mesh.ARRAY_WEIGHTS][i * n + k]:
					k = j
			var bind: int = a[Mesh.ARRAY_BONES][i * n + k]
			var bone := String(mi.skin.get_bind_name(bind))
			if bone == "":
				bone = skins[0]._skel.get_bone_name(mi.skin.get_bind_bone(bind))
			if "Hand" in bone:
				var id: int = skins[0]._skel.find_bone(bone.replace(":", "_"))
				verts[0 if "Left" in bone else 1].append([id, mi.skin.get_bind_pose(bind) * v[i]])


## Did the hit count on the way out, or only as the hand was coming back?
func _note_timing(b: Boxer, i: Dictionary) -> void:
	var late: float = b._arm_time[i.hand] if b._arm_phase[i.hand] == Boxer.ArmPhase.RETRACT else 0.0
	timing.append([["straight", "hook", "uppercut"][i.kind] + (" L" if i.hand == 0 else " R"), i.zone, late, i.raw])


func _glove(s: BoxerSkin, hand: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var xf := {}
	for e in verts[hand]:
		if not xf.has(e[0]):
			xf[e[0]] = s._skel.global_transform * s._skel.get_bone_global_pose(e[0])
		out.append(xf[e[0]] * e[1])
	return out


## Distance of the nearest glove point from the surface (minus = inside).
func _gap(points: PackedVector3Array, mid: Transform3D, size: Vector3) -> float:
	var best := 9.0
	var inv := mid.affine_inverse()
	for p in points:
		var q := (inv * p)
		var k := (q / size).length()
		best = minf(best, q.length() * (1.0 - 1.0 / maxf(k, 0.01)))
	return best


func _bone(s: BoxerSkin, bone: String, at: Vector3) -> Transform3D:
	var p: Transform3D = s._pose[bone]
	var b: Basis = (p.basis * s._rest[bone].basis.inverse()).orthonormalized()
	return Transform3D(b, p.origin + b * at)


func _mid(g: PackedVector3Array) -> Vector3:
	var m := Vector3.ZERO
	for p in g:
		m += p / g.size()
	return m


## Jittery feet show up as jumps, or as steps straight after a step.
func _watch_feet() -> void:
	frames += 1
	for me in 2:
		if skins[me]._boxer.is_down or skins[me]._planted < 1.0:
			foot_was.clear()
			continue
		for i in 2:
			var at: Vector3 = skins[me]._pose["LeftFoot" if i == 0 else "RightFoot"].origin
			var moving: bool = skins[me]._feet[i].t < 1.0
			var was: Array = foot_was.get(me * 2 + i, [at, moving, 99])
			foot_jump.append(at.distance_to(was[0]) * 100.0)
			if at.distance_to(was[0]) > 0.09 and get_parent().main.options.has("clipwhere"):
				print("JUMP t=%.2f boxer %d foot %d %.1f cm, step at %.2f, planted spot moved %.1f, hips-to-ankle %.2f, stage '%s'" % [get_parent()._t, me, i, at.distance_to(was[0]) * 100.0, skins[me]._feet[i].t, skins[me]._feet[i].at.distance_to(was[3]) * 100.0 if was.size() > 3 else 0.0, at.distance_to(skins[me]._pose["LeftUpLeg" if i == 0 else "RightUpLeg"].origin), skins[me]._style._stage[skins[me]._style._last_hand]])
			if moving and not was[1]:
				foot_steps += 1
				if was[2] < 6:
					foot_quick += 1
			foot_was[me * 2 + i] = [at, moving, 0 if moving else was[2] + 1, skins[me]._feet[i].at]


func _process(_d: float) -> void:
	_watch_feet()
	for me in 2:
		var s: BoxerSkin = skins[me]
		var o: BoxerSkin = skins[1 - me]
		if o._boxer.is_down or s._boxer.is_down:
			pending.clear()   # a knockout punch: he is already falling
			continue
		for hand in 2:
			if s._style._stage[hand] == "" and s._style._hold[hand] < 0.1:
				continue
			var g := _glove(s, hand)
			var h := _gap(g, _bone(o, "Head", HEAD_MID), HEAD_SIZE)
			var b := _gap(g, _bone(o, "Spine1", Vector3(0, 0.06, 0.0)), BODY_SIZE)
			if h < -0.03 and get_parent().main.options.has("clipwhere"):
				print("WHERE t=%.2f boxer %d hand %d stage '%s' hold %.2f zone '%s' depth %.1f covering %s planted %.2f fist-to-hand %.3f" % [get_parent()._t, me, hand, s._style._stage[hand], s._style._hold[hand], s._style.hit_zone[hand], -h * 100.0, o._boxer.is_covering, s._planted, s._fist[hand].distance_to(_mid(g))])
			head_in.append(maxf(-h, 0.0))
			body_in.append(maxf(-b, 0.0))
			var mid := Vector3.ZERO
			for p in g:
				mid += p / g.size()
			var near := 9.0
			for other in 2:
				var m2 := Vector3.ZERO
				var g2 := _glove(o, other)
				for p in g2:
					m2 += p / g2.size()
				near = minf(near, mid.distance_to(m2))
			glove_in.append(maxf(0.17 - near, 0.0))
			for q in pending.duplicate():
				if q[0] == me and q[1] == hand:
					pending.erase(q)
					gaps.append([q[2], h if q[2] == "head" else (b if q[2] == "body" else near - 0.18)])


func report() -> void:
	for e in [["head", head_in], ["body", body_in], ["other glove", glove_in]]:
		var bad: Array = e[1].filter(func(x): return x > 0.02)
		print("CLIP into %s: worst %.1f cm, %d of %d punching frames deeper than 2 cm" % [e[0], e[1].max() * 100.0, bad.size(), e[1].size()])
	for z in ["head", "body", "guard"]:
		var g: Array = gaps.filter(func(x): return x[0] == z).map(func(x): return x[1] * 100.0)
		if g.is_empty():
			continue
		g.sort()
		print("LANDING on %s: %d hits, gap at impact median %.1f cm, from %.1f to %.1f, %d within 3 cm" % [z, g.size(), g[g.size() / 2], g[0], g[-1], g.filter(func(x): return absf(x) <= 3.0).size()])
	var late := timing.filter(func(x): return x[2] > 0.001)
	print("TIMING %d of %d hits only counted on the way back" % [late.size(), timing.size()])
	for x in late:
		print("  LATE %s on %s, %.2f s after full reach, raw damage %.1f" % x)
	foot_jump.sort()
	print("FEET %.1f steps a second each man, %d of %d steps began right after the last, foot travel per frame: 99th percentile %.1f cm, most %.1f cm" % [foot_steps / 2.0 / (frames / 60.0), foot_quick, foot_steps, foot_jump[int(foot_jump.size() * 0.99)], foot_jump[-1]])

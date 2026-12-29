class_name CameraRig
extends Node3D
## Over-the-shoulder camera. It follows your boxer's hips (not his head, or
## every punch you take would shake the view), looks toward the opponent,
## eases instead of snapping, and pulls back when the boxers are far apart.

enum View { SHOULDER, OPPONENT_DOWN, PLAYER_DOWN, OVERVIEW, SIDE }

var player: Boxer
var opponent: Node3D
var view := View.SHOULDER

var _arm: SpringArm3D
var _cam: Camera3D
var _trauma := 0.0
var _noise_t := 0.0
var _started := false


func setup(p: Boxer, o: Node3D) -> void:
	player = p
	opponent = o
	_arm = SpringArm3D.new()
	_arm.collision_mask = Ring.LAYER_ROPES
	var probe := SphereShape3D.new()
	probe.radius = 0.12
	_arm.shape = probe
	_arm.margin = 0.05
	add_child(_arm)
	_cam = Camera3D.new()
	_cam.fov = 62.0
	_cam.near = 0.05
	_arm.add_child(_cam)
	_cam.make_current()


## Add shake. 0.2 = small bump, 0.6 = big hit.
func shake(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


func _process(delta: float) -> void:
	if player == null or opponent == null:
		return
	# Use real time so the camera keeps easing during hit freezes.
	var dt := delta / maxf(Engine.time_scale, 0.0001)
	dt = minf(dt, 0.1)
	var me := player.get_center()
	var them: Vector3 = opponent.get_center()
	var flat := Vector3(them.x - me.x, 0, them.z - me.z)
	var dist := maxf(flat.length(), 0.3)
	var fwd := flat / dist
	var right := fwd.cross(Vector3.UP).normalized()

	var pivot: Vector3
	var look: Vector3
	var length: float
	var fov: float
	match view:
		View.OPPONENT_DOWN:
			pivot = Vector3(me.x, 1.3, me.z) + right * 0.7
			look = Vector3(them.x, 0.35, them.z)
			length = 1.6
			fov = 58.0
		View.PLAYER_DOWN:
			pivot = Vector3(me.x, 0.7, me.z) + right * 1.3
			look = Vector3(me.x, 0.3, me.z)
			length = 0.6
			fov = 60.0
		View.SIDE:
			pivot = me.lerp(them, 0.5) + Vector3(0, 1.3, 0) + right * 0.1
			look = me.lerp(them, 0.5) + Vector3(0, 0.2, 0)
			length = 2.6
			fov = 50.0
		View.OVERVIEW:
			var mid := me.lerp(them, 0.5)
			pivot = Vector3(mid.x, 1.5, mid.z) + right * 1.0
			look = Vector3(mid.x, 1.1, mid.z)
			length = 2.6
			fov = 55.0
		_:
			# Just above and to the right of your boxer's shoulder.
			pivot = Vector3(me.x, 0, me.z) + right * 0.55 + Vector3(0, 1.85, 0)
			var their_chest := Vector3(them.x, 1.3, them.z)
			look = their_chest - right * 0.12
			length = 1.0 + dist * 0.35
			fov = 62.0 + clampf(dist - 1.0, 0.0, 2.5) * 6.0

	if view == View.SIDE:
		# look along the boxers' right side so the camera sits beside them
		pivot = look + right * -0.01
		var xf := Transform3D(Basis.looking_at(-right, Vector3.UP), look)
		global_transform = xf
		_arm.spring_length = length
		_cam.fov = fov
		return
	var target_xf := Transform3D(Basis.looking_at(look - pivot, Vector3.UP), pivot)
	if not _started:
		global_transform = target_xf
		_arm.spring_length = length
		_started = true
	else:
		var w := 1.0 - exp(-7.0 * dt)
		var wr := 1.0 - exp(-6.0 * dt)
		var q := global_basis.get_rotation_quaternion().slerp(target_xf.basis.get_rotation_quaternion(), wr)
		global_transform = Transform3D(Basis(q), global_position.lerp(pivot, w))
		_arm.spring_length = lerpf(_arm.spring_length, length, w)
	_cam.fov = lerpf(_cam.fov, fov, 1.0 - exp(-4.0 * dt))

	# Fading shake on the lens offsets.
	_trauma = maxf(_trauma - dt * 1.6, 0.0)
	_noise_t += dt * 30.0
	var k := _trauma * _trauma
	_cam.h_offset = sin(_noise_t * 1.13) * 0.06 * k
	_cam.v_offset = cos(_noise_t * 0.91) * 0.05 * k


func camera() -> Camera3D:
	return _cam

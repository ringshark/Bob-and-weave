extends Node
## How far apart do they fight, and how far does each punch reach?
## --test=x --range-log : distances during a fight, and how straight the arm is when punches land
var main
var dists := []
var at_throw := []
var straight := []
var bent := []                  # how far the back leans forward (degrees)
var looks := []                 # how far the face points down (degrees)


func _ready() -> void:
	process_priority = 100
	for b in [main.red, main.blue]:
		b.landed_hit.connect(func(i): if i.zone != "guard" and i.kind == 0: pending.append([b, i.hand]))
		seen[b] = 0


var pending := []
var seen := {}


func _gap() -> float:
	var a: Vector3 = main.red.get_center()
	var b: Vector3 = main.blue.get_center()
	return Vector2(a.x - b.x, a.z - b.z).length()


func _process(_d: float) -> void:
	if main.red.is_down or main.blue.is_down or not main.red.controls_enabled:
		pending.clear()
		return
	dists.append(_gap())
	for b in seen:
		if b.punches_thrown != seen[b]:
			seen[b] = b.punches_thrown
			at_throw.append(_gap())
	for b in seen:
		var k: BoxerSkin = b.skin
		var up: Vector3 = b.get_facing_basis().inverse() * (k._pose["Neck"].origin - k._pose["Hips"].origin)
		bent.append(rad_to_deg(atan2(-up.z, up.y)))
		var face: Vector3 = k._shape("head").basis * Vector3(0, 0, -1)
		looks.append(-rad_to_deg(asin(face.y)))
	for p in pending:
		var sk: BoxerSkin = p[0].skin
		var s := "Left" if p[1] == 0 else "Right"
		var a: Vector3 = sk._pose[s + "Arm"].origin
		var e: Vector3 = sk._pose[s + "ForeArm"].origin
		var h: Vector3 = sk._pose[s + "Hand"].origin
		straight.append(180.0 - rad_to_deg((e - a).angle_to(h - e)))
	pending.clear()


func report() -> void:
	for x in [["apart, whole fight (m)", dists], ["apart when throwing (m)", at_throw], ["elbow when a straight lands (180 = straight)", straight], ["back leaning forward (degrees)", bent], ["face pointing down (degrees)", looks]]:
		var v: Array = x[1]
		if v.is_empty():
			continue
		v.sort()
		print("RANGE %s: middle %.2f, usual spread %.2f to %.2f" % [x[0], v[v.size() / 2], v[v.size() / 10], v[v.size() * 9 / 10]])

class_name BoxerSkin
extends Node3D
## The character you see. The physics body (boxer.gd) is invisible; this wraps
## the 3D model from art/ around it, bending the model's skeleton every frame
## to match where physics has put the hips, chest, head, arms and legs.
## It only copies the physics. It never pushes back, so looks can change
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
const GLOVE_CENTER := Vector3(0.665, 1.03, 0.075)
const BONE := "mixamorig_"

var _boxer: Boxer
var _skel: Skeleton3D
var _rest := {}                 # bone name -> resting place, turned to face our way
var _id := {}
var _pose := {}                 # bone name -> where it is this frame


func setup(b: Boxer) -> void:
	_boxer = b
	top_level = true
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
	_follow()


func _process(_delta: float) -> void:
	_follow()


func _follow() -> void:
	var pelvis := _part("pelvis")
	var chest := _part("chest")
	var head := _part("head")
	global_transform = Transform3D(Basis(), pelvis.origin)

	# Torso: the hips follow the hips; the spine shares out the bend between
	# hips and chest, and the neck shares the bend between chest and head.
	var hips: Transform3D = _rest["Hips"]
	_place("Hips", Transform3D(pelvis.basis * hips.basis, pelvis.origin + pelvis.basis * (hips.origin - Vector3(0, 1.0, 0))))
	_turn("Spine", "Hips", _between(pelvis.basis, chest.basis, 0.33))
	_turn("Spine1", "Spine", _between(pelvis.basis, chest.basis, 0.67))
	_turn("Spine2", "Spine1", chest.basis)
	_turn("Neck", "Spine2", _between(chest.basis, head.basis, 0.5))
	_turn("Head", "Neck", head.basis)

	for left in [true, false]:
		_arm(left, chest.basis)
		_leg(left)


func _arm(left: bool, chest: Basis) -> void:
	var s := "Left" if left else "Right"
	var p := "_l" if left else "_r"
	var upper := _part("upper_arm" + p)
	var fore := _part("forearm" + p)
	_turn(s + "Shoulder", "Spine2", chest)
	# His arms are a little longer than the physics arms, so instead of copying
	# angles we put his glove exactly where the physics glove is and bend the
	# elbow to suit, on the same side as the physics elbow.
	var shoulder: Vector3 = _pose[s + "Shoulder"] * _local(s + "Shoulder", s + "Arm").origin
	var glove := fore * Boxer.GLOVE_OFFSET
	var elbow_hint := upper * Vector3(0, -0.14, 0)
	var rest_shoulder: Vector3 = _rest[s + "Arm"].origin
	var rest_elbow: Vector3 = _rest[s + "ForeArm"].origin
	var rest_glove := Vector3(-GLOVE_CENTER.x if left else GLOVE_CENTER.x, GLOVE_CENTER.y, -GLOVE_CENTER.z)
	var a := rest_shoulder.distance_to(rest_elbow)
	var c := rest_elbow.distance_to(rest_glove)
	var to_glove := glove - shoulder
	var d := clampf(to_glove.length(), absf(a - c) + 0.01, a + c - 0.001)
	var dir := to_glove.normalized()
	var hint := elbow_hint - shoulder
	var side := (hint - dir * hint.dot(dir)).normalized()
	var ang := acos(clampf((a * a + d * d - c * c) / (2.0 * a * d), -1.0, 1.0))
	var elbow := shoulder + (dir * cos(ang) + side * sin(ang)) * a
	_aim(s + "Arm", shoulder, upper.basis, rest_elbow - rest_shoulder, elbow - shoulder)
	_aim(s + "ForeArm", elbow, fore.basis, rest_glove - rest_elbow, glove - elbow)


func _leg(left: bool) -> void:
	var s := "Left" if left else "Right"
	var p := "_l" if left else "_r"
	var thigh := _part("thigh" + p)
	var shin := _part("shin" + p)
	var hip: Vector3 = _pose["Hips"] * _local("Hips", s + "UpLeg").origin
	_aim(s + "UpLeg", hip, thigh.basis, _rest[s + "Leg"].origin - _rest[s + "UpLeg"].origin, -thigh.basis.y)
	var knee: Vector3 = _pose[s + "UpLeg"] * _local(s + "UpLeg", s + "Leg").origin
	_aim(s + "Leg", knee, shin.basis, _rest[s + "Foot"].origin - _rest[s + "Leg"].origin, -shin.basis.y)
	# Standing feet lie flat on the canvas; a man who is down has loose ankles.
	var flat := 0.0 if _boxer.is_down else 0.85
	_turn(s + "Foot", s + "Leg", _between(shin.basis, _boxer.get_facing_basis(), flat))


func _part(part_name: String) -> Transform3D:
	var b: RigidBody3D = _boxer.parts[part_name]
	return Transform3D(b.global_basis.orthonormalized(), b.global_position)


func _between(a: Basis, b: Basis, amount: float) -> Basis:
	return Basis(Quaternion(a).slerp(Quaternion(b), amount))


## Where `bone` sits compared with its parent when the model is at rest.
func _local(parent: String, bone: String) -> Transform3D:
	return _rest[parent].affine_inverse() * _rest[bone]


## Hang a bone on its parent, turned by `b` away from its resting angle.
func _turn(bone: String, parent: String, b: Basis) -> void:
	_place(bone, Transform3D(b * _rest[bone].basis, _pose[parent] * _local(parent, bone).origin))


## Point a limb along `want`. `b` is the physics limb's rotation, which decides
## how the limb is rolled; `rest_dir` is where the limb points in the model.
func _aim(bone: String, at: Vector3, b: Basis, rest_dir: Vector3, want: Vector3) -> void:
	var hang := Basis(Quaternion(rest_dir.normalized(), Vector3.DOWN))
	var fix := Basis(Quaternion(-b.y, want.normalized()))
	_place(bone, Transform3D(fix * b * hang * _rest[bone].basis, at))


func _place(bone: String, world: Transform3D) -> void:
	_pose[bone] = world
	var here := Transform3D(world.basis, world.origin - global_position)
	var id: int = _id[bone]
	var parent := _skel.get_bone_parent(id)
	if parent >= 0:
		var pw: Transform3D = _pose[_skel.get_bone_name(parent).trim_prefix(BONE)]
		here = pw.affine_inverse() * world
	_skel.set_bone_pose(id, here)

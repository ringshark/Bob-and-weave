class_name Ring
extends Node3D
## Builds the ring and the arena around it out of simple shapes.

const INSIDE_HALF := 2.9        # half the width of the canvas inside the ropes (m)
const LAYER_ROPES := 8          # extra layer so the camera can bump into ropes only
const ROPE_HEIGHTS := [0.45, 0.85, 1.25]


func _ready() -> void:
	_build_floor()
	_build_ropes()
	_build_lights()


func _mat(col: Color, rough := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	return m


func _static_box(size: Vector3, pos: Vector3, col: Color, layer := 1) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = layer
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = _mat(col)
	sb.add_child(mi)
	sb.position = pos
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	sb.physics_material_override = pm
	add_child(sb)
	return sb


func _build_floor() -> void:
	var w := INSIDE_HALF * 2.0 + 1.0
	_static_box(Vector3(w, 0.2, w), Vector3(0, -0.1, 0), Color(0.78, 0.80, 0.84))
	# Apron edge and the arena floor far below the ring.
	var skirt := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(w + 0.05, 1.0, w + 0.05)
	skirt.mesh = sm
	skirt.material_override = _mat(Color(0.08, 0.10, 0.22))
	skirt.position = Vector3(0, -0.71, 0)
	add_child(skirt)
	var ground := MeshInstance3D.new()
	var gm := PlaneMesh.new()
	gm.size = Vector2(60, 60)
	ground.mesh = gm
	ground.material_override = _mat(Color(0.05, 0.05, 0.06))
	ground.position = Vector3(0, -1.2, 0)
	add_child(ground)
	# Rows of dim "crowd" blocks around the ring.
	var crowd_mat := _mat(Color(0.12, 0.11, 0.13))
	for side in 4:
		for row in 3:
			var cm := MeshInstance3D.new()
			var cb := BoxMesh.new()
			cb.size = Vector3(16, 0.6 + row * 0.6, 1.2)
			cm.mesh = cb
			cm.material_override = crowd_mat
			var dist := 6.5 + row * 1.3
			cm.position = Vector3(0, -1.2 + (0.6 + row * 0.6) * 0.5, -dist)
			cm.rotate_y(side * PI * 0.5)
			cm.position = cm.position.rotated(Vector3.UP, side * PI * 0.5)
			add_child(cm)


func _build_ropes() -> void:
	var h := INSIDE_HALF + 0.15
	var corners := [Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)]
	var pad_colors := [Color(0.75, 0.1, 0.1), Color(0.9, 0.9, 0.9), Color(0.1, 0.2, 0.7), Color(0.9, 0.9, 0.9)]
	for i in 4:
		var c: Vector2 = corners[i]
		_static_box(Vector3(0.12, 1.45, 0.12), Vector3(c.x, 0.72, c.y), Color(0.75, 0.75, 0.78), 1 | LAYER_ROPES)
		var pad := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.2, 1.2, 0.2)
		pad.mesh = pm
		pad.material_override = _mat(pad_colors[i])
		pad.position = Vector3(c.x, 0.8, c.y)
		add_child(pad)
	var rope_mat := _mat(Color(0.85, 0.85, 0.85), 0.4)
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var mid := (a + b) * 0.5
		var length := a.distance_to(b)
		for y in ROPE_HEIGHTS:
			var sb := StaticBody3D.new()
			sb.collision_layer = 1 | LAYER_ROPES
			sb.collision_mask = 0
			var cs := CollisionShape3D.new()
			var shape := CylinderShape3D.new()
			shape.radius = 0.03
			shape.height = length
			cs.shape = shape
			sb.add_child(cs)
			var mi := MeshInstance3D.new()
			var mesh := CylinderMesh.new()
			mesh.top_radius = 0.025
			mesh.bottom_radius = 0.025
			mesh.height = length
			mesh.radial_segments = 8
			mi.mesh = mesh
			mi.material_override = rope_mat
			sb.add_child(mi)
			sb.position = Vector3(mid.x, y, mid.y)
			# Cylinders stand up by default; lay them along the ring side.
			var along := Vector3(b.x - a.x, 0, b.y - a.y).normalized()
			sb.basis = Basis.looking_at(along, Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
			add_child(sb)


func _build_lights() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-62, 30, 0)
	sun.light_energy = 0.75
	sun.shadow_enabled = true
	add_child(sun)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0, 4.5, 0)
	fill.omni_range = 9.0
	fill.light_energy = 0.6
	add_child(fill)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.03, 0.03, 0.05)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.55, 0.62)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)

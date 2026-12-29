class_name HeavyBag
extends Node3D
## A heavy bag hanging from a chain, for practising punches (build step 2).

signal got_hit(info: Dictionary)

var bag: RigidBody3D
var last_damage := 0.0
var hits := 0


func setup(pos: Vector3) -> void:
	var anchor := StaticBody3D.new()
	anchor.position = pos + Vector3(0, 2.7, 0)
	anchor.collision_layer = 0
	add_child(anchor)

	bag = RigidBody3D.new()
	bag.mass = 35.0
	bag.position = pos + Vector3(0, 1.25, 0)
	bag.collision_layer = Boxer.LAYER_TEAM[1]
	bag.collision_mask = Boxer.LAYER_WORLD | Boxer.LAYER_TEAM[0]
	bag.angular_damp = 1.5
	bag.linear_damp = 0.3
	bag.can_sleep = false
	bag.set_meta("zone", "bag")
	bag.set_meta("boxer", self)
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.2
	shape.height = 1.0
	cs.shape = shape
	bag.add_child(cs)
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.2
	mesh.bottom_radius = 0.2
	mesh.height = 1.0
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.35, 0.12, 0.08)
	m.roughness = 0.6
	mi.material_override = m
	bag.add_child(mi)
	# The chain, drawn as a thin rod from the top of the bag to the ceiling hook.
	var chain := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.012
	cm.bottom_radius = 0.012
	cm.height = 0.95
	chain.mesh = cm
	chain.position = Vector3(0, 0.97, 0)
	var chm := StandardMaterial3D.new()
	chm.albedo_color = Color(0.6, 0.6, 0.6)
	chm.metallic = 0.8
	chain.material_override = chm
	bag.add_child(chain)
	add_child(bag)

	var pin := PinJoint3D.new()
	pin.position = anchor.position
	add_child(pin)
	pin.node_a = pin.get_path_to(anchor)
	pin.node_b = pin.get_path_to(bag)


func get_center() -> Vector3:
	return Vector3(bag.global_position.x, 1.0, bag.global_position.z)


func get_aim_point(target: int) -> Vector3:
	return bag.global_position + Vector3(0, 0.3 if target == 0 else -0.05, 0)


func receive_hit(info: Dictionary) -> void:
	var dmg: float = info.raw
	info["damage"] = dmg
	info["victim"] = self
	last_damage = dmg
	hits += 1
	bag.apply_impulse(info.dir * (2.0 + dmg * 0.6), info.point - bag.global_position)
	got_hit.emit(info)

extends Node
## Automatic checks, run from the command line (not needed to play).
## Example: godot --path . -- --mode=bag --test=punch --quit=8

var main
var _t := 0.0
var _shots: Array = []
var _shot_dir := "/tmp"
var _quit := 30.0
var _test := ""
var _log_every := 5.0
var _next_log := 0.0
var _events := []
var _min_pelvis := 99.0
var _max_speed := 0.0
var _bag_hits := []
var _zone_counts := {}
var _dmg := []
var _max_daze := {}
var _err_sum := 0.0
var _part_err := {}
var _err_n := 0
var _head_wobble := 0.0
var _clip: Node
var _range: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var o: Dictionary = main.options
	_test = o.get("test", "")
	_quit = float(o.get("quit", "30"))
	_shot_dir = o.get("shotdir", "/tmp")
	if o.has("shots"):
		for s in o["shots"].split(","):
			_shots.append(float(s))
	_log_every = float(o.get("logevery", "5"))
	await get_tree().process_frame
	if main.red:
		main.red.knocked_down.connect(func(): _events.append("%.1f red down" % _t))
		main.red.got_up.connect(func(): _events.append("%.1f red up" % _t))
	if main.blue:
		main.blue.knocked_down.connect(func(): _events.append("%.1f blue down" % _t))
		main.blue.got_up.connect(func(): _events.append("%.1f blue up" % _t))
	if main.bag:
		main.bag.got_hit.connect(func(info): _bag_hits.append("%.2f %s dmg=%.1f speed=%.2f" % [_t, "jab" if info.hand == 0 else "cross", info.damage, info.speed]))
	for b in [main.red, main.blue]:
		if b:
			b.got_hit.connect(func(info): var key: String = "%s>%s:%s" % ["jab" if info.hand == 0 else "cross", "head" if info.attacker._arm_target[info.hand] == 0 else "body", info.body.name]; _zone_counts[key] = _zone_counts.get(key, 0) + 1; if main.options.has("printhits"): print("HIT t=%.2f %s part=%s dmg=%.1f glove_y=%.2f head_y=%.2f dist=%.2f" % [_t, info.zone, info.body.name, info.damage, info.point.y, info.victim.get_head_position().y, (info.point - info.victim.get_head_position()).length()]); _dmg.append(info.damage))
	if o.has("range-log"):
		_range = load("res://tests/range_check.gd").new()
		_range.main = main
		add_child(_range)
	if _test == "combo":
		var c: Node = load("res://tests/combo_check.gd").new()
		c.main = main
		add_child(c)
	if o.has("clip"):
		_clip = load("res://tests/clip_check.gd").new()
		add_child(_clip)
		_clip.setup([main.red, main.blue])
	if main.fight:
		main.fight.finished.connect(func(r): _events.append("%.1f finished %s" % [_t, r]))


func _physics_process(delta: float) -> void:
	_t += delta
	for b in [main.red, main.blue]:
		if b == null:
			continue
		for p: RigidBody3D in b.parts.values():
			var v := p.linear_velocity.length()
			_max_speed = maxf(_max_speed, v)
			if not p.global_position.is_finite():
				print("NaN position!")
				get_tree().quit(2)
		_max_daze[b.display_name] = maxf(_max_daze.get(b.display_name, 0.0), b.daze)
		if not b.is_down:
			_min_pelvis = minf(_min_pelvis, b.get_center().y) if _t > 1.5 else _min_pelvis
	if main.red and not main.red.is_down and _t > 2.0:
		var errs: Dictionary = main.red.debug_pose_errors()
		for k in errs:
			_part_err[k] = _part_err.get(k, 0.0) + errs[k]
			if k != "pw" and k != "pelvis" and not k.begins_with("upper_arm") and not k.begins_with("forearm"):
				_err_sum += errs[k]
				_err_n += 1
		_head_wobble += main.red.parts["head"].angular_velocity.length() * delta
	if _test == "career" and not _done.has("career"):
		_done["career"] = true
		_career_checks()
	if _test == "flow":
		_flow_script()
	if _test == "punch":
		_punch_script()
	if _test == "kd" and not _done.has("kd") and _t > 4.0:
		_done["kd"] = true
		main.blue.daze = 95.0
		main.blue.head_damage = float(main.options.get("hd", "0"))
		main.blue.receive_hit({"attacker": main.red, "hand": 1, "zone": "head", "raw": 12.0, "dir": Vector3(0, 0, -1), "body": main.blue.parts["head"], "point": main.blue.get_head_position(), "speed": 6.0, "counter": false})
	if _test == "fxdemo":
		for k in [[3.0, "head", 0.8], [3.6, "body", 0.5], [4.2, "guard", 0.3]]:
			if not _done.has(k[0]) and _t >= k[0]:
				_done[k[0]] = true
				var pt: Vector3 = main.blue.get_head_position() if k[1] != "body" else main.blue.parts["chest"].global_position
				HitFx.instance.show_hit(pt, k[1], k[2], true)
				main.hud.flash_hurt(0.6)
	if _test == "touch":
		_touch_script()
	if main.options.has("lean") and main.blue:
		# Blue leans just after each punch starts: --lean=left/right/back/duck/hold
		var way: Dictionary = {"left": Vector2(-1, 0), "right": Vector2(1, 0), "back": Vector2(0, -1), "duck": Vector2(0, 1), "hold": Vector2(-1, 0), "none": Vector2.ZERO}
		var in_cycle := fposmod(_t, 0.75)
		main.blue.cover_input = main.options.lean != "none" or in_cycle > 0.4 or in_cycle < 0.3
		main.blue.lean_input = way[main.options.lean] if main.options.lean == "hold" or in_cycle > 0.65 or in_cycle < 0.25 else Vector2.ZERO
		if not _done.has("slips"):
			_done["slips"] = true
			main.blue.slipped.connect(func(): _slips += 1)
	if _test == "slipflick":
		# The opponent punches at the head; the thumb flicks --early=<seconds> after each one starts.
		var tick := int(_t * 120) % 150
		var d: float = (main.blue.get_center() - main.red.get_center()).length()
		main.blue.move_input = Vector2(0, clampf((d - 1.27) * 3.0, -1, 1))
		if not _done.has("slips"):
			_done["slips"] = true
			main.red.slipped.connect(func(): _slips += 1)
		if _t > 3.0 and tick == 60:
			main.blue.throw_punch(int(_t) % 2, 0, 0)
			_done["thrown"] = _done.get("thrown", 0) + 1
		if _t > 3.0 and tick == 60 + int(float(main.options.get("early", "0")) * 120):
			main.touch.slip.emit([Vector2(-1, 0), Vector2(1, 0), Vector2(0, 1), Vector2(0, -1)][int(_t) % 4])
		if _t + delta >= _quit:
			print("SLIPFLICK early=%s: slipped %d of %d" % [main.options.get("early", "0"), _slips, _done.get("thrown", 0)])
	if _test == "buttons":
		_buttons_script()
	if _test == "counter" and main.blue:
		_counter_script()
	if _test == "spar":
		# red walks to range and jabs/crosses at the head of an idle blue.
		var d: float = (main.blue.get_center() - main.red.get_center()).length()
		main.red.move_input = Vector2(0, clampf((d - float(main.options.get("range", "0.8"))) * 3.0, -1, 1))
		if int(_t * 120) % 90 == 0 and _t > 3.0:
			main.red.throw_punch(int(_t * 120) / 90 % 2, int(main.options.get("tgt", "0")), int(main.options.get("kind", "0")))
	if main.options.has("trace") and _t < 5.5:
		# Glove path of every punch, in the boxer's own space (x right, y up, z back).
		var inv: Basis = main.red.get_facing_basis().inverse()
		for hand in 2:
			if main.red.arm_is_extending(hand):
				var g: Vector3 = main.red.get_glove_position(hand)
				print("TRACE %.3f hand %d t=%.2f glove %s target %s speed %.1f" % [_t, hand, main.red._arm_time[hand] / main.red._arm_extend_len[hand],
					str((inv * (g - main.red.get_center())).snapped(Vector3.ONE * 0.01)), str((inv * (main.blue.get_aim_point(main.red._arm_target[hand]) - main.red.get_center())).snapped(Vector3.ONE * 0.01)), main.red._glove_vel[hand].length()])
	if main.options.has("closeup") and _t > 0.5:
		# --closeup=<height>: a camera right in front of the opponent, for checking the character model.
		if not _done.has("cam"):
			var cam := Camera3D.new()
			cam.fov = 40
			main.add_child(cam)
			_done["cam"] = cam
		var at: Vector3 = main.blue.get_center()
		at.y = float(main.options.closeup)
		_done["cam"].look_at_from_position(at + main.blue.get_facing_basis() * (Basis(Vector3.UP, deg_to_rad(float(main.options.get("around", "-32")))) * Vector3(0, 0.05, -float(main.options.get("far", "1.3")))), at)
		_done["cam"].make_current()
	if _test == "walk" and main.blue and _t > 2.3:
		# The opponent walks a square: in, right, out, left.
		main.blue.move_input = [Vector2(0, 1), Vector2(1, 0), Vector2(0, -1), Vector2(-1, 0)][int(_t - 2.3) % 4]
	if main.options.has("feet") and int(_t * 120) % 12 == 0:
		# Where each foot really is, compared with the hips (right, forward) and the floor.
		var bx: Boxer = main.blue
		var sk: BoxerSkin = bx.find_children("*", "BoxerSkin", true, false)[0]
		var line := "FEET %.2f v=%.2f" % [_t, bx.parts["pelvis"].linear_velocity.length()]
		for n in ["LeftFoot", "RightFoot"]:
			var at: Vector3 = sk._pose[n].origin
			var rel: Vector3 = bx.get_facing_basis().inverse() * (at - bx.get_center())
			line += "  %s (%.2f, %.2f) height %.2f" % [n, rel.x, -rel.z, at.y]
		print(line)
	if _test == "pd" and int(_t * 120) % 30 == 0:
		var errs: Dictionary = main.red.debug_pose_errors()
		var line := "%.2f" % _t
		for k in errs:
			line += " %s=%d" % [k.replace("upper_arm", "ua").replace("forearm", "fa"), int(errs[k])]
		print(line)

	if _t >= _next_log:
		_next_log += _log_every
		_log()
	if not _shots.is_empty() and _t >= _shots[0]:
		var at: float = _shots.pop_front()
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/shot_%06.2f.png" % [_shot_dir, at])
	if _t >= _quit:
		_summary()
		get_tree().quit()


var _done := {}


## The whole career loop by finger taps: train, FIGHT, back to the gym.
## Run with --mode=gym --test=flow --roundlen=3 --save=user://flow.cfg --quit=60
static var _flow_step := 0

func _flow_script() -> void:
	if _t < 0.5:
		return
	match _flow_step:
		0:
			DirAccess.remove_absolute(main.options.save)
			_flow_step = 1
			Main.go("gym", get_tree())
		1:
			if _tap_button("Heavy bag  +1"):
				_flow_step = 2
		2:
			if _t > 1.0 and _tap_button("FIGHT"):
				_check("tapping a drill trains it", main.career.levels.power == 4)
				_flow_step = 3
		3:
			if main.fight and _tap_button("Back to the gym"):
				_check("FIGHT starts the career fight with trained stats", is_equal_approx(main.red.power, Career.multiplier(4)))
				_flow_step = 4
		4:
			if main.fight == null and _t > 1.0:
				var c: Career = main.career
				_check("result is saved and you're back in the gym", c.wins + c.losses + c.draws == 1 and c.sessions >= 2)
				DirAccess.remove_absolute(main.options.save)
				_flow_step = 5
				get_tree().quit()


func _tap_button(text: String) -> bool:
	for b in main.find_children("*", "Button", true, false):
		if b.text == text and not b.disabled and not b.is_queued_for_deletion() and b.is_visible_in_tree() and b.size.x > 0:
			var at: Vector2 = b.get_global_rect().get_center()
			_touch(0, at, true)
			_touch(0, at, false)
			return true
	return false


## Training, results and saving, on a throwaway save file.
func _career_checks() -> void:
	var path := "user://career_test.cfg"
	DirAccess.remove_absolute(path)
	var c := Career.load_save(path)
	_check("new career starts at level 3 with 2 sessions", c.levels.power == 3 and c.sessions == 2 and c.rung == 0)
	_check("training adds a level", c.train("power") and c.levels.power == 4 and c.sessions == 1)
	c.train("chin")
	_check("no sessions, no training", not c.train("speed") and c.levels.speed == 3)
	c.record_result("KO:red")
	_check("a KO win moves up the ladder", c.rung == 1 and c.wins == 1 and c.knockouts == 1 and c.sessions == 2)
	c.record_result("DECISION:blue")
	c.record_result("DRAW:none")
	_check("a loss or draw stays put", c.rung == 1 and c.losses == 1 and c.draws == 1 and c.sessions == 4)
	var again := Career.load_save(path)
	_check("save and load", again.levels == c.levels and again.rung == 1 and again.sessions == 4 and again.wins == 1)
	for i in 3:
		again.record_result("TKO:red")
	_check("beating everyone makes you champion", again.is_champion() and again.next_opponent().name == "Marcus Bell")
	again.start_over()
	_check("start over wipes it", Career.load_save(path).rung == 0 and Career.load_save(path).levels.power == 3)
	DirAccess.remove_absolute(path)


func _check(what: String, ok: bool) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])
func _punch_script() -> void:
	var steps := [[2.5, 0, 0], [3.5, 1, 0], [4.5, 0, 1], [5.5, 1, 1], [6.5, 0, 0], [6.7, 1, 0]]
	for i in steps.size():
		if not _done.has(i) and _t >= steps[i][0]:
			_done[i] = true
			if i == 0:
				_print_pose("guard (idle)")
			main.red.throw_punch(steps[i][1], steps[i][2])
			get_tree().create_timer(0.14).timeout.connect(func(): _print_extended(steps[i][1]))


func _print_extended(hand: int) -> void:
	var b: Boxer = main.red
	var g := b.get_glove_position(hand)
	var local := b.get_facing_basis().inverse() * (g - b.get_center())
	print("  extended hand %d glove local=%s peak_speed=%.2f" % [hand, str(local.snapped(Vector3.ONE * 0.01)), b.last_glove_peak_speed(hand)])


func _print_pose(label: String) -> void:
	var b: Boxer = main.red
	print("POSE ", label)
	var errs: Dictionary = b.debug_pose_errors()
	for k in errs:
		print("  %-12s err %.1f deg" % [k, errs[k]])
	var inv := b.get_facing_basis().inverse()
	for hand in 2:
		print("  glove %d local %s" % [hand, str((inv * (b.get_glove_position(hand) - b.get_center())).snapped(Vector3.ONE * 0.01))])
	print("  head local %s" % str((inv * (b.get_head_position() - b.get_center())).snapped(Vector3.ONE * 0.01)))
	var lowest := 99.0
	for n in ["shin_l", "shin_r"]:
		var sh: RigidBody3D = b.parts[n]
		lowest = minf(lowest, (sh.global_transform * Vector3(0, -0.29, -0.05)).y)
	print("  pelvis y %.3f  lowest foot y %.3f" % [b.get_center().y, lowest])


func _log() -> void:
	var line := "t=%.1f" % _t
	for b in [main.red, main.blue]:
		if b == null:
			continue
		line += " | %s pos=%s st=%d/%d daze=%d hd=%d pts=%d thrown=%d landed=%d kd=%d%s" % [
			b.display_name, str(Vector2(b.get_center().x, b.get_center().z).snapped(Vector2.ONE * 0.01)), int(b.stamina), int(b.stamina_long),
			int(b.daze), int(b.head_damage), int(b.points), b.punches_thrown, b.punches_landed, b.knockdowns, " DOWN" if b.is_down else ""]
	if main.red and main.blue:
		if main.fight:
			line += " | state=%d" % main.fight.state
		line += " | dist=%.2f" % Vector2(main.red.get_center().x - main.blue.get_center().x, main.red.get_center().z - main.blue.get_center().z).length()
	print(line)


func _summary() -> void:
	if _clip:
		_clip.report()
	if _range:
		_range.report()
	print("SUMMARY t=%.1f min_pelvis_standing=%.3f max_part_speed=%.2f" % [_t, _min_pelvis, _max_speed])
	for e in _events:
		print("  event ", e)
	print("  NOODLE mean body pose error %.1f deg, head spin %.1f rad total" % [_err_sum / maxf(_err_n, 1), _head_wobble])
	var pe := ""
	for k in _part_err:
		pe += "%s=%.1f " % [k, _part_err[k] / maxf(_err_n / 8.0, 1.0)]
	print("  per part ", pe)
	print("  max daze ", _max_daze)
	print("  zones ", _zone_counts)
	print("  slips %d of %d punches" % [_slips, main.red.punches_thrown if main.red else 0])
	var heads := 0
	for k in _zone_counts:
		if k.ends_with(":head"):
			heads += _zone_counts[k]
	print("  clean head contacts ", heads)
	if not _dmg.is_empty():
		_dmg.sort()
		print("  damage per hit: min %.1f median %.1f max %.1f" % [_dmg[0], _dmg[_dmg.size() / 2], _dmg[-1]])
	for h in _bag_hits:
		print("  bag ", h)
	if main.fight:
		print("  fight state=%d result=%s" % [main.fight.state, main.fight.result])


func _touch(idx: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = get_viewport().get_final_transform() * pos   # game units -> window pixels
	e.pressed = pressed
	Input.parse_input_event(e)


func _drag(idx: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = get_viewport().get_final_transform() * pos   # game units -> window pixels
	Input.parse_input_event(e)


## Button controls. Run with --mode=arcade --blueidle --test=buttons --quit=11
func _buttons_script() -> void:
	var v: Vector2 = get_viewport().get_visible_rect().size
	var b: Boxer = main.red
	var tc: ButtonControls = main.touch
	tc._px_per_mm = 720.0 / 65.0     # the scale a phone uses, whatever this window is
	var jab := tc.pad_center("jab")
	var cross := tc.pad_center("cross")
	var block := tc.pad_center("block")
	var left := Vector2(v.x * 0.2, v.y * 0.7)
	var said := func(what: String): print("buttons: %s -> thrown=%d covering=%s lean=%s move=%s, last punch hand %d target %d" % [what, b.punches_thrown, b.is_covering, str(b._lean.snapped(Vector2.ONE * 0.1)), str(b.move_input.snapped(Vector2.ONE * 0.1)), b.skin._punch, b._arm_target[maxi(b.skin._punch, 0)]])
	if not _done.has("hits"):
		_done["hits"] = true
		b.landed_hit.connect(func(i): print("buttons:    landed on the ", i.zone))
	var steps := {
		2.6: func(): _touch(0, left, true); _drag(0, left - Vector2(0, 110)),
		3.0: func(): said.call("drag up (want move forward)"),
		3.8: func(): _touch(0, left - Vector2(0, 110), false),
		3.9: func(): said.call("stopped, then lifted (want no lean)"),
		4.0: func(): _touch(1, jab, true),
		4.02: func(): said.call("touched JAB (want 1 thrown, hand 0, target 0)"),
		4.05: func(): _touch(1, jab, false),
		4.6: func(): _touch(1, cross, true),
		4.64: func(): _drag(1, cross + Vector2(2, 20)),
		4.68: func(): _drag(1, cross + Vector2(4, 50)),
		4.70: func(): said.call("CROSS swiped down (want 2 thrown, hand 1, target 1)"),
		4.8: func(): _touch(1, cross + Vector2(4, 50), false),
		5.6: func(): _touch(1, jab, true),
		5.68: func(): _touch(1, jab, false); _touch(2, cross, true),
		5.75: func(): _touch(2, cross, false),
		6.1: func(): said.call("quick JAB, CROSS (want 4 thrown)"),
		6.8: func(): _touch(1, block, true),
		7.0: func(): said.call("holding BLOCK (want covering)"),
		7.1: func(): _drag(1, block.lerp(jab, 0.5)),
		7.14: func(): _drag(1, jab),
		7.18: func(): said.call("slid from BLOCK onto JAB (want 5 thrown, not covering)"),
		7.3: func(): _touch(1, jab, false),
	}
	var flicks := [["left", Vector2(-1, 0)], ["right", Vector2(1, 0)], ["up", Vector2(0, -1)], ["down", Vector2(0, 1)]]
	for i in 4:
		var at := 8.0 + i * 0.7
		var d: Vector2 = flicks[i][1]
		steps[at] = func(): _touch(0, left, true)
		steps[at + 0.03] = func(): _drag(0, left + d * 30.0)
		steps[at + 0.06] = func(): _drag(0, left + d * 60.0)
		steps[at + 0.08] = func(): _touch(0, left + d * 60.0, false)
		steps[at + 0.25] = func(): said.call("left thumb flicked %s (want a lean)" % flicks[i][0])
	steps[10.8] = func(): said.call("afterwards (want no lean)")
	for at in steps:
		if _t >= at and not _done.has(at):
			_done[at] = true
			steps[at].call()


func _touch_script() -> void:
	var v: Vector2 = get_viewport().get_visible_rect().size
	var b: Boxer = main.red
	var tc: TouchControls = main.touch
	tc._px_per_mm = 720.0 / 65.0     # the scale a phone uses, whatever this window is
	var pad: Vector2 = tc._cover_pad_center()
	var steps := {
		3.0: func(): _touch(0, Vector2(v.x * 0.2, v.y * 0.7), true),
		3.05: func(): _drag(0, Vector2(v.x * 0.2, v.y * 0.7 - 60)),
		3.3: func(): print("touch: stick up -> move_input=%s (want forward)" % str(b.move_input)),
		3.35: func(): _drag(0, Vector2(v.x * 0.2, v.y * 0.7 + 260)),
		3.4: func(): _drag(0, Vector2(v.x * 0.2, v.y * 0.7 + 250)),
		3.6: func(): print("touch: thumb dragged far down then back a bit -> move_input=%s (want backward, stick followed)" % str(b.move_input)),
		3.7: func(): _touch(0, Vector2(v.x * 0.2, v.y * 0.7 + 220), false),
		3.75: func(): print("touch: released -> move_input=%s" % str(b.move_input)),
		4.6: func(): _touch(1, Vector2(v.x * 0.8, v.y * 0.3), true),
		4.65: func(): _touch(1, Vector2(v.x * 0.8, v.y * 0.3), false),
		4.68: func(): _say_punch("plain tap (want left hand, straight, head)"),
		5.5: func(): _touch(2, pad, true),
		5.8: func(): print("touch: holding cover pad -> covering=%s thrown=%d" % [b.is_covering, b.punches_thrown]),
		5.82: func(): _touch(0, Vector2(v.x * 0.2, v.y * 0.7), true),
		5.84: func(): _drag(0, Vector2(v.x * 0.2 - 90, v.y * 0.7)),
		5.88: func(): print("touch: cover + left thumb left -> lean=%s move=%s (want lean left, no walking)" % [str(b.lean_input), str(b.move_input)]),
		5.89: func(): _touch(0, Vector2(v.x * 0.2 - 90, v.y * 0.7), false),
		5.9: func(): _touch(2, pad, false),
		6.0: func(): print("touch: let go of cover -> covering=%s" % b.is_covering),
	}
	# One lifted flick each way, then a one-two without lifting the thumb.
	var dirs := [[-1, -1], [1, -1], [-1, 0], [1, 0], [-1, 1], [1, 1]]
	for i in dirs.size():
		var at := 7.0 + i
		var from := Vector2(v.x * 0.8, v.y * (0.3 if i % 2 == 0 else 0.8))
		steps[at] = func(): _touch(1, from, true)
		steps[at + 0.03] = func(): _drag(1, from + Vector2(dirs[i][0], dirs[i][1]) * 50.0)
		steps[at + 0.06] = func(): _say_punch("flick %s from %s" % [str(dirs[i]), "high" if i % 2 == 0 else "low"])
		steps[at + 0.09] = func(): _touch(1, from + Vector2(dirs[i][0], dirs[i][1]) * 50.0, false)
	var c := Vector2(v.x * 0.8, v.y * 0.3)
	steps[14.0] = func(): _count = b.punches_thrown; _touch(1, c, true)
	steps[14.03] = func(): _drag(1, c + Vector2(-50, -50))
	steps[14.08] = func(): _drag(1, c + Vector2(-5, 0))
	steps[14.13] = func(): _drag(1, c + Vector2(50, -50))
	steps[14.18] = func(): _drag(1, c)
	steps[14.23] = func(): _touch(1, c, false)
	steps[14.5] = func(): print("touch: one-two without lifting -> %d punches (want 2)" % (b.punches_thrown - _count))
	# The same, but sloppy: the thumb only comes half way back between flicks.
	var mm: float = tc._px_per_mm
	var path := [Vector2(0, 0), Vector2(-5, -5), Vector2(-8, -8), Vector2(-5, -5), Vector2(-3, -3), Vector2(0, -5), Vector2(3, -8), Vector2(6, -10)]
	for i in path.size():
		steps[15.0 + i * 0.03] = (func(): _count = b.punches_thrown; _touch(1, c, true)) if i == 0 else (func(): _drag(1, c + path[i] * mm))
	steps[15.26] = func(): _touch(1, c + path[-1] * mm, false)
	steps[15.6] = func(): print("touch: sloppy one-two -> %d punches (want 2), last hand %d (want 1)" % [b.punches_thrown - _count, b.skin._style._last_hand])
	# One long flick and a lazy return is still only one punch.
	var lone := [Vector2(0, 0), Vector2(-5, -5), Vector2(-9, -9), Vector2(-12, -10), Vector2(-8, -7), Vector2(-4, -3), Vector2(-1, 0), Vector2(1, 1)]
	for i in lone.size():
		steps[16.2 + i * 0.03] = (func(): _count = b.punches_thrown; _touch(1, c, true)) if i == 0 else (func(): _drag(1, c + lone[i] * mm))
	steps[16.46] = func(): _touch(1, c + lone[-1] * mm, false)
	steps[16.9] = func(): print("touch: one long flick and back -> %d punches (want 1)" % (b.punches_thrown - _count))
	for k in steps:
		if not _done.has(k) and _t >= k:
			_done[k] = true
			steps[k].call()


var _count := 0
func _say_punch(what: String) -> void:
	var b: Boxer = main.red
	for hand in 2:
		if b.arm_is_extending(hand):
			print("touch: %s -> %s, %s" % [what, TouchControls.PUNCH_NAMES[b._arm_kind[hand]][hand], ["head", "body"][b._arm_target[hand]]])
			return
	print("touch: %s -> NOTHING" % what)


var _slips := 0
## Blue blocks (then slips) a red punch and hits back: is the reply a counter?
func _counter_script() -> void:
	var red: Boxer = main.red
	var blue: Boxer = main.blue
	var d: float = (blue.get_center() - red.get_center()).length()
	red.move_input = Vector2(0, clampf((d - 1.0) * 3.0, -1, 1))
	if not _done.has("cs"):
		_done["cs"] = true
		blue.landed_hit.connect(func(i): print("counter test: %.2f blue lands, counter=%s raw=%.1f" % [_t, i.counter, i.raw]))
		red.landed_hit.connect(func(i): print("counter test: %.2f red lands on %s" % [_t, i.zone]))
		blue.slipped.connect(func(): print("counter test: %.2f blue slips" % _t))
	var steps := {
		3.5: func(): blue.throw_punch(1, 0),
		5.0: func(): blue.cover_input = true,
		5.3: func(): red.throw_punch(1, 0),
		5.6: func(): blue.cover_input = false; blue.throw_punch(1, 0),
		7.0: func(): blue.cover_input = true,
		7.2: func(): blue.lean_input = Vector2(-1, 0),
		7.3: func(): red.throw_punch(1, 0),
		7.65: func(): blue.cover_input = false; blue.lean_input = Vector2.ZERO; blue.throw_punch(1, 0),
	}
	for k in steps:
		if not _done.has(k) and _t >= k:
			_done[k] = true
			steps[k].call()

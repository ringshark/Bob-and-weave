class_name Main
extends Node3D
## Sets up the game: the ring, the boxers, the camera and the menu.
## Modes: "arcade" (the animated test version of a quick fight), "menu" (two computer boxers spar behind the menu), "fight" (a quick
## one-round fight), "gym" (career: train between fights), "career" (the next
## fight on your career ladder) and "bag" (practise on the heavy bag).

static var mode := ""
## Which touch controls the animated test mode uses: buttons or flicks.
static var use_buttons := true
const SETTINGS := "user://settings.cfg"

var options := {}
var ring: Ring
var fx: HitFx
var hud: Hud
var touch: TouchControls
var rig: CameraRig
var red: Boxer
var blue: Boxer
var bag: HeavyBag
var fight: Fight
var career: Career
var _game_time := 0.0


func _ready() -> void:
	_read_options()
	if options.has("controls"):
		use_buttons = options.controls == "buttons"
	if mode == "":
		mode = options.get("mode", "menu")
	if options.has("seed"):
		seed(int(options["seed"]))
	if mode == "gym":
		_start_gym()
		_start_test()
		return
	ring = Ring.new()
	add_child(ring)
	fx = HitFx.new()
	fx.enabled_freeze = options.get("fx", "1") != "0"
	add_child(fx)
	match mode:
		"fight", "arcade":
			_start_fight(not options.has("autoplay"))
		"career":
			career = _load_career()
			_start_fight(not options.has("autoplay"), career.next_opponent())
		"bag":
			_start_bag()
		_:
			_start_menu()
	_start_test()


func _start_test() -> void:
	if options.has("test"):
		var runner = load("res://tests/test_runner.gd").new()
		runner.main = self
		add_child(runner)


func _read_options() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		options[kv[0]] = kv[1] if kv.size() > 1 else "1"


static func go(new_mode: String, tree: SceneTree) -> void:
	mode = new_mode
	Engine.time_scale = 1.0
	tree.reload_current_scene()


## Tests pass --save=<file> so they never touch your real career.
func _load_career() -> Career:
	return Career.load_save(options.get("save", Career.SAVE_PATH))


func _start_gym() -> void:
	career = _load_career()
	var gym := Gym.new()
	add_child(gym)
	gym.setup(career)
	gym.fight_pressed.connect(Main_go.bind("career"))
	gym.menu_pressed.connect(Main_go.bind("menu"))


func _make_boxer(team: int, pos: Vector3, face: Vector3, trunks: Color, gloves: Color, skin: Color, label: String, stats := {}) -> Boxer:
	var b := ArcadeBoxer.new() if mode == "arcade" else Boxer.new()
	b.team = team
	b.display_name = label
	b.trunks_color = trunks
	b.glove_color = gloves
	b.skin_color = skin
	b.show_character = not options.has("shapes")
	if not stats.is_empty():
		Career.apply_stats(b, stats)
	add_child(b)
	b.setup(pos, face)
	return b


## `them` is a ladder opponent in a career fight; empty for a quick fight.
func _spawn_pair(them := {}) -> void:
	var mine := {} if them.is_empty() else career.levels
	red = _make_boxer(0, Vector3(0, 0, 1.1), Vector3(0, 0, -1), Color(0.12, 0.22, 0.7), Color(0.12, 0.2, 0.75), Color(0.78, 0.58, 0.44), "You", mine)
	blue = _make_boxer(1, Vector3(0, 0, -1.1), Vector3(0, 0, 1), them.get("trunks", Color(0.7, 0.1, 0.1)), them.get("gloves", Color(0.8, 0.08, 0.08)), them.get("skin", Color(0.45, 0.31, 0.22)), them.get("name", "CPU"), them)
	red.opponent = blue
	blue.opponent = red


func _add_hud_and_camera(target: Node3D) -> void:
	rig = CameraRig.new()
	add_child(rig)
	rig.setup(red, target)
	if options.has("sidecam"):
		rig.view = CameraRig.View.SIDE
	hud = Hud.new()
	add_child(hud)
	hud.watch(red, blue if target == blue else null)
	hud.menu_pressed.connect(func(): Main_go("menu"))
	touch = ButtonControls.new() if mode == "arcade" and use_buttons else TouchControls.new()
	hud.add_child(touch)


func Main_go(m: String) -> void:
	go(m, get_tree())


func _start_fight(human: bool, them := {}) -> void:
	_spawn_pair(them)
	_add_hud_and_camera(blue)
	if human:
		var pc := PlayerController.new()
		add_child(pc)
		pc.setup(red, touch)
		hud.hint.text = _controls_hint()
		get_tree().create_timer(6.0).timeout.connect(func():
			if hud and hud.hint.text == _controls_hint():
				hud.hint.text = "")
	elif not options.has("redidle"):
		var ai_red := AiBoxer.new()
		add_child(ai_red)
		ai_red.setup(red, blue, 0.6)
	if not options.has("blueidle"):
		var ai := AiBoxer.new()
		add_child(ai)
		ai.setup(blue, red, float(options.get("skill", them.get("skill", 0.5))))
		ai.jab_share = them.get("jabs", ai.jab_share)
		ai.body_share = them.get("body", ai.body_share)
		ai.power_share = them.get("hooks", ai.power_share)
		ai.work_rate = them.get("work", ai.work_rate)
	fight = Fight.new()
	fight.rounds = int(options.get("rounds", "1"))
	fight.round_length = float(options.get("roundlen", "60"))
	fight.red_is_human = human
	add_child(fight)
	fight.setup(red, blue, hud, rig)
	if not them.is_empty():
		hud.show_banner("Round 1", "%s  \"%s\"" % [them.name, them.nick])
		fight.finished.connect(_on_career_fight_over)


func _on_career_fight_over(result: String) -> void:
	var was_champion := career.is_champion()
	career.record_result(result)
	if career.is_champion() and not was_champion:
		hud.show_banner("NEW CHAMPION", "You beat everyone on the ladder.")
	hud.hint.text = ""
	hud.show_continue("Back to the gym", Main_go.bind("gym"))


func _start_bag() -> void:
	bag = HeavyBag.new()
	add_child(bag)
	bag.setup(Vector3.ZERO)
	red = _make_boxer(0, Vector3(0, 0, 0.95), Vector3.ZERO, Color(0.12, 0.22, 0.7), Color(0.12, 0.2, 0.75), Color(0.78, 0.58, 0.44), "You")
	red.opponent = bag
	_add_hud_and_camera(bag)
	hud.clock_label.text = "Heavy bag"
	hud.hint.text = _controls_hint()
	var pc := PlayerController.new()
	add_child(pc)
	pc.setup(red, touch)
	bag.got_hit.connect(func(info):
		hud.show_popup("%d" % int(info.damage) if info.damage >= 1.0 else "too soft")
		fx.impact(clampf(info.damage / 28.0, 0.0, 1.0), true)
		fx.show_hit(info.point, "bag", clampf(info.damage / 28.0, 0.0, 1.0), true)
		rig.shake(0.05 + info.damage / 120.0))


func _controls_hint() -> String:
	if mode == "arcade":
		if use_buttons and DisplayServer.is_touchscreen_available():
			return "Tap JAB or CROSS. Swipe down on it = body. Hold BLOCK, slide onto a punch to counter. Left thumb: drag to move, quick flick to slip or duck."
		return "TEST: recorded boxing moves. Jab and cross only for now: every punch on the left is a jab, on the right a cross. Moving, blocking and leaning work as usual."
	if DisplayServer.is_touchscreen_available():
		return "Left thumb: move.  Right thumb: flick up = jab / cross, sideways = hook, down = uppercut.  Flick from low down = body.  Hold COVER: block, and lean with your left thumb."
	return "WASD: move.  J K: jab, cross.  U I: hooks.  N M: uppercuts.  Shift: to the body.  Hold Space: block (WASD leans)."


func _start_menu() -> void:
	_spawn_pair()
	for pair in [[red, blue], [blue, red]]:
		var ai := AiBoxer.new()
		add_child(ai)
		ai.setup(pair[0], pair[1], 0.5)
	rig = CameraRig.new()
	add_child(rig)
	rig.setup(red, blue)
	rig.view = CameraRig.View.OVERVIEW
	fx.enabled_freeze = false

	var layer := CanvasLayer.new()
	add_child(layer)
	var box := VBoxContainer.new()
	box.anchor_left = 0.0
	box.anchor_right = 0.0
	box.anchor_top = 0.5
	box.anchor_bottom = 0.5
	box.offset_left = 40
	box.offset_right = 500
	box.offset_top = -315
	box.offset_bottom = 315
	box.add_theme_constant_override("separation", 14)
	layer.add_child(box)
	var title := Label.new()
	title.text = "BOB AND WEAVE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 56)
	title.add_theme_color_override("font_outline_color", Color.BLACK)
	title.add_theme_constant_override("outline_size", 10)
	box.add_child(title)
	var sub := Label.new()
	sub.text = "first playable round"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 20)
	sub.modulate = Color(1, 1, 1, 0.7)
	box.add_child(sub)
	var settings := ConfigFile.new()
	if settings.load(SETTINGS) == OK:
		use_buttons = settings.get_value("test", "buttons", true)
	for item in [["Career", "gym"], ["Quick fight (1 round)", "fight"], ["TEST: animated boxing", "arcade"], ["Heavy bag practice", "bag"]]:
		var b := Button.new()
		b.text = item[0]
		b.custom_minimum_size = Vector2(440, 80)
		b.add_theme_font_size_override("font_size", 30)
		b.pressed.connect(Main_go.bind(item[1]))
		if item[1] != "arcade":
			box.add_child(b)
			continue
		# The test mode has a switch beside it, to compare the two kinds of controls.
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		box.add_child(row)
		b.custom_minimum_size.x = 290
		b.add_theme_font_size_override("font_size", 25)
		b.text = "TEST: animated"
		row.add_child(b)
		var swap := Button.new()
		swap.custom_minimum_size = Vector2(140, 80)
		swap.add_theme_font_size_override("font_size", 20)
		var label := func(): swap.text = "Controls:\n" + ("BUTTONS" if use_buttons else "FLICKS")
		label.call()
		swap.pressed.connect(func():
			use_buttons = not use_buttons
			settings.set_value("test", "buttons", use_buttons)
			settings.save(SETTINGS)
			label.call())
		row.add_child(swap)
	var help := Label.new()
	help.text = _controls_hint()
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.add_theme_font_size_override("font_size", 17)
	help.add_theme_color_override("font_outline_color", Color.BLACK)
	help.add_theme_constant_override("outline_size", 6)
	box.add_child(help)


func _physics_process(delta: float) -> void:
	_game_time += delta

class_name Fight
extends Node
## Runs a fight: round clock, knockdowns and the count, KOs and the decision.

signal finished(result: String)

enum State { INTRO, FIGHT, KNOCKDOWN, BREAK, OVER }

var rounds := 1
var round_length := 60.0

var red: Boxer                  # you
var blue: Boxer                 # the computer boxer
var hud: Hud
var rig: CameraRig
var red_is_human := true

var state := State.INTRO
var round_num := 1
var time_left := 60.0
var result := ""
var _timer := 0.0
var _downed: Boxer
var _count := 0.0
var _last_count_shown := -1
var _knockdowns_this_round := {}


func setup(r: Boxer, b: Boxer, h: Hud, cam: CameraRig) -> void:
	red = r
	blue = b
	hud = h
	rig = cam
	for bx in [red, blue]:
		bx.knocked_down.connect(_on_knockdown.bind(bx))
		bx.got_hit.connect(_on_hit)
	if red_is_human:
		red.slipped.connect(func(): hud.show_popup("SLIPPED!"))
	_start_round()


func _start_round() -> void:
	state = State.INTRO
	time_left = round_length
	_timer = 2.2
	_knockdowns_this_round = {red: 0, blue: 0}
	_set_controls(false)
	hud.show_banner("Round %d" % round_num, "")
	hud.set_clock(round_num, rounds, time_left)


func _set_controls(on: bool) -> void:
	red.controls_enabled = on
	blue.controls_enabled = on


func _on_hit(info: Dictionary) -> void:
	var victim: Node = info.get("victim")
	var dmg: float = info.get("damage", 0.0)
	var strength := clampf(dmg / 28.0, 0.0, 1.0)
	if info.zone == "guard":
		strength *= 0.3
	if HitFx.instance:
		var by_you: bool = info.attacker == red and red_is_human
		HitFx.instance.impact(strength, by_you, info.zone == "guard")
		HitFx.instance.show_hit(info.point, info.zone, strength, by_you)
	if victim == red and red_is_human and info.zone != "guard":
		hud.flash_hurt(strength)
	if red_is_human and info.counter and info.zone != "guard":
		hud.show_popup("COUNTER!" if info.attacker == red else "YOU GOT COUNTERED")
	if rig:
		if victim == red:
			rig.shake(0.12 + strength * 0.6)
		else:
			rig.shake(0.04 + strength * 0.25)


func _on_knockdown(who: Boxer) -> void:
	if state != State.FIGHT:
		return
	state = State.KNOCKDOWN
	_downed = who
	_count = 0.0
	_last_count_shown = -1
	_knockdowns_this_round[who] += 1
	_set_controls(false)
	_other(who).retreat_from = who
	if rig:
		rig.view = CameraRig.View.PLAYER_DOWN if who == red else CameraRig.View.OPPONENT_DOWN
	hud.show_banner("DOWN!", "")
	if who == red and red_is_human:
		hud.hint.text = "Tap fast (or press any key) to help him up"


func _process(delta: float) -> void:
	# Fight timing runs on game time, so hit freezes pause the clock too.
	match state:
		State.INTRO:
			_timer -= delta
			if _timer <= 0.0:
				state = State.FIGHT
				_set_controls(true)
				hud.show_banner("FIGHT!", "", 0.8)
				if HitFx.instance:
					HitFx.instance.bell(1)
		State.FIGHT:
			time_left -= delta
			hud.set_clock(round_num, rounds, time_left)
			if time_left <= 0.0:
				_end_round()
		State.KNOCKDOWN:
			_update_count(delta)
		State.BREAK:
			_timer -= delta
			if _timer <= 0.0:
				round_num += 1
				red.reset_for_round(false)
				blue.reset_for_round(false)
				_start_round()
		State.OVER:
			pass


func _update_count(delta: float) -> void:
	_count += delta
	var n := int(floor(_count))
	if n >= 1 and n != _last_count_shown and _downed.is_down:
		_last_count_shown = n
		hud.show_banner(str(n), "")
	if not _downed.is_down:
		# He's on his feet; wait for him to steady himself.
		if _downed._getup_ramp >= 1.0:
			hud.hint.text = ""
			if _knockdowns_this_round[_downed] >= 3:
				_finish(_other(_downed), "TKO", "Three knockdowns in a round")
				return
			state = State.FIGHT
			_set_controls(true)
			_other(_downed).retreat_from = null
			if rig:
				rig.view = CameraRig.View.SHOULDER
			hud.show_banner("FIGHT!", "", 0.8)
		return
	if _count >= 10.0:
		_downed.stay_down()
		_finish(_other(_downed), "KO", "Counted out")


func _other(b: Boxer) -> Boxer:
	return blue if b == red else red


func _end_round() -> void:
	if HitFx.instance:
		HitFx.instance.bell(2)
	if round_num < rounds:
		state = State.BREAK
		_timer = 6.0
		_set_controls(false)
		hud.show_banner("End of round %d" % round_num, "Catch your breath", 4.0)
		return
	var winner: Boxer = null
	if red.points > blue.points + 3.0:
		winner = red
	elif blue.points > red.points + 3.0:
		winner = blue
	var sub := "Damage landed: you %d, %s %d" % [int(red.points), blue.display_name, int(blue.points)]
	if winner == null:
		_finish(null, "DRAW", sub)
	else:
		_finish(winner, "DECISION", sub)


func _finish(winner: Boxer, how: String, sub: String) -> void:
	state = State.OVER
	_set_controls(false)
	if HitFx.instance:
		HitFx.instance.bell(3)
	var who := "Nobody"
	if winner == red:
		who = "You win" if red_is_human else "Red wins"
	elif winner == blue:
		who = blue.display_name + " wins" if red_is_human else "Blue wins"
	match how:
		"KO":
			hud.show_banner("KNOCKOUT", who + " by KO. " + sub)
		"TKO":
			hud.show_banner("TKO", who + ". " + sub)
		"DRAW":
			hud.show_banner("DRAW", sub)
		_:
			hud.show_banner(who, "On points. " + sub)
	hud.hint.text = "Press Menu to fight again"
	if winner == blue and rig:
		rig.view = CameraRig.View.OVERVIEW
	result = "%s:%s" % [how, "red" if winner == red else ("blue" if winner == blue else "none")]
	finished.emit(result)

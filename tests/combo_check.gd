extends Node
## Flicks quick combinations through the real controls and reports what came
## out. Run with --mode=fight --blueidle --test=combo --quit=25
## Times are real seconds (what the player feels), counted in 60 fps frames.

const J := [0, 0, 0]            # hand, target, kind
const C := [1, 0, 0]
const LH := [0, 0, 1]
const RU := [1, 0, 2]
const BJ := [0, 1, 0]
var combos := [
	["jab cross, fast", 0.09, [J, C]],
	["jab cross hook cross", 0.13, [J, C, LH, C]],
	["double jab cross", 0.14, [J, J, C]],
	["body jab, cross, hook, uppercut", 0.18, [BJ, C, LH, RU]],
	["six-punch flurry", 0.16, [J, C, LH, C, J, C]],
]
var main
var frame := 0
var at := 210
var which := 0
var sent := []
var thrown := []
var seen := 0
var both := 0
var total_sent := 0
var total_out := 0


func _process(_d: float) -> void:
	frame += 1
	var red: Boxer = main.red
	main.blue.daze = 0.0
	main.blue.head_damage = 0.0
	red.stamina = 100.0
	var gap: float = red.get_center().distance_to(main.blue.get_center())
	main.touch.move = Vector2(0, clampf((gap - 1.0 - main.red.extra_reach) * 4.0, -1.0, 1.0))
	if which >= combos.size():
		return
	var c: Array = combos[which]
	while sent.size() < c[2].size() and frame >= at + int(sent.size() * c[1] * 60.0):
		var p: Array = c[2][sent.size()]
		sent.append(frame)
		main.touch.punch.emit(p[0], p[1], p[2])
	if red.arm_is_extending(0) and red.arm_is_extending(1):
		both += 1
	if red.punches_thrown > seen and frame >= at:
		for hand in 2:
			if red.arm_is_extending(hand) and red._arm_time[hand] <= 0.03:
				thrown.append([[hand, red._arm_target[hand], red._arm_kind[hand]], frame])
		seen = red.punches_thrown
	seen = red.punches_thrown
	if frame > at + 150:
		var gaps := []
		for i in range(1, thrown.size()):
			gaps.append("%.2f" % ((thrown[i][1] - thrown[i - 1][1]) / 60.0))
		var right: bool = thrown.map(func(t): return t[0]) == c[2]
		print("COMBO %-32s flicked %d every %.2f s -> threw %d %s, gaps %s, both arms out together %.2f s" % [c[0], c[2].size(), c[1], thrown.size(), "in order" if right else "WRONG", ", ".join(gaps), both / 60.0])
		total_sent += c[2].size()
		total_out += thrown.size()
		which += 1
		at = frame + 30
		sent = []
		thrown = []
		both = 0
		if which == combos.size():
			print("COMBO total: %d of %d punches came out" % [total_out, total_sent])

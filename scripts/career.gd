class_name Career
extends RefCounted
## Your career: the four trainable stats, training sessions, your record and
## the ladder of opponents. It is saved on the phone (or PC) after every change.

const SAVE_PATH := "user://career.cfg"

const STATS := ["power", "speed", "stamina", "chin"]
const STAT_NAMES := {"power": "POWER", "speed": "SPEED", "stamina": "STAMINA", "chin": "CHIN"}
const DRILL_NAMES := {"power": "Heavy bag", "speed": "Speed bag", "stamina": "Roadwork", "chin": "Sparring"}
const MAX_LEVEL := 10
const START_LEVEL := 3
const SESSIONS_AT_START := 2
const SESSIONS_AFTER_WIN := 2
const SESSIONS_AFTER_OTHER := 1     # loss or draw: you still learn something

## The ladder, easiest first. `skill` is how sharp the computer is (0 to 1);
## jabs/body/hooks/work describe how he likes to fight.
const LADDER := [
	{
		"name": "Pete Malloy", "nick": "Sunday Pete",
		"style": "A part-timer. Slow hands, tires early.",
		"power": 2, "speed": 2, "stamina": 2, "chin": 3,
		"skill": 0.2, "jabs": 0.65, "body": 0.2, "hooks": 0.1, "work": 0.8,
		"trunks": Color(0.15, 0.5, 0.2), "gloves": Color(0.55, 0.35, 0.15), "skin": Color(0.85, 0.66, 0.52),
	},
	{
		"name": "Dario Quint", "nick": "The Hammer",
		"style": "Loads up big right hands. Don't stand in front of them.",
		"power": 5, "speed": 3, "stamina": 3, "chin": 4,
		"skill": 0.25, "jabs": 0.45, "body": 0.2, "hooks": 0.25, "work": 0.75,
		"trunks": Color(0.08, 0.08, 0.08), "gloves": Color(0.85, 0.65, 0.1), "skin": Color(0.66, 0.46, 0.32),
	},
	{
		"name": "Teo Vance", "nick": "Quicksilver",
		"style": "Fast jab, busy feet. His chin is the weak spot.",
		"power": 4, "speed": 7, "stamina": 6, "chin": 3,
		"skill": 0.45, "jabs": 0.8, "body": 0.2, "hooks": 0.25, "work": 1.15,
		"trunks": Color(0.75, 0.75, 0.78), "gloves": Color(0.1, 0.55, 0.6), "skin": Color(0.55, 0.38, 0.27),
	},
	{
		"name": "Marcus Bell", "nick": "Granite",
		"style": "The champion. Hard to hurt, works the body.",
		"power": 7, "speed": 6, "stamina": 7, "chin": 8,
		"skill": 0.7, "jabs": 0.6, "body": 0.4, "hooks": 0.4, "work": 1.0,
		"trunks": Color(0.7, 0.1, 0.1), "gloves": Color(0.8, 0.08, 0.08), "skin": Color(0.45, 0.31, 0.22),
	},
]

var path := SAVE_PATH
var levels := {"power": START_LEVEL, "speed": START_LEVEL, "stamina": START_LEVEL, "chin": START_LEVEL}
var sessions := SESSIONS_AT_START
var rung := 0                       # how many on the ladder you've beaten
var wins := 0
var losses := 0
var draws := 0
var knockouts := 0


static func load_save(from: String = SAVE_PATH) -> Career:
	var c := Career.new()
	c.path = from
	var f := ConfigFile.new()
	if f.load(from) != OK:
		return c
	for s in STATS:
		c.levels[s] = clampi(int(f.get_value("stats", s, START_LEVEL)), 1, MAX_LEVEL)
	c.sessions = maxi(int(f.get_value("career", "sessions", SESSIONS_AT_START)), 0)
	c.rung = clampi(int(f.get_value("career", "rung", 0)), 0, LADDER.size())
	c.wins = int(f.get_value("career", "wins", 0))
	c.losses = int(f.get_value("career", "losses", 0))
	c.draws = int(f.get_value("career", "draws", 0))
	c.knockouts = int(f.get_value("career", "knockouts", 0))
	return c


func save() -> void:
	var f := ConfigFile.new()
	for s in STATS:
		f.set_value("stats", s, levels[s])
	f.set_value("career", "sessions", sessions)
	f.set_value("career", "rung", rung)
	f.set_value("career", "wins", wins)
	f.set_value("career", "losses", losses)
	f.set_value("career", "draws", draws)
	f.set_value("career", "knockouts", knockouts)
	var err := f.save(path)
	if err != OK:
		push_warning("Could not save the career (error %d)" % err)


func start_over() -> void:
	var fresh := Career.new()
	for key in ["levels", "sessions", "rung", "wins", "losses", "draws", "knockouts"]:
		set(key, fresh.get(key))
	save()


func is_champion() -> bool:
	return rung >= LADDER.size()


func next_opponent() -> Dictionary:
	return LADDER[mini(rung, LADDER.size() - 1)]


func can_train(stat: String) -> bool:
	return sessions > 0 and levels[stat] < MAX_LEVEL


func train(stat: String) -> bool:
	if not can_train(stat):
		return false
	levels[stat] += 1
	sessions -= 1
	save()
	return true


## Call once when a career fight ends. `result` is Fight's "HOW:winner" text.
func record_result(result: String) -> void:
	var parts := result.split(":")
	var how := parts[0]
	var winner := parts[1]
	if winner == "red":
		wins += 1
		if how == "KO" or how == "TKO":
			knockouts += 1
		rung = mini(rung + 1, LADDER.size())
		sessions += SESSIONS_AFTER_WIN
	else:
		if winner == "blue":
			losses += 1
		else:
			draws += 1
		sessions += SESSIONS_AFTER_OTHER
	save()


func record_text() -> String:
	return "Wins %d   Losses %d   Draws %d   Knockouts %d" % [wins, losses, draws, knockouts]


## Level 5 is an average fighter (1.0). Each level is worth 5%, so a
## maxed stat helps a lot without turning punches into cannon shots.
static func multiplier(level: int) -> float:
	return 1.0 + (level - 5) * 0.05


static func apply_stats(b: Boxer, source: Dictionary) -> void:
	b.power = multiplier(source.power)
	b.hand_speed = multiplier(source.speed)
	b.cardio = multiplier(source.stamina)
	b.chin = multiplier(source.chin)

extends RefCounted

const STATS = ["Сила", "Ловкость", "Телосложение", "Выносливость",
	"Восприятие", "Харизма", "Лидерство", "Удача"]

var uid := 0
var kind := "lord"
var full_name := "Лорд"
var faction := "player"
var cell := Vector2i.ZERO
var stats: Array[int] = []
var rules: Dictionary
var rank := "wood"
var talent: Dictionary
var hp: int
var max_hp: int
var energy: int
var max_energy: int
var ap: int
var round_ap: int
var round_number: int
var activity := 0

func _init(settings: Dictionary):
	rules = settings
	stats.resize(STATS.size())
	stats.fill(rules.start_stat)

func prepare(gift: Dictionary = {}):
	talent = gift
	max_hp = stats[2] * rules.hp_per_body
	if talent.get("id") == "body":
		max_hp += roundi(max_hp * float(talent.bonus) / 100)
	hp = max_hp
	max_energy = stats[3] * rules.energy_endurance + stats[2] * rules.energy_body
	energy = max_energy
	begin_turn()

func begin_turn():
	ap = rules["ap_" + rank] + stats[1] * rules.ap_agility + stats[3] * rules.ap_endurance
	round_number = 1
	round_ap = mini(ap, rules.round_limit)
	activity = 0

func recover():
	var rates := [rules.recovery_idle, rules.recovery_walk, rules.recovery_run]
	energy = mini(max_energy, energy + roundi(stats[3] * rates[activity]))

func fatigue() -> int:
	if energy == 0:
		return 4
	return int(energy < max_energy * 0.8) + int(energy < max_energy * 0.5) + int(energy < max_energy * 0.2)

func move_to(target: Vector2i, running: bool):
	var cost: int = rules.run_ap if running else rules.walk_ap
	if round_ap < cost:
		round_number += 1
		round_ap = mini(ap, rules.round_limit)
	ap -= cost
	round_ap -= cost
	if running:
		energy -= rules.run_energy + fatigue()
	activity = maxi(activity, 2 if running else 1)
	cell = target
	if round_ap < mini(rules.run_ap, rules.walk_ap) and ap >= mini(rules.run_ap, rules.walk_ap):
		round_number += 1
		round_ap = mini(ap, rules.round_limit)

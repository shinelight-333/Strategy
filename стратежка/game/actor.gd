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
var tie_break := 0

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

func initiative() -> int:
	return stats[1]*rules.initiative_agility + stats[4]*rules.initiative_perception

func budget() -> int:
	return rules["ap_" + rank] + stats[1] * rules.ap_agility + stats[3] * rules.ap_endurance

func begin_turn():
	tie_break = randi()
	ap = budget()
	begin_round(1)
	activity = 0

func begin_round(number: int):
	round_number = number
	round_ap = mini(ap, rules.round_limit)

func recovery_amount(load_level: int) -> int:
	var rates := [rules.recovery_idle, rules.recovery_walk, rules.recovery_run]
	var base: float = rules.recovery_base + stats[3]*rules.recovery_endurance
	return roundi(base*rates[load_level])

func recover():
	energy = mini(max_energy,energy+recovery_amount(activity))

func fatigue() -> int:
	return fatigue_at(energy)

func fatigue_at(value: int) -> int:
	if value == 0:
		return 4
	var percent := 100.0*value/max_energy
	return int(percent < rules.fresh_percent) + int(percent < rules.tired_percent) + int(percent < rules.exhausted_percent)

func travel_cost(running: bool) -> int:
	return rules.run_ap if running else rules.walk_ap

func run_cost() -> int:
	return rules.run_energy + fatigue()

func needs_break(value: int) -> bool:
	var stage := fatigue_at(value)
	return stage>=3 or value<rules.run_energy+stage

# Прогноз не меняет состояние персонажа и не разыгрывает инициативу.
func travel_turns(steps: int, fast: bool, resting := false) -> int:
	var price := travel_cost(fast)
	var left := ap
	var strength := energy
	var load_level := activity
	var turns := 1
	if budget()<price or rules.round_limit<price:
		return -1
	while steps>0:
		while not resting and left>=price and steps>0:
			if fast:
				if needs_break(strength) and kind!="lord":
					resting = true
					break
				var drain: int = rules.run_energy+fatigue_at(strength)
				if strength<drain:
					return -1
				strength -= drain
				load_level = 2
			left -= price
			steps -= 1
		if steps==0:
			break
		if resting and (recovery_amount(0)<=0 or needs_break(max_energy)):
			return -1
		strength = mini(max_energy,strength+recovery_amount(load_level))
		if fatigue_at(strength)==0:
			resting = false
		left = budget()
		load_level = 0
		turns += 1
	return turns

func move_to(target: Vector2i, running: bool):
	var cost := travel_cost(running)
	assert(cost <= round_ap and cost <= ap)
	ap -= cost
	round_ap -= cost
	if running:
		energy -= run_cost()
	activity = maxi(activity, 2 if running else 1)
	cell = target

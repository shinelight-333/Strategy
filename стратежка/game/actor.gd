extends RefCounted

const STATS = ["Сила", "Ловкость", "Телосложение", "Выносливость",
	"Восприятие", "Харизма", "Лидерство", "Удача"]

var effects := {"slow":0,"bleed":0,"moved":false}
var wild := {}
var uid := 0
var kind := "lord"
var full_name := "Лорд"
var faction := "player"
var cell := Vector2i.ZERO
var stats: Array[int] = []
var rules: Dictionary
var cycle
var fogged: bool:
	get:
		return cycle!=null and faction!="wild" and cycle.mist(cell)

func strength() -> float:
	return stats[0]*(rules.mist_strength if fogged else 1.0)
var rank := "wood"
var talent: Dictionary
var inherited := []

func has_gift(id: String) -> bool:
	return talent.get("id")==id or inherited.any(func(t): return t.id==id)

func gift_value(id: String) -> int:
	if talent.get("id")==id:
		return talent.bonus
	for t in inherited:
		if t.id==id:
			return t.bonus
	return 0
var hp: int
var max_hp: int
var energy: int
var max_energy: int
var ap: int
var round_ap: int
var round_number: int
var activity := 0
var tie_break := 0
var pack
var axe := 0:
	get:
		if pack!=null:
			return pack.tool().get("durability",0)
		return axe
	set(value):
		if pack!=null:
			var tool: Dictionary = pack.tool()
			if not tool.is_empty():
				tool.durability = value
		else:
			axe = value
var broken_axes := 0

func _init(settings: Dictionary):
	rules = settings
	stats.resize(STATS.size())
	stats.fill(rules.start_stat)

func prepare(gift: Dictionary = {}):
	talent = gift
	max_hp = stats[2] * rules.hp_per_body
	if has_gift("body"):
		max_hp += roundi(max_hp * float(gift_value("body")) / 100)
	hp = max_hp
	max_energy = stats[3] * rules.energy_endurance + stats[2] * rules.energy_body
	energy = max_energy
	begin_turn()

func change_health(delta: int) -> int:
	if hp<=0:
		return 0
	var before := hp
	hp = clampi(hp+delta,0,max_hp)
	return hp-before

func exert(cost: int, drain: int):
	assert(cost<=mini(ap,round_ap))
	ap -= cost
	round_ap -= cost
	energy = maxi(0,energy-drain)
	activity = maxi(activity,2 if drain>0 else 1)

func initiative() -> int:
	return stats[1]*rules.initiative_agility + stats[4]*rules.initiative_perception

func budget() -> int:
	return rules["ap_" + rank] + stats[1] * rules.ap_agility + stats[3] * rules.ap_endurance

func begin_turn():
	effects.moved = false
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
	return roundi(base*rates[load_level]*(rules.mist_recovery if fogged else 1.0))

func recover():
	energy = mini(max_energy,energy+recovery_amount(activity))

func fatigue() -> int:
	return fatigue_at(energy)

func fatigue_at(value: int) -> int:
	if value == 0:
		return 4
	var percent := 100.0*value/max_energy
	return int(percent < rules.fresh_percent) + int(percent < rules.tired_percent) + int(percent < rules.exhausted_percent)

func load_ratio() -> float:
	return 0.0

func travel_cost(running: bool) -> int:
	var cost: int = (rules.run_ap if running else rules.walk_ap)+ceili(load_ratio()*rules.load_ap)+(rules.slow_cost if effects.slow else 0)
	return ceili(cost*(100+rules.mist_step_percent)/100.0) if fogged else cost

func step_energy(fast: bool, value: int) -> int:
	var extra := ceili(load_ratio()*rules.load_energy)
	return extra + (rules.run_energy+fatigue_at(value) if fast else 0)

func run_cost() -> int:
	return step_energy(true,energy)

func needs_break(value: int, fast := true) -> bool:
	var cost := step_energy(fast,value)
	return cost>0 and (fatigue_at(value)>=3 or value<cost)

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
			if fast or load_ratio()>0:
				if needs_break(strength,fast) and kind!="lord":
					resting = true
					break
				var drain := step_energy(fast,strength)
				if strength<drain:
					return -1
				strength -= drain
				load_level = 2
			left -= price
			steps -= 1
		if steps==0:
			break
		if resting and (recovery_amount(0)<=0 or needs_break(max_energy,fast)):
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
	var drain := step_energy(running,energy)
	assert(energy>=drain)
	exert(cost,drain)
	effects.moved = true
	cell = target

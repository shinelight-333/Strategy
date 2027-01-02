extends "res://game/actor.gd"

const ATTRIBUTES := ["strength", "agility", "body", "endurance", "perception", "charisma", "leadership", "luck"]

var first_name: String
var female: bool
var age: int
var loyalty: int
var profession: Dictionary
var mastery := "wood"
var features: Array[Dictionary] = []
var traits: Array[Dictionary] = []
var potential: float
var equipment: Dictionary
var look: Dictionary
var order := ""
var target := Vector2i.ZERO
var destination := Vector2i.ZERO
var sprint := false
var recovering := false
var blocked := false
var cargo := 0
var logs := false
var fetching := false
var waiting := false
var mimic := false
var cutting := ""
var zone := {}
var delivering := false
var harvesting := false
var finish_source := false
var replacement := {}
var unit := {"hero":false,"deeds":0,"xp":0,"squad":0,"arrows":0,"gear":{},"carrier":0,"loot":[],"civil":"","morale":100,"wall":false,"collect":false,"original":{}}
var life := {"xp":0,"hired":false,"armour":{},"load":0,"ore":0,"meal":false,"hunger":0,"thirst":0,"sleeping":false,"safe":true,"housed":false,"revolt":false}
var task: String:
	get:
		if life.revolt:
			return "Бунтует"
		if life.sleeping:
			return "Спит дома" if life.housed else "Спит на улице"
		if life.meal:
			return "За едой"
		if life.load>0:
			return "Несёт камень"
		if recovering or order == "rest":
			return "Отдыхает"
		if blocked:
			return "Ждёт прохода"
		if waiting:
			return "Ждёт добычу"
		if delivering:
			return "Несёт брёвна" if logs else "Несёт ягоды"
		if fetching:
			return "За топором"
		if cutting!="":
			return cutting
		match order:
			"mine": return "Добыча камня"
			"construct": return "Строит"
			"guard": return "В карауле"
			"escort": return "Охрана лорда"
			"assault": return "Атакует"
			"border": return "Дозор"
			"protect": return "Защита жителей"
			"hunt": return "Охота"
			"raid": return "Поход"
			"envoy": return "Посольство"
			"siege": return "Осада"
			"rescue": return "Эвакуация"
			"trophy": return "За трофеями"
			"chop": return "К дереву"
			"root": return "К пню"
			"logs": return "За брёвнами"
			"gather": return "Собирает ягоды" if harvesting else "К кусту"
			"carry": return "За грузом"
			"move": return "Бежит к цели" if sprint else "Идёт к цели"
			"follow": return "Повторяет" if mimic else "С лордом"
			"home": return "Возвращается"
			"meet": return "К лорду"
		return "Ждёт приказа"

func military() -> bool:
	return profession.get("army",false)

# После обучения в руках остаётся прежняя вещь, в том числе в старых партиях.
func held_tool(tools: Dictionary) -> String:
	if military():
		return profession.id
	if equipment.durability>0:
		for id in tools:
			if tools[id].title==equipment.tool:
				return id
	return "none"

func performance() -> float:
	var rate: float = 1.0 if mastery=="wood" else 1.0+rules.mastery_bonus/100.0
	if not life.housed and cycle and cycle.number()>1:
		rate *= rules.homeless_factor
	if loyalty<rules.low_loyalty:
		rate *= rules.loyalty_factor
	return rate*(rules.hunger_factor if maxi(life.hunger,life.thirst)>=2 else 1.0)

func practice():
	life.xp += 1
	if life.xp>=rules.practice_limit:
		mastery = "iron"

func strength() -> float:
	return super()*(rules.hunger_strength if maxi(life.hunger,life.thirst)>=2 else 1.0)

func recovery_amount(load_level: int) -> int:
	return maxi(1,roundi(super(load_level)*(rules.hunger_recovery if maxi(life.hunger,life.thirst)>=2 else 1.0)))

func capacity() -> float:
	return profession.carry_base+strength()*rules.carry_strength

func berry_limit() -> int:
	return floori(capacity()/rules.berry_weight)

func wood_load() -> bool:
	return logs if cargo>0 else order in ["chop","root","logs"]

func unit_weight() -> float:
	return rules.log_weight if wood_load() else rules.berry_weight

func load_limit() -> int:
	var extra: int = rules.overload_percent if zone.get("overload",false) else 0
	return floori(capacity()*(100+extra)/(100*unit_weight()))

func load_ratio() -> float:
	return (cargo*unit_weight()+life.load*rules.mineral_weight)/capacity()

func assign(action: String, anchor: Vector2i, goal: Vector2i, running: bool, area := {}):
	# У обычной смены задания только одна замена. Отзыв и остановка срочные.
	if action not in ["home","stop"] and order in ["gather","carry","chop","logs","root"] and (finish_source or cargo>0):
		replacement = {"action":action,"anchor":anchor,"goal":goal,"fast":running,"area":area}
		return
	set_order(action,anchor,goal,running,area)

func apply_replacement():
	var next := replacement
	set_order(next.action,next.anchor,next.goal,next.fast,next.area)

func set_order(action: String, anchor: Vector2i, goal: Vector2i, running: bool, area := {}):
	replacement = {}
	zone = area
	harvesting = false
	finish_source = false
	delivering = cargo>0 and action in ["home","gather","carry","chop","logs","root"]
	fetching = false
	waiting = false
	cutting = ""
	order = action
	target = anchor
	destination = goal
	sprint = running
	recovering = false
	blocked = false

func stop():
	set_order("follow" if mimic else "",cell,cell,false)

func recover():
	super()
	if order == "rest" and energy == max_energy and hp == max_hp:
		stop()
	if recovering and fatigue() == 0:
		recovering = false

func _init(settings: Dictionary):
	super(settings)
	kind = "human"
	loyalty = rules.initial_loyalty

func roll_profile(job: Dictionary, gifts: Array, characters: Array):
	profession = job
	# Берём младший из двух возрастов, сохраняя шанс на весь диапазон.
	age = mini(randi_range(rules.age_min, rules.age_max), randi_range(rules.age_min, rules.age_max))
	potential = randf()
	for i in ATTRIBUTES.size():
		stats[i] = job[ATTRIBUTES[i]] + randi_range(-rules.stat_spread, rules.stat_spread)
	gifts.shuffle()
	var count := 1
	while count < gifts.size() and randi_range(1,100) <= rules.extra_feature_percent:
		count += 1
	for i in count:
		var feature: Dictionary = gifts[i]
		var index := ATTRIBUTES.find(feature.stat)
		stats[index] += feature.bonus
		features.append(discovery(feature))
	var groups := []
	var target := randi_range(rules.traits_min, rules.traits_max)
	characters.shuffle()
	for item in characters:
		if not groups.has(item.group):
			traits.append(discovery(item))
			groups.append(item.group)
		if traits.size() == target:
			break
	equipment = {"clothes":job.clothes, "tool":job.tool, "durability":job.durability, "bag":job.bag}
	prepare()

func discovery(item: Dictionary) -> Dictionary:
	return {"data":item, "known":randi_range(1,100) <= rules.reveal_percent}

func revealed(entries: Array[Dictionary],all_known := false) -> String:
	var titles := PackedStringArray()
	for entry in entries:
		if entry.known or all_known:
			titles.append(entry.data.title)
	return ", ".join(titles) if titles.size() else "Пока не проявились"

func age_text() -> String:
	var suffix := "лет"
	if age % 100 not in [11,12,13,14]:
		if age % 10 == 1:
			suffix = "год"
		elif age % 10 in [2,3,4]:
			suffix = "года"
	return "%d %s" % [age, suffix]

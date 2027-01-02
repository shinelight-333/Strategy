extends RefCounted

const March = preload("res://game/march.gd")
const Duties = preload("res://game/duties.gd")
const BASE = ["head","chest","gloves","pants","boots","main","off"]
const FORMS = {"line":"Шеренга","wedge":"Клин","free":"Свободно"}
const ORDERS = {"guard":"На позиции","escort":"За лордом","assault":"В атаку","protect":"Защита жителей","border":"К границе","hunt":"Охота","raid":"К логову","trophy":"Сбор трофеев","rescue":"Эвакуация","siege":"Осада"}
var types: Dictionary
var gear: Dictionary
var s := {"level":1,"stock":{},"next":{},"unlocked":[],"squads":{},"serial":0,"arrows":0,"fallen":{},"templates":{},"merit":false}

func setup(w):
	types = w.table("troops")
	gear = w.table("gear")
	var sword: Dictionary = types.sword
	w.rules.merge({"sword_stock":sword.cap,"sword_daily":sword.daily,"sword_price":sword.price,"guard_daily_time":sword.time,
		"guard_armour":sword.armour,"guard_ap":sword.ap,"sword_power":sword.power})
	for spec in types.values():
		var job: Dictionary = w.professions.sword.duplicate()
		job.id = spec.id
		job.army = true
		job.title = spec.title
		if spec.reach>2:
			job.perception += 3
		if spec.id=="captain":
			job.leadership += 5
		if spec.id=="shield":
			job.body += 3
		w.professions[spec.id] = job

func available(id: String) -> bool:
	return id!="militia" and (types[id].grade<=s.level or id in s.unlocked)

func stock(w,id: String) -> int:
	return w.estate.s.reserve if id=="sword" else s.stock.get(id,0)

func cap(id: String) -> int:
	return types[id].cap*s.level

func open_hall(w):
	for id in types:
		if id=="sword" or not available(id) or s.stock.has(id):
			continue
		s.stock[id] = types[id].daily*s.level
		s.next[id] = w.cycle.minutes+w.DAY-posmod(w.cycle.minutes-types[id].time,w.DAY)

func upgrade(w) -> String:
	if not w.estate.count("barracks") or s.level>1:
		return "Нужна деревянная казарма"
	if w.wood.stock<w.rules.barracks_logs or w.estate.s.stock.stone<w.rules.barracks_stone:
		return "Недостаточно материалов"
	s.level += 1
	w.wood.stock -= w.rules.barracks_logs
	w.estate.s.stock.stone -= w.rules.barracks_stone
	open_hall(w)
	return ""

func heroes(w) -> int:
	var n: int = w.residents.filter(func(p): return p.unit.hero).size()
	for row in s.fallen.values():
		if row.unit.hero:
			n += 1
	return n

func hire(w,id: String,scroll := "") -> String:
	if not types.has(id) or id=="militia":
		return "Выберите вид войск"
	if scroll=="":
		if id=="sword":
			return w.estate.hire(w)
		if not w.estate.count("barracks") or stock(w,id)<1 or not available(id):
			return "Нет бойцов в казарме"
		if w.supplies.gold<types[id].price:
			return "Мало золота"
	if w.estate.troops(w).size()>=w.estate.capacity(w,true):
		return "Военный лимит исчерпан"
	if scroll=="hero_scroll" and heroes(w)>=w.rules.hero_limit:
		return "Место героя занято"
	var slots: Array = w.gathering(1)
	if slots.is_empty():
		return "Нет места для бойца"
	if scroll!="":
		if not w.inventory.linked(w) or not w.estate.consume(w,scroll):
			return "Нужен свиток во владении"
	else:
		s.stock[id] -= 1
		w.supplies.gold -= types[id].price
	w.spawn_person(id,slots[0],randf()<0.5,w.names.values().pick_random(),w.names.values().pick_random(),[])
	var p = w.residents.back()
	p.life.hired = true
	if scroll=="hero_scroll":
		awaken(w,p)
	if w.estate.s.template:
		w.estate.equip(w,p)
	w.food.log_event(w,types[id].title+"  ·  "+p.full_name,"Жители")
	return ""

func issue_kit(w,p):
	var id: String = p.profession.id
	p.equipment.tool = types[id].weapon
	for slot in BASE:
		p.unit.gear[slot] = {"title":types[id].weapon if slot=="main" else "Походное","durability":100,"bonus":0,"rank":"wood"}
	if s.templates.has(id):
		for slot in s.templates[id]:
			forge(w,p,slot,false)

func enlist(w,p,id: String) -> String:
	if not p or not p in w.residents or not w.plot.has_point(p.cell) or not w.inventory.linked(w):
		return "Нужны ученик и лорд во владении"
	if p.cargo or p.life.load or p.unit.carrier or p.unit.loot or p.order=="envoy":
		return "Сначала доставьте груз"
	if id=="release":
		if p.profession.id!="militia" or p.unit.civil=="":
			return "Выберите ополченца"
		if p.life.armour:
			w.estate.equip(w,p)
		p.profession = w.professions[p.unit.civil]
		p.equipment = p.unit.original
		p.unit.civil = ""
		p.unit.squad = 0
		p.unit.gear.clear()
		p.look.role = p.profession.id
		p.stop()
		return ""
	if p.military() or w.estate.troops(w).size()>=w.estate.capacity(w,true):
		return "Выберите гражданского и проверьте военный лимит"
	if id=="militia":
		if p.profession.id!="farmer" or w.wood.stock<1:
			return "Нужны фермер и бревно на дубину"
		p.unit.civil = p.profession.id
		p.unit.original = p.equipment.duplicate(true)
		w.wood.stock -= 1
	elif not w.estate.consume(w,"war_book"):
		return "Нужна военная книга"
	else:
		s.unlocked.append(id)
		p.mastery = "wood"
		p.life.xp = 0
		if w.estate.count("barracks"):
			open_hall(w)
	p.profession = w.professions[id]
	p.look.role = id
	p.mimic = false
	p.set_order("guard",p.cell,p.cell,false)
	issue_kit(w,p)
	return ""

func awaken(w,p):
	p.unit.hero = true
	p.potential = 1.0
	for i in p.stats.size():
		p.stats[i] += w.rules.hero_bonus
	p.max_hp += w.rules.hero_bonus*w.rules.hp_per_body
	p.max_energy += w.rules.hero_bonus*(w.rules.energy_endurance+w.rules.energy_body)
	p.change_health(w.rules.hero_bonus*w.rules.hp_per_body)
	for slot in w.inventory.SLOTS:
		if not p.unit.gear.has(slot):
			p.unit.gear[slot] = {"title":"Знак героя","durability":100,"rank":"wood","bonus":0}
	w.food.log_event(w,p.full_name+" становится героем","Жители")

func promote(w,p) -> String:
	if not p or p.unit.hero or heroes(w)>=w.rules.hero_limit or p.profession.id=="militia":
		return "Выберите солдата и проверьте место героя"
	if p.potential<w.rules.hero_potential:
		return "Недостаточный потенциал"
	if p.unit.deeds<w.rules.hero_deeds and not s.merit:
		if not w.inventory.linked(w) or not w.estate.consume(w,"hero_heart"):
			return "Нужен подвиг, признание или Сердце героя"
	elif p.unit.deeds<w.rules.hero_deeds:
		s.merit = false
	awaken(w,p)
	return ""

func forge(w,p,slot: String,enchant: bool) -> String:
	if not p or not w.plot.has_point(p.cell) or not p.unit.gear.has(slot):
		return "Выберите бойца во владении"
	var item: Dictionary = p.unit.gear[slot]
	if enchant:
		if item.bonus==0 or item.get("magic",false) or w.estate.s.stock.magic<w.rules.enchant_magic:
			return "Нужны улучшенная вещь без чар и кристаллы"
		w.estate.s.stock.magic -= w.rules.enchant_magic
		item.magic = true
		item.bonus += 1
		if slot=="ring1" or slot=="cape":
			p.stats[0 if slot=="ring1" else 1] += 1
		return ""
	if item.bonus or w.wood.stock<w.rules.gear_logs or w.estate.s.stock.ore<w.rules.gear_ore:
		return "Уже улучшено или не хватает дерева и руды"
	w.wood.stock -= w.rules.gear_logs
	w.estate.s.stock.ore -= w.rules.gear_ore
	item.rank = w.ranks.keys()[mini(w.ranks.size()-1,w.ranks.keys().find(p.rank)+w.lord.gift_value("craft"))]
	var spec: Dictionary = gear[slot]
	item.bonus = w.battle.rolls.randi_range(spec.low,spec.high)+int(p.rank!="wood")
	if slot=="ring1" or slot=="cape":
		p.stats[0 if slot=="ring1" else 1] += item.bonus
	item.title = "Усиленное"
	item.durability = 100
	return ""

func bonus(p,slot: String) -> int:
	var item: Dictionary = p.unit.gear.get(slot,{})
	return item.get("bonus",0) if item.get("durability",0)>0 else 0

func arrows(w) -> String:
	if w.wood.stock<w.rules.arrow_logs or not w.inventory.linked(w):
		return "Нужны древесина и лорд во владении"
	w.wood.stock -= w.rules.arrow_logs
	s.arrows += w.rules.arrow_batch
	for p in w.estate.troops(w):
		refill(w,p)
	return ""

func refill(w,p):
	if types[p.profession.id].reach>2 and w.plot.has_point(p.cell):
		var n := mini(s.arrows,w.rules.quiver-p.unit.arrows)
		p.unit.arrows += n
		s.arrows -= n

func commander(p) -> bool:
	return p.unit.hero or p.profession.id=="captain"

func limit(w,lead) -> int:
	var n: int = lead.stats[6]
	if lead==w.lord and lead.has_gift("leader"):
		n = ceili(n*(1.0+lead.gift_value("leader")/100.0))
	return n

func command(w,group: Array,order: String,form: String,cell := Vector2i.MAX,uid := 0) -> String:
	if group.is_empty() or not ORDERS.has(order):
		return "Отметьте бойцов в гарнизоне"
	var lead = w.lord
	for p in group:
		if not p in w.residents or not p.military() or p.life.revolt:
			return "Боец недоступен"
		if commander(p) and (lead==w.lord or p.stats[6]>lead.stats[6]):
			lead = p
	if group.size()>limit(w,lead):
		return "Лидерство позволяет вести до %d бойцов" % limit(w,lead)
	if group.any(func(p): return March.distance(p.cell,lead.cell)>w.rules.horn_range):
		return "Отряд вне слышимости. Нужен командир поблизости"
	if order=="siege":
		if lead==w.lord:
			return "Включите командира или героя"
		var error: String = w.realms.siege_error(w,cell)
		if error!="":
			return error
	if order=="assault" and not w.battle.visible.any(func(e): return e.uid==uid):
		return "Укажите видимую цель"
	if order=="raid" and (not sited(w,cell) or w.front.s.dens[cell].closed):
		return "Выберите открытое логово"
	if order=="raid" and lead==w.lord and March.distance(w.lord.cell,cell)>w.rules.den_radius:
		return "Для дальнего похода нужен командир или герой"
	if order=="trophy" and not group.any(func(p): return commander(p) or p.unit.collect):
		return "Назначьте сборщика или включите командира"
	if order=="rescue" and not s.fallen.has(uid):
		return "Выберите пострадавшего"
	if group.any(func(p): return p.unit.carrier or p.unit.loot):
		return "Дождитесь возвращения носильщика"
	s.serial += 1
	s.squads[s.serial] = {"leader":lead.uid,"form":form,"order":order,"cell":cell,"target":uid}
	for i in group.size():
		var p = group[i]
		p.unit.squad = s.serial
		p.unit.index = i
		p.mimic = false
		p.set_order(order,cell,p.cell,false)
		if order=="border":
			var posts := [Vector2i.LEFT,Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN]
			var dir: Vector2i = posts[i%4]
			p.destination = w.plot.get_center()+dir*(floori(w.plot.size.x*0.5)-2)+Vector2i(dir.y,dir.x)*floori(i/4.0)
	w.food.log_event(w,"%s  ·  %s  ·  %d" % [ORDERS[order],FORMS[form],group.size()],"Приказы")
	return ""

func sited(w,cell: Vector2i) -> bool:
	return w.front.s.dens.has(cell) and w.scout.known.has(cell)

func offset(p,form: String) -> Vector2i:
	var i: int = p.unit.get("index",0)
	var x := ceili(i/2.0)*(-1 if i%2 else 1)
	match form:
		"line": return Vector2i(x,2)
		"wedge": return Vector2i(x,2+absi(x))
	return Vector2i.ZERO

func experience(w,p,n: int):
	p.unit.xp += n
	if p.unit.xp>=w.rules.training_xp and p.rank=="wood" and s.level>1 and p.potential>=w.rules.hero_potential:
		p.rank = "iron"
		p.max_hp += 4*w.rules.hp_per_body
		p.change_health(4*w.rules.hp_per_body)
		w.food.log_event(w,p.full_name+"  ·  железный ранг","Жители")

func fall(w,p):
	if p.military() and w.lord.has_gift("undying") and w.battle.rolls.randi_range(1,100)<=w.lord.gift_value("undying"):
		p.hp = ceili(p.max_hp*0.4)
		w.paths.set_point_solid(p.cell)
		w.food.log_event(w,"Бессмертная армия  ·  "+p.full_name,"Бой")
		return
	if p.unit.carrier and s.fallen.has(p.unit.carrier):
		s.fallen[p.unit.carrier].cell = p.cell
		s.fallen[p.unit.carrier].carrier = 0
	if not p.unit.loot.is_empty():
		if not w.inventory.ground.has(p.cell):
			w.inventory.ground[p.cell] = []
		w.inventory.ground[p.cell].append_array(p.unit.loot)
	p.unit.carrier = 0
	p.unit.loot = []
	w.battle.drop_cargo(w,p)
	p.mimic = false
	p.stop()
	var row := {}
	for k in "uid kind full_name faction cell stats rank talent max_hp max_energy first_name female age loyalty mastery features traits potential equipment look axe broken_axes unit life".split(" "):
		row[k] = p.get(k)
	row.job = p.profession.id
	row.stable = false
	row.dead = not p.military()
	row.due = w.elapsed()+(w.rules.revive_minutes if row.dead else w.rules.rescue_minutes)
	row.carrier = 0
	row.home = false
	s.fallen[p.uid] = row
	w.paths.set_point_solid(p.cell,false)
	w.residents.erase(p)
	w.resident_lost.emit(p)
	w.food.log_event(w,p.full_name+(" погибает" if row.dead else " без сознания"),"Потери")

func cost(w,row: Dictionary) -> int:
	return w.rules.revive_gold*(w.ranks.keys().find(row.rank)+1)

func restore(w,id: int) -> String:
	if not s.fallen.has(id):
		return "Нет тела"
	var row: Dictionary = s.fallen[id]
	if row.carrier or (not row.home and March.distance(w.lord.cell,row.cell)>1):
		return "Сначала доставьте тело или подойдите вплотную"
	if row.dead:
		if not row.home or not w.estate.count("altar"):
			return "Нужны тело в поселении и алтарь"
		if w.supplies.gold<cost(w,row):
			return "Мало золота"
	var place: Vector2i = w.front.vacant(w,w.placed.house if row.home else row.cell,6)
	if place==Vector2i.MAX:
		return "Нет свободной клетки"
	if row.dead:
		w.supplies.gold -= cost(w,row)
	var p = w.Resident.new(w.rules)
	for key in row:
		if key not in ["job","dead","due","stable","home","carrier"]:
			p.set(key,row[key])
	p.cell = place
	p.profession = w.professions[row.job]
	p.cycle = w.cycle
	p.hp = maxi(1,ceili(p.max_hp*0.35))
	p.energy = floori(p.max_energy*0.35)
	p.life.hunger = 0
	p.life.thirst = 0
	p.life.meal = false
	p.begin_turn()
	p.ap = 0
	p.round_ap = 0
	p.unit.squad = 0
	if p.military():
		p.set_order("guard",place,place,false)
	w.residents.append(p)
	w.paths.set_point_solid(place)
	s.fallen.erase(id)
	w.scout.reveal(w,p)
	w.food.log_event(w,p.full_name+" возвращается в строй","Жители")
	return ""

func salvage(w,id: int,recipient = null) -> String:
	if not s.fallen.has(id):
		return "Нет тела"
	var row: Dictionary = s.fallen[id]
	if row.carrier:
		return "Дождитесь доставки тела"
	if not row.home and March.distance(w.lord.cell,row.cell)>1:
		return "Сначала доставьте тело или подойдите вплотную"
	if row.life.armour:
		var pack = w.inventory
		if row.home:
			pack.house.append(row.life.armour)
		elif pack.fits(w,row.life.armour):
			pack.add(row.life.armour)
		else:
			return "Нет места"
		row.life.armour = {}
		row.equipment.clothes = w.professions[row.job].clothes
		return ""
	if row.home and recipient and w.plot.has_point(recipient.cell):
		for slot in row.unit.gear:
			var part: Dictionary = row.unit.gear[slot]
			if slot in BASE and part.bonus>bonus(recipient,slot) and w.ranks.keys().find(recipient.rank)>=w.ranks.keys().find(part.rank):
				var old: Dictionary = recipient.unit.gear[slot]
				recipient.unit.gear[slot] = part
				row.unit.gear[slot] = old
				return ""
	return "Нет подходящей вещи. Для передачи улучшений нужен боец в доме"

func step_to(w,p,goal: Vector2i,radius: int) -> bool:
	if not w.MAP.has_point(goal) or March.distance(p.cell,goal)<=radius:
		return false
	p.sprint = (w.battle.seen or (p.order=="envoy" and w.estate.count("stable")>0)) and p.energy>p.max_energy*0.55 and March.distance(p.cell,goal)>3
	if p.round_ap<p.travel_cost(p.sprint):
		return false
	var path: Array = []
	if p.order in ["siege","envoy"]:
		return w.realms.advance(w,p,goal,radius)
	if radius==0 and w.free_cell(goal):
		path = March.route(w,p,goal)
	if path.is_empty():
		var slot: Dictionary = Duties.approach(w,p,goal,maxi(1,radius))
		path = slot.get("path",[])
	if path.is_empty():
		p.blocked = true
		return false
	return March.take_step(w,p,path[0])

func carry(w,p) -> bool:
	if March.distance(p.cell,w.placed.house)>w.buildings.house.radius+1:
		return step_to(w,p,w.placed.house,w.buildings.house.radius+1)
	if not Duties.pay(p,w.rules.unload_ap):
		return false
	if p.unit.carrier and s.fallen.has(p.unit.carrier):
		var row: Dictionary = s.fallen[p.unit.carrier]
		row.home = true
		row.carrier = 0
		row.cell = w.placed.house
		if not row.dead:
			row.stable = true
			restore(w,row.uid)
	p.unit.carrier = 0
	for item in p.unit.loot:
		w.inventory.put(w.inventory.house,item)
	p.unit.loot.clear()
	p.set_order("guard",p.cell,p.cell,false)
	return true

func aid(w,p,id: int) -> bool:
	if not s.fallen.has(id) or s.fallen[id].carrier or s.fallen[id].home:
		p.stop()
		return false
	var row: Dictionary = s.fallen[id]
	if March.distance(p.cell,row.cell)>1:
		return step_to(w,p,row.cell,1)
	if not Duties.pay(p,w.rules.pickup_ap):
		return false
	if p.profession.id=="medic" and not row.dead:
		row.stable = true
		p.stop()
		w.food.log_event(w,row.full_name+"  ·  кровотечение остановлено","Жители")
	else:
		p.unit.carrier = row.uid
		row.carrier = p.uid
	return true

func target_for(w,p,squad: Dictionary):
	var best := INF
	var target = null
	for e in w.battle.visible:
		var dist := March.distance(e.cell,p.cell)
		if p.order=="escort" and March.distance(w.lord.cell,e.cell)>maxi(4,types[p.profession.id].reach) and dist>1:
			continue
		var explicit: bool = p.order=="assault" and squad.get("target",0)==e.uid
		var priority: bool = e.wild.get("raid",false) and (p.order=="border" or March.distance(w.lord.cell,e.cell)<=5 or March.distance(w.placed.house,e.cell)<=6)
		if not priority and not explicit and dist>w.rules.sword_reach and p.order!="hunt":
			continue
		if p.order=="guard" and not w.front.s.raid and dist>1 and March.distance(e.cell,p.destination)>maxi(w.rules.guard_range,types[p.profession.id].reach):
			continue
		var score: float = -100 if explicit else dist+float(e.hp)/e.max_hp
		if p.order=="protect" and w.residents.any(func(a): return not a.military() and March.distance(a.cell,e.cell)<4):
			score -= 5
		if p.order=="escort":
			score += March.distance(w.lord.cell,e.cell)*1.5
		if score<best:
			target = e
			best = score
	return target

func act(w,p) -> bool:
	if p.unit.carrier or (p.unit.loot and p.order!="trophy"):
		return carry(w,p)
	var squad: Dictionary = s.squads.get(p.unit.squad,{})
	if p.order=="rescue":
		return aid(w,p,squad.get("target",0))
	if p.order=="trophy" and (p.unit.collect or commander(p)):
		for body in w.battle.bodies:
			if not w.scout.known.has(body.cell) or March.distance(body.cell,p.target)>w.rules.den_radius:
				continue
			if March.distance(body.cell,p.cell)>1:
				return step_to(w,p,body.cell,1)
			if not Duties.pay(p,w.rules.extract_ap):
				return false
			w.battle.extract(w,p,body.cell)
			return true
		if p.unit.loot:
			return carry(w,p)
		p.set_order("guard",p.cell,p.cell,false)
		return false
	var spec: Dictionary = types[p.profession.id]
	var enemy = target_for(w,p,squad)
	if enemy:
		var dist := March.distance(p.cell,enemy.cell)
		var ranged: bool = spec.reach>2 and p.unit.arrows>0 and dist>1
		var reach: int = spec.reach if ranged or spec.reach==2 else 1
		if dist>reach:
			if p.unit.wall:
				return false
			return step_to(w,p,enemy.cell,1)
		if ranged and w.battle.intercept(w,p,enemy)!=enemy:
			if p.unit.wall:
				return false
			return flank(w,p,enemy) or step_to(w,p,enemy.cell,1)
		if not Duties.pay(p,spec.ap-bonus(p,"boots"),w.rules.guard_energy):
			return false
		var strength: float = p.strength()+spec.power+bonus(p,"main")
		if spec.id=="spear" and ("large" in enemy.wild.get("mods",[]) or enemy.kind=="bear"):
			strength *= 1.5
		if ranged:
			p.unit.arrows -= 1
			w.battle.fire(w,p,enemy,strength)
		else:
			w.battle.strike(w,p,enemy,strength if spec.reach<=2 else strength*0.55,0)
		experience(w,p,2)
		p.practice()
		return true
	if p.order=="siege":
		return w.realms.assault(w,p,spec)
	if p.order=="raid" and sited(w,p.target):
		if March.distance(p.cell,p.target)<=1:
			if w.front.clear_den(w,p.target,p)=="":
				p.set_order("guard",p.cell,p.cell,false)
			return false
		return step_to(w,p,p.target,1)
	if p.order=="escort":
		var form: String = squad.get("form","free")
		var at: Vector2i = w.lord.cell+offset(p,form)
		return step_to(w,p,at,w.rules.follow_radius if form=="free" else 0)
	if p.order=="guard" and p.unit.has("post"):
		if p.unit.wall:
			return false
		return step_to(w,p,p.unit.post,1)
	if p.order=="protect":
		var ward = null
		var distance := INF
		for worker in w.residents:
			if worker.military() or w.plot.has_point(worker.cell):
				continue
			var d := March.distance(worker.cell,p.cell)
			if d<distance:
				distance = d
				ward = worker
		if ward:
			return step_to(w,p,ward.cell,2)
	if p.order in ["guard","border","protect"]:
		return step_to(w,p,p.destination,0)
	if p.order=="hunt":
		for cell in w.front.s.dens:
			if sited(w,cell) and not w.front.s.dens[cell].closed:
				return step_to(w,p,cell,1)
	if p.order=="assault" or p.order=="raid":
		p.set_order("guard",p.cell,p.cell,false)
	return false

func flank(w,p,target) -> bool:
	p.sprint = false
	if p.round_ap<p.travel_cost(false):
		return false
	for dir in w.front.DIRS:
		var cell: Vector2i = p.cell+dir
		if w.free_cell(cell) and cell!=w.lord.cell and w.battle.intercept(w,p,target,cell)==target:
			return March.take_step(w,p,cell)
	return false

func tick(w):
	for id in s.next:
		while w.cycle.minutes>=s.next[id]:
			s.next[id] += w.DAY
			s.stock[id] = mini(cap(id),s.stock[id]+types[id].daily*s.level)
	var smith: bool = w.residents.any(func(p): return p.profession.id=="smith" and w.plot.has_point(p.cell))
	var troops: Array = w.estate.troops(w)
	for p in troops:
		if p.order=="":
			p.set_order("guard",p.cell,p.cell,false)
		if p.unit.has("post"):
			if p.order!="guard" or not w.estate.s.sites.has(p.unit.post):
				p.unit.erase("post")
				p.unit.wall = false
			else:
				p.unit.wall = March.distance(p.cell,p.unit.post)<=1
		refill(w,p)
		var nearby := 0
		var leadership := 0
		for a in [w.lord]+troops:
			if March.distance(a.cell,p.cell)<=6:
				nearby += 1
				if a==w.lord or commander(a):
					leadership += 1
		var foes: int = w.battle.visible.filter(func(e): return March.distance(p.cell,e.cell)<=6).size()
		p.unit.morale = clampi(80+leadership*12+(nearby-foes)*4,50,100)
		p.energy = mini(p.max_energy,p.energy+bonus(p,"belt"))
		if bonus(p,"amulet"):
			p.change_health(bonus(p,"amulet"))
		if smith and w.plot.has_point(p.cell):
			for item in p.unit.gear.values():
				item.durability = mini(100,item.durability+5)
		if p.order=="guard" and not foes and p.activity==0 and w.elapsed()%60==0:
			experience(w,p,1)
		if p.unit.hero and p.loyalty<w.rules.low_loyalty and w.cycle.minute()==w.rules.dawn_minutes and w.battle.rolls.randi_range(1,100)<=w.rules.refusal:
			w.paths.set_point_solid(p.cell,false)
			w.residents.erase(p)
			w.resident_lost.emit(p)
			w.food.log_event(w,p.full_name+" покидает владение","Потери")
	for id in s.fallen.keys():
		var row: Dictionary = s.fallen[id]
		if row.stable or row.due>w.elapsed():
			continue
		if row.dead:
			for p in w.residents:
				if p.unit.carrier==id:
					p.unit.carrier = 0
			s.fallen.erase(id)
		else:
			row.dead = true
			row.due = w.elapsed()+w.rules.revive_minutes
			w.food.log_event(w,row.full_name+" погибает от ран","Потери")
	for id in s.squads.keys():
		if not w.residents.any(func(p): return p.unit.squad==id):
			s.squads.erase(id)

func command_medic(w,p,row: Dictionary) -> String:
	s.serial += 1
	s.squads[s.serial] = {"leader":0,"target":row.uid,"form":"free","order":"rescue","cell":row.cell}
	p.unit.squad = s.serial
	p.mimic = false
	p.set_order("rescue",row.cell,row.cell,false)
	return ""

func improve_wall(w,cell: Vector2i) -> String:
	var site: Dictionary = w.estate.s.sites.get(cell,{})
	if not site.get("done",false) or site.id!="wall" or site.get("level",1)>=w.rules.wall_level:
		return "Выберите готовую секцию частокола первого уровня"
	if w.estate.s.stock.stone<w.rules.wall_price:
		return "Нужен камень"
	w.estate.s.stock.stone -= w.rules.wall_price
	site.level = w.rules.wall_level
	site.hp += w.rules.gate_bonus
	return ""

func station(w,p,cell: Vector2i) -> String:
	var site: Dictionary = w.estate.s.sites.get(cell,{})
	if not p or types[p.profession.id].reach<3 or site.get("level",1)<w.rules.wall_level:
		return "Выберите стрелка и усиленную секцию стены"
	if not w.plot.has_point(p.cell) or w.residents.any(func(a): return a.unit.get("post")==cell):
		return "Стрелок вне владения или пост уже занят"
	p.unit.post = cell
	p.set_order("guard",cell,cell,false)
	return ""

func open_chest(w) -> String:
	if not w.inventory.linked(w):
		return "Верните лорда во владение"
	for items in [w.inventory.house,w.inventory.items]:
		for item in items:
			if item.id!="chest_reward":
				continue
			var grade: int = w.ranks.keys().find(item.rank)+1
			if is_same(items,w.inventory.house):
				w.inventory.remove_from(items,item,1)
			else:
				w.inventory.take(item,1)
			var coins: int = grade*w.front.rng.randi_range(12,24)
			w.supplies.gold += coins
			w.estate.s.stock.magic += grade
			if w.front.rng.randi_range(1,100)<=20*grade:
				w.front.reward(w,"war_book")
			w.food.log_event(w,"Сундук   ·   золото +%d   ·   кристаллы +%d" % [coins,grade],"Добыча")
			return ""
	return "Нет сундуков"

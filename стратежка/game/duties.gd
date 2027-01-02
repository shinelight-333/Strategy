extends RefCounted

const JOBS := ["mine","construct","guard","escort","assault","border","hunt","protect","raid","rescue","trophy","envoy","siege"]

static func assign(w, people: Array, job: String, cell := Vector2i.ZERO, outside := false, settings := {}, fast := false) -> String:
	if job in w.army.ORDERS:
		return w.army.command(w,people,job,"free",cell,w.battle.focus().uid)
	if people.is_empty() or job not in JOBS:
		return "Выберите исполнителей"
	var config := {}
	if job=="mine":
		config = w.logistics.draft(w,job,cell) if settings.is_empty() else settings.duplicate(true)
		config.outside = outside
		if not outside and (not w.plot.has_point(cell) or people.any(func(p): return not w.plot.has_point(p.cell))):
			return "Нужно разрешение на выход за границу"
		if not w.food.has_minerals(w,cell) or not w.food.inside(w,config,cell):
			return "Выберите валун или добычу на земле внутри зоны"
		config.porters = config.porters.filter(func(uid): return people.any(func(p): return p.uid==uid))
		if config.porters.size()==people.size():
			return "Оставьте хотя бы одного добытчика"
	if job=="construct" and not w.estate.s.sites.values().any(func(site): return not site.done):
		return "Сначала разместите постройку"
	for p in people:
		if p not in w.residents or p.cell.distance_to(w.lord.cell)>w.rules.horn_range:
			return "Не все слышат рог"
		if p.military() or p.order=="envoy":
			return "Проверьте профессии выбранной группы"
		if job=="construct" and p.profession.id!="builder":
			return "Для строительства нужен строитель"
		if (job!="mine" and (p.cargo or p.life.load>0)) or (p.cargo and p.order not in w.food.WORK):
			return "Дождитесь доставки груза"
		if p.life.revolt or (p.loyalty<w.rules.low_loyalty and randi_range(1,100)<=w.rules.refusal):
			return p.first_name+" отказывается  ·  низкая лояльность"
	var zone: Dictionary = w.logistics.start(w,config) if job=="mine" else {}
	for p in people:
		p.mimic = false
		p.assign(job,cell,p.cell if job=="guard" else cell,fast,zone)
	w.food.log_event(w,"%s  ·  %d" % [{"mine":"Добыча камня","construct":"Строительство"}[job],people.size()],"Приказы")
	return ""

static func handles(p) -> bool:
	return p.unit.carrier!=0 or not p.unit.loot.is_empty() or p.order in JOBS or p.life.meal or p.life.sleeping or p.life.revolt or p.life.load>0

static func ready(w, p) -> bool:
	if p.life.revolt or p.life.sleeping or p.recovering or p.ap<min(w.rules.unload_ap,w.rules.walk_ap):
		return false
	if p.life.meal or p.life.load>0:
		return true
	if p.unit.carrier or p.unit.loot:
		return true
	if p.order=="guard" and not w.battle.seen and p.cell==p.destination:
		return false
	return true

static func approach(w, p, anchor: Vector2i, radius: int, inside := false) -> Dictionary:
	if w.March.distance(p.cell,anchor)<=radius:
		return {"path":[],"anchor":anchor,"goal":p.cell}
	var cells := []
	for x in range(-radius,radius+1):
		for y in range(-radius,radius+1):
			if maxi(absi(x),absi(y))==radius:
				var pos := anchor+Vector2i(x,y)
				if w.free_cell(pos) and pos!=w.lord.cell and (not inside or w.plot.has_point(pos)):
					cells.append(pos)
	cells.sort_custom(func(a,b): return p.cell.distance_squared_to(a)<p.cell.distance_squared_to(b))
	for cell in cells:
		var path: Array = w.March.route(w,p,cell,inside)
		if not path.is_empty():
			return {"path":path,"anchor":anchor,"goal":cell}
	return {}

static func storage(w,p) -> Dictionary:
	var sites: Dictionary = w.estate.s.sites
	var stores := []
	for cell in sites:
		if sites[cell].done and sites[cell].id=="store":
			stores.append(cell)
	stores.sort_custom(func(a,b): return p.cell.distance_squared_to(a)<p.cell.distance_squared_to(b))
	for cell in stores:
		var slot := approach(w,p,cell,w.estate.projects.store.radius+1,not p.zone.get("outside",true))
		if not slot.is_empty():
			return slot
	return w.food.approach(w,p,w.placed.house,true)

static func walk(w,p,slot: Dictionary) -> bool:
	p.blocked = slot.is_empty()
	if p.blocked or slot.path.is_empty() or p.round_ap<p.travel_cost(p.sprint):
		return false
	return w.March.take_step(w,p,slot.path[0])

static func pay(p, cost: int, energy := 0) -> bool:
	if p.round_ap<cost:
		return false
	if p.energy<energy:
		p.recovering = true
		return false
	p.exert(cost,energy)
	return true

static func act(w,p) -> bool:
	var changed := false
	while ready(w,p) and p.round_ap>0:
		if not act_one(w,p):
			break
		changed = true
		if not handles(p):
			break
	return changed

static func act_one(w,p) -> bool:
	p.blocked = false
	if p.life.meal or p.life.load>0:
		var slot := storage(w,p)
		if slot.is_empty() or not slot.path.is_empty():
			return walk(w,p,slot)
		if not pay(p,w.rules.unload_ap):
			return false
		if p.life.load>0:
			w.estate.s.stock.stone += p.life.load-p.life.ore
			w.estate.s.stock.ore += p.life.ore
			w.food.log_event(w,"%s  ·  камень +%d   руда +%d" % [p.first_name,p.life.load-p.life.ore,p.life.ore],"Доставка")
			if p.order=="mine":
				w.logistics.record(p.zone,"deliver",p.life.load-p.life.ore)
				w.logistics.check_end(w,p.zone)
			p.life.load = 0
			p.life.ore = 0
		if p.life.meal:
			p.life.meal = false
			if w.food.stock>0:
				w.food.stock -= 1
				p.life.hunger = 0
		return true
	if p.order=="envoy":
		return w.realms.trade.travel(w,p)
	if p.order=="construct":
		return construct(w,p)
	if p.order=="mine":
		return mine(w,p)
	if p.military() or p.order=="rescue" or p.unit.carrier:
		return w.army.act(w,p)
	return false

static func construct(w,p) -> bool:
	var e = w.estate
	var remaining := false
	for cell in e.s.sites:
		var site: Dictionary = e.s.sites[cell]
		if site.done:
			continue
		remaining = true
		var spec: Dictionary = e.projects[site.id]
		var slot := approach(w,p,cell,spec.radius+1,w.plot.has_point(p.cell))
		if slot.is_empty():
			continue
		p.target = cell
		p.waiting = false
		if not slot.path.is_empty():
			return walk(w,p,slot)
		if not pay(p,w.rules.building_ap,w.rules.building_energy):
			return false
		site.progress += maxi(1,roundi(w.rules.building_points*p.performance()*(1+w.lord.gift_value("time")/100.0)))
		site.hp = maxi(1,roundi(spec.hp*float(site.progress)/spec.work))
		p.practice()
		if site.progress>=spec.work:
			e.finish(w,cell)
		return true
	if remaining:
		if not p.waiting:
			w.food.log_event(w,p.first_name+"  ·  нет подхода к стройке","Проблемы")
		p.waiting = true
		p.blocked = true
	else:
		p.stop()
		w.food.log_event(w,p.first_name+"  ·  все объекты готовы","Приказы")
	return false

static func mine(w,p) -> bool:
	var zone: Dictionary = p.zone
	var porter: bool = p.uid in zone.porters
	var staffed: bool = not porter and w.residents.any(func(other): return is_same(other.zone,zone) and other.uid in zone.porters and not other.blocked)
	var cells := []
	if not staffed:
		for c in w.inventory.ground:
			if w.food.inside(w,zone,c) and w.inventory.ground[c].any(func(item): return item.id in ["stone","ore"]):
				cells.append(c)
	cells.sort_custom(func(a,b): return p.cell.distance_squared_to(a)<p.cell.distance_squared_to(b))
	var collecting := not cells.is_empty()
	if not collecting:
		var seams: Array = w.estate.s.deposits.keys().filter(func(c): return w.food.inside(w,zone,c))
		if porter and not seams.is_empty() and w.residents.any(func(other): return is_same(other.zone,zone) and other.uid not in zone.porters):
			p.waiting = true
			return false
		if seams.is_empty() or porter:
			w.food.end_work(p)
			w.food.log_event(w,p.first_name+"  ·  залежи в зоне исчерпаны","Приказы")
			return false
		seams.sort_custom(func(a,b): return p.cell.distance_squared_to(a)<p.cell.distance_squared_to(b))
		if p.target in seams:
			seams.erase(p.target)
			seams.push_front(p.target)
		cells = seams
	p.waiting = false
	var slot := {}
	var cell: Vector2i
	for target in cells:
		cell = target
		slot = approach(w,p,cell,1,not zone.outside)
		if not slot.is_empty():
			break
	if slot.is_empty() or not slot.path.is_empty():
		return walk(w,p,slot)
	if collecting:
		if not pay(p,w.rules.pickup_ap):
			return false
		var extra: int = w.rules.overload_percent if zone.overload else 0
		var limit := maxi(1,floori(p.capacity()*(1+extra/100.0)/w.rules.mineral_weight))
		var pile: Array = w.inventory.ground[cell]
		for item in pile.duplicate():
			if item.id in ["stone","ore"]:
				var n := mini(limit-p.life.load,item.amount)
				w.inventory.remove_from(pile,item,n)
				p.life.load += n
				if item.id=="ore":
					p.life.ore += n
				if p.life.load>=limit:
					break
		if pile.is_empty():
			w.inventory.ground.erase(cell)
		return true
	p.target = cell
	if not pay(p,w.rules.mining_ap,w.rules.mining_energy):
		return false
	var batch := maxi(1,roundi(w.rules.mining_batch*p.performance()*(w.rules.miner_bonus if p.profession.id=="miner" else 1)))
	if zone.condition=="mine":
		batch = mini(batch,zone.limit-zone.progress)
	var amount := extract_rock(w,cell,batch)
	p.practice()
	w.logistics.record(zone,"mine",amount)
	w.logistics.check_end(w,zone)
	return true

static func extract_rock(w,cell: Vector2i,batch: int) -> int:
	var e = w.estate
	var deposit: Dictionary = e.s.deposits[cell]
	if deposit.new:
		deposit.new = false
		if w.battle.rolls.randi_range(1,100)<=e.book_chance(w):
			w.inventory.put(w.inventory.house,w.inventory.create("builder_book"))
			w.food.log_event(w,"На залежи найдена книга строителя  ·  в доме","Добыча")
	var amount := mini(batch,deposit.stone)
	deposit.stone -= amount
	var left := mini(deposit.ore,floori(float(deposit.stone)*w.rules.deposit_ore/w.rules.deposit_stone))
	if not w.inventory.ground.has(cell):
		w.inventory.ground[cell] = []
	var pile: Array = w.inventory.ground[cell]
	w.inventory.put(pile,w.inventory.create("stone",amount))
	if deposit.ore>left:
		w.inventory.put(pile,w.inventory.create("ore",deposit.ore-left))
	deposit.ore = left
	if deposit.stone==0:
		w.objects.erase(cell)
		e.s.deposits.erase(cell)
		w.paths.set_point_solid(cell,false)
		w.wood.revision += 1
	return amount

# До сброса активности видно, кто действительно отдыхал весь ход.
static func recover_health(w, sleeping: bool):
	var patients := []
	var medics := []
	for p in [w.lord]+w.residents:
		if p.hp<=0 or p.effects.bleed or w.battle.near(w,p):
			continue
		var asleep: bool
		if p==w.lord:
			if w.supplies.urgent()!="" or w.battle.seen:
				continue
			asleep = sleeping
			if asleep and p.activity==0:
				p.energy = mini(p.max_energy,p.energy+roundi(p.recovery_amount(0)*(w.rules.sleep_recovery-1)))
		else:
			if p.life.revolt or maxi(p.life.hunger,p.life.thirst)>=2:
				continue
			asleep = p.life.sleeping
			if p.profession.id=="medic" and w.plot.has_point(p.cell) and p.activity==0 and p.order=="" and not handles(p) and not p.cargo and not p.recovering:
				medics.append(p)
		if p.activity==0 and p.hp<p.max_hp:
			p.change_health(w.rules.sleep_heal if asleep else w.rules.rest_heal)
		if w.plot.has_point(p.cell) and p.hp<p.max_hp:
			patients.append(p)
	# Каждый свободный лекарь помогает одному раненому с наименьшей долей ОЗ.
	for medic in medics:
		var target = null
		for p in patients:
			if p!=medic and (not target or p.hp*target.max_hp<target.hp*p.max_hp):
				target = p
		if not target:
			continue
		patients.erase(target)
		var gain: int = target.change_health(maxi(1,roundi(w.rules.medic_heal*medic.performance())))
		medic.practice()
		w.food.log_event(w,"Лекарь %s  ·  %s  +%d ОЗ" % [medic.first_name,target.full_name,gain],"Жители")

static func tick(w):
	var r = w.rules
	var beds: int = w.estate.count("home")*r.home_beds
	var supply: bool = w.estate.count("well")>0
	var minutes: int = w.cycle.minutes
	var meal: bool = posmod(minutes-r.dawn_minutes,r.meal_minutes)<r.minutes_per_turn
	var night: bool = posmod(minutes-r.sleep_start,w.DAY)<r.sleep_minutes
	var morning: bool = posmod(minutes-r.dawn_minutes,w.DAY)<r.minutes_per_turn
	for p in w.residents.duplicate():
		var life: Dictionary = p.life
		life.housed = beds>0
		beds -= 1
		life.safe = not w.battle.near(w,p)
		life.sleeping = night and life.safe and not p.military()
		if meal:
			life.hunger += 1
			if not supply and w.elapsed()>=r.thirst_grace:
				if not w.estate.consume_house_water(w):
					life.thirst += 1
				else:
					life.thirst = 0
		if supply:
			life.thirst = 0
		if life.hunger>0 and w.food.stock>0 and life.safe and not (p.military() and w.battle.combat(w)):
			life.meal = true
		if w.food.stock==0 or (p.military() and w.battle.combat(w)):
			life.meal = false
		var deprivation := maxi(life.hunger,life.thirst)
		if deprivation>=3 and minutes%r.starve_interval<r.minutes_per_turn:
			p.change_health(-r.hunger_damage*(deprivation-2))
			if p.hp<=0:
				w.army.fall(w,p)
				continue
		if morning:
			var unmet := int(not life.housed)+int(not life.safe)+int(p.equipment.clothes=="")+int(deprivation>1)
			p.loyalty = clampi(p.loyalty+ (r.loyal_gain if unmet==0 else -r.loyal_loss*unmet),0,100)
			life.revolt = p.loyalty==0
			if life.revolt:
				p.stop()
				w.food.log_event(w,p.first_name+"  ·  бунт из-за условий жизни","Проблемы")
			elif p.loyalty<r.low_loyalty and randi_range(1,100)<=r.sabotage and not w.estate.count("jail"):
				w.wood.stock = maxi(0,w.wood.stock-1)
				w.food.log_event(w,p.first_name+"  ·  саботаж, потеря древесины","Проблемы")

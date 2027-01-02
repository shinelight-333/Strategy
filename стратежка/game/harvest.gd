extends RefCounted

const Resident = preload("res://game/resident.gd")
const WORK := ["gather","carry","chop","root","logs"]
const TITLES := {"mine":"Камень и руда","gather":"Сбор ягод","carry":"Перенос ягод","chop":"Заготовка древесины","root":"Корчевание","logs":"Перенос брёвен"}
var wood := preload("res://game/timber.gd").new()
var ripe := {}
var growth := {}
var ground := {}
var stock := 0
var journal: Array[String] = []
var history: Array[Dictionary] = []
var rules: Dictionary

func setup(settings: Dictionary, objects: Dictionary):
	rules = settings
	for cell in objects:
		if objects[cell]=="B":
			ripe[cell] = rules.berry_max
			growth[cell] = 0

func log_event(w, message: String, category := "Добыча", open_inventory := false):
	var clock: String = w.cycle.stamp(w.cycle.minutes)
	journal.push_front(clock+"   "+message)
	history.push_front({"day":w.cycle.number(),"clock":clock,"category":category,"text":message,"inventory":open_inventory})
	if journal.size()>rules.history_limit:
		journal.pop_back()
		history.pop_back()

func grow():
	for cell in ripe:
		if ripe[cell]<rules.berry_max:
			growth[cell] += 1
			if growth[cell]>=rules.berry_growth_turns:
				ripe[cell] += 1
				growth[cell] = 0

func on_ground(logs := false) -> int:
	var total := 0
	for count in (wood.ground if logs else ground).values():
		total += count
	return total

func make_zone(center: Vector2i, outside: bool) -> Dictionary:
	return {"center":center,"radius":rules.work_radius,"outside":outside}

func inside(w, zone: Dictionary, cell: Vector2i) -> bool:
	if not w.scout.known.has(cell) or (not zone.outside and not w.plot.has_point(cell)):
		return false
	if zone.get("bounds",Rect2i()).has_area():
		return zone.bounds.has_point(cell)
	return cell.distance_squared_to(zone.center)<=zone.radius*zone.radius

func available(action: String, cell: Vector2i) -> int:
	if action in wood.JOBS:
		return wood.available(action,cell)
	return ground.get(cell,0)+(ripe.get(cell,0) if action=="gather" else 0)

func full(logs: bool) -> bool:
	return wood.stock>=rules.wood_capacity if logs else stock>=rules.house_capacity

func issue(w, members: Array, action: String, target: Vector2i, fast: bool, outside: bool, copying := false, settings := {}) -> String:
	if not w.scout.known.has(target):
		return "Сначала разведайте местность"
	if full(action in wood.JOBS) and not w.logistics.has_room(w):
		return "Дом заполнен"
	if not outside and (not w.plot.has_point(target) or members.any(func(p): return not w.plot.has_point(p.cell))):
		return "Нужно разрешение на выход за границу"
	if action=="gather" and not ripe.has(target):
		return "Выберите ягодный куст"
	if action in ["chop","root"] and (not wood.trees.has(target) or (wood.trees[target].stage=="root")!=(action=="root")):
		return "Выберите дерево или ствол" if action=="chop" else "Выберите пень"
	if available(action,target)==0:
		if action=="logs":
			return "На земле нет брёвен"
		return "На земле нет ягод" if action=="carry" else "Ягоды ещё не созрели"
	var config: Dictionary = w.logistics.draft(w,action,target) if settings.is_empty() else settings.duplicate(true)
	config.outside = outside
	config.action = action
	if not inside(w,config,target):
		return "Цель за границей зоны"
	config.porters = config.porters.filter(func(id): return members.any(func(p): return p.uid==id))
	if action not in ["logs","carry"] and config.porters.size()==members.size():
		return "Оставьте хотя бы одного добытчика"
	var old_team: Array = w.residents.filter(func(p): return config.id!=0 and p.zone.get("id",-1)==config.id)
	if config.id:
		for p in w.residents:
			if p.replacement.get("area",{}).get("id",-1)==config.id:
				p.replacement.clear()
		if not old_team.is_empty():
			# До окончания старой работы сохраняем прежние границы отдельно.
			w.logistics.serial += 1
			for p in old_team:
				p.zone.id = w.logistics.serial
				p.zone.permanent = false
			w.logistics.saved.erase(config.id)
	var zone: Dictionary = w.logistics.start(w,config)
	var haul := "logs" if action in wood.JOBS else "carry"
	for p in old_team:
		if p not in members:
			p.mimic = false
			p.stop()
	for p in members:
		p.mimic = copying
		var job := haul if p.uid in zone.porters else action
		if p in old_team and p.order==job and p.zone.action==action:
			p.set_order(job,target,target,fast,zone)
		else:
			p.assign(job,target,target,fast,zone)
	log_event(w,"%s  ·  %s  ·  ×%d" % [zone.name,TITLES[action],members.size()],"Приказы")
	return ""

func working(p: Resident) -> bool:
	return p.order in WORK or p.delivering

func can_act(p: Resident) -> bool:
	return p.hp>0 and not p.recovering and working(p) and p.ap>=mini(p.travel_cost(p.sprint),mini(rules.gather_ap,mini(rules.pickup_ap,rules.unload_ap)))

# Куст непроходим. Подходить к нему и к кучке можно с любой стороны.
# Для дома годятся клетки по внешнему периметру фундамента.
func approach(w, p: Resident, cell: Vector2i, home: bool, area := {}) -> Dictionary:
	var radius: int = w.buildings.house.radius+1 if home else 1
	var restricted: bool = not area.outside if not area.is_empty() else not p.zone.is_empty() and not p.zone.outside
	if w.March.distance(p.cell,cell)<=radius and (not home or w.plot.has_point(p.cell)):
		return {"path":[],"goal":p.cell,"anchor":cell}
	var cells: Array[Vector2i] = []
	for x in range(-radius,radius+1):
		for y in range(-radius,radius+1):
			if maxi(absi(x),absi(y))!=radius:
				continue
			var goal := cell+Vector2i(x,y)
			if (home or restricted) and not w.plot.has_point(goal):
				continue
			if w.free_cell(goal) and goal!=w.lord.cell:
				cells.append(goal)
	cells.sort_custom(func(a,b): return p.cell.distance_squared_to(a)<p.cell.distance_squared_to(b))
	if p.destination in cells:
		cells.erase(p.destination)
		cells.push_front(p.destination)
	for goal in cells:
		var path: Array = w.March.route(w,p,goal,restricted)
		if not path.is_empty():
			return {"path":path,"goal":goal,"anchor":cell}
	return {}

func mineral_count(w, cell: Vector2i, id: String) -> int:
	var total: int = w.estate.s.deposits.get(cell,{}).get(id,0)
	for item in w.inventory.ground.get(cell,[]):
		if item.id==id:
			total += item.amount
	return total

func has_minerals(w, cell: Vector2i) -> bool:
	return w.estate.s.deposits.has(cell) or w.inventory.ground.get(cell,[]).any(func(item): return item.id in ["stone","ore"])

func mineral_cells(w) -> Array:
	var cells: Array = w.estate.s.deposits.keys()
	for cell in w.inventory.ground:
		if not w.estate.s.deposits.has(cell) and has_minerals(w,cell):
			cells.append(cell)
	return cells

func sources(action: String, zone: Dictionary, w) -> Array:
	if action=="mine":
		return mineral_cells(w).filter(func(c): return inside(w,zone,c))
	# Сохраняем порядок целей при равной оценке, не копируя весь лес для каждого жителя.
	var piles: Dictionary = wood.ground if action in wood.JOBS else ground
	var result := []
	for cell in piles:
		if inside(w,zone,cell) and available(action,cell)>0:
			result.append(cell)
	var sources_map: Dictionary = ripe if action=="gather" else wood.trees if action in ["chop","root"] else {}
	var area: Rect2i = zone.get("bounds",Rect2i())
	if not area.has_area():
		var radius: int = zone.radius
		area = Rect2i(zone.center-Vector2i.ONE*radius,Vector2i.ONE*(2*radius+1))
	for cell in sources_map:
		if area.has_point(cell) and not piles.has(cell) and inside(w,zone,cell) and available(action,cell)>0:
			result.append(cell)
	return result

func candidates(w, p: Resident) -> Array:
	var result := sources(p.order,p.zone,w)
	var separate: bool = w.logistics.has_porter(w,p)
	if separate:
		result = result.filter(func(cell): return w.can_work(p.order,cell))
	var scores := {}
	var pile := wood.ground if p.order in wood.JOBS else ground
	for cell in result:
		var score := p.cell.distance_to(cell)
		if not separate and pile.has(cell):
			score -= p.load_limit()*0.5
		elif p.order in wood.JOBS and wood.trees.has(cell) and wood.tool_for(p,wood.trees[cell].stage)=="":
			score += p.cell.distance_to(w.placed.house)
		for other in w.residents:
			if not w.logistics.same_team(p,other) or other.target!=cell or other.delivering or other.fetching or other.recovering:
				continue
			if other.order!=p.order:
				continue
			var own := p.cell.distance_to(cell)+float(p.fatigue())-p.stats[0]*0.1
			var rival: float = other.cell.distance_to(cell)+float(other.fatigue())-other.stats[0]*0.1
			if rival<own or (rival==own and other.uid<p.uid):
				score += p.zone.radius
		if cell==p.target:
			score -= p.zone.radius*0.5
		scores[cell] = score
	result.sort_custom(func(a,b): return scores[a]<scores[b])
	if p.mimic and p.finish_source and p.target not in result:
		return []
	if p.target in result and (p.finish_source or p.mimic or w.March.distance(p.cell,p.target)<=1 or not w.residents.any(func(other): return w.logistics.same_team(p,other) and other.order==p.order)):
		result.erase(p.target)
		result.push_front(p.target)
	return result

func path_for(w, p: Resident) -> Dictionary:
	if p.delivering and full(p.logs) and p.order!="home" and w.logistics.has_room(w):
		return w.logistics.yard_route(w,p)
	if p.delivering and p.order!="home" and w.estate.count("store")>0:
		return w.Duties.storage(w,p)
	if p.delivering or p.fetching:
		return approach(w,p,w.placed.house,true)
	for cell in candidates(w,p):
		if p.order in wood.JOBS and not wood.ground.has(cell) and not wood.eligible(p,cell):
			continue
		if p.finish_source and not p.replacement.is_empty() and cell!=p.target:
			continue
		var slot := approach(w,p,cell,false)
		if not slot.is_empty():
			return slot
	return {}

func spend(p, cost: int) -> bool:
	if p.round_ap<cost or p.ap<cost:
		return false
	p.ap -= cost
	p.round_ap -= cost
	p.activity = maxi(1,p.activity)
	return true

func unload(w, p: Resident, destination: Vector2i):
	var yard: bool = w.logistics.yards.has(destination)
	var room: int = rules.wood_capacity-wood.stock if p.logs else rules.house_capacity-stock
	if yard:
		room = w.logistics.room(w,destination)
	var amount := mini(p.cargo,room)
	if yard:
		w.logistics.yards[destination]["logs" if p.logs else "berries"] += amount
	elif p.logs:
		wood.stock += amount
	else:
		stock += amount
	p.cargo -= amount
	if amount>0:
		w.logistics.record(p.zone,"deliver",amount)
		log_event(w,"%s  ·  %s  ·  %s +%d" % [p.first_name,"площадка" if yard else "дом" if destination==w.placed.house else "склад","брёвна" if p.logs else "ягоды",amount],"Доставка")
	if p.cargo>0:
		if p.order!="home" and w.logistics.has_room(w):
			log_event(w,p.first_name+"  ·  остаток на площадку","Доставка")
			return
		var pile := wood.ground if p.logs else ground
		pile[p.cell] = pile.get(p.cell,0)+p.cargo
		log_event(w,"Дом полон  ·  на земле %d" % p.cargo,"Проблемы")
		p.cargo = 0
	p.delivering = false
	p.logs = false
	p.harvesting = false
	var filled: bool = full(p.order in wood.JOBS) and not w.logistics.has_room(w)
	if filled and p.order!="home":
		log_event(w,p.first_name+"  ·  нет места для хранения","Проблемы")
	if not p.replacement.is_empty() and (not p.finish_source or available(p.order,p.target)==0 or filled):
		p.apply_replacement()
	elif p.order=="home" or filled or (p.mimic and not p.finish_source):
		p.stop()

func pick_up(w, p: Resident):
	p.logs = p.order in wood.JOBS
	var pile := wood.ground if p.logs else ground
	var count := mini(p.load_limit()-p.cargo,pile[p.target])
	pile[p.target] -= count
	p.cargo += count
	if p.load_ratio()>1:
		log_event(w,p.first_name+"  ·  перегруз %d %%" % roundi(p.load_ratio()*100),"Доставка")
	if pile[p.target]==0:
		pile.erase(p.target)
	var far: bool = p.cell.distance_to(w.placed.house)>rules.delivery_distance
	var done := available(p.order,p.target)==0
	p.finish_source = not done
	p.delivering = p.logs or done or p.cargo>=p.load_limit() or p.fatigue()>=2 or (far and p.load_ratio()*100>=rules.early_delivery_percent)

func gather(w, actor, cell: Vector2i) -> bool:
	if ripe.get(cell,0)<=0 or not spend(actor,rules.gather_ap):
		return false
	var amount := mini(ripe[cell],rules.berry_batch)
	if actor.kind!="lord":
		actor.practice()
		amount = mini(ripe[cell],maxi(1,roundi(amount*actor.performance())))
		if actor.zone.condition=="mine":
			amount = mini(amount,actor.zone.limit-actor.zone.progress)
		w.logistics.record(actor.zone,"mine",amount)
	ripe[cell] -= amount
	if ripe[cell]==0:
		growth[cell] = 0
	w.realms.s.berries += amount*w.lord.gift_value("gather")
	amount += floori(w.realms.s.berries/100.0)
	w.realms.s.berries %= 100
	ground[cell] = ground.get(cell,0)+amount
	log_event(w,"%s  ·  собрано %d" % ["Лорд" if actor.kind=="lord" else actor.first_name,amount])
	return true

func end_work(p: Resident):
	if p.replacement.is_empty():
		p.stop()
	else:
		p.apply_replacement()

func act_one(w, p: Resident) -> bool:
	var zone := p.zone
	var changed := do_work(w,p)
	w.logistics.check_end(w,zone)
	return changed

func do_work(w, p: Resident) -> bool:
	var logs := p.order in wood.JOBS
	p.waiting = false
	if full(logs) and p.cargo==0 and not w.logistics.has_room(w):
		log_event(w,"Нет места  ·  работа завершена","Проблемы")
		end_work(p)
		return false
	if p.cargo>0 and (full(p.logs) or available(p.order,p.target)==0):
		p.delivering = true
		p.finish_source = false
	if not p.delivering and not p.replacement.is_empty() and available(p.order,p.target)==0:
		p.apply_replacement()
		return false
	var slot := path_for(w,p)
	if slot.is_empty():
		if not p.delivering and not p.fetching and candidates(w,p).is_empty():
			if w.logistics.awaiting(w,p):
				p.waiting = true
				p.blocked = false
				return false
			log_event(w,p.first_name+"  ·  "+p.zone.name+"  ·  источники исчерпаны","Приказы")
			end_work(p)
		else:
			if not p.blocked:
				log_event(w,p.first_name+"  ·  нет прохода","Проблемы")
			p.blocked = true
		return false
	p.blocked = false
	if not p.delivering and not p.fetching:
		p.target = slot.anchor
		if logs and (not wood.ground.has(p.target) or w.logistics.has_porter(w,p)) and wood.tool_for(p,wood.trees[p.target].stage)=="":
			if wood.axes<=0:
				log_event(w,p.first_name+"  ·  нет топора","Проблемы")
				end_work(p)
				return false
			p.fetching = true
			p.cutting = ""
			slot = path_for(w,p)
			if slot.is_empty():
				p.blocked = true
				return false
	p.destination = slot.goal
	if not slot.path.is_empty():
		p.cutting = ""
		if p.round_ap<p.travel_cost(p.sprint):
			return false
		return w.March.take_step(w,p,slot.path[0])
	if p.delivering:
		if not spend(p,rules.unload_ap):
			return false
		unload(w,p,slot.anchor)
	elif p.fetching:
		if wood.axes<=0:
			log_event(w,p.first_name+"  ·  нет топора","Проблемы")
			end_work(p)
			return false
		if not spend(p,rules.pickup_ap):
			return false
		wood.equip(w,p)
		p.fetching = false
	elif (wood.ground if logs else ground).has(p.target) and not w.logistics.has_porter(w,p):
		if not spend(p,rules.pickup_ap):
			return false
		p.cutting = ""
		pick_up(w,p)
	elif logs:
		if p.energy<rules.cut_energy or p.fatigue()>=3:
			p.recovering = true
			log_event(w,p.first_name+"  ·  отдых","Жители")
			return false
		if not wood.strike(w,p,p.target):
			return false
		p.cutting = wood.TASKS[wood.trees[p.target].stage] if wood.trees.has(p.target) and not wood.ground.has(p.target) else "За брёвнами"
		p.finish_source = true
	else:
		if not gather(w,p,p.target):
			return false
		p.harvesting = true
		p.finish_source = true
	return true

func act(w, p: Resident) -> bool:
	var changed := false
	while can_act(p) and p.round_ap>0:
		if not act_one(w,p):
			break
		changed = true
	return changed

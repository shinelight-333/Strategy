extends RefCounted

const Resident = preload("res://game/resident.gd")
const WORK := ["gather","carry"]
var ripe := {}
var growth := {}
var ground := {}
var stock := 0
var journal: Array[String] = []
var rules: Dictionary

func setup(settings: Dictionary, objects: Dictionary):
	rules = settings
	for cell in objects:
		if objects[cell]=="B":
			ripe[cell] = rules.berry_max
			growth[cell] = 0

func log_event(w, message: String):
	var mins: int = (rules.start_minutes+w.elapsed())%1440
	journal.push_front("%02d:%02d   %s" % [int(mins/60.0),mins%60,message])
	if journal.size()>100:
		journal.pop_back()

func grow():
	for cell in ripe:
		if ripe[cell]<rules.berry_max:
			growth[cell] += 1
			if growth[cell]>=rules.berry_growth_turns:
				ripe[cell] += 1
				growth[cell] = 0

func on_ground() -> int:
	var total := 0
	for count in ground.values():
		total += count
	return total

func make_zone(center: Vector2i, outside: bool) -> Dictionary:
	return {"center":center,"radius":rules.work_radius,"outside":outside}

func inside(w, zone: Dictionary, cell: Vector2i) -> bool:
	return (zone.outside or w.plot.has_point(cell)) and cell.distance_squared_to(zone.center)<=zone.radius*zone.radius

func available(action: String, cell: Vector2i) -> int:
	return ground.get(cell,0)+(ripe.get(cell,0) if action=="gather" else 0)

func issue(w, members: Array, action: String, target: Vector2i, fast: bool, outside: bool) -> String:
	if stock>=rules.house_capacity:
		return "Дом заполнен"
	if not outside and (not w.plot.has_point(target) or members.any(func(p): return not w.plot.has_point(p.cell))):
		return "Нужно разрешение на выход за границу"
	if action=="gather" and not ripe.has(target):
		return "Выберите ягодный куст"
	if available(action,target)==0:
		return "На земле нет ягод" if action=="carry" else "Ягоды ещё не созрели"
	var zone := make_zone(target,outside)
	for p in members:
		p.assign(action,target,target,fast,zone)
	log_event(w,("Сбор ягод" if action=="gather" else "Перенос ягод")+"  ·  жителей %d" % members.size())
	return ""

func working(p: Resident) -> bool:
	return p.order in WORK or p.delivering

func can_act(p: Resident) -> bool:
	return p.hp>0 and not p.recovering and working(p) and p.ap>=mini(p.travel_cost(p.sprint),mini(rules.gather_ap,mini(rules.pickup_ap,rules.unload_ap)))

# Куст непроходим. Подходить к нему и к кучке можно с любой стороны.
# Для дома годятся клетки по внешнему периметру фундамента.
func approach(w, p: Resident, cell: Vector2i, home: bool) -> Dictionary:
	var radius: int = w.buildings.house.radius+1 if home else 1
	var restricted: bool = not p.zone.is_empty() and not p.zone.outside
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

func candidates(w, p: Resident) -> Array:
	var result := []
	for cell in ground:
		if inside(w,p.zone,cell):
			result.append(cell)
	if p.order=="gather":
		for cell in ripe:
			if ripe[cell]>0 and not ground.has(cell) and inside(w,p.zone,cell):
				result.append(cell)
	result.sort_custom(func(a,b): return p.cell.distance_squared_to(a)<p.cell.distance_squared_to(b))
	if p.target in result:
		result.erase(p.target)
		result.push_front(p.target)
	return result

func path_for(w, p: Resident) -> Dictionary:
	if p.delivering:
		return approach(w,p,w.placed.house,true)
	for cell in candidates(w,p):
		var slot := approach(w,p,cell,false)
		if not slot.is_empty():
			return slot
	return {}

func spend(p: Resident, cost: int) -> bool:
	if p.round_ap<cost or p.ap<cost:
		return false
	p.ap -= cost
	p.round_ap -= cost
	p.activity = maxi(1,p.activity)
	return true

func unload(w, p: Resident):
	var amount := mini(p.cargo,rules.house_capacity-stock)
	stock += amount
	p.cargo -= amount
	if amount>0:
		log_event(w,"%s  ·  в дом +%d" % [p.first_name,amount])
	if p.cargo>0:
		ground[p.cell] = ground.get(p.cell,0)+p.cargo
		log_event(w,"Дом полон  ·  оставлено %d" % p.cargo)
		p.cargo = 0
	p.delivering = false
	p.harvesting = false
	if not p.replacement.is_empty() and (not p.finish_source or available(p.order,p.target)==0 or stock>=rules.house_capacity):
		p.apply_replacement()
	elif p.order=="home" or stock>=rules.house_capacity:
		p.stop()

func pick_up(w, p: Resident):
	var count := mini(p.berry_limit()-p.cargo,ground[p.target])
	ground[p.target] -= count
	p.cargo += count
	if ground[p.target]==0:
		ground.erase(p.target)
	# На дальнем маршруте или при усталости не ждём полной загрузки.
	var far: bool = p.cell.distance_to(w.placed.house)>rules.delivery_distance
	var done := available(p.order,p.target)==0
	p.finish_source = not done
	p.delivering = done or p.cargo>=p.berry_limit() or p.fatigue()>=2 or (far and p.load_ratio()*100>=rules.early_delivery_percent)

func act_one(w, p: Resident) -> bool:
	if stock>=rules.house_capacity and p.cargo==0:
		log_event(w,"Дом полон  ·  сбор завершён")
		if not p.replacement.is_empty() and p.replacement.action not in WORK:
			p.apply_replacement()
		else:
			p.stop()
		return false
	if p.cargo>0 and (stock>=rules.house_capacity or available(p.order,p.target)==0):
		p.delivering = true
		p.finish_source = false
	if not p.delivering and not p.replacement.is_empty() and available(p.order,p.target)==0:
		p.apply_replacement()
		return false
	var slot := path_for(w,p)
	if slot.is_empty():
		if not p.delivering and candidates(w,p).is_empty():
			log_event(w,p.first_name+"  ·  зона пуста")
			p.stop()
		else:
			if not p.blocked:
				log_event(w,p.first_name+"  ·  нет прохода")
			p.blocked = true
		return false
	p.blocked = false
	p.destination = slot.goal
	if not p.delivering:
		p.target = slot.anchor
	if not slot.path.is_empty():
		if p.round_ap<p.travel_cost(p.sprint):
			return false
		return w.March.take_step(w,p,slot.path[0])
	if p.delivering:
		if not spend(p,rules.unload_ap):
			return false
		unload(w,p)
	elif ground.has(p.target):
		if not spend(p,rules.pickup_ap):
			return false
		pick_up(w,p)
	else:
		if not spend(p,rules.gather_ap):
			return false
		var amount := mini(ripe[p.target],rules.berry_batch)
		ripe[p.target] -= amount
		if ripe[p.target]==0:
			growth[p.target] = 0
		ground[p.target] = amount
		p.harvesting = true
		p.finish_source = true
		log_event(w,"%s  ·  собрано %d" % [p.first_name,amount])
	return true

func act(w, p: Resident) -> bool:
	var changed := false
	while can_act(p) and p.round_ap>0:
		if not act_one(w,p):
			break
		changed = true
	return changed

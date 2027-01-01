extends RefCounted

const Resident = preload("res://game/resident.gd")
const TRAVEL := ["move","home","follow","meet"]

# Решётка уже содержит других жителей. На время поиска освобождаем
# исходную клетку и учитываем лорда так же, как остальных участников.
static func route(w, p: Resident, goal: Vector2i, local_only := false) -> Array[Vector2i]:
	if local_only and (not w.plot.has_point(p.cell) or not w.plot.has_point(goal)):
		return []
	if goal == p.cell or goal == w.lord.cell or not w.free_cell(goal):
		return []
	var grid: AStarGrid2D = w.paths
	grid.set_point_solid(p.cell,false)
	grid.set_point_solid(w.lord.cell)
	var path: Array[Vector2i] = w.known_path(p.cell,goal)
	# Если кратчайший путь выходит за границу, ищем обход внутри владения.
	if local_only and path.any(func(cell): return not w.plot.has_point(cell)):
		var local := AStarGrid2D.new()
		local.region = w.plot
		local.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
		local.update()
		for x in range(w.plot.position.x,w.plot.end.x):
			for y in range(w.plot.position.y,w.plot.end.y):
				var cell := Vector2i(x,y)
				if grid.is_point_solid(cell):
					local.set_point_solid(cell)
		path = local.get_id_path(p.cell,goal)
	grid.set_point_solid(w.lord.cell,false)
	grid.set_point_solid(p.cell)
	if not path.is_empty():
		path.pop_front()
	return path

static func distance(a: Vector2i, b: Vector2i) -> int:
	var delta := (a-b).abs()
	return maxi(delta.x,delta.y)

# Учитываем интервалы в изометрической проекции. В узком проходе
# можно встать плотнее, но две фигуры не займут одну клетку.
static func spacing(a: Vector2i, b: Vector2i) -> int:
	var d := a-b
	if absi(d.x+d.y)>=8:
		return 0
	return maxi(0,3-absi(d.x-d.y))

# Для сопровождения оставляем лорду место для шага. Цель возвращения
# находится за стеной дома, внутри владения.
static func find_slot(w, p: Resident, action: String, anchor: Vector2i, taken: Dictionary) -> Dictionary:
	var start := 0
	if action == "home":
		start = w.buildings.house.radius+1
	elif action == "follow":
		start = w.rules.follow_radius
	elif action == "meet":
		start = 1
	var choices: Array[Vector2i] = []
	var scores := {}
	var limit: int = w.rules.formation_radius
	if action in ["follow","home"]:
		limit = start+1
	elif action=="meet":
		limit = start
	for radius in range(start,maxi(start,limit)+1):
		for x in range(-radius,radius+1):
			for y in range(-radius,radius+1):
				if maxi(absi(x),absi(y)) != radius:
					continue
				var cell := anchor+Vector2i(x,y)
				if taken.has(cell) or cell == w.lord.cell:
					continue
				if action=="home" and not w.plot.has_point(cell):
					continue
				if cell == p.cell or w.free_cell(cell):
					choices.append(cell)
					var overlap := spacing(cell,w.lord.cell)
					for reserved in taken:
						var gap := spacing(cell,reserved)
						overlap += maxi(0,gap-1) if action=="move" else gap
					var score := radius*3+overlap*9+cell.distance_to(p.cell)
					# Сначала заполняем ближайшие два кольца. Более дальние
					# нужны только при тесноте или непроходимых препятствиях.
					if action=="move" and distance(cell,anchor)>2:
						score += 100*radius
					if action=="move" and (x-y)%2!=0:
						score += 6
					if action=="home" and x+y<2:
						score += 60
					scores[cell] = score
		if radius==0 and not choices.is_empty():
			break
	choices.sort_custom(func(a,b): return scores[a]<scores[b])
	for goal in choices:
		var path := route(w,p,goal,p.mimic and action=="follow")
		if goal==p.cell or not path.is_empty():
			return {"goal":goal,"path":path}
	return {}

static func plan(w, members: Array, action: String, target: Vector2i) -> Dictionary:
	var anchor := target
	if action == "home":
		anchor = w.placed.house
	elif action in ["follow","meet"]:
		anchor = w.lord.cell
	if action == "move" and (not w.scout.known.has(anchor) or not w.free_cell(anchor) or anchor==w.lord.cell):
		return {}
	var taken := {}
	var slots := {}
	var ordered := members.duplicate()
	ordered.sort_custom(func(a,b): return a.cell.distance_squared_to(anchor)<b.cell.distance_squared_to(anchor))
	for p in ordered:
		var slot := find_slot(w,p,action,anchor,taken)
		if slot.is_empty() or (slots.is_empty() and action=="move" and slot.goal!=anchor):
			return {}
		taken[slot.goal] = true
		slots[p] = slot
	return slots

static func issue(w, members: Array, action: String, target: Vector2i, running: bool, outside: bool, settings := {}) -> String:
	var repeat_lord := action=="repeat"
	if repeat_lord:
		action = "follow"
	if members.is_empty():
		return "Выберите жителей"
	if action not in TRAVEL and action not in ["rest","stop"] and action not in w.food.WORK:
		return "Неизвестный приказ"
	for p in members:
		if p.order=="envoy" and action!="home":
			return "Сначала отзовите посланника домой"
		if p.life.revolt or (action in w.food.WORK and p.loyalty<w.rules.low_loyalty and randi_range(1,100)<=w.rules.refusal):
			return p.first_name+" отказывается  ·  низкая лояльность"
		if p.military() and (action in w.food.WORK or repeat_lord):
			return "Назначьте на работу гражданских"
		if p.hp<=0 or p not in w.residents:
			return "Житель недоступен"
		if p.cell.distance_squared_to(w.lord.cell)>w.rules.horn_range*w.rules.horn_range:
			return "%s не слышит рог. Подведите лорда ближе" % p.first_name
	if action=="move" and not w.scout.known.has(target):
		return "Сначала разведайте местность"
	if action in w.food.WORK:
		return w.food.issue(w,members,action,target,running,outside,false,settings)
	var slots := {}
	if action in TRAVEL:
		slots = plan(w,members,action,target)
		if slots.is_empty():
			return "Нет пути для всей группы. Выберите другую клетку"
	for p in members:
		p.mimic = repeat_lord
		if action == "stop":
			p.stop()
		elif action == "rest":
			p.assign(action,p.cell,p.cell,false)
		else:
			var anchor: Vector2i = w.lord.cell if action in ["follow","meet"] else w.placed.house if action=="home" else target
			p.assign(action,anchor,slots[p].goal,running)
	return ""

static func moving(p: Resident) -> bool:
	return p.order in TRAVEL and p.hp>0 and not p.recovering and p.ap>=p.travel_cost(p.sprint)

static func take_step(w, p: Resident, next: Vector2i) -> bool:
	if w.realms.blocked(w,next) and p.order!="envoy":
		return false
	if p.needs_break(p.energy,p.sprint):
		p.recovering = true
		w.food.log_event(w,p.first_name+"  ·  отдых","Жители")
		return false
	var origin := p.cell
	w.paths.set_point_solid(p.cell,false)
	p.move_to(next,p.sprint)
	w.paths.set_point_solid(p.cell)
	w.scout.reveal(w,p)
	if p.order=="home" and w.battle.near(w,p):
		w.battle.drop_cargo(w,p)
	w.resident_moved.emit(p,origin,next)
	return true

static func path_for(w, p: Resident) -> Dictionary:
	var anchor: Vector2i = w.lord.cell if p.order in ["follow","meet"] else p.target
	if p.mimic and p.order=="follow" and not w.plot.has_point(anchor):
		return {}
	if anchor == p.target:
		if p.cell == p.destination:
			return {"goal":p.cell,"path":[]}
		var path := route(w,p,p.destination,p.mimic and p.order=="follow")
		if not path.is_empty():
			return {"goal":p.destination,"path":path}
	var taken := {}
	for other in w.residents:
		if other!=p and other.order=="":
			taken[other.cell] = true
		if other != p and other.order in TRAVEL and (other.order!="follow" or other.target==w.lord.cell):
			taken[other.destination] = true
	return find_slot(w,p,p.order,anchor,taken)

static func act(w, p: Resident) -> bool:
	var moved := false
	while moving(p) and p.round_ap>=p.travel_cost(p.sprint):
		var slot := path_for(w,p)
		p.blocked = slot.is_empty()
		if p.blocked:
			break
		p.destination = slot.goal
		if p.order in ["follow","meet"]:
			p.target = w.lord.cell
		if not slot.path.is_empty():
			if not take_step(w,p,slot.path[0]):
				break
			moved = true
		if p.cell == p.destination:
			if p.order=="meet":
				w.food.log_event(w,p.first_name+"  ·  у лорда за предметом","Жители",true)
			if p.order!="follow":
				p.stop()
			break
	return moved

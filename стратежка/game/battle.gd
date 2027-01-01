extends RefCounted

const Actor = preload("res://game/actor.gd")
const March = preload("res://game/march.gd")
var wolf: Actor
var weapons: Dictionary
var loot: Dictionary
var seen := false
var alerts := 0
var rest := false
var dodge := false
var guard := 0.0
var bodies: Array[Dictionary] = []
var body_until: int:
	get:
		return -1 if bodies.is_empty() else bodies[0].expires
var body_cell: Vector2i:
	get:
		return wolf.cell if bodies.is_empty() else bodies[0].cell
var retreat := false
var den: Vector2i
var kills := 0
var siege := false
var last_hit := ""
var rolls := RandomNumberGenerator.new()

func setup(w):
	weapons = w.table("weapons")
	loot = w.table("wolf_wood_normal")
	spawn(w,Vector2i(w.rules.wolf_x,w.rules.wolf_y))

func spawn(w, cell: Vector2i):
	var r: Dictionary = w.rules
	rest = false
	last_hit = ""
	den = cell
	wolf = Actor.new(r)
	wolf.uid = -1-kills
	wolf.kind = "wolf"
	wolf.full_name = "Лесной волк"
	wolf.faction = "wild"
	wolf.cell = cell
	wolf.stats[2] = r.wolf_body
	wolf.stats[1] = r.wolf_agility
	wolf.stats[4] = r.wolf_perception
	wolf.prepare()
	assert(w.free_cell(wolf.cell))
	w.paths.set_point_solid(wolf.cell)

func nightfall(w):
	retreat = false
	siege = false
	if wolf.hp>0:
		return
	var edge: Rect2i = w.plot.grow(w.rules.night_spawn_range).intersection(w.MAP.grow(-1))
	for i in edge.size.y:
		var y := 1+ceili(i*0.5)*(-1 if i%2 else 1)
		var cell := Vector2i(edge.position.x,y)
		if w.free_cell(cell) and not has_body(cell) and cell!=w.lord.cell:
			spawn(w,cell)
			return

func has_body(cell: Vector2i) -> bool:
	return bodies.any(func(body): return body.cell==cell)

func observe(w):
	bodies.sort_custom(func(a,b): return a.cell.distance_squared_to(w.lord.cell)<b.cell.distance_squared_to(w.lord.cell))
	var now: bool = wolf.hp>0 and w.scout.sees(w,wolf.cell)
	if now and not seen:
		alerts += 1
		w.end_work()
		w.food.log_event(w,"Замечен лесной волк","Бой")
		w.danger.emit()
	seen = now

func protected_by_dome(w, cell: Vector2i) -> bool:
	return w.dome_end>0 and w.plot.has_point(cell)

func near(w, actor) -> bool:
	return wolf.hp>0 and actor.hp>0 and not protected_by_dome(w,actor.cell) and wolf.cell.distance_squared_to(actor.cell)<=w.rules.wolf_scent**2

func warn_worker(w, p):
	if not seen or p.military() or p.order=="home" or w.plot.has_point(p.cell) or not near(w,p):
		return
	var slot: Dictionary = w.March.find_slot(w,p,"home",w.placed.house,{})
	if slot.is_empty():
		return
	drop_cargo(w,p)
	p.mimic = false
	p.life.meal = false
	p.life.sleeping = false
	p.set_order("home",w.placed.house,slot.goal,true)
	w.food.log_event(w,p.first_name+" зовёт на помощь и бежит домой","Бой")

func drop_cargo(w, p):
	if p.life.load>0:
		if not w.inventory.ground.has(p.cell):
			w.inventory.ground[p.cell] = []
		for i in p.life.load-p.life.ore:
			w.inventory.ground[p.cell].append(w.inventory.create("stone"))
		for i in p.life.ore:
			w.inventory.ground[p.cell].append(w.inventory.create("ore"))
		p.life.load = 0
		p.life.ore = 0
	if p.cargo<=0:
		return
	var piles: Dictionary = w.wood.ground if p.logs else w.food.ground
	piles[p.cell] = piles.get(p.cell,0)+p.cargo
	w.food.log_event(w,p.first_name+" оставляет груз  ·  "+str(p.cargo),"Потери")
	p.cargo = 0
	p.delivering = false
	p.logs = false

func can_act(w) -> bool:
	if wolf.hp<=0 or rest or wolf.ap<mini(w.rules.bite_ap,w.rules.run_ap):
		return false
	if retreat or near(w,w.lord) or w.residents.any(func(p): return near(w,p)):
		return true
	return w.cycle.night and not siege

# Ищем доступного противника по длине пути до соседней клетки.
# На время поиска запрещаем всё защищённое владение, включая проход насквозь.
func pursuit(w) -> Dictionary:
	var grid := AStarGrid2D.new()
	grid.region = w.MAP
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	for y in range(w.MAP.position.y,w.MAP.end.y):
		for x in range(w.MAP.position.x,w.MAP.end.x):
			var cell := Vector2i(x,y)
			if not w.free_cell(cell) or cell==w.lord.cell:
				grid.set_point_solid(cell)
	if w.dome_end>0:
		grid.fill_solid_region(w.plot)
	grid.set_point_solid(wolf.cell,false)
	if retreat:
		var home := grid.get_id_path(wolf.cell,den,true)
		if home.size()>1:
			return {"next":home[1]}
		retreat = false
		return {}
	var shortest := INF
	var choice := {}
	for p in [w.lord]+w.residents:
		if not near(w,p):
			continue
		if March.distance(wolf.cell,p.cell)==1:
			return {"target":p}
		for x in range(-1,2):
			for y in range(-1,2):
				var to: Vector2i = p.cell+Vector2i(x,y)
				if not w.MAP.has_point(to) or grid.is_point_solid(to):
					continue
				var path := grid.get_id_path(wolf.cell,to)
				if path.size()>1 and path.size()<shortest:
					shortest = path.size()
					choice = {"next":path[1]}
	if choice.is_empty() and w.cycle.night:
		if w.dome_end>0 and w.plot.grow(1).has_point(wolf.cell):
			if not siege:
				siege = true
				w.food.log_event(w,"Купол сдерживает волка","Бой")
		else:
			var path := grid.get_id_path(wolf.cell,w.placed.get("house",Vector2i.ZERO),true)
			if path.size()>1:
				choice = {"next":path[1]}
	return choice

func act(w) -> bool:
	var moved := false
	while can_act(w) and wolf.round_ap>0 and w.lord.hp>0:
		var plan := pursuit(w)
		if plan.is_empty():
			break
		if wolf.fatigue()>=3:
			rest = true
			break
		if plan.has("target"):
			if wolf.round_ap<w.rules.bite_ap:
				break
			if wolf.energy<w.rules.bite_energy:
				rest = true
				break
			wolf.exert(w.rules.bite_ap,w.rules.bite_energy)
			var power: float = w.rules.bite_power
			if w.cycle.night:
				power *= w.rules.night_power+(w.cycle.number()-1)*w.rules.night_growth
			strike(w,wolf,plan.target,power,0)
		else:
			if wolf.round_ap<wolf.travel_cost(true):
				break
			if wolf.needs_break(wolf.energy):
				rest = true
				break
			siege = false
			w.paths.set_point_solid(wolf.cell,false)
			wolf.move_to(plan.next,true)
			w.paths.set_point_solid(wolf.cell)
			observe(w)
		moved = true
	return moved

func weapon(w) -> Dictionary:
	var item: Dictionary = w.inventory.equipped("main")
	return weapons.get(item.get("id",""),weapons.unarmed)

func enter_lord_queue():
	guard = 0
	dodge = false

func strike(w, attacker: Actor, target: Actor, power: float, bonus: int):
	var r: Dictionary = w.rules
	if target==w.lord and dodge:
		dodge = false
		last_hit = "Перекат  ·  укус мимо"
		w.food.log_event(w,last_hit,"Бой")
		return
	var armour: int = r.wolf_armour if target==wolf else r.clothes_armour
	if target!=wolf and target!=w.lord and target.military():
		armour = r.guard_armour+(r.leather_armour if target.life.armour else 0)
	if target==w.lord:
		var chest: Dictionary = w.inventory.equipped("chest")
		if chest.is_empty():
			armour = 0
		elif chest.id=="leather":
			armour = r.leather_armour
	var critical: bool = rolls.randf()*100 < r.critical_base+attacker.stats[1]*r.critical_agility+bonus
	var damage := maxf(power*0.01,power-armour)
	damage *= 1.0-attacker.fatigue()*r.fatigue_penalty
	if critical:
		damage *= r.critical_multiplier
	var blocked: bool = target==w.lord and guard>0
	if blocked:
		damage *= 1.0-guard
		guard = 0
	var loss := -target.change_health(-maxi(1,roundi(damage)))
	last_hit = "%s  −%d ОЗ" % [target.full_name,loss]
	if critical:
		last_hit += "  ·  крит."
	if blocked:
		last_hit += "  ·  блок"
	w.food.log_event(w,last_hit,"Бой")
	if target.hp>0:
		return
	w.food.log_event(w,target.full_name+" погибает","Потери")
	if target==w.lord:
		w.end_work()
		return
	w.paths.set_point_solid(target.cell,false)
	if target==wolf:
		seen = false
		kills += 1
		bodies.append({"cell":wolf.cell,"expires":w.elapsed()+w.DAY,"night":w.cycle.night})
		observe(w)
		if attacker==w.lord and attacker.talent.id=="feast":
			var heal := attacker.change_health(attacker.talent.bonus)
			w.food.log_event(w,"Кровавый пир  ·  +%d ОЗ" % heal,"Бой")
	else:
		drop_cargo(w,target)
		w.residents.erase(target)
		w.resident_lost.emit(target)
		observe(w)

func check_action(w, action: String, cell: Vector2i) -> String:
	var p: Actor = w.lord
	if p.hp<=0:
		return "Лорд погиб"
	if action=="extract":
		if not has_body(cell):
			return "Тела уже нет"
		if March.distance(p.cell,cell)>1:
			return "Подойдите к телу"
		return ""
	if not seen or wolf.hp<=0:
		return "Волк вне поля зрения"
	if action in ["attack","strong"] and (wolf.cell!=cell or March.distance(p.cell,cell)!=1):
		return "Сначала подойдите на соседнюю клетку"
	if action=="roll" and (not w.free_cell(cell) or (p.cell-cell).length_squared()!=1):
		return "Выберите свободную клетку по направлению шага"
	if action=="block" and weapon(w).guard==0:
		return "Для блока экипируйте нож или топор"
	if action in ["roll","strong"] and p.energy<w.rules[action+"_energy"]:
		return "Не хватает физических сил"
	if action in ["roll","block"] and (dodge or guard>0):
		return "Защита уже активна"
	return ""

func perform(w, action: String, cell: Vector2i) -> String:
	if action not in ["attack","strong","block","roll","extract"]:
		return "Неизвестная команда"
	var error := check_action(w,action,cell)
	if error!="":
		return error
	var cost: int = w.rules[action+"_ap"]
	if not w.open_action(cost):
		return w.interruption()
	error = check_action(w,action,cell)
	if error!="":
		return error
	var p: Actor = w.lord
	var drain: int = w.rules.get(action+"_energy",0)
	var factor: float = w.rules.weak_factor if p.energy<drain else 1.0
	p.exert(cost,drain)
	match action:
		"roll":
			dodge = true
			p.cell = cell
			w.scout.reveal(w,p)
		"block":
			guard = weapon(w).guard*factor/100.0
		"attack","strong":
			if action=="strong":
				factor *= w.rules.strong_multiplier
			var blade := weapon(w)
			strike(w,p,wolf,(p.strength()+blade.power)*factor,blade.critical)
		"extract":
			extract(w,p,cell)
	w.close_action()
	return ""

func drops(w, nocturnal: bool) -> Dictionary:
	var enhanced := loot.duplicate(true)
	enhanced.builder_book.chance = w.estate.book_chance(w)
	if not nocturnal:
		return enhanced
	for row in enhanced.values():
		row.chance = mini(100,roundi(row.chance*(100+w.rules.night_loot_percent)/100.0))
	return enhanced

func trophies(w, collector: Actor, nocturnal := false) -> Dictionary:
	var result := {}
	var absolute: bool = collector==w.lord and collector.talent.get("id")=="loot"
	for row in drops(w,nocturnal).values():
		if absolute or rolls.randf()*100<float(row.chance):
			result[row.id] = row.maximum if absolute else rolls.randi_range(1,row.maximum)
	return result

func extract(w, collector: Actor, cell: Vector2i):
	if March.distance(collector.cell,cell)>1:
		return
	var index := bodies.find_custom(func(body): return body.cell==cell and body.expires>w.elapsed())
	if index<0:
		return
	var body: Dictionary = bodies.pop_at(index)
	var items := trophies(w,collector,body.night)
	var pack = w.inventory
	var extra := 0
	for id in items:
		# Каждый трофей можно отдельно выгрузить или передать в дом.
		for i in items[id]:
			var item: Dictionary = pack.create(id)
			if collector==w.lord and pack.fits(w,item)>0:
				pack.add(item)
			else:
				if not pack.ground.has(cell):
					pack.ground[cell] = []
				pack.ground[cell].append(item)
				extra += 1
		w.food.log_event(w,"%s ×%d" % [pack.catalog[id].title,items[id]],"Добыча",true)
	if extra:
		w.food.log_event(w,"Трофеи на земле  ·  %d" % extra,"Проблемы",true)

func end_turn(w):
	if wolf.fatigue()<=1:
		rest = false
	for i in range(bodies.size()-1,-1,-1):
		if w.elapsed()>=bodies[i].expires:
			bodies.remove_at(i)
			w.food.log_event(w,"Тело волка исчезло","Потери")

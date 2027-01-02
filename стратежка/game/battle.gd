extends RefCounted

const Actor = preload("res://game/actor.gd")
const March = preload("res://game/march.gd")
var wolf: Actor
var weapons: Dictionary
var loot: Dictionary
var seen := false
var visible := []
var focus_id := 0

func focus():
	for p in visible:
		if p.uid==focus_id:
			return p
	return wolf if visible.is_empty() else visible[0]

func at(cell: Vector2i):
	for p in visible:
		if p.cell==cell:
			return p
	return null

func combat(w) -> bool:
	return seen or not w.front.s.raid.is_empty() or w.realms.in_combat(w)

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
	if w.dome_end==0:
		w.front.night(w)
		return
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
	var previous := seen
	visible.clear()
	for p in [wolf]+w.front.enemies+w.realms.guards:
		if p.faction=="rival" and not w.realms.hostile(p):
			continue
		if p.hp>0 and w.scout.known.has(p.cell) and w.scout.sees(w,p.cell):
			visible.append(p)
	visible.sort_custom(func(a,b): return a.cell.distance_squared_to(w.lord.cell)<b.cell.distance_squared_to(w.lord.cell))
	seen = not visible.is_empty()
	if seen and not previous:
		alerts += 1
		w.end_work()
		w.food.log_event(w,"Угроза  ·  "+focus().full_name,"Бой")
		w.danger.emit()

func protected_by_dome(w, cell: Vector2i) -> bool:
	return w.dome_end>0 and w.plot.has_point(cell)

func near(w,actor) -> bool:
	if actor.hp<=0 or protected_by_dome(w,actor.cell):
		return false
	for p in visible:
		if p.hp>0 and March.distance(actor.cell,p.cell)<=w.rules.wolf_scent:
			return true
	return wolf_near(w,actor)

func wolf_near(w, actor) -> bool:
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
	if retreat or wolf_near(w,w.lord) or w.residents.any(func(p): return wolf_near(w,p)):
		return true
	return w.cycle.night and not siege

# Ищем доступного противника по длине пути до соседней клетки.
# На время поиска запрещаем всё защищённое владение, включая проход насквозь.
func pursuit(w) -> Dictionary:
	var grid := AStarGrid2D.new()
	var bounds := Rect2i(wolf.cell,Vector2i.ONE).grow(w.rules.wolf_scent+3)
	if retreat:
		bounds = bounds.expand(den).grow(2)
	elif w.cycle.night:
		bounds = bounds.expand(w.placed.get("house",Vector2i.ZERO)).grow(2)
	grid.region = bounds.intersection(w.MAP)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	for y in range(grid.region.position.y,grid.region.end.y):
		for x in range(grid.region.position.x,grid.region.end.x):
			var cell := Vector2i(x,y)
			if not w.free_cell(cell) or cell==w.lord.cell:
				grid.set_point_solid(cell)
	if w.dome_end>0 and grid.region.intersects(w.plot):
		grid.fill_solid_region(w.plot.intersection(grid.region))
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
		if not wolf_near(w,p):
			continue
		if March.distance(wolf.cell,p.cell)==1:
			return {"target":p}
		for x in range(-1,2):
			for y in range(-1,2):
				var to: Vector2i = p.cell+Vector2i(x,y)
				if not grid.region.has_point(to) or grid.is_point_solid(to):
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
			var origin: Vector2i = wolf.cell
			wolf.move_to(plan.next,true)
			w.enemy_moved.emit(wolf,origin,wolf.cell)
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

func formation(w,attacker,target) -> float:
	var allies: Array = [w.lord]+w.residents if attacker.faction=="player" else [wolf]+w.front.enemies+w.realms.guards
	var opponents: Array = [wolf]+w.front.enemies+w.realms.guards if attacker.faction=="player" else [w.lord]+w.residents
	var strength := 0
	var flank := false
	for a in allies:
		if a.hp>0 and March.distance(a.cell,target.cell)<=1:
			strength += 1
			if a!=attacker and Vector2(a.cell-target.cell).dot(Vector2(attacker.cell-target.cell))<0:
				flank = true
	for a in opponents:
		if a.hp>0 and March.distance(a.cell,target.cell)<=1:
			strength -= 1
	return (1.15 if flank else 1.0)*(1.1 if strength>0 else 1.0)

func armour_for(w,target) -> int:
	if target.faction=="rival":
		return w.rules.guard_armour
	if target.faction=="wild":
		return w.front.beasts[target.kind].armour+(5 if "plate" in target.wild.get("mods",[]) else 0)
	if target==w.lord:
		var chest: Dictionary = w.inventory.equipped("chest")
		return 0 if chest.is_empty() else w.rules.leather_armour if chest.id=="leather" else w.rules.clothes_armour
	if not target.military():
		return w.rules.clothes_armour
	var armour: int = w.army.types[target.profession.id].armour
	if target.life.armour:
		armour += w.rules.leather_armour
	for slot in ["head","chest","pants","off"]:
		armour += w.army.bonus(target,slot)
	return roundi(armour*target.unit.morale/100.0)

func inflict(w,source,target,ailment: String):
	if ailment=="bleed" or ailment=="slow":
		target.effects[ailment] = w.rules.wound_ticks
	if ailment=="push":
		var delta: Vector2i = target.cell-source.cell
		var cell: Vector2i = target.cell+Vector2i(signi(delta.x),signi(delta.y))
		if w.free_cell(cell) and cell!=w.lord.cell and not (target.faction=="wild" and protected_by_dome(w,cell)):
			if target!=w.lord:
				w.paths.set_point_solid(target.cell,false)
				w.paths.set_point_solid(cell)
			if target.faction=="wild":
				w.enemy_moved.emit(target,target.cell,cell)
			target.cell = cell
			if target.faction=="player":
				w.scout.reveal(w,target)
			else:
				observe(w)

func strike(w, attacker: Actor, target: Actor, power: float, bonus: int):
	if target.faction=="rival" and not w.realms.hostile(target):
		return
	if target.hp<=0 or (attacker.faction=="wild" and protected_by_dome(w,target.cell)):
		return
	var r: Dictionary = w.rules
	if target==w.lord and dodge:
		dodge = false
		last_hit = "Перекат  ·  атака мимо"
		w.food.log_event(w,last_hit,"Бой")
		return
	var armour := armour_for(w,target)
	var ailment := ""
	var kind := "cut"
	var mult: float = r.critical_multiplier
	if attacker.faction=="wild":
		kind = w.front.beasts[attacker.kind].damage
		if attacker!=wolf:
			ailment = w.front.beasts[attacker.kind].ailment
	elif attacker.faction=="rival":
		kind = "cut"
	elif attacker!=w.lord and attacker.military():
		var job: Dictionary = w.army.types[attacker.profession.id]
		kind = job.damage
		ailment = job.effect
		if job.id=="crossbow":
			armour = floori(armour*0.4)
		if job.id=="axeman":
			mult += 0.25
		power *= attacker.unit.morale/100.0
		if attacker.rank!="wood":
			power *= 1.55
		bonus += w.army.bonus(attacker,"gloves")
		mult += w.army.bonus(attacker,"ring2")/100.0
		if attacker.unit.gear.has("main"):
			var blade: Dictionary = attacker.unit.gear.main
			blade.durability = maxi(0,blade.durability-1)
			if not blade.durability:
				power *= 0.6
	elif weapon(w).id=="bow":
		kind = "pierce"
	var critical: bool = rolls.randf()*100 < r.critical_base+attacker.stats[1]*r.critical_agility+bonus
	var damage := maxf(power*0.01,power-armour)
	var gap: int = maxi(0,w.ranks.keys().find(target.rank)-w.ranks.keys().find(attacker.rank))
	damage *= maxf(r.rank_floor/100.0,1.0-gap*r.rank_penalty/100.0)
	damage *= 1.0-attacker.fatigue()*r.fatigue_penalty
	if attacker.faction!=target.faction:
		damage *= formation(w,attacker,target)
	if critical:
		damage *= mult
	var blocked: bool = target==w.lord and guard>0
	if blocked:
		damage *= 1.0-guard
		guard = 0
	var loss := -target.change_health(-maxi(1,roundi(damage)))
	last_hit = "%s  −%d ОЗ  ·  %s" % [target.full_name,loss,{"cut":"рубящий","pierce":"колющий","crush":"дробящий"}[kind]]
	if critical:
		last_hit += "  ·  крит."
	if blocked:
		last_hit += "  ·  блок"
	w.food.log_event(w,last_hit,"Бой")
	if target.hp>0:
		if ailment!="" and (critical or rolls.randi_range(1,100)<=20):
			inflict(w,attacker,target,ailment)
		if target!=w.lord and target.faction=="player" and target.military():
			w.army.experience(w,target,1)
			if target.unit.gear.has("chest"):
				target.unit.gear.chest.durability = maxi(0,target.unit.gear.chest.durability-1)
		return
	finish_victim(w,attacker,target)

func finish_victim(w,attacker,target):
	if target==w.lord:
		w.end_work()
		return
	if target.faction=="player":
		w.army.fall(w,target)
	elif target.faction=="rival":
		w.realms.fallen(w,target)
	else:
		w.food.log_event(w,target.full_name+" погибает","Потери")
		w.paths.set_point_solid(target.cell,false)
		kills += 1
		var grade: String = target.wild.get("grade","normal")
		bodies.append({"cell":target.cell,"expires":w.elapsed()+w.DAY,"night":w.cycle.night,"id":target.kind,"rank":target.rank,"grade":grade})
		w.front.s.book[target.kind] = w.front.s.book.get(target.kind,0)+1
		if target!=wolf:
			w.front.enemies.erase(target)
			if target.wild.raid and w.front.s.raid:
				w.front.s.raid.slain += 1
	if target.faction!="player":
		if attacker==w.lord:
			w.realms.s.xp += 1
			if attacker.has_gift("feast"):
				var heal: int = attacker.change_health(attacker.gift_value("feast"))
				w.food.log_event(w,"Кровавый пир  ·  +%d ОЗ" % heal,"Бой")
		elif attacker and attacker.kind=="human" and attacker.military():
			attacker.unit.deeds += 1
	observe(w)

# Проверяем каждую пересечённую клетку от стрелка до цели.
func intercept(w,source,target,origin := Vector2i.MAX):
	var start: Vector2i = source.cell if origin==Vector2i.MAX else origin
	var n := March.distance(start,target.cell)
	for i in range(1,n):
		var cell := Vector2i(Vector2(start).lerp(target.cell,float(i)/n).round())
		if w.free_cell(cell) and cell!=w.lord.cell:
			continue
		for a in [w.lord,wolf]+w.residents+w.front.enemies+w.realms.guards:
			if a!=source and a.hp>0 and a.cell==cell:
				return a
		if cell!=source.cell:
			return null
	return target

func fire(w,p,target,power: float):
	var hit = intercept(w,p,target)
	if not hit:
		w.food.log_event(w,"Стрела попала в преграду","Бой")
		return
	var high: bool = p!=w.lord and p.unit.wall
	var skill: int = w.army.bonus(p,"main")+int(p.mastery=="iron")*4 if p!=w.lord else weapon(w).critical
	var chance: int = 72+p.stats[4]+p.stats[1]+skill-3*March.distance(p.cell,hit.cell)
	chance += int(high)*14-int(w.cycle.night)*10-int(p.fogged)*15-int(p.effects.moved)*7-int(hit.effects.moved)*8
	if rolls.randi_range(1,100)>clampi(chance,10,98):
		w.food.log_event(w,"Промах  ·  "+p.full_name,"Бой")
		return
	# Союзник на траектории получает обычный урон с учётом собственной брони.
	if power>0:
		strike(w,p,hit,power,skill)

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
	if not seen:
		return "Цель вне поля зрения"
	if action=="shoot":
		if not at(cell) or weapon(w).id!="bow" or March.distance(p.cell,cell)>w.rules.bow_range:
			return "Нужны лук и видимая цель в пределах дальности"
		if not w.army.s.arrows or p.energy<w.rules.shoot_energy:
			return "Нужны стрелы и силы"
		return ""
	if action in ["attack","strong"] and (not at(cell) or March.distance(p.cell,cell)!=1):
		return "Сначала подойдите на соседнюю клетку"
	if action=="roll" and (not w.free_cell(cell) or w.realms.blocked(w,cell) or (p.cell-cell).length_squared()!=1):
		return "Выберите свободную клетку по направлению шага"
	if action=="block" and weapon(w).guard==0:
		return "Для блока экипируйте нож или топор"
	if action in ["roll","strong"] and p.energy<w.rules[action+"_energy"]:
		return "Не хватает физических сил"
	if action in ["roll","block"] and (dodge or guard>0):
		return "Защита уже активна"
	return ""

func perform(w, action: String, cell: Vector2i) -> String:
	if action not in ["attack","strong","block","roll","extract","shoot"]:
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
			strike(w,p,at(cell),(p.strength()+blade.power)*factor,blade.critical)
		"shoot":
			w.army.s.arrows -= 1
			fire(w,p,at(cell),p.strength()+w.rules.sword_power)
		"extract":
			extract(w,p,cell)
	w.close_action()
	return ""

func drops(w, nocturnal: bool,body := {}) -> Dictionary:
	var enhanced := {}
	var id: String = body.get("id","wolf")
	var grade: String = body.get("grade","normal")
	if id=="wolf":
		enhanced = loot.duplicate(true)
		enhanced.builder_book.chance = w.estate.book_chance(w)
	for row in w.front.loot.values():
		if row.id.trim_suffix("2")==id or (id!="wolf" and row.id=="common") or (grade!="normal" and row.id in ["rare",grade]):
			enhanced[row.item] = {"id":row.item,"chance":row.chance,"maximum":row.maximum}
	var level: int = w.ranks.keys().find(body.get("rank","wood"))
	for row in enhanced.values():
		row.maximum += level
		row.chance = mini(100,row.chance+level*5)
	if not nocturnal:
		return enhanced
	for row in enhanced.values():
		row.chance = mini(100,roundi(row.chance*(100+w.rules.night_loot_percent)/100.0))
	return enhanced

func trophies(w, collector: Actor, nocturnal := false,body := {}) -> Dictionary:
	var result := {}
	var absolute: bool = collector==w.lord and collector.has_gift("loot")
	for row in drops(w,nocturnal,body).values():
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
	var items := trophies(w,collector,body.night,body)
	var pack = w.inventory
	var extra := 0
	for id in items:
		# Каждый трофей можно отдельно выгрузить или передать в дом.
		for i in items[id]:
			var item: Dictionary = pack.create(id)
			if collector!=w.lord and collector.kind=="human":
				collector.unit.loot.append(item)
			elif collector==w.lord and pack.fits(w,item)>0:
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
	for p in [w.lord,wolf]+w.residents+w.front.enemies+w.realms.guards:
		if p.hp<=0:
			continue
		p.effects.slow = maxi(0,p.effects.slow-1)
		if p.effects.bleed:
			p.effects.bleed -= 1
			p.change_health(-w.rules.bleed_damage)
			if p.hp<=0:
				finish_victim(w,null,p)
	if wolf.fatigue()<=1:
		rest = false
	for i in range(bodies.size()-1,-1,-1):
		if w.elapsed()>=bodies[i].expires:
			bodies.remove_at(i)
			w.food.log_event(w,"Тело исчезло","Потери")

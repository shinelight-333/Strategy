extends RefCounted

# Статические определения остаются в таблицах. В слот уходит только s.
var s := {"rank":"wood","portal":"wood","charges":0,"next":-1,"serial":0,
	"sites":{},"plans":[],"deposits":{},"stock":{"stone":0,"ore":0,"magic":0},
	"reserve":0,"recruit_at":-1,"template":false}
var projects: Dictionary
var iron: Dictionary
var pool: Dictionary
var base_food: int
var base_logs: int

func setup(w):
	projects = w.table("projects")
	for spec in projects.values():
		spec.sprite = load("res://art/"+spec.art+".tres")
	iron = w.table("iron")
	pool = w.table("portal")
	base_logs = w.rules.wood_capacity
	base_food = w.rules.house_capacity
	for cell in w.objects:
		if w.objects[cell]=="R":
			s.deposits[cell] = {"stone":w.rules.deposit_stone,"ore":w.rules.deposit_ore,"new":true}

func count(id: String) -> int:
	var n := 0
	for site in s.sites.values():
		if site.id==id and site.done:
			n += 1
	return n

func troops(w) -> Array:
	return w.residents.filter(func(p): return p.military())

func capacity(w, army: bool) -> int:
	if army:
		return w.rules.iron_army if s.rank=="iron" else w.rules.army_limit
	return w.rules.iron_limit if s.rank=="iron" else w.rules.civil_limit

func portal_max(w) -> int:
	return w.rules.portal_iron_stock if s.portal=="iron" else w.rules.portal_stock

func roll_group(w, n: int) -> Array:
	var army := troops(w).size()
	var room: int = capacity(w,false)-(w.residents.size()-army)
	var military := capacity(w,true)-army
	var jobs := []
	for i in n:
		var options := []
		for row in pool.values():
			if (row.id=="sword" and military>0) or (row.id!="sword" and room>0):
				for j in row.weight:
					options.append(row.id)
		if options.is_empty():
			return []
		var id: String = options.pick_random()
		if id=="sword":
			military -= 1
		else:
			room -= 1
		jobs.append(id)
	return jobs

func improve_portal(w) -> String:
	if not w.summoned or s.portal!="wood":
		return "Портал уже улучшен или ещё не активен"
	if w.wood.stock<w.rules.portal_upgrade_logs or s.stock.stone<w.rules.portal_upgrade_stone:
		return "Недостаточно древесины или камня"
	w.wood.stock -= w.rules.portal_upgrade_logs
	s.stock.stone -= w.rules.portal_upgrade_stone
	s.portal = "iron"
	w.food.log_event(w,"Портал железного ранга  ·  запас %d" % portal_max(w),"Поселение")
	return ""

func tick(w):
	while s.next>=0 and w.elapsed()>=s.next:
		s.next += w.DAY
		if s.charges<portal_max(w):
			s.charges += 1
			w.food.log_event(w,"Портал готов  ·  зарядов %d" % s.charges,"Поселение")
	while s.recruit_at>=0 and w.cycle.minutes>=s.recruit_at:
		s.recruit_at += w.DAY
		s.reserve = mini(w.army.cap("sword"),s.reserve+w.rules.sword_daily*w.army.s.level)
		w.food.log_event(w,"Казарма  ·  доступно мечников %d" % s.reserve,"Поселение")

func has_builder(w) -> bool:
	return w.residents.any(func(p): return p.profession.id=="builder")

func book_chance(w) -> int:
	return w.battle.loot.builder_book.chance if has_builder(w) else w.rules.builder_chance

func supply_count(w, id: String) -> int:
	var total: int = w.inventory.count(id)
	for item in w.inventory.house:
		if item.id==id:
			total += item.amount
	return total

func consume_house_water(w) -> bool:
	for item in w.inventory.house:
		if item.id=="water":
			w.inventory.remove_from(w.inventory.house,item,1)
			return true
	return false

func consume(w, id: String) -> bool:
	for item in w.inventory.house:
		if item.id==id:
			w.inventory.remove_from(w.inventory.house,item,1)
			return true
	if w.inventory.count(id)>0:
		w.inventory.consume(id)
		return true
	return false

const TRAINING := ["builder","farmer","medic","smith","diplomat"]

func training_error(w, p, id: String) -> String:
	if not p in w.residents or p.military() or p.hp<=0 or id not in TRAINING:
		return "Отметьте одного гражданского жителя"
	if p.profession.id==id:
		return "Уже владеет этой профессией"
	if not w.plot.has_point(p.cell) or not w.inventory.linked(w):
		return "Лорд и ученик должны быть во владении"
	if p.cargo or p.life.load>0 or p.unit.carrier or p.order=="rescue" or w.realms.s.missions.has(p.uid):
		return "Дождитесь доставки груза"
	if supply_count(w,id+"_book")==0:
		return "Ищите книгу на залежах или у волка" if id=="builder" else "Книгу можно купить в магазине  ·  B"
	return ""

func train(w, p, id: String) -> String:
	var error := training_error(w,p,id)
	if error!="":
		return error
	if not consume(w,id+"_book"):
		return "Нужна книга профессии в доме или у лорда"
	p.mimic = false
	p.stop()
	p.mastery = "wood"
	p.life.xp = 0
	p.profession = w.professions[id]
	p.look.role = id
	w.food.log_event(w,p.full_name+"  ·  новая профессия  ·  "+p.profession.title,"Жители")
	return ""

func study(w, id: String) -> String:
	if id not in ["well_plan","wall_plan"] or id in s.plans:
		return "Чертёж уже изучен"
	if not w.inventory.linked(w) or not consume(w,id):
		return "Нужны чертёж и лорд во владении"
	s.plans.append(id)
	w.food.log_event(w,"Изучен  ·  "+w.inventory.catalog[id].title,"Поселение")
	return ""

func value(w, id: String) -> int:
	match id:
		"logs": return w.wood.stock
		"people": return w.residents.filter(func(p): return not p.life.hired).size()
	if s.stock.has(id):
		return s.stock[id]
	return count(id)

func deposit(w) -> String:
	if not w.inventory.linked(w):
		return "Верните лорда во владение"
	var amount := 0
	for item in w.inventory.items.duplicate():
		if s.stock.has(item.id) and w.inventory.can_move(item):
			amount += item.amount
			s.stock[item.id] += item.amount
			w.inventory.take(item,item.amount)
	if amount==0:
		return "Нет камня, руды и кристаллов для передачи"
	w.food.log_event(w,"Принято материалов  ·  %d" % amount,"Доставка")
	return ""

func resize(w):
	var side: int = w.rules.iron_side if s.rank=="iron" else w.rules.plot_side
	var corner: Vector2i = w.realms.s.capital-Vector2i.ONE*floori(side*0.5)
	w.plot = Rect2i(corner.clamp(w.MAP.position,w.MAP.end-Vector2i.ONE*side),Vector2i.ONE*side)
	w.cycle.plot = w.plot
	var factor: float = count("store")*(1.0+w.rules.iron_store_bonus/100.0 if s.rank=="iron" else 1.0)
	w.rules.wood_capacity = base_logs+roundi(w.rules.warehouse_logs*factor)
	w.rules.house_capacity = base_food+roundi(w.rules.warehouse_food*factor)

func upgrade(w) -> String:
	if s.rank!="wood":
		return "Владение уже железного ранга"
	if not w.inventory.linked(w) or w.battle.seen:
		return "Вернитесь во владение и завершите бой"
	for row in iron.values():
		if value(w,row.id)<row.need:
			return "Не выполнено условие  ·  "+row.title
	w.wood.stock -= iron.logs.need
	for id in s.stock:
		s.stock[id] -= iron[id].need
	s.rank = "iron"
	resize(w)
	for x in range(w.plot.position.x,w.plot.end.x):
		for y in range(w.plot.position.y,w.plot.end.y):
			w.scout.known[Vector2i(x,y)] = true
	w.scout.rebuild(w.MAP)
	var b = w.battle
	if w.dome_end>0 and b.wolf.hp>0 and w.plot.has_point(b.wolf.cell):
		var spot: Vector2i = w.MAP.end
		var distance := INF
		for x in range(w.MAP.position.x,w.MAP.end.x):
			for y in range(w.MAP.position.y,w.MAP.end.y):
				var cell := Vector2i(x,y)
				if not w.plot.has_point(cell) and w.free_cell(cell) and cell.distance_to(b.wolf.cell)<distance:
					spot = cell
					distance = cell.distance_to(b.wolf.cell)
		if w.MAP.has_point(spot):
			w.paths.set_point_solid(b.wolf.cell,false)
			b.wolf.cell = spot
			b.den = spot
			w.paths.set_point_solid(spot)
			b.observe(w)
	if w.dome_end>0 and w.plot.has_point(b.den) and not w.plot.has_point(b.wolf.cell):
		b.den = b.wolf.cell
	for i in w.lord.stats.size():
		w.lord.stats[i] += w.rules.iron_stat
	w.lord.max_hp += w.rules.iron_stat*w.rules.hp_per_body
	w.lord.max_energy += w.rules.iron_stat*(w.rules.energy_endurance+w.rules.energy_body)
	w.inventory.put(w.inventory.house,w.inventory.create("wall_plan"))
	w.food.log_event(w,"Железный ранг  ·  чертёж частокола в доме лорда","Поселение")
	return ""

func area(id: String, cell: Vector2i) -> Rect2i:
	return Rect2i(cell,Vector2i.ONE).grow(projects[id].radius)

func refresh_paths(w):
	resize(w)
	for cell in s.sites:
		if s.sites[cell].id!="gate" or not s.sites[cell].done:
			w.paths.fill_solid_region(area(s.sites[cell].id,cell))

func requirement(w, id: String) -> String:
	var key: String = projects[id].unlock
	if not w.summoned:
		return "Сначала призовите первых жителей"
	if key=="iron" and s.rank!="iron":
		return "Нужен железный ранг владения"
	if key.ends_with("_plan") and key not in s.plans:
		return "Изучите чертёж в разделе строительства"
	if id=="barracks" and s.sites.values().any(func(site): return site.id=="barracks"):
		return "Казарма уже есть"
	return ""

func cost(w, id: String, material: String, n := 1) -> int:
	var discount: int = w.lord.gift_value("economy")
	return ceili(projects[id][material]*n*(100-discount)/100.0)

func validate(w, id: String, cells: Array, moving := false) -> String:
	if cells.is_empty() or (id!="wall" and cells.size()!=1):
		return "Выберите место строительства"
	if not moving:
		var error := requirement(w,id)
		if error!="":
			return error
		if w.wood.stock<cost(w,id,"logs",cells.size()) or s.stock.stone<cost(w,id,"stone",cells.size()):
			return "Недостаточно материалов в хранилище"
	var seen := {}
	for cell in cells:
		var bounds := area(id,cell)
		if not w.plot.encloses(bounds):
			return "За пределами владения"
		for x in range(bounds.position.x,bounds.end.x):
			for y in range(bounds.position.y,bounds.end.y):
				var c := Vector2i(x,y)
				if c==w.lord.cell or s.sites.has(c) or seen.has(c) or not w.free_cell(c) or w.food.ground.has(c) or w.wood.ground.has(c) or w.inventory.ground.has(c) or w.logistics.yards.has(c):
					return "Клетка занята  ·  %s" % c
				seen[c] = true
	return ""

func build(w, id: String, cells: Array) -> String:
	var error := validate(w,id,cells)
	if error!="":
		return error
	w.wood.stock -= cost(w,id,"logs",cells.size())
	s.stock.stone -= cost(w,id,"stone",cells.size())
	for cell in cells:
		s.sites[cell] = {"id":id,"progress":0,"done":false,"hp":1}
		w.paths.fill_solid_region(area(id,cell))
	w.food.log_event(w,"Заложено  ·  %s ×%d" % [projects[id].title,cells.size()],"Поселение")
	return ""

func relocate(w, source: Vector2i, cell: Vector2i) -> String:
	if not s.sites.has(source):
		return "Выберите постройку"
	var site: Dictionary = s.sites[source]
	var error := validate(w,site.id,[cell],true)
	if error!="":
		return error
	w.paths.fill_solid_region(area(site.id,source),false)
	s.sites.erase(source)
	s.sites[cell] = site
	if site.id!="gate" or not site.done:
		w.paths.fill_solid_region(area(site.id,cell))
	return ""

func finish(w, cell: Vector2i):
	var site: Dictionary = s.sites[cell]
	var spec: Dictionary = projects[site.id]
	site.progress = spec.work
	site.done = true
	site.hp = spec.hp
	if site.id=="gate":
		w.paths.set_point_solid(cell,false)
	if site.id=="watch":
		for dx in range(-w.rules.realm_watch,w.rules.realm_watch+1):
			for dy in range(-w.rules.realm_watch,w.rules.realm_watch+1):
				var point := cell+Vector2i(dx,dy)
				if w.MAP.has_point(point):
					w.scout.known[point] = true
		w.scout.rebuild(w.MAP)
	if site.id=="board":
		w.realms.charter(w)
	if site.id=="store":
		resize(w)
	if site.id=="barracks":
		w.army.open_hall(w)
		s.reserve = w.rules.sword_daily
		s.recruit_at = w.cycle.minutes+w.DAY-posmod(w.cycle.minutes-w.rules.guard_daily_time,w.DAY)
	w.food.log_event(w,"Построено  ·  "+spec.title,"Поселение")

func hire(w) -> String:
	if count("barracks")==0 or s.reserve<=0:
		return "Нет бойцов в запасе казармы"
	if w.supplies.gold<w.rules.sword_price or troops(w).size()>=capacity(w,true):
		return "Проверьте золото и военный лимит"
	var cells: Array = w.gathering(1)
	if cells.is_empty():
		return "Нет места для бойца"
	w.spawn_person("sword",cells[0],randf()<0.5,w.names.values().pick_random(),w.names.values().pick_random(),[])
	var p = w.residents.back()
	p.life.hired = true
	s.reserve -= 1
	w.supplies.gold -= w.rules.sword_price
	if s.template:
		equip(w,p)
	w.food.log_event(w,"Нанят мечник  ·  "+p.full_name,"Жители")
	return ""

func equip(w,p) -> String:
	if not p in w.residents or not p.military() or not w.plot.has_point(p.cell) or not w.inventory.linked(w):
		return "Боец и лорд должны быть во владении"
	if p.life.armour:
		w.inventory.house.append(p.life.armour)
		p.life.armour = {}
		p.equipment.clothes = p.profession.clothes
		return ""
	var pack = w.inventory
	for source in [pack.house,pack.items]:
		for item in source:
			if item.id!="leather" or not pack.can_move(item):
				continue
			p.life.armour = item.duplicate(true)
			if source==pack.house:
				source.erase(item)
			else:
				pack.take(item,1)
			p.equipment.clothes = pack.catalog.leather.title
			return ""
	return "Нужна свободная кожаная броня в доме или инвентаре"

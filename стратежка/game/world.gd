extends RefCounted

const Actor = preload("res://game/actor.gd")
const Resident = preload("res://game/resident.gd")
const March = preload("res://game/march.gd")
const Harvest = preload("res://game/harvest.gd")
var food := Harvest.new()
var estate := preload("res://game/estate.gd").new()
const Duties = preload("res://game/duties.gd")
var newcomers := []
var logistics := preload("res://game/logistics.gd").new()
var wood := food.wood
var work := {}
var front := preload("res://game/frontier.gd").new()
var realms := preload("res://game/realms.gd").new()
var army := preload("res://game/army.gd").new()
var MAP := Rect2i(-32, -32, 65, 65)
const DAY := 1440
var rules := {}
var ranks: Dictionary
var talents: Array[Dictionary]
var buildings: Dictionary
var objects := {}
var placed := {}
var inventory := preload("res://game/inventory.gd").new()
var plot: Rect2i
var lord: Actor
var residents: Array[Resident] = []
var professions: Dictionary
var features: Dictionary
var traits: Dictionary
var names: Dictionary
var turn := 0
var partial_minutes := 0
var dome_end := -1
var paths := AStarGrid2D.new()
var lord_active := false
var groups := {}
var summoned := false
var cycle := preload("res://game/cycle.gd").new()
var supplies := preload("res://game/provisions.gd").new()
var scout := preload("res://game/scouting.gd").new()
var battle := preload("res://game/battle.gd").new()
signal danger
signal resident_lost(person)
signal resident_moved(person, origin, destination)
signal enemy_moved(enemy, origin, destination)

func table(name: String) -> Dictionary:
	var f := FileAccess.open("res://data/" + name + ".csv", FileAccess.READ)
	var header := f.get_csv_line()
	var records := {}
	while not f.eof_reached():
		var values := f.get_csv_line()
		if values.size() == 1 and values[0].is_empty():
			continue
		if values.size() != header.size() or values.has("") or records.has(values[0]):
			push_error("Ошибка строки %s: %s" % [name, values])
			continue
		var record := {}
		for i in header.size():
			record[header[i]] = values[i].to_int() if values[i].is_valid_int() else values[i]
		records[values[0]] = record
	return records

func _init():
	for entry in table("rules").values():
		rules[entry.id] = float(entry.value) if entry.value is String else entry.value
	ranks = table("ranks")
	talents.assign(table("talents").values())
	buildings = table("buildings")
	professions = table("professions")
	front.setup(self)
	army.setup(self)
	wood.setup(self)
	for job in professions.values():
		job.durability = wood.tools[job.tool].durability
		job.tool = wood.tools[job.tool].title
		job.art = load("res://art/farmer.tres")
		if not job.art or not job.has_all(Resident.ATTRIBUTES):
			push_error("Не хватает данных профессии " + job.id)
	features = table("features")
	for feature in features.values():
		if not Resident.ATTRIBUTES.has(feature.stat):
			push_error("Неизвестная характеристика " + feature.stat)
	traits = table("traits")
	names = table("names")
	realms.setup(self)
	for b in buildings.values():
		if b.id != "dome":
			b.texture = load("res://art/%s.tres" % b.id)
			if not b.texture:
				push_error("Нет графики для " + b.id)
	plot = Rect2i(-Vector2i.ONE * int(rules.plot_side / 2.0), Vector2i.ONE * rules.plot_side)
	cycle.setup(self)
	supplies.setup(self)
	lord = Actor.new(rules)
	lord.cycle = cycle
	inventory.setup(self)
	lord.pack = inventory
	var weights := PackedFloat32Array()
	for gift in talents:
		gift.description = gift.description.format(gift)
		weights.append(ranks[gift.rank].weight)
	var random := RandomNumberGenerator.new()
	random.randomize()
	lord.prepare(talents[random.rand_weighted(weights)])
	paths.region = MAP
	paths.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	paths.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	paths.update()
	var rows := FileAccess.get_file_as_string("res://data/glade.txt").strip_edges().split("\n")
	for y in rows.size():
		for x in rows[y].strip_edges().length():
			var symbol := rows[y][x]
			if symbol != ".":
				var p := MAP.position + Vector2i(x, y) * 2
				objects[p] = symbol
				paths.set_point_solid(p)
	for y in range(MAP.position.y, MAP.end.y):
		for x in range(bank(y), bank(y) + 2):
			var p := Vector2i(x, y)
			objects.erase(p)
			if abs(y - 3) > 1:
				objects[p] = "~"
				paths.set_point_solid(p)
			else:
				paths.set_point_solid(p, false)

	food.setup(rules,objects)
	wood.populate(self)
	scout.setup(self)
	battle.setup(self)
	estate.setup(self)
	scout.reveal(self,lord)

func bank(y: int) -> int:
	return 16 + roundi(2 * sin(y * 0.27))

func free_cell(p: Vector2i) -> bool:
	return MAP.has_point(p) and not paths.is_point_solid(p)

# Если прямой путь выходит в туман, ищем обход по открытой части карты.
func known_path(origin: Vector2i, target: Vector2i) -> Array[Vector2i]:
	if not scout.known.has(target):
		return []
	var path := paths.get_id_path(origin,target)
	if path.any(func(p): return not scout.known.has(p)):
		var local := AStarGrid2D.new()
		local.region = MAP
		local.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
		local.update()
		local.fill_solid_region(MAP)
		for p in scout.known:
			if free_cell(p):
				local.set_point_solid(p,false)
		path = local.get_id_path(origin,target)
	return path

func route(target: Vector2i) -> Array[Vector2i]:
	if not free_cell(target):
		return []
	var result := known_path(lord.cell,target)
	result.pop_front()
	return result

func footprint(id: String, p: Vector2i) -> Rect2i:
	return Rect2i(p, Vector2i.ONE).grow(buildings[id].radius)

func placement_error(id: String, p: Vector2i) -> String:
	if placed.has(id):
		return "Свиток уже использован"
	if id=="dome" and battle.wolf.hp>0 and plot.has_point(battle.wolf.cell):
		return "Выведите волка за пределы владения"
	var area := footprint(id, p)
	if not plot.encloses(area):
		return "Выберите место внутри границ участка"
	if area.has_point(lord.cell):
		return "Здесь стоит лорд"
	for x in range(area.position.x, area.end.x):
		for y in range(area.position.y, area.end.y):
			var cell := Vector2i(x,y)
			if not free_cell(cell) or logistics.yards.has(cell) or inventory.ground.has(cell) or food.ground.has(cell) or wood.ground.has(cell):
				return "Место занято"
	return ""

func place(id: String, p: Vector2i) -> String:
	var error := placement_error(id, p)
	if error != "":
		return error
	placed[id] = p
	inventory.consume(id)
	paths.fill_solid_region(footprint(id, p))
	if id == "house":
		wood.axes = wood.tools.axe.stock
		inventory.consume("core")
	if id == "dome":
		dome_end = elapsed() + DAY * rules.shield_days
	food.log_event(self,"Построено  ·  "+buildings[id].title,"Поселение")
	return ""

func summon_error() -> String:
	if summoned and estate.s.charges==0:
		return "До призыва  ·  %d мин" % maxi(0,estate.s.next-elapsed())
	for id in ["house","portal","dome"]:
		if not placed.has(id):
			return "Сначала используйте свиток «%s»" % buildings[id].title
	if not plot.has_point(lord.cell):
		return "Для призыва верните лорда в границы владения"
	return ""

func summon_count() -> int:
	var multiplier: int = maxi(1,lord.gift_value("call"))
	return (rules.iron_call if estate.s.rank=="iron" else rules.first_farmers)*multiplier

# Места в двух рядах. У границы и рядом с постройками сдвигаем места
# к ближайшим свободным клеткам, сохраняя интервалы в проекции карты.
func gathering(count: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var available: Array[Vector2i] = []
	for x in range(plot.position.x,plot.end.x):
		for y in range(plot.position.y,plot.end.y):
			var p := Vector2i(x,y)
			if free_cell(p) and lord.cell.distance_squared_to(p) > 2:
				available.append(p)
	# Оставляем середину первого ряда свободной перед лордом.
	var near_row := mini(4,count)
	var far_row := count-near_row
	var facing := -1 if lord.cell.x+lord.cell.y > plot.end.x-2 else 1
	for i in count:
		if available.is_empty():
			break
		var offset := 2*(i-near_row)-far_row+1
		var row := 7
		if i < near_row:
			offset = [-5,-3,3,5][i]
			row = 2
		var ideal := lord.cell+Vector2i(facing*row+offset,facing*row-offset)
		var best := INF
		var chosen := Vector2i.ZERO
		for p in available:
			var score := float(p.distance_squared_to(ideal))
			if score >= best:
				continue
			var relative := p-lord.cell
			if absi(relative.x-relative.y)<4 and absi(relative.x+relative.y)<13:
				score += plot.get_area()
			for other in cells:
				var d := p-other
				if absi(d.x-d.y) < 4 and absi(d.x+d.y) < 9:
					score += plot.get_area()
			if score < best:
				best = score
				chosen = p
		cells.append(chosen)
		available.erase(chosen)
	return cells

func summon() -> String:
	var error := summon_error()
	if error != "":
		return error
	var count := summon_count()
	var cells := gathering(count)
	if cells.size() < count:
		return "Недостаточно места для всех жителей"
	var jobs := []
	if summoned:
		jobs = estate.roll_group(self,count)
		if jobs.is_empty():
			return "Не хватает мест в поселении и армии"
		estate.s.charges -= 1
	else:
		jobs.resize(count)
		jobs.fill("farmer")
		estate.s.next = elapsed()+DAY
	var sexes := [] if summoned else [true,false]
	while sexes.size() < count:
		sexes.append(randf() < 0.5)
	sexes.shuffle()
	var first := names.values()
	var last := names.values()
	var portraits := []
	first.shuffle()
	last.shuffle()
	newcomers.clear()
	for i in count:
		spawn_person(jobs[i],cells[i],sexes[i],first[i%first.size()],last[i%last.size()],portraits)
		newcomers.append(residents.back())
	summoned = true
	food.log_event(self,"Из портала прибыло  ·  %d" % count,"Жители")
	return ""

func spawn_person(job: String, cell: Vector2i, female: bool, name_row: Dictionary, surname: Dictionary, portraits: Array):
	var person := Resident.new(rules)
	person.cycle = cycle
	estate.s.serial += 1
	person.uid = estate.s.serial
	person.cell = cell
	person.female = female
	person.first_name = name_row.female if person.female else name_row.male
	person.full_name = person.first_name+" "+surname.family
	person.roll_profile(professions[job],features.values(),traits.values())
	if job=="logger":
		person.axe = wood.tools.axe.durability
	if person.military():
		if lord.has_gift("commander"):
			for i in person.stats.size():
				person.stats[i] = roundi(person.stats[i]*(1+lord.gift_value("commander")/100.0))
		if estate.s.rank=="iron" and person.potential>=0.5:
			person.rank = "iron"
		person.prepare()
		army.issue_kit(self,person)
		person.order = "guard"
		person.destination = person.cell
	person.begin_round(lord.round_number)
	# В ленте различаем лица даже при совпадающем костюме.
	for attempt in 32:
		person.look = person.profession.art.variant(person.female)
		var face := [person.look.face,person.look.hair,person.look.tint,person.look.beard]
		if not portraits.has(face):
			portraits.append(face)
			break
	person.look.role = job
	residents.append(person)
	paths.set_point_solid(person.cell)
	scout.reveal(self,person)

# У чётного участка центр лежит на стыке четырёх клеток.
func plot_center() -> Vector2:
	return Vector2(plot.position)+Vector2(plot.size-Vector2i.ONE)*0.5

func elapsed() -> int:
	return turn * rules.minutes_per_turn + partial_minutes

func turns_per_day() -> int:
	return ceili(float(DAY)/rules.minutes_per_turn)

func store_group(number: int, members: Array):
	groups[number] = members.map(func(p): return p.uid)

func recall_group(number: int) -> Array:
	var ids: Array = groups.get(number,[])
	return residents.filter(func(p): return p.uid in ids and p.hp>0)

func issue(members: Array, action: String, target := Vector2i.ZERO, running := false, outside := false, settings := {}) -> String:
	if action=="mine":
		return Duties.assign(self,members,action,target,outside,settings,running)
	var error := March.issue(self,members,action,target,running,outside,settings)
	if error=="" and action=="repeat" and not work.is_empty():
		imitate(members)
	return error

func imitate(members: Array):
	var helpers := members.filter(func(p): return p.mimic and p.hp>0)
	if helpers.is_empty():
		return
	var allowed := helpers.filter(func(p): return plot.has_point(p.cell) and plot.has_point(work.cell))
	if allowed.size()!=helpers.size():
		food.log_event(self,"Вне зоны  ·  нужен приказ","Проблемы")
	if not allowed.is_empty():
		var error := ""
		if work.action=="mine":
			var zone := logistics.draft(self,"mine",work.cell)
			zone.radius = 0
			error = Duties.assign(self,allowed,"mine",work.cell,false,zone)
			if error=="":
				for p in allowed:
					p.mimic = true
		else:
			error = food.issue(self,allowed,work.action,work.cell,false,false,true)
		if error!="":
			food.log_event(self,error,"Проблемы")

func approach_path(cell: Vector2i, radius: int) -> Array[Vector2i]:
	var shortest: Array[Vector2i] = []
	if March.distance(lord.cell,cell)<=radius:
		return shortest
	for x in range(-radius,radius+1):
		for y in range(-radius,radius+1):
			if maxi(absi(x),absi(y))!=radius:
				continue
			var path := route(cell+Vector2i(x,y))
			if not path.is_empty() and (shortest.is_empty() or path.size()<shortest.size()):
				shortest = path
	return shortest

func take_axe() -> String:
	if not placed.has("house") or March.distance(lord.cell,placed.house)>buildings.house.radius+1:
		return "Подойдите к дому"
	if lord.axe>0 or wood.axes==0:
		return "Нет доступного топора"
	if inventory.free_space(self)<inventory.catalog.axe.litres:
		return inventory.overflow(self,0)
	if not open_action(rules.pickup_ap):
		return interruption()
	if not wood.equip(self,lord):
		return "Топоры закончились"
	food.spend(lord,rules.pickup_ap)
	close_action()
	return ""

func can_work(action: String, cell: Vector2i) -> bool:
	if action=="mine":
		return estate.s.deposits.has(cell)
	if action=="gather":
		return food.ripe.get(cell,0)>0
	return wood.trees.has(cell) and (wood.trees[cell].stage=="root")==(action=="root")

func start_work(action: String, cell: Vector2i) -> String:
	if battle.seen and battle.near(self,lord):
		return "Рядом волк  ·  работа опасна"
	if action not in ["gather","chop","root","mine"] or not can_work(action,cell):
		return "Работа уже закончена"
	if March.distance(lord.cell,cell)>1:
		return "Сначала подойдите к цели"
	if action in ["chop","root"]:
		if lord.axe<=0:
			return "Возьмите топор в доме"
		inventory.active_tool = inventory.tool().uid
	work = {"action":action,"cell":cell}
	imitate(residents)
	return ""

func end_work():
	work.clear()
	inventory.active_tool = 0

func work_step() -> String:
	if work.is_empty():
		return ""
	var cell: Vector2i = work.cell
	var berries: bool = work.action=="gather"
	if March.distance(lord.cell,cell)>1 or not can_work(work.action,cell):
		end_work()
		return "Работа завершена"
	if work.action=="mine":
		if lord.energy<rules.mining_energy:
			end_work()
			return "Не хватает сил  ·  Пробел для отдыха"
		if not open_action(rules.mining_ap) or work.is_empty():
			return interruption()
		if not can_work("mine",cell):
			end_work()
			return "Валун уже разобран"
		lord.exert(rules.mining_ap,rules.mining_energy)
		var mined := Duties.extract_rock(self,cell,rules.mining_batch)
		end_work()
		close_action()
		return "Добыто камня  ·  %d  ·  Q — подобрать с земли" % mined
	if not berries and (lord.axe<=0 or lord.energy<rules.cut_energy):
		end_work()
		return "Нужен новый топор" if lord.axe<=0 else "Не хватает сил  ·  Пробел для отдыха"
	var action: String = work.action
	if not open_action(rules.gather_ap if berries else rules.cut_ap) or work.is_empty():
		return interruption()
	# Житель с большей инициативой мог закончить объект в этом круге.
	if can_work(work.action,cell):
		var success := food.gather(self,lord,cell) if berries else wood.strike(self,lord,cell)
		if not success:
			end_work()
			return "Все места заняты"
		close_action()
	if not can_work(action,cell):
		end_work()
		return "Работа завершена  ·  добыча на земле"
	return ""

func ready_to_act(p: Actor) -> bool:
	if p.faction=="rival":
		return realms.ready(self,p)
	if p==battle.wolf:
		return battle.can_act(self)
	if p.faction=="wild":
		return front.ready(self,p)
	if p.hp<=0:
		return false
	if Duties.handles(p):
		return Duties.ready(self,p)
	return food.can_act(p) if food.working(p) else March.moving(p)

func carried(logs := false) -> int:
	var total := 0
	for p in residents:
		if p.logs==logs:
			total += p.cargo
	return total

func precedes(a: Actor, b: Actor) -> bool:
	if a.initiative()!=b.initiative():
		return a.initiative()>b.initiative()
	if a.tie_break!=b.tie_break:
		return a.tie_break>b.tie_break
	return a.uid<b.uid

# Пока игрок выбирает следующие действия в своей очереди, быстрые
# участники этого круга уже походили, медленные ещё ждут.
func play_part(before_lord: bool) -> bool:
	var moved := false
	var ordered: Array = [battle.wolf]+front.enemies+realms.guards+residents
	ordered.sort_custom(precedes)
	for person in ordered:
		if lord.hp<=0:
			break
		if person.hp<=0:
			continue
		if person.faction=="player" and precedes(person,lord)==before_lord:
			battle.warn_worker(self,person)
		if precedes(person,lord)==before_lord and ready_to_act(person):
			if person.faction=="rival":
				moved = realms.act(self,person) or moved
				continue
			if person==battle.wolf:
				moved = battle.act(self) or moved
				continue
			if person.faction=="wild":
				moved = front.act(self,person) or moved
				continue
			if Duties.handles(person):
				moved = Duties.act(self,person) or moved
				continue
			if person.order=="home" and battle.near(self,person):
				battle.drop_cargo(self,person)
			var changed := food.act(self,person) if food.working(person) else March.act(self,person)
			if changed:
				moved = true
	return moved

func begin_next_round():
	wood.begin_round()
	var number := lord.round_number+1
	lord.begin_round(number)
	for p in [battle.wolf]+front.enemies+realms.guards+residents:
		p.begin_round(number)
	lord_active = false

func finish_turn(sleeping := false):
	if lord.hp<=0:
		return
	var alerts := battle.alerts
	# Пробел отдаёт остаток хода остальным участникам. После полного
	# круга без движения повторять поиск заблокированных путей незачем.
	var partial := lord_active
	while true:
		var moved := false
		if not lord_active:
			moved = play_part(true)
			if lord.hp<=0:
				return
			if lord.round_ap>=rules.run_ap:
				battle.enter_lord_queue()
				if battle.alerts!=alerts:
					lord_active = true
					return
		moved = play_part(false) or moved
		if lord.hp<=0:
			return
		if not partial and not moved:
			break
		if not battle.can_act(self) and not realms.guards.any(ready_to_act) and not front.enemies.any(ready_to_act) and not residents.any(ready_to_act) and battle.alerts==alerts:
			break
		begin_next_round()
		partial = false
	if alerts==battle.alerts and front.s.raid.is_empty():
		Duties.recover_health(self,sleeping)
	for actor in [lord,battle.wolf]+front.enemies+realms.guards+residents:
		if actor.hp>0:
			actor.recover()
			actor.begin_turn()
	lord_active = false
	var duration: int = rules.minutes_per_turn-partial_minutes
	partial_minutes = 0
	turn += 1
	if dome_end>0 and elapsed()>=dome_end:
		paths.fill_solid_region(footprint("dome",placed.dome),false)
		dome_end = 0
		battle.siege = false
		food.log_event(self,"Защита купола завершилась","Время")
	cycle.advance(self)
	battle.end_turn(self)
	supplies.tick(self,duration)
	logistics.tick(self)
	estate.tick(self)
	Duties.tick(self)
	wood.begin_round()
	wood.grow(self)
	food.grow()
	front.tick(self)
	army.tick(self)
	realms.tick(self,duration)

func step(target: Vector2i, running: bool) -> String:
	if lord.hp<=0:
		return "Лорд не может двигаться"
	# Уступить может стоявший здесь союзник. Если клетку заняли
	# позднее по инициативе, приоритет остаётся у занявшего её.
	var ally = null
	if not free_cell(target):
		for resident in residents:
			if resident.cell==target and not resident.unit.wall and not resident.life.revolt and not resident.life.sleeping:
				ally = resident
				break
	if (not ally and not free_cell(target)) or (lord.cell - target).length_squared() != 1:
		return "Проход закрыт"
	if running and lord.energy < lord.run_cost():
		return "Мало сил для бега. Перейдите на шаг или отдохните"
	var cost := lord.travel_cost(running)
	if cost > mini(lord.budget(),rules.round_limit):
		return "Шаг дороже доступного лимита ОД"
	if not open_action(cost):
		return interruption()
	if not free_cell(target) and (not ally or not ally in residents or ally.cell!=target or ally.unit.wall):
		return "Клетку уже заняли"
	if lord.travel_cost(running)>lord.round_ap:
		return "В тумане шаг стоит больше ОД"
	if not free_cell(target):
		paths.set_point_solid(target,false)
		ally.cell = lord.cell
		paths.set_point_solid(ally.cell)
		scout.reveal(self,ally)
	if realms.blocked(self,target):
		return "Чужой купол закрывает проход"
	lord.move_to(target, running)
	scout.reveal(self,lord)
	close_action()
	return ""

func interruption() -> String:
	return "Лорд погиб" if lord.hp<=0 else "Замечена угроза  ·  действие прервано"

func open_action(cost: int) -> bool:
	if lord.hp<=0 or cost>mini(lord.budget(),rules.round_limit):
		return false
	var alerts := battle.alerts
	if lord.ap < cost:
		finish_turn()
	elif lord.round_ap < cost:
		play_part(false)
		begin_next_round()
	if not lord_active and lord.hp>0:
		play_part(true)
		battle.enter_lord_queue()
		lord_active = true
	return lord.hp>0 and alerts==battle.alerts and lord.round_ap>=cost

func close_action():
	if lord.ap < mini(rules.run_ap, rules.walk_ap):
		finish_turn()
	elif lord.round_ap < mini(rules.run_ap, rules.walk_ap):
		play_part(false)
		begin_next_round()

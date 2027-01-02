extends SceneTree

var g
var w
var e
var failures := 0
var checks := 0
var gui := DisplayServer.get_name()!="headless"
const BUSH := Vector2i(2,8)
const TREE := Vector2i(-10,8)
const ROCK := Vector2i(-6,4)
const Archive = preload("res://game/archive.gd")

func _initialize():
	run.call_deferred()

func check(ok: bool, subject: String):
	checks += 1
	if not ok:
		failures += 1
		push_error(subject)

func setup():
	if is_instance_valid(g):
		g.free()
	seed(2025)
	g = load("res://game/meadow.tscn").instantiate()
	root.add_child(g)
	g.command("auto")
	g.command("begin")
	w = g.world
	e = w.estate
	w.battle.rolls.seed = 123
	w.lord.prepare(w.talents[0])
	check(w.place("house",Vector2i(-6,1))=="","Дом")
	check(w.place("portal",Vector2i(0,-7))=="","Портал")
	check(w.place("dome",Vector2i(6,1))=="","Купол")
	check(w.summon()=="","Призыв")

func frame(id := ""):
	if gui:
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		if id!="":
			check(root.get_texture().get_image().save_png("res://.godot/estate-"+id+".png")==OK,"Снимок "+id)

func key(code: Key):
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	g._input(event)

func mouse(point: Vector2):
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.pressed = true
	g._input(event)
	event.pressed = false
	g._input(event)

func click(id: String):
	if gui:
		await frame()
		check(g.buttons.has(id),"Нет кнопки "+id)
		if g.buttons.has(id):
			mouse(g.buttons[id].get_center())
	else:
		g.estate_action(id)

func ready_sites(id: String, n := 1) -> Array:
	var result := []
	for y in range(-9,11):
		for x in range(-10,11):
			var cell := Vector2i(x,y)
			if e.validate(w,id,[cell])=="":
				result.append(cell)
				if result.size()>=n:
					return result
	return result

func roundtrip():
	var archive = Archive.new("user://estate-test-"+str(Time.get_ticks_usec()))
	check(archive.write_slot(0,g,"estate",50.0),"Запись")
	var record = archive.read_slot(0)
	var other = load("res://game/meadow.tscn").instantiate()
	check(record.has("data") and Archive.Snapshot.restore(other,record.data),"Загрузка")
	check(e.s==other.world.estate.s and w.plot==other.world.plot and w.rules.wood_capacity==other.world.rules.wood_capacity,"Состояние владения")
	check(w.residents.map(func(p): return p.life)==other.world.residents.map(func(p): return p.life),"Быт и гарнизон")
	for cell in e.s.sites:
		check(not other.world.free_cell(cell),"Путь через здание закрыт")
	other.free()

func portal():
	setup()
	w.turn = w.turns_per_day()-1
	e.tick(w)
	check(w.summon_error()!="" and e.s.charges==0,"До суток")
	w.turn = w.turns_per_day()*3+13
	e.tick(w)
	check(e.s.charges==w.rules.portal_stock,"Лишний заряд пропущен")
	var at: int = e.s.next
	g.first_summon(true)
	check(g.results and w.newcomers.size()==5 and w.residents.size()==10,"Вторая группа")
	check(e.s.charges==1 and e.s.next==at,"Ритм не сбит")
	check(w.newcomers.all(func(p): return p.uid>5),"Новые идентификаторы")
	g.population_command("all")
	check(g.arrivals==w.newcomers,"Выделение только прибывших")
	check(w.summon()=="" and e.s.charges==0,"Расход запаса")
	w.wood.stock = 90
	e.s.stock.stone = 30
	check(e.improve_portal(w)=="" and e.portal_max(w)>2 and e.s.next==at,"Улучшение портала")
	w.turn = w.turns_per_day()*4
	e.tick(w)
	check(e.s.charges==1,"Следующая дата")
	var legacy := Archive.Snapshot.capture(g)
	legacy.erase("estate")
	for row in legacy.people:
		row.erase("life")
	var next = load("res://game/meadow.tscn").instantiate()
	check(Archive.Snapshot.restore(next,legacy) and next.world.estate.s.next==w.elapsed()+w.DAY,"Сохранение без данных владения")
	next.free()

func old_slot():
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].begins_with("session-test-") or not args[0].trim_prefix("session-test-").is_valid_int():
		return
	var archive = Archive.new("user://"+args[0])
	var record: Dictionary = archive.read_slot(5)
	var next = load("res://game/meadow.tscn").instantiate()
	check(record.has("data") and not record.data.has("estate") and Archive.Snapshot.restore(next,record.data),"Исходный быстрый слот версии 0.1.6")
	check(next.world.residents.size()==5 and next.world.estate.s.next==next.world.elapsed()+next.world.DAY,"Первый заряд старой партии")
	next.world.finish_turn()
	next.free()

func geology():
	setup()
	key(KEY_HOME)
	await click("people")
	await click("pick:1")
	await click("pick:2")
	await click("mine")
	await click("rock:"+str(g.list_entries().find(ROCK)))
	await click("mine_now")
	check(g.zone_open and g.work_mode=="mine","Открыт редактор зоны добычи")
	g.draft.porters = [2]
	g.draft.permanent = true
	await frame("zone")
	if gui:
		await click("zone_apply")
	else:
		g.confirm_zone()
	check(w.residents[0].order=="mine" and w.residents[1].zone.porters==[2],"Команда с носильщиком")
	g.return_to_lord()
	for i in 12:
		w.finish_turn()
	check(e.s.stock.stone>0 and w.residents[0].life.load==0,"Назначенный носильщик доставил груз")
	var edge := Vector2i(2,-14)
	check(w.issue([w.residents[2]],"mine",edge)!="","Запрет выхода")
	check(w.issue([w.residents[2]],"mine",edge,false,true)=="","Разрешение для конкретной зоны")
	roundtrip()
	var other = w.residents[3]
	var zone = w.logistics.draft(w,"mine",Vector2i(12,0))
	zone.condition = "mine"
	zone.limit = 3
	check(w.issue([other],"mine",Vector2i(12,0),false,false,zone)=="","Ограниченная добыча")
	for i in 18:
		w.finish_turn()
	check(other.order=="" and e.s.deposits[Vector2i(12,0)].stone==w.rules.deposit_stone-3,"Остановка после трёх единиц")

func needs():
	setup()
	var p = w.residents[0]
	w.food.stock = 12
	w.cycle.minutes = w.rules.dawn_minutes+w.DAY
	w.turn = w.turns_per_day()+6
	w.inventory.house.append(w.inventory.create("water"))
	w.Duties.tick(w)
	check(p.life.meal and p.life.thirst==0 and w.residents[1].life.thirst==1,"Еда и фляга")
	check(p.loyalty<w.rules.initial_loyalty,"Ночлег на улице")
	for i in 12:
		w.finish_turn()
	check(w.food.stock<12 and not p.life.meal,"Путь за едой")
	p.life.hunger = 4
	p.life.thirst = 3
	var hp: int = p.hp
	w.cycle.minutes = 600
	w.Duties.tick(w)
	check(p.hp<hp,"Ущерб при истощении")
	var d = e.s.deposits[ROCK]
	d.new = false
	d.stone -= 1
	w.lord.cell = Vector2i(-5,4)
	w.inventory.collect(w,w.inventory.row("rock",1,ROCK))
	check(not e.s.deposits.has(ROCK),"Валун в инвентаре")
	var rock = w.inventory.items.back()
	w.inventory.drop(w,ROCK,{rock.uid:1})
	check(e.s.deposits.get(ROCK)==d,"Нет повторной книги и восстановленной руды")

func development():
	setup()
	var farmer = w.residents[0]
	var hp: int = farmer.hp
	var eq: Dictionary = farmer.equipment.duplicate()
	check(e.train(w,farmer,"builder")!="","Без книги")
	check(w.Duties.assign(w,[w.residents[1]],"mine",ROCK)=="","Назначена добыча")
	var z = w.logistics.draft(w,"chop",TREE)
	z.radius = 32
	check(w.issue([w.residents[2],w.residents[3]],"chop",TREE,false,true,z)=="","Лесозаготовка")
	check(w.issue([w.residents[4]],"gather",BUSH)=="","Ягоды")
	for i in 86:
		w.finish_turn()
		if e.s.stock.stone>=w.rules.deposit_stone and w.wood.stock>=28 and e.supply_count(w,"builder_book")>0:
			break
	check(e.s.stock.ore>0 and e.s.stock.stone>=w.rules.deposit_stone,"Руда и камень доставлены")
	check(not e.s.deposits.get(ROCK,{"new":false}).new,"Первая добыча")
	check(e.supply_count(w,"builder_book")==1,"Книга из залежи")
	check(e.train(w,farmer,"builder")=="" and farmer.hp==hp and farmer.equipment==eq and farmer.uid==1,"Обучение сохраняет жителя")
	check(e.supply_count(w,"builder_book")==0 and e.book_chance(w)<w.rules.builder_chance,"Книга потрачена, шанс снижен")
	check(w.wood.stock>=28,"Группа доставила брёвна")
	check(e.upgrade(w)!="","Раннее повышение отклонено")
	print("day one: ",w.turn," wood=",w.wood.stock," minerals=",e.s.stock)
	if failures:
		return
	check(e.build(w,"quarry",[ready_sites("quarry")[0]])=="","Закладка каменоломни")
	check(w.Duties.assign(w,[farmer],"construct")=="","Строительство каменоломни")
	for i in 100:
		w.finish_turn()
		if e.count("quarry") and e.s.stock.stone>=w.rules.quarry_stone and w.wood.stock>=e.cost(w,"store","logs"):
			break
	check(e.count("quarry")==1 and e.s.stock.stone>=w.rules.quarry_stone,"Камень поступил за смену")
	var sites := ready_sites("store")
	check(not sites.is_empty(),"Хватает дерева и места для склада")
	if sites.is_empty():
		return
	var spot: Vector2i = sites[0]
	var before: int = w.wood.stock
	check(e.build(w,"store",[spot])=="" and w.wood.stock<before,"Закладка склада")
	var old: int = w.wood.stock
	check(e.build(w,"home",[spot])!="" and old==w.wood.stock,"Повторно не списываем")
	check(w.Duties.assign(w,[farmer],"construct")=="","Стройка")
	w.finish_turn()
	roundtrip()
	for i in 32:
		w.finish_turn()
		if e.count("store"):
			break
	check(e.count("store")==1 and w.rules.wood_capacity>300,"Склад завершён")
	check(w.supplies.trade(w,"well_plan",1,true)=="" and e.study(w,"well_plan")=="","Чертёж колодца")
	check(e.study(w,"well_plan")!="","Однократное изучение")
	for id in ["home","home","well"]:
		w.wood.stock += 35
		e.s.stock.stone += 10
		check(e.build(w,id,[ready_sites(id)[0]])=="","Строительство "+id)
	check(w.Duties.assign(w,[farmer],"construct")=="","Очередь")
	for i in 60:
		w.finish_turn()
		if e.count("well") and e.count("home")==2 and farmer.life.housed:
			break
	check(e.count("well")==1 and e.count("home")==2 and farmer.life.housed,"Жильё и вода")
	e.s.charges = 1
	g.first_summon(true)
	await frame("arrival")
	g.return_to_lord()
	check(e.value(w,"people")==10,"Все люди из портала")
	w.wood.stock = 300
	e.s.stock.stone = 150
	var need: int = e.iron.ore.need
	e.s.stock.ore = 3*need
	check(g.meter_fill(e.value(w,"ore"),need)==1.0,"Избыток руды не расширяет шкалу")
	check(g.meter_fill(1,2)==0.5 and g.meter_fill(0,need)==0.0,"Частично заполненная и пустая шкалы")
	w.inventory.add(w.inventory.create("magic",19))
	e.deposit(w)
	check(e.upgrade(w)!="" and w.wood.stock==300,"Не выполнено одно условие")
	w.inventory.add(w.inventory.create("magic",1))
	e.deposit(w)
	key(KEY_HOME)
	check(g.estate_page=="overview","Клавиша владения")
	await frame("overview")
	await click("people")
	await frame("people")
	await click("mine")
	await frame("mine")
	await click("overview")
	await click("upgrade")
	check(e.s.rank=="iron" and w.plot.size==Vector2i(50,50) and w.cycle.plot==w.plot and e.s.stock.magic==0 and w.wood.stock==0,"Расширение и списание")
	check(e.s.stock.ore==2*need,"После повышения лишняя руда остаётся на складе")
	check(e.supply_count(w,"wall_plan")==1 and e.upgrade(w)!="","Однократная награда")
	w.wood.stock = 130
	e.s.stock.stone = 28
	await click("works")
	await click("wall_plan")
	await frame("works")
	await click("build:wall")
	await frame()
	var cells := ready_sites("wall",16)
	var start: Vector2i = cells[0]
	for c in cells:
		if e.validate(w,"wall",[c,c+Vector2i.RIGHT,c+Vector2i.RIGHT*2])=="":
			start = c
			break
	mouse(g.field.to_global(g.iso(start)))
	mouse(g.field.to_global(g.iso(start+Vector2i.RIGHT*2)))
	check(g.plan_cells.size()==3,"Непрерывная линия")
	await frame("outline")
	key(KEY_ENTER)
	check(g.estate_page=="works","Закладка по Enter")
	check(e.build(w,"barracks",[ready_sites("barracks")[0]])=="","Казарма")
	await click("workers")
	key(KEY_ESCAPE)
	for i in 70:
		w.finish_turn()
		if e.count("wall")==3 and e.count("barracks"):
			break
	check(e.count("wall")==3 and e.count("barracks")==1,"Готовы стена и казарма")
	if failures:
		return
	var count: int = w.residents.size()
	var gold: int = w.supplies.gold
	var reserve: int = e.s.reserve
	key(KEY_HOME)
	await click("army")
	await click("hire")
	check(w.residents.size()==count+1 and w.supplies.gold==gold-w.rules.sword_price and e.s.reserve==reserve-1,"Мгновенный найм")
	var guard = w.residents.back()
	check(guard.military() and e.value(w,"people")==10,"Военный лимит")
	var armour: Dictionary = w.inventory.add(w.inventory.create("leather"))
	var earlier: int = w.inventory.worn.chest
	w.inventory.worn.chest = armour.uid
	check(e.equip(w,guard)!="" and w.inventory.find(armour.uid)==armour,"Нельзя отдать надетую броню лорда")
	w.inventory.worn.chest = earlier
	await click("pick:"+str(guard.uid))
	await click("armour")
	check(guard.life.armour.get("uid",0)==armour.uid and w.inventory.find(armour.uid).is_empty(),"Выдача брони")
	await click("escort")
	check(guard.order=="escort","Сопровождение")
	await frame("army")
	key(KEY_ESCAPE)
	w.cycle.minutes = e.s.recruit_at
	e.tick(w)
	check(e.s.reserve==reserve-1+w.rules.sword_daily,"Пополнение запаса")
	w.cycle.minutes = w.rules.start_minutes+w.elapsed()
	roundtrip()
	g.territory = true
	g.focus = Vector2.ZERO
	g.zoom = 0
	g.folded = true
	g.field.trails.clear()
	g.field.positions.clear()
	await frame("village")
	w.paths.set_point_solid(w.battle.wolf.cell,false)
	w.battle.wolf.hp = 0
	w.battle.nightfall(w)
	check(w.battle.wolf.hp>0 and not w.plot.has_point(w.battle.wolf.cell),"Ночной волк за новыми границами")
	w.dome_end = 0
	for dir in [Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN,Vector2i.RIGHT]:
		if w.free_cell(guard.cell+dir) and guard.cell+dir!=w.lord.cell:
			w.paths.set_point_solid(w.battle.wolf.cell,false)
			w.battle.wolf.cell = guard.cell+dir
			w.paths.set_point_solid(w.battle.wolf.cell)
			break
	w.battle.observe(w)
	var wolf_hp: int = w.battle.wolf.hp
	check(w.Duties.assign(w,[guard],"assault")=="","Приказ атаки")
	guard.begin_turn()
	w.Duties.act(w,guard)
	check(w.battle.wolf.hp<wolf_hp,"Удар мечника")

func rescue():
	setup()
	var p = w.residents[0]
	w.paths.set_point_solid(p.cell,false)
	p.cell = Vector2i(-15,1)
	w.paths.set_point_solid(p.cell)
	w.paths.set_point_solid(w.battle.wolf.cell,false)
	w.battle.wolf.cell = p.cell+Vector2i.LEFT
	w.paths.set_point_solid(w.battle.wolf.cell)
	w.scout.reveal(w,p)
	p.life.load = 2
	p.life.ore = 1
	w.battle.warn_worker(w,p)
	check(p.order=="home" and p.sprint and w.plot.has_point(p.destination),"Житель бежит от волка к дому")
	check(p.life.load==0 and w.inventory.ground.get(p.cell,[]).size()==2,"При бегстве руда и камень остаются на земле")

func run():
	rescue()
	old_slot()
	portal()
	await geology()
	needs()
	await development()
	print("estate checks=",checks," failures=",failures)
	quit(1 if failures else 0)

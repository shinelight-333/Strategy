extends SceneTree

const Archive = preload("res://game/archive.gd")
const Snapshot = preload("res://game/snapshot.gd")
const Meadow = preload("res://game/meadow.tscn")
var w
var g
var f
var a
var b
var failures := 0
var checks := 0
var gui := DisplayServer.get_name()!="headless"

func _initialize():
	run.call_deferred()

func check(ok: bool,topic: String):
	checks += 1
	if not ok:
		failures += 1
		push_error(topic)

func setup(key := "Испытание"):
	if is_instance_valid(g):
		g.free()
	seed(114)
	g = Meadow.instantiate()
	w = g.world
	f = w.front
	a = w.army
	b = w.battle
	b.rolls.seed = 1924
	f.generate(w,key)
	root.add_child(g)
	g.command("auto")
	g.command("begin")
	w.lord.prepare(w.talents[0])
	w.place("house",Vector2i(-6,1))
	w.place("portal",Vector2i(0,-7))
	w.place("dome",Vector2i(6,1))
	check(w.summon()=="","Основание")
	g.timeout = 0

func frame(id: String):
	if not gui:
		return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("res://.godot/trial-"+id+".png")==OK,"Снимок "+id)

func elapsed_to(minute: int):
	w.turn = floori(minute/float(w.rules.minutes_per_turn))
	w.cycle.minutes = w.rules.start_minutes+w.elapsed()

func end_dome():
	w.paths.set_point_solid(w.placed.dome,false)
	w.dome_end = 0

func jump(cell: Vector2i):
	w.lord.cell = cell
	g.field.hero_pos = g.iso(cell)
	w.scout.reveal(w,w.lord)

func geography():
	setup()
	var other = Meadow.instantiate()
	var copy = other.world
	copy.front.generate(copy,"Испытание")
	check(w.MAP.size==Vector2i(129,129) and w.objects==copy.objects and f.s==copy.front.s,"Повторяемость мира")
	check(f.enemies.size()==28 and f.s.dens.size()==7,"Гарнизоны логов")
	for i in f.enemies.size():
		var p = f.enemies[i]
		var mods: Array = p.wild.mods
		check(p.wild==copy.front.enemies[i].wild and (mods.size()==2 and mods[0]!=mods[1] if p.wild.grade=="leader" else mods.size()==int(p.wild.grade=="elite")),"Модификаторы")
	other.free()
	other = Meadow.instantiate()
	other.world.front.generate(other.world,"Север")
	check(other.world.objects!=w.objects,"Другой ключ")
	other.free()
	check(not b.seen and not w.scout.known.has(f.s.dens.keys()[0]),"Нет утечки тумана войны")
	var point: Vector2i = f.s.dens.keys()[2]
	jump(f.vacant(w,point+Vector2i(1,1),2))
	check(b.visible.size()>=4 and f.clear_den(w,point,w.lord)!="","Вожак защищает логово")
	g.territory = true
	g.focus = g.iso(point)
	g.folded = true
	await frame("den")
	var pack: Array = f.members(point)
	b.strike(w,w.lord,pack[0],10000,0)
	jump(point)
	check(f.clear_den(w,point,w.lord)=="" and not f.s.dens.has(point),"Уничтожение логова")
	check(pack[1].wild.flee and w.estate.supply_count(w,"den_core")==1 and f.s.book.goblin==1,"Разбегание и награда")
	check(f.clear_den(w,point,w.lord)!="","Повтор исключён")
	var cave: Vector2i = f.s.dens.keys().back()
	for p in f.members(cave):
		b.strike(w,w.lord,p,10000,0)
	jump(cave)
	var prev: int = f.s.dens[cave].level
	check(f.clear_den(w,cave,w.lord)=="" and f.s.dens[cave].level==prev+1,"Зачистка пещеры")
	elapsed_to(f.s.dens[cave].closed)
	f.ecology(w)
	check(f.members(cave).size()==w.rules.den_limit and not f.s.dens[cave].closed,"Пещера снова открыта")

func fortify():
	w.estate.s.rank = "iron"
	w.estate.resize(w)
	w.wood.stock = 90
	w.estate.s.stock.stone = 400
	w.estate.s.stock.ore = 60
	w.estate.s.stock.magic = 50
	w.estate.s.plans = ["wall_plan"]
	w.supplies.gold = 2000
	for spec in ["barracks","altar"]:
		w.wood.stock = w.rules.wood_capacity
		for x in range(-10,11):
			var cell := Vector2i(x,-10)
			if not w.estate.build(w,spec,[cell]):
				w.estate.finish(w,cell)
				break
		check(w.estate.count(spec)==1,spec)
	w.wood.stock = w.rules.wood_capacity
	check(a.upgrade(w)=="","Казарма II")
	for id in a.types:
		if id!="militia":
			check(a.hire(w,id)=="","Найм "+id)
	w.wood.stock = 50
	check(a.arrows(w)=="" and w.estate.troops(w)[4].unit.arrows>0,"Производство стрел")

func troops():
	setup()
	fortify()
	var fighters: Array = w.estate.troops(w)
	check(fighters.size()==8 and w.residents.size()==13,"Найм не меняет число гражданских")
	var p = w.residents[0]
	check(a.enlist(w,p,"militia")=="" and p.military(),"Ополчение")
	check(a.enlist(w,p,"release")=="" and p.profession.id=="farmer","Возврат к профессии")
	check(a.command(w,fighters,"escort","wedge")=="","Клин под командованием")
	check(a.offset(fighters[2],"wedge")!=a.offset(fighters[2],"line"),"Интервалы строя")
	var captain = fighters.back()
	captain.potential = 0.9
	f.reward(w,"hero_heart")
	check(a.promote(w,captain)=="" and captain.unit.gear.size()==12 and fighters[0].unit.gear.size()==7,"Герой и слоты")
	check(a.forge(w,captain,"main",false)=="" and a.forge(w,captain,"main",true)=="","Снаряжение и чары")
	check(a.forge(w,captain,"main",true)!="","Повторные чары")
	check(a.bonus(captain,"main")>=a.gear.main.low+1,"Чары усиливают оружие")
	var force: int = captain.stats[0]
	check(a.forge(w,captain,"ring1",false)=="" and captain.stats[0]==force+a.bonus(captain,"ring1"),"Сила кольца героя")
	check(a.command(w,fighters,"guard","line")=="","Шеренга")
	g.open_estate("defense")
	g.picked = [captain.uid]
	g.section = "hire"
	await frame("hall")
	g.section = "command"
	await frame("orders")
	g.section = "forge"
	await frame("gear")
	g.estate_page = ""
	var man = fighters[1]
	w.inventory.add(w.inventory.create("leather"))
	check(w.estate.equip(w,man)=="","Броня")
	var gear: Dictionary = man.life.armour.duplicate()
	end_dome()
	b.strike(w,b.wolf,man,5000,0)
	check(a.s.fallen.has(man.uid) and not a.s.fallen[man.uid].dead,"Без сознания")
	g.open_estate("defense")
	g.section = "fallen"
	await frame("fallen")
	g.estate_page = ""
	elapsed_to(a.s.fallen[man.uid].due)
	a.tick(w)
	check(a.s.fallen[man.uid].dead and a.restore(w,man.uid)!="","Алтарь требует доставки")
	check(a.command(w,[captain],"rescue","free",Vector2i.MAX,man.uid)=="","Приказ эвакуации")
	for i in 25:
		w.finish_turn()
		if a.s.fallen[man.uid].home:
			break
	check(a.s.fallen[man.uid].home,"Тело доставлено")
	var gold: int = w.supplies.gold
	var price: int = a.cost(w,a.s.fallen[man.uid])
	check(a.restore(w,man.uid)=="" and w.supplies.gold==gold-price and w.residents.back().life.armour==gear,"Воскрешение с экипировкой")
	check(a.restore(w,man.uid)!="","Повтор исключён")
	var state := Snapshot.capture(g).duplicate(true)
	var next = Meadow.instantiate()
	check(Snapshot.restore(next,state),"Восстановление")
	var saved := Snapshot.capture(next)
	for key in state:
		check(state[key]==saved[key],"Состояние "+key)
	next.free()

func archery():
	setup()
	end_dome()
	var p = w.residents[0]
	w.paths.set_point_solid(p.cell,false)
	p.cell = Vector2i(1,0)
	w.paths.set_point_solid(p.cell)
	var enemy = f.spawn(w,"boar",Vector2i(2,0))
	b.observe(w)
	w.rules.critical_base = -100
	w.lord.stats[4] = 100
	var hp: int = p.hp
	check(b.intercept(w,w.lord,enemy)==p,"Перехват стрелы")
	b.fire(w,w.lord,enemy,30)
	check(hp-p.hp==30-w.rules.clothes_armour and enemy.hp==enemy.max_hp,"Полный дружественный урон")
	w.paths.set_point_solid(p.cell,false)
	p.cell = Vector2i(1,1)
	w.paths.set_point_solid(p.cell)
	var bow: Dictionary = w.inventory.add(w.inventory.create("bow"))
	w.inventory.worn.main = bow.uid
	a.s.arrows = 2
	check(b.perform(w,"shoot",enemy.cell)=="" and enemy.hp<enemy.max_hp and a.s.arrows==1,"Ручной выстрел")
	w.paths.set_point_solid(Vector2i(1,0))
	check(not b.intercept(w,w.lord,enemy),"Преграда")

func siege():
	setup()
	var due: int = w.dome_end
	elapsed_to(due-w.rules.minutes_per_turn)
	check(w.dome_end>0 and not f.s.raid,"До пяти суток")
	w.finish_turn()
	check(w.dome_end==0 and not f.s.raid,"Купол истёк днём")
	var sunset: int = w.cycle.next_dawn()-w.DAY+w.rules.daylight_minutes
	elapsed_to(sunset-w.rules.start_minutes-w.rules.minutes_per_turn)
	w.finish_turn()
	check(f.s.raid.big and f.s.raid.wave==1 and f.raiders().size()==w.rules.wave_size,"Первая ночь вторжения")
	var start: int = f.s.major
	var before: int = w.estate.s.stock.magic
	f.dawn(w)
	check(f.s.points==0 and w.estate.s.stock.magic==before+w.rules.night_chest and w.estate.supply_count(w,"chest_reward")==1,"Выдержали до рассвета")
	f.dawn(w)
	check(f.s.wins==1,"Нет двойной награды")
	elapsed_to(w.elapsed()+w.DAY)
	f.night(w)
	check(not f.s.raid.big and f.s.raid.total==1,"Малый налёт")
	f.dawn(w)
	elapsed_to(w.elapsed()+w.DAY*6)
	f.night(w)
	check(f.s.major==start+7 and f.s.raid.big,"Ровно через неделю")
	for wave in w.rules.major_waves:
		check(f.s.raid.wave==wave+1 and f.raiders().size()>0,"Волна "+str(wave+1))
		for p in f.raiders():
			b.strike(w,w.lord,p,10000,0)
		if wave==w.rules.major_waves-1:
			f.dawn(w)
		f.tick(w)
		if wave<w.rules.major_waves-1:
			check(b.combat(w) and f.s.points==0,"Пауза между волнами")
			elapsed_to(f.s.raid.due)
			f.tick(w)
	check(f.s.points==w.rules.major_points and w.estate.supply_count(w,"unit_scroll")==1 and f.s.raid.is_empty(),"Полная зачистка")
	f.damage_site(w,w.placed.house,w.rules.core_hp)
	check(w.lord.hp==0 and f.s.core==0,"Гибель ядра")

func defense():
	setup()
	fortify()
	end_dome()
	w.food.stock = 55
	check(a.command(w,w.estate.troops(w),"escort","line")=="","Охрана лорда в шеренге")
	for cell in [Vector2i(-10,1),Vector2i(-10,2),Vector2i(-10,3),Vector2i(-10,4)]:
		var id := "gate" if cell.y==2 else "wall"
		if w.estate.build(w,id,[cell])=="":
			w.estate.finish(w,cell)
	var wall: Vector2i = w.estate.s.sites.keys().back()
	check(w.estate.count("wall")>0,"Частокол")
	var hp: int = w.estate.s.sites[wall].hp
	f.damage_site(w,wall,50)
	check(f.repair(w,wall)=="" and w.estate.s.sites[wall].hp==hp-50+w.rules.repair_hp,"Ремонт")
	elapsed_to(5*w.DAY+1320-w.rules.start_minutes)
	f.night(w)
	g.territory = true
	g.folded = true
	g.zoom = 0
	var photographed := false
	for i in 79:
		w.finish_turn()
		if b.seen and not photographed:
			g.focus = g.iso(b.focus().cell)*0.7
			await frame("battle")
			g.open_estate("defense")
			g.section = "walls"
			await frame("defense")
			g.estate_page = ""
			photographed = true
		if not f.s.raid or w.lord.hp<=0:
			break
	if not f.s.wins:
		print("minutes ",w.cycle.minutes," raid ",f.s.raid," hp ",w.lord.hp," turn ",w.turn)
		for p in f.raiders():
			print(p.kind," ",p.cell," ap ",p.ap," hp ",p.hp," energy ",p.energy)
		for p in w.estate.troops(w):
			print(p.profession.id," ",p.cell," ",p.order," ",p.energy)
	print("defense core=",f.s.core," soldiers=",w.estate.troops(w).size()," pts=",f.s.points," result=",f.s.report)
	check(f.s.wins==1 and w.lord.hp>0 and f.s.core>0,"Оборона без ручного устранения противников")

func load_test():
	setup()
	for i in 66:
		var cell: Vector2i = f.vacant(w,Vector2i(-10+i%15,-11+floori(i/15.0)),6)
		w.spawn_person("sword",cell,false,w.names.values()[0],w.names.values()[1],[])
	var p = f.enemies[0]
	p.energy = 1
	var before: int = Time.get_ticks_msec()
	for i in 3:
		w.finish_turn()
	check(p.energy>1 and w.residents.size()+f.enemies.size()+1==100,"Восстановление сил у 100 участников")
	print("test=100 ticks_ms=",Time.get_ticks_msec()-before)

func input_key(receiver,code: Key,unicode := 0):
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.unicode = unicode
	e.pressed = true
	receiver._input(e)

func clicks():
	if not gui:
		return
	setup()
	input_key(g,KEY_END)
	await frame("recruit")
	check(g.estate_page=="defense","End открывает оборону")
	for id in ["tab:command","tab:walls","tab:scout","tab:forge","tab:fallen","tab:hire","unit:spear"]:
		var button := "war/"+str(id)
		check(g.buttons.has(button),"Кнопка "+button)
		if not g.buttons.has(button):
			return
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = g.buttons[button].get_center()
		event.pressed = true
		g._input(event)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
	check(g.unit_id=="spear","Выбор бойца мышью")
	input_key(g,KEY_END)
	check(g.estate_page=="","End закрывает оборону")
	g.free()
	var menu = load("res://game/session.tscn").instantiate()
	menu.folder = "user://invasion-test-"+str(Time.get_ticks_usec())
	root.add_child(menu)
	menu.select_action("seed")
	for symbol in "Лес-71":
		input_key(menu,KEY_UNKNOWN,symbol.unicode_at(0))
	input_key(menu,KEY_ENTER)
	await frame("key")
	menu.select_action("new")
	check(menu.game.world.front.s.key=="Лес-71","Ключ из меню")
	menu.free()

func battle_load(zoom: int) -> Array:
	setup()
	end_dome()
	while f.enemies:
		f.remove(w,f.enemies.back())
	w.paths.set_point_solid(b.wolf.cell,false)
	b.wolf.hp = 0
	for p in w.residents:
		w.paths.set_point_solid(p.cell,false)
	w.residents.clear()
	for i in 49:
		var cell: Vector2i = f.vacant(w,Vector2i(-5+i%10,4+floori(i/10.0)),8)
		w.spawn_person("sword",cell,false,w.names.values()[0],w.names.values()[1],[])
	for i in 50:
		f.spawn(w,"skeleton",Vector2i(-5+i%10,-4-floori(i/10.0)),Vector2i.MAX,"normal",0,true)
	g.zoom = zoom
	g.territory = true
	g.focus = Vector2(2100,800) if zoom==0 else Vector2.ZERO
	b.observe(w)
	var before: int = Time.get_ticks_msec()
	w.finish_turn()
	if not w.turn:
		w.finish_turn()
	var result := []
	for p in [w.lord]+w.residents+f.enemies:
		result.append([p.uid,p.cell,p.hp,p.energy,p.ap])
	print("test=100 battle_ms=",Time.get_ticks_msec()-before," turn=",w.turn," survivors=",result.size())
	check(w.turn==1 and result.size()<=100 and result.any(func(row): return row[3]<100),"Общий ход сражения")
	return result

func relief():
	setup()
	fortify()
	end_dome()
	var fighter = w.estate.troops(w)[0]
	var medic = w.residents[0]
	f.reward(w,"medic_book")
	check(not w.estate.train(w,medic,"medic"),"Книга лекаря")
	b.strike(w,b.wolf,fighter,9999,0)
	var row: Dictionary = a.s.fallen[fighter.uid]
	a.command_medic(w,medic,row)
	for i in 10:
		if row.stable:
			break
		w.finish_turn()
	check(row.stable and not row.dead,"Стабилизация лекарем")
	var collector = w.estate.troops(w).back()
	var nearest: Vector2i = f.vacant(w,collector.cell,2)
	var victim = f.spawn(w,"goblin",nearest)
	b.strike(w,w.lord,victim,9000,0)
	var other = f.spawn(w,"goblin",nearest)
	b.strike(w,w.lord,other,9000,0)
	w.lord.talent = w.talents.filter(func(t): return t.id=="loot")[0]
	f.loot.goblin.chance = 100
	f.loot.goblin2.chance = 0
	g.open_estate("defense")
	g.section = "command"
	g.picked = [collector.uid]
	check(g.defense_action("order:trophy")=="" and g.choosing_trophies,"Выбор области сбора")
	await frame("trophies")
	if gui:
		var button := "war/collect_at:0"
		check(g.buttons.has(button),"Кнопка выбора места сбора")
		if g.buttons.has(button):
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.position = g.buttons[button].get_center()
			event.pressed = true
			g._input(event)
	else:
		g.defense_action("collect_at:0")
	check(collector.order=="trophy","Командир идёт за трофеями")
	g.estate_page = ""
	for i in 20:
		if w.estate.supply_count(w,"gold_coin"):
			break
		w.finish_turn()
	check(w.estate.supply_count(w,"gold_coin")>0 and w.estate.supply_count(w,"war_book")==0 and b.bodies.is_empty(),"Доставка без бонуса лорда")

func previous_slot():
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].begins_with("session-test-") or not args[0].trim_prefix("session-test-").is_valid_int():
		return
	var prior := Archive.new("user://"+args[0])
	var record: Dictionary = prior.read_slot(5)
	var next = Meadow.instantiate()
	check(record.has("data") and record.data.has("estate") and not record.data.has("front") and Snapshot.restore(next,record.data),"Загрузка исходного слота 0.2")
	check(next.world.MAP.size==Vector2i(129,129) and next.world.front.s.dens.size()==7,"Расширение карты 0.2")
	var fresh := Archive.new("user://invasion-test-"+str(Time.get_ticks_usec()))
	check(fresh.write_slot(0,next,"Переход",5.0),"Запись продолженной партии в отдельный слот")
	var loaded = Meadow.instantiate()
	var data: Dictionary = fresh.read_slot(0).get("data",{})
	check(Snapshot.restore(loaded,data) and loaded.world.front.s==next.world.front.s and loaded.world.estate.s==next.world.estate.s,"Переход между версиями с повторной загрузкой")
	loaded.world.finish_turn()
	loaded.free()
	next.free()

func run():
	previous_slot()
	await clicks()
	await geography()
	await relief()
	check(battle_load(0)==battle_load(2),"Масштаб и камера не меняют исход")
	await troops()
	archery()
	siege()
	await defense()
	load_test()
	print("trial checks=",checks," failures=",failures)
	quit(1 if failures>0 else 0)

extends SceneTree

const OAK := Vector2i(-10,8)
const BIRCH := Vector2i(12,6)
var bag
var game
var w
var wood
var p
var failures := 0
var completed := 0
var graphical := DisplayServer.get_name()!="headless"

func _initialize():
	run.call_deferred()

func check(ok: bool, subject: String):
	if not ok:
		failures += 1
		push_error(subject)

func frame(name := ""):
	await process_frame
	await process_frame
	if graphical:
		await RenderingServer.frame_post_draw
		if name!="":
			check(root.get_texture().get_image().save_png("res://.godot/inventory-"+name+".png")==OK,name)

func key(code: Key):
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	game._input(event)

func mouse(point: Vector2, right := false):
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT if right else MOUSE_BUTTON_LEFT
	event.position = point
	event.pressed = true
	game._input(event)

func click(id: String):
	await frame()
	if graphical:
		check(game.buttons.has(id),"Нет кнопки "+id)
		if game.buttons.has(id):
			mouse(game.buttons[id].get_center())
	elif id.begins_with("open_bag_"):
		game.work_command(id)
	else:
		game.sync_choice(game.bag_rows())
		game.command(id)

func setup(before_build := false):
	if is_instance_valid(game):
		game.free()
	game = load("res://game/meadow.tscn").instantiate()
	root.add_child(game)
	w = game.world
	wood = w.wood
	bag = w.inventory
	game.command("auto")
	game.command("begin")
	for t in w.talents:
		if t.id=="wood":
			w.lord.prepare(t)
	if before_build:
		return
	check(w.place("house",Vector2i(-6,1))=="","Дом")
	check(w.place("portal",Vector2i(0,-7))=="","Портал")
	check(w.place("dome",Vector2i(6,1))=="","Купол")
	game.first_summon(true)
	game.return_to_lord()
	p = w.residents[0]
	check(wood.trees[OAK].data.title=="Дуб" and wood.trees[BIRCH].data.title=="Берёза","Породы")

func scrolls():
	setup(true)
	var site := Vector2i(-6,1)
	var ap: int = w.lord.ap
	w.food.ground[site] = 2
	check(w.placement_error("house",site)!="","Нельзя застроить запас")
	w.food.ground.clear()
	key(KEY_E)
	await click("search")
	var letter := InputEventKey.new()
	letter.pressed = true
	letter.physical_keycode = KEY_L
	letter.unicode = "д".unicode_at(0)
	game._input(letter)
	key(KEY_ENTER)
	check(game.bag_query=="д" and game.bag_rows().size()<bag.size(),"Поиск")
	await click("clear")
	await click("row_4")
	await click("bind_2")
	await click("use")
	check(game.build=="house" and not game.bag_open,"Выбор свитка дома")
	game.select_cell(site)
	check(bag.hotbar[2]==0 and bag.count("core")==0 and bag.count("house")==0 and w.lord.ap==ap,"Установка дома с ядром")
	completed += 1

func goods():
	setup()
	var here: Vector2i = w.lord.cell
	var ap: int = w.lord.ap
	var travel := [w.lord.travel_cost(true),w.lord.run_cost()]
	check(bag.size()==3 and bag.SLOTS.size()==12 and bag.equipped("main").id=="knife","Стартовые вещи")
	var space: int = bag.free_space(w)
	w.lord.rank = "iron"
	check(bag.free_space(w)>space,"Объём по рангу")
	w.lord.rank = "wood"
	w.food.ground[here] = 15
	w.ranks.wood.litres = bag.used()+9
	key(KEY_E)
	await click("tab_1")
	await click("more")
	await click("pickup")
	check(bag.count("berries")==2 and w.lord.ap==ap-w.rules.pickup_ap,"Подобрать две")
	key(KEY_ESCAPE)
	key(KEY_Q)
	check(bag.count("berries")==9 and w.food.ground[here]==6 and bag.free_space(w)==0,"Частичный подбор")
	check(travel==[w.lord.travel_cost(true),w.lord.run_cost()],"Загрузка и движение")
	ap = w.lord.ap
	key(KEY_Q)
	check(w.lord.ap==ap and w.food.history.front().inventory,"Переполнение")
	key(KEY_K)
	await frame("history")
	await click("open_bag_0")
	check(game.bag_open and game.overlay=="","Из журнала в инвентарь")
	await click("row_3")
	await click("more")
	await click("split")
	check(bag.size()==5 and bag.count("berries")==9,"Деление стопки")
	await click("merge")
	await click("sort")
	check(bag.size()==4 and w.lord.ap==ap and bag.count("berries")==9,"Бесплатные действия")
	w.rules.berries_ground_turns = 2
	for i in 4:
		w.finish_turn()
	check(w.food.ground.get(here,0)<6 and bag.count("berries")==9,"Заморожено только внутри сумки")
	w.ranks.wood.litres = 1000
	game.bag_sort = 0
	wood.ground[here] = 3
	key(KEY_Q)
	check(bag.count("logs")==3 and bag.size()==5,"Объединение при подборе")
	await click("row_3")
	await click("more")
	await click("stage")
	await click("row_4")
	await click("max")
	await click("stage")
	await click("drop")
	ap = w.lord.ap
	var dest := here+Vector2i.RIGHT
	check(bag.drop_error(w,here+Vector2i(3,0),game.basket)!="","Дальность выгрузки")
	await frame("drop")
	mouse(game.field.to_global(game.iso(dest)))
	check(not game.bag_open and w.food.ground.get(dest)==2 and wood.ground.get(dest)==3 and w.lord.ap==ap-w.rules.unload_ap,"Выгрузка двух видов")
	w.lord.cell = Vector2i(9,8)
	key(KEY_E)
	await click("row_3")
	await click("more")
	await click("store")
	check(w.food.stock==2 and bag.linked(w),"Доставка издалека")
	await click("tab_2")
	await frame("house")
	await click("withdraw")
	check(w.food.stock==1,"Забрать одну")
	w.lord.cell = Vector2i(31,31)
	ap = w.lord.ap
	bag.exchange(w,bag.at_home(w)[0],1,true)
	check(w.food.stock==1 and w.lord.ap==ap,"Обмен за границей запрещён")
	completed += 1

func tools():
	setup()
	var ap: int = w.lord.ap
	var knife: Dictionary = bag.equipped("main")
	wood.axes = 3
	wood.rack[0].durability = 4
	var first: Dictionary = wood.rack[0]
	var second: Dictionary = wood.rack[1]
	bag.exchange(w,first,1,true)
	bag.exchange(w,second,1,true)
	check(wood.axes==1 and bag.size()==5 and w.lord.ap==ap-2*w.rules.exchange_ap,"Два разных топора")
	key(KEY_E)
	await click("row_3")
	await click("prefer")
	await click("bind_1")
	await click("key_1")
	key(KEY_Y)
	key(KEY_E)
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_Y
	ev.alt_pressed = true
	ev.pressed = true
	game._input(ev)
	check(bag.equipped("main")==first and w.lord.ap==ap-2*w.rules.exchange_ap-w.rules.equip_ap,"Alt+Y и надевание")
	key(KEY_E)
	await click("row_4")
	if graphical:
		await frame()
		game.set_process(false)
		game.pointer = game.buttons.row_4.get_center()
		game.queue_redraw()
		await frame("compare")
		game.set_process(true)
	await click("row_1")
	await click("equip")
	key(KEY_E)
	w.lord.cell = OAK+Vector2i.UP
	w.finish_turn()
	check(w.start_work("chop",OAK)=="" and bag.equipped("main")==first,"Предпочтение")
	w.work_step()
	game.cancel()
	check(first.durability==3 and bag.equipped("main")==knife,"Износ и возврат после отмены")
	wood.trees[OAK].stage = "process"
	wood.trees[OAK].done = wood.trees[OAK].data.process-1
	var tree: Dictionary = bag.nearby(w).filter(func(e): return e.id=="trunk")[0]
	bag.collect(w,tree)
	check(wood.trees[OAK].stage=="root" and bag.count("trunk")==1,"Пень остаётся")
	var dest: Vector2i = w.lord.cell+Vector2i.RIGHT
	bag.drop(w,dest,{bag.items.back().uid:1})
	check(w.start_work("chop",dest)=="","Продолжить обработку")
	w.work_step()
	check(wood.ground.has(dest) and not wood.trees.has(dest) and bag.equipped("main")==knife,"Нет второго пня, экипировка возвращена")
	bag.exchange(w,first,1,false)
	check(wood.rack.back().durability==2 and bag.hotbar[1]==0,"Сохранение прочности и очистка панели")
	completed += 1

func contact():
	setup()
	var axe: Dictionary = wood.rack.front()
	axe.durability = 7
	bag.exchange(w,axe,1,true)
	bag.add(bag.create("berries",18))
	bag.add(bag.create("logs",3))
	key(KEY_E)
	await click("row_3")
	await frame("bag")
	await click("give")
	await frame("give")
	await click("person_0")
	check(p.order=="meet" and p.axe==0 and bag.count("axe")==1,"Передача на расстоянии запрещена")
	for i in 6:
		w.finish_turn()
		if p.order=="":
			break
	check(w.March.distance(p.cell,w.lord.cell)==1 and p.order=="","Прибытие")
	var ap: int = w.lord.ap
	key(KEY_E)
	await click("give")
	await click("person_0")
	check(p.axe==7 and bag.count("axe")==0 and w.lord.ap==ap-w.rules.handoff_ap,"Личная передача")
	var berries: Dictionary = bag.items[3]
	bag.give(w,berries.uid,2,p)
	bag.give(w,bag.items[4].uid,1,p)
	check(p.cargo==2 and not p.logs and bag.count("logs")==3,"Один вид груза")
	key(KEY_E)
	await frame("hud")
	completed += 1

func loose_items():
	setup()
	var here: Vector2i = w.lord.cell
	var cell := here+Vector2i.RIGHT
	w.objects[cell] = "R"
	w.paths.set_point_solid(cell)
	var stone: Dictionary = bag.nearby(w).filter(func(e): return e.id=="rock")[0]
	bag.collect(w,stone)
	check(w.free_cell(cell) and bag.count("rock")==1,"Валун освобождает проход")
	bag.drop(w,cell,{bag.items.back().uid:1})
	check(not w.free_cell(cell) and w.objects.get(cell)=="R","Валун снова занимает клетку")
	var axe: Dictionary = wood.rack.front()
	axe.durability = 1
	bag.exchange(w,axe,1,true)
	bag.drop(w,here,{axe.uid:1})
	check(bag.ground.has(here) and bag.count("axe")==0,"Топор на земле")
	bag.collect(w,bag.nearby(w).filter(func(e): return e.id=="axe")[0])
	check(bag.find(axe.uid).durability==1 and not bag.ground.has(here),"Подбор конкретного экземпляра")
	w.lord.cell = OAK+Vector2i.UP
	check(not bag.nearby(w).any(func(e): return e.cell==OAK),"Дерево с корнями остаётся на месте")
	w.finish_turn()
	bag.equip(w,axe.uid)
	w.start_work("chop",OAK)
	w.work_step()
	w.end_work()
	bag.equip(w,axe.uid)
	check(bag.equipped("main").is_empty() and bag.find(axe.uid).durability==0,"Снять сломанный инструмент")
	completed += 1

func run():
	await scrolls()
	loose_items()
	await goods()
	await tools()
	await contact()
	check(completed==5,"Все сценарии инвентаря завершились")
	print("Inventory checks: %d failures" % failures)
	quit(1 if failures else 0)

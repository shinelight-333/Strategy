extends SceneTree

var s
var archive
var failures := 0
var checks := 0
var graphical := DisplayServer.get_name()!="headless"
var folder := "user://session-test-"+str(Time.get_ticks_usec())

func _initialize():
	run.call_deferred()

func check(ok: bool, subject: String):
	checks += 1
	if not ok:
		failures += 1
		push_error(subject)

func start():
	s = load("res://game/session.tscn").instantiate()
	s.folder = folder
	root.add_child(s)
	archive = s.archive

func frame(id := ""):
	await process_frame
	await process_frame
	if graphical:
		await RenderingServer.frame_post_draw
		if id!="":
			check(root.get_texture().get_image().save_png("res://.godot/session-"+id+".png")==OK,id)

func key(code: Key):
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	s._input(event)

func mouse(point: Vector2):
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	s._input(event)

func choose(id: String):
	if graphical:
		await frame()
		check(s.buttons.has(id),"Нет кнопки "+id)
		if s.buttons.has(id):
			mouse(s.menu_transform()*s.buttons[id].get_center())
	else:
		s.select_action(id)

func village():
	s.game.command("auto")
	s.game.command("begin")
	var w = s.game.world
	w.lord.prepare(w.talents[0])
	check(w.place("house",Vector2i(-6,1))=="","Дом")
	check(w.place("portal",Vector2i(0,-7))=="","Портал")
	check(w.place("dome",Vector2i(6,1))=="","Купол")
	check(w.summon()=="","Призыв")
	w.store_group(1,w.residents.slice(0,2))
	var bush := Vector2i(2,8)
	var zone = w.logistics.draft(w,"gather",bush)
	zone.permanent = true
	check(w.issue(w.recall_group(1),"gather",bush,false,false,zone)=="","Общая зона")
	w.finish_turn()
	w.battle.bodies.append({"cell":Vector2i(3,1),"expires":w.elapsed()+640,"night":false})
	w.inventory.add(w.inventory.create("berries",5))
	w.inventory.house.append(w.inventory.create("water",3))
	w.supplies.gold = 21
	w.wood.trees[Vector2i(-10,8)].done = 14
	w.food.ground[Vector2i(0,1)] = 9
	w.battle.rolls.seed = 1844

func roundtrip():
	var w = s.game.world
	var before = archive.Snapshot.capture(s.game).duplicate(true)
	var minutes: int = w.cycle.minutes
	var rand_next: int = w.battle.rolls.randi()
	w.supplies.gold = 0
	key(KEY_F9)
	check(s.game.world!=w,"Новая сцена")
	var restored = s.game.world
	var after = archive.Snapshot.capture(s.game)
	for k in before:
		check(before[k]==after[k],"Совпадение "+k)
	check(restored.cycle.minutes==minutes and restored.battle.rolls.randi()==rand_next,"Время и случайные события боя")
	check(restored.lord.pack==restored.inventory and restored.food.wood==restored.wood,"Общие хранилища")
	var team = restored.recall_group(1)
	check(team.size()==2 and is_same(team[0].zone,team[1].zone) and is_same(team[0].zone,restored.logistics.saved.values()[0]),"Ссылки на одну зону")
	check(restored.logistics.team(restored,team[0].zone).size()==2,"Общая задача")
	var paths_ok := true
	for x in range(-32,33):
		for y in range(-32,33):
			var cell := Vector2i(x,y)
			if restored.free_cell(cell)!=w.free_cell(cell):
				paths_ok = false
	check(paths_ok,"Проходимость всех клеток")
	restored.finish_turn()
	check(restored.turn==w.turn+1,"Игра идёт после восстановления")

func underway():
	var bush := Vector2i(2,8)
	var w = s.game.world
	var path = w.approach_path(bush,1)
	check(not path.is_empty(),"Путь к кусту")
	s.game.route.assign(path)
	s.game.menu_target = bush
	check(s.save_slot(0) and s.load_slot(0) and s.page=="pause","Маршрут на паузе")
	check(s.game.route==path and s.game.menu_target==bush,"Путь и выбранная цель")
	w = s.game.world
	w.lord.cell = path.back()
	s.game.route.clear()
	w.food.ripe[bush] = w.rules.berry_max
	check(w.start_work("gather",bush)=="","Начало личной работы")
	var ap: int = w.lord.ap
	w.dome_end = 0
	w.paths.fill_solid_region(w.footprint("dome",w.placed.dome),false)
	check(s.save_slot(0) and s.load_slot(0) and s.page=="pause","Личная работа на паузе")
	w = s.game.world
	check(w.lord.ap==ap and w.work.get("cell")==bush,"Сохранение ОД и цели работы")
	check(w.free_cell(w.placed.dome) and w.dome_end==0,"Купол уже истёк")
	w.work_step()
	check(w.food.ripe[bush]<w.rules.berry_max,"Работа продолжается")
	check(s.load_slot(5) and s.page=="","Возврат к быстрой записи")

func interval_checks():
	s.seconds = 0.0
	s.open("pause")
	s.tick(700)
	check(s.seconds==0,"Пауза")
	s.open("")
	s.game.shop_open = true
	s.tick(700)
	s.game.shop_open = false
	check(s.seconds==0,"Магазин")
	s.tick(599)
	check(archive.slots[6].is_empty(),"Десять минут ещё не прошло")
	s.game.fight.seen = true
	var serial: int = archive.sequence
	s.tick(1)
	key(KEY_F5)
	check(not s.save_slot(0) and archive.sequence==serial,"Боевой запрет")
	s.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check(s.page=="leave" and archive.slots[9].is_empty(),"Предупреждение при выходе")
	key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	s.game.fight.seen = false
	s.tick(0)
	check(archive.latest()==6 and s.seconds==0,"Отложенная запись")
	for i in [7,8,6]:
		s.tick(600)
		check(archive.latest()==i,"Цикл автосохранений")
	s.seconds = 391.0
	check(s.save_slot(9),"Выходной слот")

func damaged():
	var current = s.game
	var f := FileAccess.open(archive.path(1),FileAccess.WRITE)
	f.store_string("broken")
	f.close()
	check(not s.load_slot(1) and s.game==current,"Обрыв записи")
	var bytes := FileAccess.get_file_as_bytes(archive.path(0))
	bytes[70] ^= 1
	f = FileAccess.open(archive.path(2),FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	check(not s.load_slot(2) and s.game==current,"Повреждение данных")
	bytes[4] = 15
	f = FileAccess.open(archive.path(3),FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	check(not s.load_slot(3) and archive.slots[3].error.begins_with("Другая"),"Другая версия")
	var slot: String = archive.path(0)
	check(DirAccess.rename_absolute(slot,slot+".bak")==OK and archive.read_slot(0).has("meta"),"Прерывание замены")
	check(s.save_slot(0),"Запись после прерывания")

func screen():
	s.open("pause")
	await choose("screen")
	await frame("screen")
	if graphical:
		for i in [1,2,0]:
			s.select_action("mode"+str(i))
			await frame()
			check(root.mode==s.MODES[i],"Режим экрана "+str(i))
	for i in [1,6]:
		s.select_action("size"+str(i))
		await frame()
		await choose("back")
		key(KEY_F10)
		await frame("scale"+str(s.percent))
		var g = s.game
		check(is_equal_approx(g.field.global_scale.x,g.ZOOMS[g.zoom]),"Масштаб карты не изменён")
		g.pointer = g.to_local(g.field.to_global(g.iso(g.world.lord.cell)))
		check(g.cursor_cell()==g.world.lord.cell,"Клетка под курсором")
		if graphical:
			s.pan = Vector2(720,405)*maxf(0,s.ui_factor()-1)
			await frame()
			mouse(g.to_global(g.buttons.pause.get_center()))
		else:
			key(KEY_F10)
		check(s.page=="pause","Мышь при новом масштабе")
		await choose("screen")
	s.select_action("size2")
	key(KEY_ESCAPE)

func run():
	start()
	await frame("menu")
	check(s.page=="home" and archive.latest()==-1,"Начало без сохранений")
	key(KEY_F9)
	check(s.page=="home","Пустой быстрый слот")
	await choose("new")
	check(not s.save_slot(0),"До выхода на поляну")
	village()
	await frame()
	var virtual := InputEventKey.new()
	virtual.pressed = true
	for physical in [KEY_NONE,KEY_PAUSE]:
		virtual.physical_keycode = physical
		for code in [KEY_L,KEY_ESCAPE,KEY_E,KEY_ESCAPE]:
			virtual.keycode = code
			root.push_input(virtual,true)
			check(s.page=="" and s.game.wait_open==(code==KEY_L) and s.game.bag_open==(code==KEY_E),"Горячая клавиша %d при физическом коде %d" % [code,physical])
	var input := InputEventKey.new()
	input.physical_keycode = KEY_G
	input.keycode = KEY_L
	input.pressed = true
	root.push_input(input,true)
	check(s.game.grid,"Событие окна обрабатывается ровно один раз")
	root.push_input(input,true)
	check(not s.game.grid,"Сетка выключается")
	key(KEY_F5)
	check(archive.latest()==5,"Быстрая запись")
	roundtrip()
	key(KEY_F10)
	await choose("save")
	await choose("slot0")
	check(archive.latest()==0,"Ручное сохранение")
	await choose("save")
	await choose("slot0")
	check(s.page=="overwrite","Подтверждение замены")
	await choose("yes")
	s.open("")
	underway()
	interval_checks()
	damaged()
	key(KEY_F10)
	await choose("load")
	await frame("errors")
	for i in [1,2,3]:
		check(s.save_slot(i),"Замена повреждённого файла")
	s.note = ""
	await frame("slots")
	await choose("slot9")
	check(s.seconds>=391 and s.seconds<400,"Остаток интервала")
	s.game.until_dawn = s.game.world.cycle.next_dawn()
	check(s.save_slot(4) and s.load_slot(4) and s.page=="pause","Ожидание после загрузки на паузе")
	var turn: int = s.game.world.turn
	await frame()
	check(s.game.world.turn==turn,"Пауза не делает ход")
	s.game.until_dawn = 0
	key(KEY_F10)
	s.game.world.lord.hp = 0
	s.tick(0.1)
	check(s.page=="defeat" and not s.save_slot(9),"Поражение")
	s.note = ""
	await frame("defeat")
	key(KEY_ENTER)
	check(s.game.world.lord.hp>0 and s.game.until_dawn>0,"Восстановление после поражения")
	s.game.until_dawn = 0
	await screen()
	s.free()
	start()
	check(s.percent==90 and archive.latest()==4,"Повторный запуск")
	await choose("resume")
	check(s.game.world.turn==turn and s.page=="pause","Игра закрыта, таймеры стоят")
	s.new_party()
	s.game.command("auto")
	s.game.command("begin")
	check(archive.latest(s.party)==-1,"Отдельная история новой партии")
	s.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check(archive.latest()==9 and archive.read_slot(9).meta.party==s.party,"Штатный выход")
	print("session checks=",checks," failures=",failures)
	quit(1 if failures else 0)

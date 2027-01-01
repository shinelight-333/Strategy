extends SceneTree

const BUSH := Vector2i(2,8)
const EDGE := Vector2i(-4,-8)
const OUTSIDE := Vector2i(-4,-14)
var failures := 0
var graphical := DisplayServer.get_name()!="headless"
var game
var w
var food
var p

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
			check(root.get_texture().get_image().save_png("res://.godot/"+name+".png")==OK,name)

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
	if not graphical:
		game.command(id)
	elif game.buttons.has(id):
		mouse(game.buttons[id].get_center())
	else:
		check(false,"Нет кнопки "+id)

func setup():
	if is_instance_valid(game):
		game.free()
	game = load("res://game/meadow.tscn").instantiate()
	root.add_child(game)
	w = game.world
	game.command("auto")
	game.command("begin")
	for t in w.talents:
		if t.id=="wood":
			w.lord.prepare(t)
	check(w.place("house",Vector2i(-6,1))=="","Дом")
	check(w.place("portal",Vector2i(0,-7))=="","Портал")
	check(w.place("dome",Vector2i(6,1))=="","Купол")
	game.first_summon(true)
	p = w.residents[0]
	food = w.food
	check(food.ripe.has(BUSH) and food.ripe.has(EDGE) and food.ripe.has(OUTSIDE),"Объекты карты")

func relocate(person, cell: Vector2i):
	w.paths.set_point_solid(person.cell,false)
	check(w.free_cell(cell) and cell!=w.lord.cell,"Свободное место в сценарии")
	person.cell = cell
	w.paths.set_point_solid(cell)

func cycle():
	setup()
	relocate(p,Vector2i(2,7))
	var r = w.rules
	var ap = p.ap
	var energy = p.energy
	check(w.issue([p],"gather",BUSH)=="","Начать сбор")
	check(p.ap==ap and w.turn==0 and food.stock==0,"Нет расхода на приказ")
	check(food.act_one(w,p) and food.ripe[BUSH]==r.berry_max-r.berry_batch,"Частичный сбор")
	check(food.ground[BUSH]==r.berry_batch and p.cargo==0 and p.ap==ap-r.gather_ap and p.energy==energy,"Ягоды сначала на земле")
	check(not food.act_one(w,p),"Ограничение круга при подборе")
	p.begin_round(2)
	check(food.act_one(w,p) and food.ground.is_empty() and p.cargo==r.berry_batch,"Подбор")
	check(p.travel_cost(false)>r.walk_ap and p.step_energy(false,p.energy)>0,"Влияние веса на ОД и силы")
	check(w.issue([p],"home")=="" and p.delivering and p.cargo==r.berry_batch,"Срочный отзыв с грузом")
	# Сбор и подбор разыграли по одному действию вручную. На шаг
	# с грузом остатка круга уже не хватает. Проверяем расход до восстановления.
	p.begin_round(3)
	var origin = p.cell
	check(food.act_one(w,p) and p.cell!=origin and p.energy<energy and food.stock==0,"Доставка требует движения")
	for i in 12:
		if p.order=="":
			break
		w.finish_turn()
	check(p.cargo==0 and food.stock==r.berry_batch and p.order=="","Разгрузка в доме")
	food.ripe[BUSH] = 0
	food.growth[BUSH] = 0
	for i in r.berry_growth_turns-1:
		w.finish_turn()
	check(food.ripe[BUSH]==0 and not w.free_cell(BUSH),"Пустой куст не исчез")
	w.finish_turn()
	check(food.ripe[BUSH]==1,"Первая новая ягода")
	for i in r.berry_growth_turns*r.berry_max:
		w.finish_turn()
	check(food.ripe[BUSH]==r.berry_max,"Созревание до предела")

func hauling():
	setup()
	var q = w.residents[1]
	relocate(p,Vector2i(2,7))
	relocate(q,Vector2i(3,8))
	var amount: int = p.berry_limit()+3
	food.ground[BUSH] = amount
	check(w.issue([p],"carry",BUSH)=="","Перенос")
	check(food.act_one(w,p) and p.cargo==p.berry_limit() and food.ground[BUSH]==3,"Остаток сверх грузоподъёмности")
	check(w.issue([q],"carry",BUSH)=="" and food.act_one(w,q) and q.cargo==3,"Остаток достался другому")
	p.energy = 0
	w.begin_next_round()
	w.finish_turn()
	check(p.recovering and p.order=="carry" and p.energy>0,"Вынужденный отдых с грузом")
	for i in 32:
		w.finish_turn()
		check(w.carried()+food.on_ground()+food.stock==amount,"Сохранность груза")
		if p.order=="" and q.order=="":
			break
	check(food.stock==amount and w.carried()==0 and food.ripe[BUSH]==w.rules.berry_max,"Возврат к переноске после отдыха без сбора")
	setup()
	food.stock = w.rules.house_capacity-2
	food.ground[BUSH] = 7
	check(w.issue([p],"carry",BUSH)=="","Доставка при нехватке места")
	for i in 25:
		w.finish_turn()
		if p.order=="":
			break
	check(food.stock==w.rules.house_capacity and food.on_ground()==5 and p.cargo==0,"Переполнение без потери ягод")
	check(w.issue([p],"gather",BUSH)!="","Дом заполнен")

func reassignment():
	setup()
	relocate(p,Vector2i(2,7))
	check(w.issue([p],"gather",BUSH)=="" and food.act_one(w,p),"Начат сбор перед заменой приказа")
	check(w.issue([p],"follow")=="" and p.order=="gather" and not p.replacement.is_empty(),"Отложенная смена задания")
	for i in 45:
		w.finish_turn()
		if p.order=="follow":
			break
	check(p.order=="follow" and p.zone.is_empty() and food.stock>=w.rules.berry_max and p.cargo==0,"Завершить куст и доставить весь урожай перед сменой")
	setup()
	relocate(p,Vector2i(2,7))
	food.ground[BUSH] = 4
	check(w.issue([p],"carry",BUSH)=="" and food.act_one(w,p),"Груз перед остановкой")
	check(w.issue([p],"stop")=="" and p.order=="" and p.cargo==4 and not p.delivering,"Остановка сохраняет груз")
	check(w.issue([p],"home")=="" and p.delivering,"Отзыв после остановки")
	for i in 15:
		w.finish_turn()
		if p.order=="":
			break
	check(food.stock==4 and p.cargo==0,"Доставка после остановки")

func resume_gathering():
	setup()
	relocate(p,Vector2i(2,7))
	check(w.issue([p],"gather",BUSH)=="","Сбор до утомления")
	p.energy = 0
	w.finish_turn()
	check(p.recovering and p.cargo>0 and p.order=="gather","Сборщик отдыхает с ягодами")
	var remaining: int = food.ripe[BUSH]
	for i in 35:
		w.finish_turn()
		if food.stock>0 and food.ripe[BUSH]<remaining:
			break
	check(food.stock>0 and food.ripe[BUSH]<remaining,"После отдыха работает в той же зоне")

func limits():
	setup()
	check(w.issue([p],"gather",OUTSIDE)!="" and p.order=="","Запрет за границей")
	check(w.issue([p],"gather",OUTSIDE,false,true)=="" and p.zone.outside,"Явное разрешение")
	for i in 25:
		w.finish_turn()
		if food.ripe[OUTSIDE]<w.rules.berry_max:
			break
	check(food.ripe[OUTSIDE]<w.rules.berry_max,"Сбор за границей с разрешением")
	w.issue([p],"stop")
	check(p.zone.is_empty() and w.issue([p],"gather",OUTSIDE)!="","Разрешение не переносится")
	setup()
	relocate(p,Vector2i(-1,11))
	for y in range(8,13):
		w.paths.set_point_solid(Vector2i(0,y))
	var unrestricted = w.March.route(w,p,Vector2i(1,11))
	var inside = w.March.route(w,p,Vector2i(1,11),true)
	check(unrestricted.any(func(cell): return not w.plot.has_point(cell)),"Кратчайший путь пересекает границу")
	check(not inside.is_empty() and inside.all(func(cell): return w.plot.has_point(cell)),"Обход внутри владения")
	setup()
	var second := Vector2i(-8,-4)
	var group = w.residents.slice(0,3)
	check(w.issue(group,"gather",EDGE)=="","Группа на сбор")
	for i in 42:
		w.finish_turn()
		for person in group:
			check(w.plot.has_point(person.cell) and person.cargo<=person.berry_limit(),"Граница и вес")
		if food.stock>0 and food.ripe[second]<w.rules.berry_max:
			break
	check(food.stock>0 and food.ripe[second]<w.rules.berry_max,"Смена источника в зоне и доставка")
	check(food.ripe[OUTSIDE]==w.rules.berry_max and food.ripe[BUSH]==w.rules.berry_max,"Другие участки не затронуты")

func controls():
	setup()
	await frame()
	click("mark_0")
	await frame("food-summary")
	click("berries")
	await frame()
	check(game.targeting and game.work_mode=="gather","Сбор из итогов")
	mouse(game.field.to_global(game.iso(BUSH)))
	await frame("food-zone")
	check(game.zone_open and not game.allow_outside and game.zone_center==BUSH,"Предпросмотр временной зоны")
	key(KEY_SPACE)
	click("outside")
	await frame()
	check(game.allow_outside and w.turn==0,"Изменение разрешения без хода")
	click("outside")
	await frame()
	click("zone_apply")
	await frame("food-route")
	check(p.order=="gather" and not p.zone.outside and w.turn==0,"Применение")
	for i in 16:
		key(KEY_SPACE)
		if p.cargo>0:
			break
	game.field.animate_steps(5)
	game.timeout = 0
	await frame("food-load")
	check(p.cargo>0 and food.stock==0,"Груз в пути")
	game.set_process(false)
	game.pointer = game.field.to_global(game.iso(BUSH)-Vector2(0,12))
	var alt := InputEventKey.new()
	alt.physical_keycode = KEY_ALT
	alt.keycode = KEY_ALT
	alt.pressed = true
	Input.parse_input_event(alt)
	await process_frame
	check(game.resource_at()==BUSH and Input.is_physical_key_pressed(KEY_ALT),"Подсказка куста по Alt")
	game.queue_redraw()
	await frame("food-tooltip")
	alt.pressed = false
	Input.parse_input_event(alt)
	game.set_process(true)
	key(KEY_ENTER)
	await frame("food-card")
	key(KEY_ESCAPE)
	for i in 22:
		key(KEY_SPACE)
		if food.stock>0:
			break
	game.field.animate_steps(5)
	await frame("food-home")
	check(food.stock>0 and food.journal.size()>=2,"Запасы и журнал")
	key(KEY_J)
	check(game.journal_folded,"Сворачивание журнала")
	key(KEY_J)
	key(KEY_X)
	key(KEY_C)
	check(game.targeting and game.work_mode=="carry","Команда переноса")
	food.ground[BUSH] = 3
	mouse(game.field.to_global(game.iso(BUSH)+Vector2(23,-1)))
	check(game.zone_open and game.zone_center==BUSH,"Выбор корзины на земле")
	key(KEY_ENTER)
	check(p.order=="carry" and p.zone.center==BUSH,"Подтверждение переноса с клавиатуры")
	key(KEY_B)
	key(KEY_ESCAPE)
	check(not game.targeting and p.order=="carry","Отмена выбора куста сохраняет приказ")
	key(KEY_TAB)
	key(KEY_F1)
	var before = food.stock
	key(KEY_F6)
	check(food.stock==mini(w.rules.house_capacity,before+w.rules.debug_berries),"Ресурсы в режиме разработки")

func run():
	cycle()
	hauling()
	reassignment()
	resume_gathering()
	limits()
	await controls()
	print("Harvest checks: ",failures," failures")
	quit(failures)

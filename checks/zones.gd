extends SceneTree

const OAK := Vector2i(-10,8)
const BIRCH := Vector2i(12,6)
const BUSH := Vector2i(2,8)
var game
var w
var wood
var p
var failures := 0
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
			check(root.get_texture().get_image().save_png("res://.godot/zones-"+name+".png")==OK,name)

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
	elif game.object_open:
		game.object_command(id)
	else:
		game.command(id)

func setup(gift := "wood"):
	if is_instance_valid(game):
		game.free()
	game = load("res://game/meadow.tscn").instantiate()
	root.add_child(game)
	w = game.world
	wood = w.wood
	game.command("auto")
	game.command("begin")
	for t in w.talents:
		if t.id==gift:
			w.lord.prepare(t)
	check(w.place("house",Vector2i(-6,1))=="","Дом")
	check(w.place("portal",Vector2i(0,-7))=="","Портал")
	check(w.place("dome",Vector2i(6,1))=="","Купол")
	game.first_summon(true)
	game.return_to_lord()
	p = w.residents[0]
	check(wood.trees[OAK].data.title=="Дуб" and wood.trees[BIRCH].data.title=="Берёза","Породы")

func move_to(person, cell: Vector2i):
	w.paths.set_point_solid(person.cell,false)
	check(w.free_cell(cell) and cell!=w.lord.cell,"Свободное место")
	person.cell = cell
	w.paths.set_point_solid(cell)

const YARD := Vector2i(6,7)
const EDGE := Vector2i(-4,-8)
const OUTER := Vector2i(-4,-14)

func limits():
	setup()
	var z: Dictionary = w.logistics.draft(w,"gather",EDGE)
	z.bounds = Rect2i(-5,-15,3,9)
	check(w.food.sources("gather",z,w)==[EDGE],"Ручные границы обрезаны по владению")
	z.outside = true
	check(OUTER in w.food.sources("gather",z,w),"Разрешение включает внешнюю часть")
	check(w.issue([p],"gather",BUSH,false,true,z)!="" and p.order=="","Нельзя выйти за ручные границы")
	z.outside = false
	z.condition = "turns"
	z.limit = 2
	z.permanent = true
	check(w.issue([p],"gather",EDGE,false,false,z)=="","Начать ограниченный приказ")
	var zone: Dictionary = p.zone
	p.energy = 0
	p.recovering = true
	w.finish_turn()
	check(p.order=="gather" and zone.progress==1,"Ход во время отдыха")
	var display: Dictionary = zone.duplicate(true)
	display.name = "Север"
	display.visible = false
	check(w.logistics.update_display(w,display,[p]) and zone.name=="Север" and zone.progress==1,"Оформление не обнуляет срок")
	w.finish_turn()
	check(p.order=="" and zone.closed and w.logistics.saved.size()==1,"Срок завершает даже при отдыхе")
	z = zone.duplicate(true)
	z.condition = "time"
	z.limit = (w.rules.start_minutes+w.elapsed()+w.rules.minutes_per_turn)%1440
	check(w.issue([p],"gather",EDGE,false,false,z)=="" and not p.zone.closed,"Повторное назначение")
	w.finish_turn()
	check(p.order=="" and w.logistics.saved.size()==1,"Время суток и отсутствие дублей")
	w.rules.start_minutes = 1435
	w.turn = 0
	z.limit = 5
	w.issue([p],"gather",EDGE,false,false,z)
	w.finish_turn()
	check(p.order=="gather","Переход через полночь")
	w.finish_turn()
	check(p.order=="","Остановка на следующий день")
	setup()
	var q = w.residents[1]
	move_to(p,BUSH+Vector2i.UP)
	move_to(q,BUSH+Vector2i.RIGHT)
	z = w.logistics.draft(w,"gather",BUSH)
	z.condition = "mine"
	z.limit = 7
	w.issue([p,q],"gather",BUSH,false,false,z)
	zone = p.zone
	for i in 4:
		w.finish_turn()
		if zone.closed:
			break
	check(zone.progress==7 and p.order=="" and q.order=="","Общая квота двух сборщиков")
	check(w.food.on_ground()+w.carried()+w.food.stock==7,"Добыча не исчезла после остановки")
	check(w.logistics.zones(w).is_empty(),"Временная зона удалена")

func saved_zone():
	setup("call")
	check(w.residents.size()==10,"Двойной призыв")
	game.choose(w.residents.duplicate())
	await frame()
	key(KEY_B)
	mouse(game.field.to_global(game.iso(BUSH)))
	await click("permanent")
	await click("role_9")
	await click("condition")
	await frame("ten")
	key(KEY_ENTER)
	check(w.residents[9].order=="carry" and w.logistics.saved.size()==1,"Выбор переносчика из второго ряда")
	for i in 20:
		w.finish_turn()
		if p.order=="":
			break
	check(w.residents.all(func(person): return person.order=="") and w.logistics.saved.size()==1,"Постоянная зона после завершения")
	var q = w.residents[1]
	game.choose([q])
	key(KEY_Z)
	await click("entry_0")
	check(game.crew==[q] and game.draft.porters.is_empty(),"Новый состав в постоянной зоне")
	await click("color_4")
	key(KEY_ENTER)
	check(q.order=="gather" and q.zone.color==4 and w.logistics.saved.size()==1,"Повторное назначение через список")
	key(KEY_Z)
	await click("entry_0")
	await click("color_2")
	var old: Dictionary = q.zone
	key(KEY_ENTER)
	check(is_same(old,q.zone) and q.zone.color==2,"Правка активной зоны без перезапуска")
	key(KEY_Z)
	await click("remove_0")
	await click("remove_0")
	check(w.logistics.saved.is_empty() and not q.zone.permanent,"Снятие закрепления")
	key(KEY_ESCAPE)
	key(KEY_X)
	check(w.logistics.zones(w).is_empty(),"После остановки временная зона исчезает")

func delivery():
	setup()
	check(w.logistics.add_yard(w,OUTER)!="" and w.logistics.add_yard(w,OAK)!="","Запрет площадки на дереве и за пределами")
	check(w.logistics.add_yard(w,YARD)=="" and w.logistics.add_yard(w,YARD)!="","Назначение площадки")
	var z: Dictionary = w.logistics.draft(w,"carry",BUSH)
	var usual: int = p.load_limit()
	z.overload = true
	move_to(p,BUSH+Vector2i.UP)
	w.food.ground[BUSH] = usual+2
	w.food.stock = w.rules.house_capacity-1
	var before: int = w.food.stock
	check(w.issue([p],"carry",BUSH,false,false,z)=="" and w.food.act_one(w,p),"Перенос с разрешением")
	check(p.cargo==usual+2 and p.load_ratio()>1 and p.cargo<=p.load_limit(),"Разрешённый перегруз")
	check(p.travel_cost(false)>w.rules.walk_ap+w.rules.load_ap and p.step_energy(false,p.energy)>w.rules.load_energy,"Цена перегруза")
	var partial := false
	var yard: Dictionary = w.logistics.yards[YARD]
	for i in 70:
		w.finish_turn()
		check(w.food.stock-before+w.carried()+yard.berries+w.food.on_ground()==usual+2,"Сохранность на маршруте")
		if w.food.stock==w.rules.house_capacity and p.cargo>0 and yard.berries==0:
			partial = true
		if p.order=="":
			break
	check(partial and yard.berries==usual+1 and w.March.distance(p.cell,YARD)<=1,"Физическая доставка остатка после дома")
	check(p.load_limit()==usual and p.order=="","Перегруз не переносится")
	w.logistics.remove_yard(w,YARD)
	check(w.food.ground.get(YARD,0)==usual+1 and w.logistics.yards.is_empty(),"Закрытие площадки без потерь")
	setup()
	w.logistics.add_yard(w,YARD)
	yard = w.logistics.yards[YARD]
	yard.berries = w.rules.yard_capacity-1
	wood.stock = w.rules.wood_capacity
	wood.ground[OAK] = 4
	check(w.issue([p],"logs",OAK)=="","Доставка на последнее место")
	for i in 40:
		w.finish_turn()
		if p.order=="":
			break
	check(yard.logs==1 and w.food.on_ground(true)==3 and p.order=="","Площадка заполнена без потери остатка")
	check(w.issue([p],"logs",OAK)!="","Больше нет места")

func decay():
	setup()
	w.logistics.add_yard(w,YARD)
	var yard: Dictionary = w.logistics.yards[YARD]
	yard.berries = 10
	w.food.ground[BUSH] = 10
	w.food.stock = 10
	wood.ground[OAK] = 10
	w.rules.berries_ground_turns = 2
	w.rules.berries_yard_turns = 4
	w.rules.berries_house_turns = 6
	for i in 6:
		w.finish_turn()
		if i==1:
			check(w.food.ground[BUSH]<10 and yard.berries==10 and w.food.stock==10,"На земле портится быстрее")
		if i==3:
			check(yard.berries<10 and w.food.stock==10,"Порча на площадке")
	check(w.food.stock<10 and wood.ground[OAK]==10,"Порча в доме и разные материалы")
	check(w.food.history[0].category=="Потери","Событие порчи")

func rectangle(a: Vector2i,b: Vector2i):
	mouse(game.field.to_global(game.iso(a)))
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = false
	event.position = game.field.to_global(game.iso(b))
	game._input(event)

func rename_zone(title: String):
	for letter in title:
		var event := InputEventKey.new()
		event.unicode = letter.unicode_at(0)
		event.pressed = true
		game._input(event)
	key(KEY_ENTER)

func teams():
	setup()
	await frame()
	key(KEY_P)
	await frame("placement")
	mouse(game.field.to_global(game.iso(YARD)))
	check(w.logistics.yards.has(YARD) and game.overlay=="zones","Площадка с карты")
	key(KEY_ESCAPE)
	game.choose(w.residents.slice(0,3))
	await frame()
	key(KEY_L)
	mouse(game.field.to_global(game.iso(OAK)))
	await click("rename")
	rename_zone("Западная роща")
	await click("permanent")
	await click("role_2")
	await click("outline")
	rectangle(Vector2i(-12,6),Vector2i(-8,10))
	await click("overload")
	await click("condition")
	await click("condition")
	await click("minus")
	await frame("editor")
	check(game.draft.name=="Западная роща" and game.draft.bounds==Rect2i(-12,6,5,5) and game.draft.condition=="deliver","Имя, прямоугольник и условие")
	key(KEY_ENTER)
	var team: Dictionary = p.zone
	check(team.get("permanent",false) and w.residents[2].order=="logs","Третий житель только переносит")
	game.choose(w.residents.slice(3,5))
	await frame()
	key(KEY_B)
	mouse(game.field.to_global(game.iso(BUSH)))
	await click("color_2")
	await click("role_4")
	await click("condition")
	await click("condition")
	await frame("berries")
	key(KEY_ENTER)
	check(w.residents[3].order=="gather" and w.residents[4].order=="carry" and w.turn==0,"Три и два без расхода хода")
	key(KEY_U)
	await frame("map")
	key(KEY_Z)
	await frame("catalog")
	await click("eye_0")
	check(not team.visible,"Скрытие зоны")
	await click("eye_0")
	key(KEY_ESCAPE)
	w.food.stock = w.rules.house_capacity
	wood.stock = w.rules.wood_capacity
	var yard: Dictionary = w.logistics.yards[YARD]
	var waiting := false
	for i in 90:
		w.finish_turn()
		waiting = waiting or w.residents[2].waiting
		check(w.residents[2].axe==0,"Переносчик не рубит")
		if yard.logs>0 and yard.berries>=10 and w.residents[4].order=="":
			break
	check(waiting and yard.logs>0 and yard.berries>=10,"Ожидание переносчиком и доставка двух грузов")
	check(w.residents[3].order=="" and w.residents[4].order=="","Общая цель доставки ягод")
	check(wood.trees[Vector2i(-10,12)].done==0 and wood.trees[Vector2i(-10,12)].stage=="fell","Соседнее дерево вне прямоугольника сохранено")
	game.field.animate_steps(5)
	await frame("delivered")
	key(KEY_K)
	await frame("journal")
	var before: int = game.filtered_events().size()
	await click("filter_3")
	check(game.filtered_events().size()<before,"Фильтр добычи")
	await click("all_events")
	check(game.filtered_events().size()==before,"Возврат истории")
	await click("page_next")
	check(game.page==1,"Страницы журнала")
	key(KEY_ESCAPE)
	key(KEY_Z)
	await click("entry_0")
	check(game.zone_open and game.draft.name=="Западная роща","Повторное открытие зоны")
	await click("color_3")
	key(KEY_ESCAPE)
	check(team.color!=3,"Отмена изменения")
	game.choose(w.residents.slice(0,3))
	w.food.ripe[BUSH] = w.rules.berry_max
	key(KEY_B)
	await frame()
	mouse(game.field.to_global(game.iso(BUSH)))
	await frame()
	key(KEY_ENTER)
	check(p.order=="gather" or p.replacement.get("action","")=="gather","Переназначение группы")

func run():
	limits()
	delivery()
	decay()
	await saved_zone()
	await teams()
	print("Zone checks: ",failures," failures")
	quit(failures)

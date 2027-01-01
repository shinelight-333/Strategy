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
			check(root.get_texture().get_image().save_png("res://.godot/timber-"+name+".png")==OK,name)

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
	if graphical:
		check(game.buttons.has(id),"Нет кнопки "+id)
		if game.buttons.has(id):
			mouse(game.buttons[id].get_center())
	elif game.object_open:
		game.object_command(id)
	else:
		game.command(id)

func setup():
	if is_instance_valid(game):
		game.free()
	game = load("res://game/meadow.tscn").instantiate()
	root.add_child(game)
	w = game.world
	wood = w.wood
	game.command("auto")
	game.command("begin")
	for t in w.talents:
		if t.id=="wood":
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

func equip_lord():
	w.lord.cell = Vector2i(-6,4)
	var axes: int = wood.axes
	check(w.take_axe()=="" and w.lord.axe>0 and wood.axes==axes-1,"Выдача топора")
	w.lord.cell = OAK+Vector2i.UP

func personal():
	setup()
	check(w.start_work("chop",OAK)!="" and w.turn==0,"Дистанционная рубка запрещена")
	equip_lord()
	var t: Dictionary = wood.trees[OAK]
	var ap: int = w.lord.ap
	var energy: int = w.lord.energy
	var axe: int = w.lord.axe
	check(w.start_work("chop",OAK)=="" and w.lord.ap==ap,"Начать рубку")
	w.work_step()
	check(t.done>0 and w.lord.ap==ap-w.rules.cut_ap and w.lord.energy==energy-w.rules.cut_energy and w.lord.axe==axe-1,"Затраты за удар")
	game.cancel()
	var done: int = t.done
	w.finish_turn()
	check(w.work.is_empty() and t.done==done,"Сохранение прогресса")
	for i in w.rules.tree_heal_delay:
		w.finish_turn()
	check(t.done<done,"Восстановление живого дерева")
	w.start_work("chop",OAK)
	for i in 16:
		if t.stage=="process":
			break
		w.work_step()
	check(t.stage=="process" and wood.ground.is_empty() and not w.free_cell(OAK),"Ствол до обработки")
	for i in 16:
		if w.work.is_empty():
			break
		w.work_step()
	check(t.stage=="root" and wood.ground.get(OAK,0)>=t.data.logs and wood.stock==0 and w.work.is_empty(),"Пень и брёвна без автоподбора")
	var logs: int = wood.ground.get(OAK,0)
	check(w.start_work("root",OAK)=="","Начать корчевание")
	for i in 16:
		if w.work.is_empty():
			break
		w.work_step()
	check(wood.ground.get(OAK,0)>logs and not wood.trees.has(OAK) and w.free_cell(OAK),"Пень удалён, клетка свободна")
	w.lord.cell = BUSH+Vector2i.LEFT
	check(w.start_work("gather",BUSH)=="","Личный сбор")
	for i in 10:
		if w.work.is_empty():
			break
		w.work_step()
	check(w.food.ripe[BUSH]==0 and w.food.ground.get(BUSH,0)==w.rules.berry_max and w.food.stock==0,"Лорд оставляет ягоды на земле")

func transfer():
	setup()
	equip_lord()
	var t: Dictionary = wood.trees[OAK]
	w.start_work("chop",OAK)
	w.work_step()
	game.cancel()
	move_to(p,OAK+Vector2i.RIGHT)
	p.axe = 1
	var initial: int = t.done
	var single: int = wood.power(w,p,OAK,"axe")
	check(w.issue([p],"chop",OAK)=="" and w.food.act_one(w,p),"Продолжение чужой рубки")
	check(t.done>initial and t.crew.size()==2 and p.broken_axes==1 and p.axe==0,"Общий прогресс и поломка")
	t.crew.clear()
	check(wood.power(w,p,OAK,"axe")>single,"Снижение совместной эффективности")
	check(w.issue([p],"gather",BUSH)=="" and p.order=="chop" and not p.replacement.is_empty(),"Смена работы отложена")
	var axes: int = wood.axes
	var peak := 0
	for i in 160:
		w.finish_turn()
		peak = maxi(peak,p.cargo)
		check(p.cargo<=p.load_limit() and w.plot.has_point(p.cell),"Грузоподъёмность и границы")
		if p.order=="gather":
			break
	check(wood.axes<axes and p.axe>0,"Самостоятельная замена топора")
	check(p.order=="gather" and wood.stock>=t.data.logs and peak>0 and not wood.ground.has(OAK),"Доставка за несколько рейсов перед сменой")
	check(wood.trees[OAK].stage=="root" and wood.trees[Vector2i(-10,12)].done==0,"Работник закончил только исходный объект")

func tools_and_cargo():
	setup()
	wood.axes = 0
	check(w.issue([p],"chop",OAK)=="","Приказ без топора")
	w.finish_turn()
	check(p.order=="" and "нет топора" in w.food.journal[0],"Сообщение о нехватке инструмента")
	wood.trees[OAK].stage = "process"
	move_to(p,OAK+Vector2i.RIGHT)
	check(wood.tool_for(p,"process")=="hoe" and wood.power(w,p,OAK,"hoe")<wood.power(w,p,OAK,"axe"),"Непрофильный инструмент")
	check(w.issue([p],"chop",OAK)=="" and w.food.act_one(w,p) and p.equipment.durability<p.profession.durability,"Износ мотыги")
	check(w.issue([p],"home")=="" and p.order=="home","Срочный отзыв")
	setup()
	wood.ground[OAK] = 9
	wood.stock = w.rules.wood_capacity-1
	check(w.issue([p],"logs",OAK)=="","Подбор брёвен")
	for i in 50:
		w.finish_turn()
		if p.cargo:
			check(p.logs and p.unit_weight()==w.rules.log_weight and w.carried()==0,"Тип груза")
			w.issue([p],"home")
		elif p.order=="":
			break
	check(wood.stock==w.rules.wood_capacity and w.food.on_ground(true)==8 and w.food.stock==0,"Переполнение без потерь")
	check(w.issue([p],"gather",BUSH)=="","Ягоды при полном запасе древесины")

func ecology():
	setup()
	var t: Dictionary = wood.trees[OAK]
	t.stage = "root"
	w.turn = w.rules.tree_regrow
	wood.grow(w)
	check(wood.trees[OAK].stage=="fell" and wood.trees[OAK].size==1,"Дерево из пня")
	var before: int = wood.trees.size()
	w.turn = w.rules.tree_spread
	wood.grow(w)
	check(wood.trees.size()>before and wood.trees.size()<=before+w.rules.tree_seeds,"Распространение леса")
	for cell in wood.trees:
		check(not w.free_cell(cell) and cell!=w.lord.cell,"Препятствие на месте дерева")
	var base: int = t.data.logs+t.data.extra
	p.stats[0] = w.rules.start_stat
	p.stats[7] = w.rules.start_stat
	var total := 0
	for i in 10:
		total += wood.yield_count(w,p,t.data,"process","axe")
	check(total==11*base,"Бонус Лесоруба для фермеров с дробными остатками")
	w.lord.talent = w.talents[1]
	check(wood.yield_count(w,p,t.data,"process","axe")==base,"Без бонуса")

func group_work():
	setup()
	var t: Dictionary = wood.trees[OAK]
	var crew = w.residents.slice(0,3)
	var positions := [Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]
	for i in crew.size():
		move_to(crew[i],OAK+positions[i])
		crew[i].axe = 20
	check(w.issue(crew,"chop",OAK)=="","Рубка группой")
	check(w.food.act_one(w,crew[0]) and w.food.act_one(w,crew[1]),"Два участника")
	var ap: int = crew[2].ap
	check(not wood.strike(w,crew[2],OAK) and crew[2].ap==ap and t.crew.size()==t.data.workers,"Лимит мест без потери ОД")
	w.finish_turn()
	for i in 55:
		w.finish_turn()
		if wood.stock>0:
			break
	check(wood.stock>0 and crew.all(func(person): return w.plot.has_point(person.cell)),"Групповая доставка")
	setup()
	var outer: Vector2i
	for cell in wood.trees:
		if w.scout.known.has(cell) and not w.plot.has_point(cell) and cell.length()<20:
			outer = cell
			break
	check(w.issue([p],"chop",outer)!="" and w.issue([p],"chop",outer,false,true)=="","Разрешение для рубки за границей")
	w.issue([p],"stop")
	equip_lord()
	check(w.issue([p],"repeat")=="" and w.start_work("chop",OAK)=="" and p.order=="chop","Смена занятия вслед за лордом")
	game.cancel()
	w.lord.cell = BUSH+Vector2i.LEFT
	check(w.start_work("gather",BUSH)=="" and p.order=="gather" and p.mimic and not p.zone.outside,"Повторять сбор ягод внутри владения")
	game.cancel()
	w.issue([p],"stop")
	w.lord.cell = Vector2i.ZERO
	w.issue([p],"repeat")
	w.lord.cell = outer+Vector2i.RIGHT
	w.start_work("chop",outer)
	w.finish_turn()
	check(p.order=="follow" and w.plot.has_point(p.cell),"Повтор не разрешает выход из владения")

func controls():
	setup()
	await frame()
	mouse(game.field.to_global(game.iso(OAK)),true)
	await frame("object")
	check(game.object_open and w.turn==0,"Меню дерева")
	click("axe")
	for i in 20:
		if game.object_open:
			break
		game._process(0.5)
	check(w.lord.axe>0 and game.object_open,"Маршрут к дому за инструментом")
	await frame()
	click("approach")
	for i in 40:
		if game.object_open:
			break
		game._process(0.5)
	await frame("ready")
	check(game.object_open and w.work.is_empty() and wood.trees[OAK].done==0,"После подхода лорд ждёт")
	click("personal")
	game._process(0.5)
	await frame("progress")
	key(KEY_ESCAPE)
	check(w.work.is_empty() and wood.trees[OAK].done>0,"Прерывание работы")
	game.choose([p])
	await frame()
	key(KEY_V)
	check(p.mimic and p.order=="follow","Повторять")
	game.return_to_lord()
	check(w.start_work("chop",OAK)=="" and p.order=="chop" and p.mimic,"Помощь лорду")
	game.cancel()
	game.choose([p])
	await frame()
	key(KEY_L)
	mouse(game.field.to_global(game.iso(OAK)))
	await frame("zone")
	check(game.zone_open and game.work_mode=="chop","Рабочая зона")
	key(KEY_ENTER)
	check(p.order=="chop" and not p.mimic,"Самостоятельная рубка")
	var seen := false
	for i in 65:
		key(KEY_SPACE)
		game.field.animate_steps(5)
		if wood.trees[OAK].stage=="process" and not seen:
			seen = true
			await frame("trunk")
		if p.logs:
			await frame("load")
			break
	check(p.logs,"Фермер несёт брёвна")
	key(KEY_ENTER)
	await frame("card")
	key(KEY_ESCAPE)
	for i in 50:
		key(KEY_SPACE)
		if wood.stock>0:
			break
	game.field.animate_steps(5)
	await frame("home")
	check(wood.stock>0,"Поступление в дом")
	key(KEY_X)
	key(KEY_C)
	mouse(game.field.to_global(game.field.pile_position(OAK)))
	check(game.zone_open and game.work_mode=="logs","Команда переноса брёвен")
	key(KEY_ENTER)
	check(p.order=="logs","Приказ переносчику")
	key(KEY_L)
	mouse(game.field.to_global(game.iso(OAK)))
	check(game.zone_open and game.work_mode=="root","Выбор пня")
	key(KEY_ESCAPE)
	key(KEY_TAB)
	key(KEY_F1)
	var axes: int = wood.axes
	key(KEY_F7)
	check(wood.axes==axes+1,"Выдача инструментов разработчику")

func run():
	personal()
	transfer()
	tools_and_cargo()
	ecology()
	group_work()
	await controls()
	print("Timber checks: ",failures," failures")
	quit(failures)

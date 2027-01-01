extends SceneTree

var game
var w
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
			check(root.get_texture().get_image().save_png("res://.godot/"+name+".png")==OK,name)

func key(code: Key, ctrl := false):
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.ctrl_pressed = ctrl
	event.pressed = true
	game._input(event)

func mouse(point: Vector2, pressed := true, right := false, double := false, ctrl := false):
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT if right else MOUSE_BUTTON_LEFT
	event.position = point
	event.pressed = pressed
	event.double_click = double
	event.ctrl_pressed = ctrl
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
		if t.id=="call":
			w.lord.prepare(t)
	check(w.place("house",Vector2i(-6,1))=="","Дом")
	check(w.place("portal",Vector2i(0,-7))=="","Портал")
	check(w.place("dome",Vector2i(6,1))=="","Купол")
	game.first_summon(true)
	check(w.residents.size()==10,"Группа")

func relocate(p, cell: Vector2i):
	w.paths.set_point_solid(p.cell,false)
	check(w.free_cell(cell) and cell!=w.lord.cell,"Установка участника сценария")
	p.cell = cell
	w.paths.set_point_solid(cell)

func occupancy():
	var busy := {}
	for p in w.residents:
		check(p.cell!=w.lord.cell and not busy.has(p.cell) and not w.free_cell(p.cell),"Клетка занята одним жителем")
		check(not w.objects.has(p.cell),"Нет наложения на дерево или воду")
		busy[p.cell] = true

func timing():
	setup()
	var fast = w.residents[0]
	var slow = w.residents[1]
	relocate(fast,Vector2i(1,1))
	relocate(slow,Vector2i(-1,1))
	fast.stats[1] = 18
	slow.stats[1] = 5
	fast.begin_turn()
	slow.begin_turn()
	var a = fast.ap
	var b = slow.ap
	var ap = w.lord.ap
	w.issue([fast],"move",Vector2i(1,-4))
	w.issue([slow],"move",Vector2i(-1,-4))
	check(w.step(Vector2i(0,1),false)=="","Первый шаг лорда")
	check(fast.ap==a-40 and fast.round_ap==0 and slow.ap==b,"Быстрый участник ходит раньше лорда")
	check(w.step(Vector2i.ZERO,false)=="","Второй шаг лорда")
	check(fast.ap==a-40 and slow.ap==b-40 and w.lord.ap==ap-40,"Одна очередь за круг")
	check(w.lord.round_number==2 and fast.round_number==2 and w.turn==0,"Круг не меняет время")
	w.finish_turn()
	check(w.turn==1 and fast.cell==Vector2i(1,-4) and slow.ap==b,"Остаток хода и новый бюджет")
	check(fast.order=="" and slow.order=="move","Разные запасы ОД")
	w.finish_turn()
	check(slow.order=="" and slow.cell==Vector2i(-1,-4),"Завершение на следующем ходу")
	occupancy()
	setup()
	fast = w.residents[0]
	relocate(fast,Vector2i(1,1))
	fast.stats[1] = 20
	fast.begin_turn()
	w.issue([fast],"move",Vector2i(1,0))
	check(w.step(Vector2i(1,0),false)!="" and fast.cell==Vector2i(1,0),"Клетка досталась более быстрому")
	check(w.lord.cell==Vector2i.ZERO and w.lord.ap==ap and w.turn==0,"Неудачный шаг не списал ОД")
	check(w.step(Vector2i(-1,0),false)=="","После конфликта можно выбрать другую клетку")
	occupancy()

func stamina():
	setup()
	var p = w.residents[0]
	var other = w.residents[1]
	var original = other.energy
	var ap = p.ap
	p.energy = 0
	var cell = p.cell
	check(w.issue([p],"move",Vector2i(10,-1),true)=="","Дальний бег")
	var length: int = w.March.path_for(w,p).path.size()
	var estimate: int = p.travel_turns(length,true)
	check(estimate>1 and p.energy==0 and w.turn==0,"Прогноз учитывает отдых и не меняет мир")
	w.finish_turn()
	var recovered = roundi((w.rules.recovery_base+p.stats[3]*w.rules.recovery_endurance)*w.rules.recovery_idle)
	check(p.energy==recovered and p.ap==ap and p.cell==cell and p.recovering,"Восстановление один раз за ход")
	check(other.energy==original,"Независимые силы")
	for i in 9:
		w.finish_turn()
		if p.cell!=cell:
			break
	check(p.cell!=cell and p.energy<p.max_energy,"Возобновление после отдыха")
	for i in 20:
		if p.order=="":
			break
		w.finish_turn()
	check(p.cell==Vector2i(10,-1) and w.turn==estimate,"Прогноз одиночного бега")
	w.issue([p],"rest")
	cell = p.cell
	w.finish_turn()
	check(p.cell==cell and p.order in ["rest",""],"Отдых по приказу")
	w.issue([p],"stop")
	check(p.order=="" and not p.recovering,"Остановка")
	w.lord.energy = 0
	check(w.step(Vector2i(0,1),true)!="" and w.step(Vector2i(0,1),false)=="","Без сил доступна ходьба")
	occupancy()

func groups():
	setup()
	var first = w.residents.slice(0,5)
	var second = w.residents.slice(5,10)
	for n in 10:
		w.store_group(n,[w.residents[n]])
	for n in 10:
		check(w.recall_group(n)==[w.residents[n]],"Группа "+str(n))
	var goal := Vector2i(11,-1)
	check(w.issue(first,"move",goal)=="","Группа к лесу")
	check(w.issue(second,"follow")=="","Группа сопровождения")
	check(w.issue(first,"move",w.placed.house)!="" and first[0].target==goal,"Недопустимая цель сохраняет приказ")
	check(w.turn==0 and w.lord.ap==w.lord.budget(),"Приказы бесплатны")
	for i in 13:
		w.finish_turn()
		occupancy()
	game.field.animate_steps(5)
	game.choose(first)
	game.zoom = 0
	await frame("orders-forest")
	check(first.all(func(p): return p.order=="" and w.March.distance(p.cell,goal)<=2),"Группа достигла разных клеток у леса")
	check(second.all(func(p): return p.order=="follow" and w.March.distance(p.cell,w.lord.cell)<=3),"Сопровождение рядом")
	for i in 3:
		var path = w.route(Vector2i(-1,-4))
		if path.is_empty():
			break
		w.step(path.front(),false)
	w.finish_turn()
	check(w.lord.cell!=Vector2i.ZERO and second.all(func(p): return p.target==w.lord.cell),"Цель сопровождения меняется")
	check(w.issue(first,"home")=="","Сигнал возвращения")
	for i in 15:
		w.finish_turn()
		occupancy()
	game.field.animate_steps(5)
	game.zoom = 1
	await frame("orders-return")
	check(first.all(func(p): return p.order=="" and w.plot.has_point(p.cell) and w.March.distance(p.cell,w.placed.house)<=4),"Возвращение к дому")
	check(second.all(func(p): return p.order=="follow"),"Другая группа сохранила приказ")

func screen(p) -> Vector2:
	return game.field.to_global(game.iso(p.cell)-Vector2(0,34))

func controls():
	setup()
	await frame()
	click("mark_0")
	click("mark_1")
	await frame("orders-summary")
	click("dispatch")
	check(game.targeting and game.members.size()==2,"Из итогов к выбору цели")
	var goal := Vector2i(9,1)
	var point: Vector2 = game.field.to_global(game.iso(goal))
	game.pointer = point
	game.refresh_preview()
	check(game.preview.size()==2,"Предпросмотр маршрутов")
	var initial_ap = game.members[0].ap
	mouse(point)
	check(game.members.all(func(p): return p.order=="move"),"Движение из итогов")
	check(game.members[0].ap==initial_ap and game.members[0].energy==game.members[0].max_energy,"Выдача приказа не расходует ОД или силы")
	key(KEY_1,true)
	game.timeout = 0
	await frame("orders-route")
	key(KEY_TAB)
	await frame()
	var p = w.residents[0]
	mouse(screen(p))
	mouse(screen(p),false)
	check(game.members==[p],"Один житель на карте")
	mouse(screen(p),true,false,true)
	check(game.members.size()==10,"Двойной щелчок по профессии")
	key(KEY_ESCAPE)
	await frame()
	mouse(screen(p)-Vector2(23,25))
	mouse(screen(w.residents[1])+Vector2(23,25),false)
	check(game.members.size()==2,"Рамка")
	key(KEY_2,true)
	key(KEY_F)
	check(p.order=="follow","Следование")
	key(KEY_SHIFT)
	key(KEY_M)
	mouse(point,true,true)
	check(not game.targeting and p.order=="follow","Отмена цели")
	key(KEY_X)
	check(p.order=="","Стоп")
	key(KEY_R)
	check(p.order=="rest","Отдых")
	key(KEY_H)
	check(p.order=="home","Возврат")
	key(KEY_TAB)
	await frame()
	click("pick_3")
	await frame()
	if graphical:
		mouse(game.buttons.pick_4.get_center(),true,false,false,true)
	else:
		game.toggle_member(w.residents[3],true,false)
	check(game.members.size()==2,"Добавление через ленту")
	key(KEY_0,true)
	key(KEY_1)
	check(game.members==[p,w.residents[1]],"Вызов группы")
	await frame()
	mouse(game.field.to_global(game.iso(goal)),true,true)
	await frame("orders-menu")
	check(game.context.has_area(),"Контекстное меню")
	click("move")
	check(p.order=="move" and p.target==goal and w.turn==0,"Приказ из меню")
	key(KEY_0)
	check(game.members==[w.residents[2],w.residents[3]],"Вызов десятой группы")
	key(KEY_F)
	await frame("orders-panel")
	key(KEY_SPACE)
	check(w.turn==1 and p.cell!=Vector2i(-3,7),"Пропуск хода с выделением")
	occupancy()

func run():
	timing()
	stamina()
	await groups()
	await controls()
	print("Orders checks: ",failures," failures")
	quit(failures)

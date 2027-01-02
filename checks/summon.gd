extends SceneTree

var failures := 0
var game
var graphical := DisplayServer.get_name() != "headless"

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
		if name != "":
			check(root.get_texture().get_image().save_png("res://.godot/"+name+".png")==OK,name)

func press(code: Key):
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	game._input(event)

func mouse(point: Vector2, code := MOUSE_BUTTON_LEFT):
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = code
	event.pressed = true
	game._input(event)

func click(id: String):
	if not graphical:
		game.command(id)
	elif game.buttons.has(id):
		mouse(game.buttons[id].get_center())
	else:
		check(false,"Нет кнопки "+id)

func setup(double: bool):
	game = load("res://game/meadow.tscn").instantiate()
	root.add_child(game)
	game.command("auto")
	game.command("begin")
	var w = game.world
	for gift in w.talents:
		if gift.id == ("call" if double else "wood"):
			w.lord.prepare(gift)
	check(w.summon()!="" and w.residents.is_empty(),"До основания")
	check(w.place("house",Vector2i(-6,1))=="","Дом")
	check(w.place("portal",Vector2i(0,-7))=="","Портал")
	check(w.summon()!="","Без купола")
	check(w.place("dome",Vector2i(6,1))=="","Купол")
	w.lord.cell = Vector2i(13,0)
	check(w.summon()!="" and w.residents.is_empty(),"Вне владения")
	w.lord.cell = Vector2i.ZERO
	game.timeout = 0

func group(count: int):
	var w = game.world
	var sexes := {}
	var names := {}
	var cells := {}
	var ids := {}
	check(w.residents.size()==count,"Размер группы")
	for p in w.residents:
		sexes[p.female] = true
		names[p.full_name] = true
		ids[p.uid] = true
		cells[p.cell] = true
		check(w.plot.has_point(p.cell) and p.cell!=w.lord.cell and not w.objects.has(p.cell),"Клетка")
		check(not w.free_cell(p.cell) and w.route(p.cell).is_empty(),"Занято жителем")
		for id in w.placed:
			check(not w.footprint(id,w.placed[id]).has_point(p.cell),"Вне построек")
		check(p.age>=18 and p.age<=45 and p.profession.id=="farmer" and p.kind=="human","Анкета")
		check(p.stats.size()==8 and p.stats.reduce(func(a,b): return a+b)<w.lord.stats.reduce(func(a,b): return a+b),"Сравнение с лордом")
		check(p.hp==p.max_hp and p.energy==p.max_energy and p.hp>0 and p.energy>0,"Состояние")
		check(p.talent.is_empty() and p.features.size()>=1 and p.traits.size() in [1,2,3,4],"Особенности")
		var groups := {}
		for t in p.traits:
			groups[t.data.group] = true
		check(groups.size()==p.traits.size(),"Совместимость")
		for items in [p.features,p.traits]:
			for item in items:
				check(p.revealed(items).contains(item.data.title)==item.known,"Скрытые сведения")
		check(p.look.has_all(["face","hair","tint","beard","outfit","tool"]) and p.equipment.has_all(["tool","bag","clothes"]),"Внешность и вещи")
	check(names.size()==count and ids.size()==count and cells.size()==count and sexes.size()==2,"Разные жители")
	check(w.summon()!="" and w.residents.size()==count,"Повторный призыв")
	if w.residents.size()>=2:
		w.residents[0].equipment.durability -= 1
		check(w.residents[1].equipment.durability==w.professions.farmer.durability,"Личное снаряжение")
		w.residents[0].equipment.durability += 1

func hint_checks():
	var p = game.selected
	var w = game.world
	game.set_process(false)
	game.pointer = Vector2(835,234)
	check(game.dossier_hint().is_empty(),"Без Alt нет подсказки")
	var alt := InputEventKey.new()
	alt.physical_keycode = KEY_ALT
	alt.keycode = KEY_ALT
	alt.pressed = true
	Input.parse_input_event(alt)
	await process_frame
	for i in p.stats.size():
		game.pointer = Vector2(1017,234+41*i)
		var hint = game.dossier_hint()
		check(hint.size()==2 and hint[0].contains(p.STATS[i]) and hint[1]!="","Подсказка "+p.STATS[i])
	game.pointer = Vector2(832,316)
	game.queue_redraw()
	await frame("resident-stat")
	var old_features = p.features
	var old_traits = p.traits
	p.features = [{"data":w.features.strong,"known":true},{"data":w.features.lucky,"known":false}] as Array[Dictionary]
	p.traits = [{"data":w.traits.kind,"known":false}] as Array[Dictionary]
	game.pointer = Vector2(1150,415)
	var bonus := " ".join(game.dossier_hint())
	check(bonus.contains("Сила +"+str(w.features.strong.bonus)) and not bonus.contains(w.features.lucky.title),"Только известные особенности")
	game.queue_redraw()
	await frame("resident-feature")
	game.pointer = Vector2(1170,503)
	check(not " ".join(game.dossier_hint()).contains(w.traits.kind.title),"Скрытая черта не раскрывается")
	p.traits[0].known = true
	check(" ".join(game.dossier_hint()).contains(w.traits.kind.hint),"Описание открытой черты")
	game.queue_redraw()
	await frame("resident-trait")
	alt.pressed = false
	Input.parse_input_event(alt)
	await process_frame
	check(game.dossier_hint().is_empty(),"Отпускание Alt скрывает подсказку")
	p.features = old_features
	p.traits = old_traits
	game.set_process(true)

func run():
	setup(false)
	game.world.lord.cell = Vector2i(12,12)
	press(KEY_2)
	group(5)
	game._process(4.0)
	check(game.results and game.world.turn==0,"Обычный призыв")
	await frame("five")
	check(not game.buttons.has("berries"),"В итогах нет отдельного сбора ягод")
	click("inspect_0")
	await frame()
	click("harvest")
	check(game.estate_page=="mine" and game.team()==[game.world.residents[0]] and not game.results and not game.details,"Добыча из итогов призыва")
	game.free()
	setup(false)
	await frame()
	click("portal")
	check(game.arrival>=0 and game.world.residents.size()==5,"Кнопка портала")
	game.free()
	setup(true)
	var w = game.world
	var ap = w.lord.ap
	await frame("portal-ready")
	game.select_cell(Vector2i(-10,1))
	check(not game.route.is_empty(),"Маршрут перед призывом")
	mouse(game.field.to_global(game.iso(w.placed.portal)-Vector2(0,55)))
	group(10)
	check(game.route.is_empty() and game.arrival>=0,"Призыв останавливает маршрут")
	press(KEY_SPACE)
	game._process(0.55)
	check(game.arrival_progress(0)>0 and game.arrival_progress(4)==0,"Выход по очереди")
	await frame("arrival")
	game._process(5.0)
	await frame("summon")
	check(game.results,"Окно итогов")
	for i in 5:
		mouse(Vector2(704,445),MOUSE_BUTTON_WHEEL_DOWN)
	await frame("last-five")
	click("inspect_9")
	await frame("resident")
	check(game.details and game.selected==w.residents[9],"Последний в итогах")
	check(not game.buttons.has("berries_one") and not game.buttons.has("chop_one"),"В карточке нет старых кнопок добычи")
	await hint_checks()
	press(KEY_SPACE)
	press(KEY_D)
	press(KEY_ESCAPE)
	await frame()
	check(game.results and game.result_start==5,"Обратно к итогам")
	click("inspect_9")
	await frame()
	click("find")
	await frame("roster")
	check(not game.details and game.selected==w.residents[9] and game.roster_start==5,"Найти жителя")
	click("lord")
	await frame("group")
	check(not game.inspecting(),"Портрет лорда")
	click("fold")
	await frame("folded")
	check(game.folded,"Сворачивание")
	click("fold")
	await frame()
	click("filter")
	await frame()
	check(game.professions_open,"Меню профессий")
	click("job:farmer")
	await frame()
	check(game.profession=="farmer" and game.filtered().size()==10 and game.roster_start==0,"Фильтр")
	click("next")
	await frame()
	check(game.roster_start==1,"Стрелка ленты")
	for i in 6:
		mouse(Vector2(732,602),MOUSE_BUTTON_WHEEL_DOWN)
	await frame()
	check(game.roster_start==5 and game.zoom==1,"Колесо над лентой")
	click("pick_10")
	await frame()
	click("detail")
	await frame()
	check(game.details and game.selected==w.residents[9],"Карточка из ленты")
	press(KEY_TAB)
	check(not game.inspecting() and w.turn==0 and w.lord.ap==ap and w.lord.cell==Vector2i.ZERO,"Без расхода хода и ОД")
	press(KEY_SPACE)
	check(w.turn==1,"Ожидание снова доступно")
	game.free()
	setup(false)
	press(KEY_F1)
	press(KEY_F4)
	check(game.world.residents.size()==5 and game.results and game.world.turn==0,"Отладочный призыв")
	print("Summon checks: ",failures," failures")
	quit(failures)

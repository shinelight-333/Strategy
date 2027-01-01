extends SceneTree

const OAK := Vector2i(-10,8)
const BIRCH := Vector2i(12,6)
const BUSH := Vector2i(2,8)
var game
var w
var wood
var p
var failures := 0
var screens := 0
var complete := false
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
			check(root.get_texture().get_image().save_png("res://.godot/management-"+name+".png")==OK,name)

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
	p = w.residents[0]
	check(wood.trees[OAK].data.title=="Дуб" and wood.trees[BIRCH].data.title=="Берёза","Породы")

func views(name: String, button := ""):
	for z in 3:
		game.zoom = z
		if name=="06-zone":
			game.editor_zoom = game.ZOOMS[z]
		await frame(name+"-"+str(z))
		if graphical:
			check(button=="" or game.buttons.has(button),name+"  "+button)
			for rect in game.buttons.values():
				check(Rect2(-1,-1,1442,812).encloses(rect),name+"  "+str(rect))
		screens += 1
	game.zoom = 1
	await frame()

func release(at: Vector2):
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	game._input(event)

func scenario():
	setup()
	await views("02-summon","all")
	key(KEY_ESCAPE)
	await views("01-population","bio_1")
	await click("bio_1")
	check(game.details and game.selected==p,"Лупа в ленте")
	await views("03-worker","close")
	key(KEY_ESCAPE)
	key(KEY_TAB)
	key(KEY_E)
	await views("04-inventory","tab_0")
	key(KEY_ESCAPE)
	await frame()
	var target: Vector2 = game.field.to_global(game.iso(OAK))
	mouse(target)
	release(target)
	check(game.object_selected and not game.object_open,"Выбор объекта")
	await click("return_object")
	mouse(target,true)
	check(game.object_open,"Меню объекта")
	await views("05-object","approach")
	check(game.small_map.area.visible,"Мини-карта при осмотре дерева")
	key(KEY_ESCAPE)
	game.choose(w.residents.slice(0,3))
	game.use_group(1,true)
	key(KEY_L)
	game.inspect_zone(OAK)
	await views("06-zone","zone_apply")
	key(KEY_ENTER)
	game.choose(w.residents.slice(3,5))
	game.use_group(2,true)
	key(KEY_B)
	game.inspect_zone(BUSH)
	await click("color_2")
	key(KEY_ENTER)
	check(w.residents[3].order=="gather" and p.order=="chop" and w.turn==0,"Две группы")
	key(KEY_K)
	await views("07-history","all_events")
	key(KEY_ESCAPE)
	key(KEY_N)
	await views("08-map","layer_routes")
	check(game.map_paths.size()>0 and game.desk=="map","Пути на карте")
	for layer in game.option_ids("layers"):
		if layer=="enemies":
			continue
		await click("layer_"+layer)
		check(game.ui[layer]==0,layer)
		await click("layer_"+layer)
	await click("closer")
	await frame("zoom")
	check(game.big_map.level==2 and game.zoom==1,"Независимый масштаб большой карты")
	await click("farther")
	await click("farther")
	await frame("overview")
	check(game.big_map.level==0,"Весь мир на карте")
	var pin: Vector2 = game.big_map.to_global(game.big_map.point(p.cell))
	mouse(pin)
	check(game.selected==p and game.desk=="","Найти работника")
	await frame()
	check(game.preview.has(p),"Путь выбранного работника")
	key(KEY_TAB)
	key(KEY_TAB)
	await frame()
	var site := Vector2i(8,-5)
	var mini = game.small_map
	mouse(mini.to_global(mini.point(site)))
	check(game.territory and game.focus==game.iso(site),"Щелчок по мини-карте")
	key(KEY_N)
	await frame()
	var spot := Vector2i(-7,10)
	mouse(game.big_map.to_global(game.big_map.point(spot)))
	check(game.focus==game.iso(spot) and game.desk=="","Обзор территории")
	key(KEY_TAB)
	await frame()
	check(not game.territory and game.selected==null and p.order=="chop","Возврат к лорду")
	var ap: int = w.lord.ap
	await click("settings")
	await views("09-settings","size_tab")
	await click("toggle_hp")
	key(KEY_ESCAPE)
	check(game.ui.hp==1,"Отмена настроек")
	key(KEY_O)
	await click("toggle_hp")
	await click("toggle_logs")
	await click("toggle_action")
	await click("down_marks")
	await click("size_tab")
	await click("minus_mini")
	await click("minus_roster")
	await frame("size")
	key(KEY_ENTER)
	check(game.ui.hp==0 and game.ui.logs==0 and game.ui.action==1,"Применить")
	check(p.task in game.field.status_lines(p) and game.field.group_text(p)=="1","Действие и группа над жителем")
	check(game.ui.mini==95 and game.ui.roster==95 and game.ui.info==100 and game.zoom==1,"Отдельный масштаб")
	key(KEY_O)
	await click("size_tab")
	for id in game.option_ids("scale"):
		for i in 5:
			if game.pending_ui[id]>75:
				game.desk_command("minus_"+id)
	key(KEY_ENTER)
	await frame("compact")
	if graphical:
		check(game.buttons.pick_1.size.x==192 and game.buttons.bag.size.x==114,"Размеры после уменьшения")
	await click("pick_1")
	check(game.selected==p,"Выбор из уменьшенной ленты")
	await click("lord")
	await click("bag")
	check(game.bag_open,"Уменьшенная панель команд")
	key(KEY_E)
	await click("settings")
	await click("reset_ui")
	await click("apply_ui")
	check(game.ui==game.default_ui() and w.lord.ap==ap and w.turn==0,"Сброс и бесплатный осмотр")
	for z in 3:
		game.zoom = z
		await frame()
		game.set_process(false)
		game.pointer = game.field.to_global(game.iso(BUSH))
		game.queue_redraw()
		await frame("10-tooltip-"+str(z))
		check(game.resource_at()==BUSH,"Подсказка куста")
		game.set_process(true)
		screens += 1
	# Лорд исследует лес, пока обе группы работают в своих зонах.
	var path: Array = []
	for x in range(-9,10):
		path = w.route(Vector2i(x,-14))
		if not path.is_empty():
			break
	check(not path.is_empty(),"Путь за границу")
	for step in path:
		if w.step(step,false)!="":
			break
	check(not w.plot.has_point(w.lord.cell),"Лорд вышел из владения")
	for i in 40:
		if wood.stock and w.food.stock:
			break
		key(KEY_SPACE)
	game.field.animate_steps(5)
	game.zoom = 1
	await frame("delivery")
	check(w.food.stock>0 and wood.stock>0,"Обе группы доставили ресурсы в дом")
	complete = true

func run():
	await scenario()
	check(complete and screens==30,"Завершены 10 экранов в трёх масштабах")
	print("Management checks: %d failures, %d views" % [failures,screens])
	quit(1 if failures else 0)

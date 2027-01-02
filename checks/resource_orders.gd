extends SceneTree

const ROCK := Vector2i(-6,4)
const BUSH := Vector2i(2,8)
const OAK := Vector2i(-10,8)
var g
var w
var failures := 0
var checks := 0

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
	w.lord.prepare(w.talents[0])
	w.battle.rolls.seed = 123
	w.place("house",Vector2i(-6,1))
	w.place("portal",Vector2i(0,-7))
	w.place("dome",Vector2i(6,1))
	check(w.summon()=="","Призыв")
	g._process(0.01)

func click(point: Vector2, key := MOUSE_BUTTON_LEFT):
	var event := InputEventMouseButton.new()
	event.button_index = key
	event.position = point
	event.pressed = true
	g._input(event)
	event.pressed = false
	g._input(event)

func stock(kind: String) -> int:
	match kind:
		"mine": return w.estate.s.stock.stone
		"chop": return w.wood.stock
	return w.food.stock

func delivery(kind: String):
	var before := stock(kind)
	for i in 100:
		g.command("wait_group")
		if stock(kind)>before:
			break
	check(stock(kind)>before,"Доставка в хранилище · "+kind)

func order(kind: String, cell: Vector2i):
	setup()
	g.command("harvest")
	check(g.estate_page=="mine","Кнопка добычи")
	g.estate_action("kind:"+kind)
	check(cell in g.list_entries(),"Источник в списке · "+kind)
	g.estate_action("rock:"+str(g.list_entries().find(cell)))
	g.estate_action("free_workers")
	check(g.team().size()==w.residents.size(),"Свободные жители")
	g.estate_action("start_work")
	check(g.estate_page=="" and g.members.size()==w.residents.size() and g.members.all(func(p): return p.order==kind and p.zone.center==cell),"Приказ · "+kind)
	delivery(kind)

func stone_on_ground():
	setup()
	w.lord.cell = ROCK+Vector2i.RIGHT
	w.start_work("mine",ROCK)
	w.work_step()
	check(not w.estate.s.deposits.has(ROCK) and w.inventory.ground.has(ROCK),"Лорд разобрал валун")
	g.command("harvest")
	check(ROCK in g.list_entries(),"Камень после исчезновения валуна доступен в списке")
	g.estate_action("rock:"+str(g.list_entries().find(ROCK)))
	g.estate_action("pick_workers")
	g.estate_action("pick:1")
	g.estate_action("to_harvest")
	check(g.mine_cell==ROCK and g.team().size()==1,"Сохранение цели при выборе рабочего")
	g.estate_action("mine_now")
	check(g.zone_open and g.first_source()==ROCK,"Зона над оставленной добычей")
	g.work_command("zone_apply")
	for i in 35:
		w.finish_turn()
	check(w.estate.s.stock.stone==w.rules.deposit_stone and w.estate.s.stock.ore==w.rules.deposit_ore and not w.inventory.ground.has(ROCK),"Перенос всего камня и руды без потерь")

func map_orders():
	setup()
	g.choose([w.residents[0]],false)
	var point: Vector2 = g.field.transform*g.iso(ROCK)
	click(point)
	check(g.zone_open and g.zone_center==ROCK and g.work_mode=="mine","ЛКМ по валуну с выбранным жителем")
	g.work_command("zone_cancel")
	click(point,MOUSE_BUTTON_RIGHT)
	check(g.context.has_area() and g.menu_target==ROCK,"ПКМ по валуну")
	g.command("mine_here")
	check(g.zone_open and g.first_source()==ROCK,"Назначение из контекстного меню")
	g.work_command("zone_cancel")
	g.command("harvest")
	g.estate_action("map_source")
	check(g.targeting and g.work_mode=="mine","Выбор на карте")
	click(point)
	check(g.zone_open and g.first_source()==ROCK,"Цель на карте")
	g.work_command("zone_apply")
	delivery("mine")

func change_job():
	setup()
	var p = w.residents[0]
	w.issue([p],"gather",BUSH)
	for i in 30:
		w.finish_turn()
		if p.cargo:
			break
	check(p.cargo>0,"Работник несёт ягоды")
	g.choose([p])
	g.command("harvest")
	g.estate_action("start_work")
	check(p.replacement.get("action")=="mine","Камень после доставки ягод")
	delivery("mine")
	check(w.food.stock>0 and p.cargo==0,"Ягоды не потеряны при смене задания")

func boundary():
	setup()
	var cell := Vector2i(2,-14)
	g.command("harvest")
	g.estate_action("free_workers")
	g.estate_action("rock:"+str(g.list_entries().find(cell)))
	g.estate_action("start_work")
	check(g.estate_page=="mine" and g.estate_note!="" and w.residents[0].order=="","Нет автоматического выхода за границу")
	g.estate_action("mine_now")
	g.work_command("outside")
	g.work_command("zone_apply")
	check(w.residents[0].order=="mine" and w.residents[0].zone.outside,"Явное разрешение на выход")

func press(id: String):
	await process_frame
	await process_frame
	RenderingServer.force_draw(false)
	check(g.buttons.has(id),"Доступна кнопка "+id)
	if g.buttons.has(id):
		click(g.buttons[id].get_center())

func buttons():
	setup()
	g.choose(w.residents.slice(0,2))
	await press("detail")
	check(g.details,"Карточка выбранного жителя")
	await press("harvest")
	check(g.estate_page=="mine" and g.team()==[w.residents[0]] and not g.details,"Из карточки в добычу с одним жителем")
	g.estate_action("close")
	g.return_to_lord()
	await press("harvest")
	await press("kind:gather")
	await press("kind:chop")
	await press("kind:mine")
	await press("pick_workers")
	await press("pick:1")
	await press("to_harvest")
	await press("start_work")
	check(g.selected==w.residents[0] and g.selected.order=="mine","Кнопки от карты до приказа")
	await press("harvest")
	await press("mine_now")
	await press("zone_apply")
	check(g.selected==w.residents[0] and not g.zone_open,"Применение настроек из панели жителя")
	delivery("mine")

func run():
	await buttons()
	order("gather",BUSH)
	order("chop",OAK)
	order("mine",ROCK)
	stone_on_ground()
	map_orders()
	change_job()
	boundary()
	print("Resource orders checks=",checks," failures=",failures)
	quit(1 if failures else 0)

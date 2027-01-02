extends SceneTree

var game
var w
var sky
var stock
var pack
var b
var failures := 0
var checks := 0
var graphical := DisplayServer.get_name()!="headless"

func _initialize():
	run.call_deferred()

func check(ok: bool, subject: String):
	checks += 1
	if not ok:
		failures += 1
		push_error(subject)

func setup(village := false):
	if is_instance_valid(game):
		game.free()
	game = load("res://game/meadow.tscn").instantiate()
	root.add_child(game)
	w = game.world
	sky = w.cycle
	stock = w.supplies
	pack = w.inventory
	b = w.battle
	game.command("auto")
	game.command("begin")
	w.lord.prepare(w.talents[0])
	if village:
		w.place("house",Vector2i(-6,1))
		w.place("portal",Vector2i(0,-7))
		w.place("dome",Vector2i(6,1))
		check(w.summon()=="","Поселение")
	game.timeout = 0

func key(code: Key):
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	game._input(event)

func frame(id := ""):
	if not graphical:
		return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	if id!="":
		check(root.get_texture().get_image().save_png("res://.godot/day-"+id+".png")==OK,id)

func click(id: String):
	await frame()
	if graphical:
		check(game.buttons.has(id),"Кнопка "+id)
		if not game.buttons.has(id):
			return
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = game.buttons[id].get_center()
		event.pressed = true
		game._input(event)
	elif game.shop_open:
		game.shop_command(id)
	else:
		game.command(id)

func to_minute(target: int):
	# Имитируем безопасный запас для сравнения света на одной поляне.
	for i in 310:
		if sky.minutes>=target:
			break
		stock.remaining.water = stock.limit("water")
		stock.remaining.berries = stock.limit("berries")
		w.finish_turn()
	check(sky.minutes==target,"Часы "+str(target))

func trade():
	setup()
	var gold: int = stock.gold
	var ap: int = w.lord.ap
	await click("market")
	check(game.shop_open and w.placed.is_empty(),"Доступ с пробуждения")
	await click("offer_water")
	await click("more")
	await frame("market")
	await click("trade")
	check(pack.count("water")==2 and stock.gold==gold-2*stock.prices.water.buy,"Покупка фляг")
	await click("sell")
	await click("offer_water")
	await click("trade")
	check(pack.count("water")==1 and stock.gold<gold-stock.prices.water.buy,"Обратная цена")
	await frame("sell")
	key(KEY_ESCAPE)
	check(w.turn==0 and w.lord.ap==ap and not game.shop_open,"Торговля без хода")
	check(stock.trade(w,"knife",1,false)!="" and pack.count("knife")==1,"Защита экипировки")
	check(stock.trade(w,"axe",1,true)=="" and w.lord.axe==w.wood.tools.axe.durability,"Целый топор")
	check(stock.trade(w,"berries",5,true)=="" and pack.count("berries")==5,"Покупка ягод")
	var balance: int = stock.gold
	check(stock.trade(w,"logs",999,true)!="" and balance==stock.gold,"Не хватает монет")
	pack.add(pack.create("logs",8))
	check(stock.trade(w,"logs",1,true)!="" and stock.gold==balance and pack.count("logs")==8,"Не хватает места")
	check(stock.trade(w,"logs",9,false)!="" and balance==stock.gold,"Продажа сверх остатка")
	key(KEY_F)
	check(pack.count("berries")==5 and w.lord.ap==ap,"При сытости расхода нет")
	w.finish_turn()
	key(KEY_F)
	check(pack.count("berries")==4 and stock.percent("berries")==100 and w.lord.ap==ap-w.rules.consume_ap,"Есть за ОД")
	key(KEY_E)
	game.select_item(pack.items.filter(func(i): return i.id=="water")[0])
	game.bag_command("consume")
	check(pack.count("water")==0 and stock.percent("water")==100 and w.lord.ap==ap-2*w.rules.consume_ap,"Пить из инвентаря")
	key(KEY_E)

func needs():
	setup(true)
	stock.trade(w,"berries",6,true)
	stock.trade(w,"water",3,true)
	key(KEY_Y)
	game.advance_wait(1)
	key(KEY_ESCAPE)
	var turn: int = w.turn
	game.advance_wait(5)
	check(game.until_dawn==0 and w.turn==turn and turn==1,"Отмена ожидания")
	key(KEY_Y)
	for i in 300:
		game.advance_wait(1)
	check(stock.percent("water")==25 and game.until_dawn==0 and pack.count("water")==3,"Жажда останавливает без автопитья")
	var current: int = w.turn
	key(KEY_Y)
	game.advance_wait(1)
	check(w.turn==current,"Ожидание нельзя возобновить при жажде")
	for i in 12:
		if sky.number()==2:
			break
		if stock.percent("water")<=25:
			key(KEY_V)
		if stock.percent("berries")<=25:
			key(KEY_F)
		key(KEY_Y)
		for j in 300:
			if not game.until_dawn:
				break
			game.advance_wait(1)
	check(sky.minute()==w.rules.dawn_minutes and sky.number()==2 and game.until_dawn==0,"До рассвета ровно")
	check(w.turn==129 and w.lord.hp==w.lord.max_hp and w.dome_end>w.elapsed(),"День, ночь и купол")
	check(w.food.history.any(func(e): return e.text.contains("Рассвет")),"Уведомление в журнале")
	setup()
	stock.remaining.water = w.rules.minutes_per_turn
	w.finish_turn()
	check(w.lord.hp==w.lord.max_hp,"Отсрочка урона")
	for i in ceili(60.0/w.rules.minutes_per_turn):
		w.finish_turn()
	check(w.lord.hp==w.lord.max_hp-w.rules.starve_damage,"Урон за час")
	stock.trade(w,"water",1,true)
	key(KEY_V)
	check(stock.remaining.water==w.rules.flask_minutes,"Вода после истощения")
	w.lord.hp = 1
	stock.remaining.berries = -w.rules.starve_interval+w.rules.minutes_per_turn
	w.finish_turn()
	check(w.lord.hp==0,"Смерть от голода")

func forest():
	setup(true)
	w.lord.cell = Vector2i(-20,1)
	w.scout.reveal(w,w.lord)
	b.strike(w,w.lord,b.wolf,300,0)
	var site: Vector2i = b.body_cell
	var expiry: int = b.body_until
	w.lord.cell = Vector2i.ZERO
	w.scout.reveal(w,w.lord)
	to_minute(w.rules.dawn_minutes+w.rules.daylight_minutes-w.rules.minutes_per_turn)
	check(not sky.night and b.wolf.hp==0,"Последний светлый ход")
	w.finish_turn()
	check(sky.night and b.wolf.hp>0 and b.body_cell==site and b.body_until==expiry,"Ночной волк не уничтожил дневное тело")
	check(b.wolf.cell!=site and b.drops(w,true).heart.chance>b.loot.heart.chance,"Усиленная ночная добыча")
	var p = w.lord
	var budget: int = p.budget()
	var cost: int = p.travel_cost(false)
	var regen: int = p.recovery_amount(0)
	var sight: int = sky.visibility(w,p)
	check(sight<w.rules.lord_sight,"Видимость ночью")
	p.cell = Vector2i(13,1)
	check(p.fogged and sky.visibility(w,p)<sight and p.budget()==budget and p.travel_cost(false)>cost and p.strength()<p.stats[0] and p.recovery_amount(0)<regen,"Штрафы за границей")
	p.cell = Vector2i(-12,1)
	check(not p.fogged and p.travel_cost(false)==cost and p.strength()==p.stats[0] and p.recovery_amount(0)==regen,"Снятие штрафов")
	key(KEY_Y)
	for i in 5:
		if game.until_dawn:
			game.advance_wait(1)
	check(b.seen and game.until_dawn==0,"Волк прерывает ожидание")
	for i in 6:
		w.finish_turn()
	check(w.plot.grow(1).has_point(b.wolf.cell) and not w.plot.has_point(b.wolf.cell) and p.hp==p.max_hp,"Волк дошёл до купола")
	b.strike(w,p,b.wolf,300,0)
	check(b.bodies.size()==2 and b.has_body(site),"Два независимых тела")
	check(b.perform(w,"extract",b.body_cell)=="" and b.bodies.size()==1 and b.body_cell==site,"Извлечение с ближайшего тела")
	w.dome_end = 0
	check(not p.fogged,"После истечения купола внутри нет тумана")

func gallery():
	setup(true)
	game.zoom = 1
	await frame("morning")
	to_minute(760)
	check(sky.phase=="День","Дневной свет")
	await frame("noon")
	to_minute(1120)
	check(sky.phase=="Вечер","Вечер")
	await frame("evening")
	to_minute(1400)
	check(sky.phase=="Ночь","Ночь")
	await frame("night")
	game.zoom = 0
	await frame("wide")
	w.lord.cell = Vector2i(-11,1)
	w.scout.reveal(w,w.lord)
	game.field.hero_pos = game.iso(w.lord.cell)
	game.zoom = 1
	await frame("sentinel")
	w.lord.cell = Vector2i.ZERO
	w.scout.reveal(w,w.lord)
	game.field.hero_pos = Vector2.ZERO
	to_minute(1440)
	check(sky.number()==1 and sky.night and sky.stamp(sky.minutes)=="00:00","Полночь")
	to_minute(1680)
	check(not sky.night and sky.phase=="Утро" and b.retreat,"Рассвет и отступление")
	for i in 6:
		w.finish_turn()
	check(not b.retreat and not w.plot.grow(1).has_point(b.wolf.cell),"Возврат в лес")
	key(KEY_K)
	await frame("journal")

func run():
	await trade()
	needs()
	forest()
	await gallery()
	print("Day checks: %d failures / %d checks" % [failures,checks])
	quit(1 if failures else 0)

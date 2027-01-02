extends SceneTree

const Snapshot = preload("res://game/snapshot.gd")
var checks := 0
var failures := 0

func check(ok: bool, subject: String):
	checks += 1
	if not ok:
		failures += 1
		push_error(subject)

func _initialize():
	run.call_deferred()

func key(game, code: Key):
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	game._input(event)

func run():
	var scene = load("res://game/meadow.tscn")
	var game = scene.instantiate()
	root.add_child(game)
	game.command("auto")
	game.command("begin")
	var w = game.world
	w.lord.prepare(w.talents[0])
	w.place("house",Vector2i(-6,1))
	w.place("portal",Vector2i(0,-7))
	w.place("dome",Vector2i(6,1))
	check(w.summon()=="","Поселение")
	check(w.turns_per_day()==144 and w.rules.minutes_per_turn==10,"144 хода по десять минут")
	w.lord.change_health(-30)
	var hp: int = w.lord.hp
	key(game,KEY_L)
	check(game.wait_open and w.turn==0,"Выбор срока без хода")
	game.wait_command("turns:5")
	key(game,KEY_RIGHT)
	key(game,KEY_ENTER)
	for i in 8:
		game.advance_wait(1)
	check(w.turn==6 and w.elapsed()==60 and not game.until_dawn,"Ожидание ровно час")
	check(w.lord.hp==hp+6*w.rules.rest_heal,"Отдых восстанавливает здоровье")
	hp = w.lord.hp
	key(game,KEY_R)
	check(w.lord.hp==hp+w.rules.sleep_heal,"Сон лечит быстрее")
	key(game,KEY_L)
	game.wait_command("turns:144")
	game.wait_command("start")
	game.advance_wait(1)
	key(game,KEY_ESCAPE)
	game.advance_wait(1)
	check(w.turn==8 and not game.until_dawn,"Отмена длинного ожидания")
	var p = w.residents[0]
	var pack = w.inventory
	pack.house.append(pack.create("medic_book"))
	game.open_estate("people")
	game.estate_action("pick:"+str(p.uid))
	game.estate_action("train:medic")
	check(p.profession.id=="farmer" and w.estate.supply_count(w,"medic_book")==1,"Просмотр книги")
	game.estate_action("retrain")
	check(p.profession.id=="medic" and not w.estate.supply_count(w,"medic_book"),"Смена профессии из списка")
	check(p.equipment.tool==w.wood.tools.hoe.title and p.held_tool(w.wood.tools)=="hoe","Лекарь сохраняет мотыгу фермера")
	game.estate_action("close")
	hp = w.lord.hp
	w.finish_turn()
	check(w.lord.hp==hp+w.rules.rest_heal+w.rules.medic_heal and p.life.xp==1,"Лекарь помогает лорду")
	var hurt = w.residents[1]
	hurt.hp = 5
	w.finish_turn()
	check(hurt.hp==5+w.rules.rest_heal+w.rules.medic_heal,"Лекарь помогает тяжелораненому жителю")
	hurt.hp = hurt.max_hp-2
	w.lord.hp = w.lord.max_hp
	w.finish_turn()
	check(hurt.hp==hurt.max_hp,"Предел здоровья")
	w.lord.hp -= 10
	w.lord.effects.bleed = 1
	hp = w.lord.hp
	w.finish_turn()
	check(w.lord.hp==hp-w.rules.bleed_damage,"Нет лечения при кровотечении")
	p.assign("rest",p.cell,p.cell,false)
	hp = w.lord.hp
	w.finish_turn()
	check(w.lord.hp==hp+w.rules.rest_heal,"Занятый лекарь не лечит")
	w.lord.hp = w.lord.max_hp
	w.lord.activity = 1
	hurt.hp = hurt.max_hp-1
	w.finish_turn()
	check(hurt.hp==hurt.max_hp,"Отдых жителя без превышения предела")
	w.wood.stock = 6
	pack.add(pack.create("logs",8))
	var gold: int = w.supplies.gold
	game.open_bag()
	game.bag_command("tab_2")
	game.select_item(pack.at_home(w).filter(func(it): return it.id=="logs").front())
	game.quantity = 3
	game.bag_command("sell_home")
	check(w.wood.stock==3 and pack.count("logs")==8 and w.supplies.gold==gold+3*w.supplies.prices.logs.sell,"Продажа при полном инвентаре")
	gold = w.supplies.gold
	var repeated := InputEventMouseButton.new()
	repeated.pressed = true
	repeated.button_index = MOUSE_BUTTON_LEFT
	repeated.double_click = true
	repeated.position = Vector2(1050,580)
	game.buttons.sell_home = Rect2(988,566,380,49)
	check(game.bag_input(repeated) and w.wood.stock==3 and w.supplies.gold==gold and game.chosen.amount==3,"Двойной щелчок при частичной продаже")
	w.supplies.sell_home(w,pack.row("logs",10),4)
	check(w.wood.stock==3 and w.supplies.gold==gold,"Отказ при нехватке товара")
	w.estate.s.stock.stone = 5
	w.supplies.sell_home(w,pack.row("stone",5),3)
	check(w.estate.s.stock.stone==2,"Камень со склада")
	var flasks = pack.create("water",4)
	pack.house.append(flasks)
	w.supplies.sell_home(w,flasks,2)
	check(flasks.amount==2,"Часть стопки")
	w.wood.axes = 2
	var axe = w.wood.rack[1]
	w.supplies.sell_home(w,axe,1)
	check(w.wood.axes==1 and axe not in w.wood.rack,"Конкретный топор")
	var broken = pack.create("axe")
	broken.durability = 0
	pack.house.append(broken)
	gold = w.supplies.gold
	w.supplies.sell_home(w,broken,1)
	check(w.supplies.gold==gold and broken in pack.house,"Сломанное не продаётся")
	w.wood.axes = 2
	game.select_item(w.wood.rack[0])
	game.bag_command("sell_home")
	game.sync_choice(game.bag_rows())
	game.bag_command("sell_home")
	check(game.chosen.is_empty() and w.wood.axes==1 and w.supplies.gold==gold+w.supplies.prices.axe.sell,"Следующий топор не продаётся без выбора")
	gold = w.supplies.gold
	w.lord.cell = Vector2i(16,0)
	w.supplies.sell_home(w,flasks,1)
	check(w.supplies.gold==gold and flasks.amount==2,"Нет доступа вне владения")
	w.lord.cell = Vector2i.ZERO
	game.close_bag()
	var old := Snapshot.capture(game).duplicate(true)
	old.erase("minutes_per_turn")
	old.erase("partial_minutes")
	old.map.turn = 13
	old.logistics.ages = {"logs":4}
	old.zones.append({"id":8,"condition":"time","limit":510,"deadline":24})
	old.saved[8] = old.zones.size()-1
	old.food.growth[Vector2i(2,8)] = 6
	old.view.until_dawn = 510
	var next = scene.instantiate()
	check(Snapshot.restore(next,old),"Старая партия")
	var other = next.world
	check(other.elapsed()==65 and other.cycle.minutes==455 and other.turn==6,"Точное время старой партии")
	check(other.food.growth[Vector2i(2,8)]==3 and other.logistics.ages.logs==2,"Перенос таймеров")
	check(other.logistics.saved[8].deadline==12 and old.zones.back().deadline==24,"Перенос срока зоны без изменения исходника")
	var water: int = other.supplies.remaining.water
	next.advance_wait(1)
	check(other.elapsed()==70 and other.supplies.remaining.water==water-5,"Первый неполный ход")
	for i in 6:
		next.advance_wait(1)
	check(other.cycle.minutes==510 and not next.until_dawn,"Цель ожидания после загрузки")
	next.free()
	var start: int = w.turn
	w.supplies.remaining.water = w.DAY*2
	w.supplies.remaining.berries = w.DAY*2
	game.day_command("wait_menu")
	game.wait_command("turns:144")
	game.wait_command("start")
	for i in 145:
		game.advance_wait(1)
	check(w.turn==start+144 and not game.until_dawn and w.cycle.number()==2,"Полные сутки за 144 хода")
	check(w.estate.s.charges==1 and w.dome_end==5*w.DAY,"Заряд портала и длительность купола")
	game.free()
	print("Проверок: %d, ошибок: %d" % [checks,failures])
	quit(1 if failures else 0)

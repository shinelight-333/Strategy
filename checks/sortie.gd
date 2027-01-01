extends SceneTree

var game
var w
var b
var wolf
var lord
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

func setup(gift := "wood"):
	if is_instance_valid(game):
		game.free()
	game = load("res://game/meadow.tscn").instantiate()
	root.add_child(game)
	w = game.world
	b = w.battle
	wolf = b.wolf
	lord = w.lord
	game.command("auto")
	game.command("begin")
	for t in w.talents:
		if t.id==gift:
			lord.prepare(t)
	w.rules.critical_base = -100

func jump(cell: Vector2i):
	lord.cell = cell
	game.field.hero_pos = game.iso(cell)
	w.scout.reveal(w,lord)

func relocate(cell: Vector2i):
	w.paths.set_point_solid(wolf.cell,false)
	wolf.cell = cell
	w.paths.set_point_solid(cell)
	b.observe(w)

func village():
	w.place("house",Vector2i(-6,1))
	w.place("portal",Vector2i(0,-7))
	w.place("dome",Vector2i(6,1))
	check(w.summon()=="","Призыв")

func frame(id: String):
	if not graphical:
		return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("res://.godot/sortie-"+id+".png")==OK,id)

func press(id: String):
	if not graphical:
		game.command(id)
		return
	check(game.buttons.has(id),"Кнопка "+id)
	if game.buttons.has(id):
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = game.buttons[id].get_center()
		event.pressed = true
		game._input(event)

func exploration():
	setup()
	village()
	check(not b.seen and not w.scout.known.has(wolf.cell),"Неизвестный лес скрыт")
	var tree: Vector2i = w.wood.trees.keys().filter(func(c): return not w.scout.known.has(c)).front()
	check(w.issue([w.residents[0]],"chop",tree,false,true)!="","Разрешение не открывает туман")
	check(w.route(Vector2i(-25,1)).is_empty(),"Маршрут не выдаёт препятствия в тумане")
	var target := Vector2i(-14,1)
	game.route = w.route(target)
	check(not game.route.is_empty(),"Есть путь к лесу")
	for i in 45:
		if game.route.is_empty():
			break
		game.cooldown = 0
		game._process(0.01)
	check(b.seen and game.route.is_empty() and lord.cell!=target,"Прерывание маршрута при встрече")
	check(w.scout.known.has(wolf.cell),"Волк в поле зрения")
	jump(Vector2i.ZERO)
	check(not b.seen and w.scout.known.has(wolf.cell),"Исследованное остаётся, волк скрыт")
	var p = w.residents[0]
	w.paths.set_point_solid(p.cell,false)
	p.cell = Vector2i(-15,1)
	w.paths.set_point_solid(p.cell)
	w.scout.reveal(w,p)
	check(b.seen,"Обзор фермера")
	p.cargo = 2
	w.issue([p],"home")
	w.finish_turn()
	check(w.food.ground.get(Vector2i(-15,1),0)==2 and p.cargo==0,"При срочном отзыве сброшен груз")
	check(not w.plot.has_point(wolf.cell),"Купол преграждает путь")
	setup()
	village()
	jump(Vector2i(-12,1))
	relocate(Vector2i(-13,1))
	w.finish_turn()
	check(lord.hp==lord.max_hp,"Купол защищает от укуса")
	check(b.perform(w,"attack",wolf.cell)=="" and wolf.hp<wolf.max_hp,"Из-под купола можно атаковать")
	setup()
	jump(Vector2i(2,7))
	check(w.start_work("gather",Vector2i(2,8))=="","Длительная работа начата")
	relocate(Vector2i(1,7))
	check(w.work.is_empty() and w.food.ripe[Vector2i(2,8)]==w.rules.berry_max,"Работа прервана до сбора")
	setup()
	village()
	var scout = w.residents[0]
	w.paths.set_point_solid(scout.cell,false)
	scout.cell = Vector2i(-14,1)
	w.paths.set_point_solid(scout.cell)
	scout.stats[1] = 30
	scout.set_order("move",Vector2i(-15,1),Vector2i(-15,1),false)
	w.scout.reveal(w,scout)
	w.finish_turn()
	check(b.seen and w.turn==0 and w.lord_active,"Ожидание остановлено в очереди лорда")

func duel():
	for first in [true,false]:
		setup()
		relocate(Vector2i.LEFT)
		lord.stats[1] = 25 if first else 1
		wolf.hp = 1
		lord.hp = 1
		b.perform(w,"attack",wolf.cell)
		check((wolf.hp==0 and lord.hp>0) if first else (lord.hp==0 and wolf.hp>0),"Смертельная инициатива "+str(first))
		if not first:
			await frame("defeat")
			var ap: int = lord.ap
			check(w.inventory.equip(w,lord.pack.worn.main)!="" and lord.ap==ap,"Погибший не действует")
	setup()
	lord.stats[1] = 1
	relocate(Vector2i.LEFT)
	wolf.hp = 1
	wolf.ap = 60
	wolf.begin_round(1)
	b.perform(w,"attack",wolf.cell)
	check(wolf.ap==20 and wolf.hp==0 and w.turn==0,"Два укуса, ответ, третьего нет")
	setup()
	lord.stats[1] = 30
	relocate(Vector2i(-2,0))
	lord.ap = 40
	lord.begin_round(1)
	var health: int = wolf.hp
	check(w.step(Vector2i.LEFT,false)=="" and wolf.hp==health,"Шаг без удара")
	check(b.perform(w,"attack",wolf.cell)=="" and wolf.hp<health and w.turn==1,"Шаг и удар за общий ход")
	setup()
	lord.stats[1] = 30
	relocate(Vector2i.LEFT)
	lord.energy = 0
	var ap: int = lord.ap
	check(w.step(Vector2i.RIGHT,true)!="" and b.perform(w,"roll",Vector2i.RIGHT)!="" and b.perform(w,"strong",wolf.cell)!="" and lord.ap==ap,"Истощение")
	check(b.perform(w,"attack",wolf.cell)=="" and wolf.max_hp-wolf.hp<10,"Ослабленный удар")
	wolf.ap = 20
	check(b.perform(w,"block",wolf.cell)=="" and lord.max_hp-lord.hp==7 and b.guard==0,"Ослабленный блок смягчает укус")
	setup()
	lord.stats[1] = 30
	relocate(Vector2i.LEFT)
	check(b.perform(w,"roll",Vector2i.DOWN)=="" and lord.cell==Vector2i.DOWN and b.dodge,"Перекат")
	wolf.ap = 40
	w.finish_turn()
	check(lord.max_hp-lord.hp==w.rules.bite_power-w.rules.clothes_armour and not b.dodge,"Перекат спас от одного укуса из двух")
	setup()
	lord.hp -= 20
	lord.energy = 0
	game.fight_command("sleep")
	check(lord.hp==lord.max_hp-20+w.rules.sleep_heal and lord.energy>lord.recovery_amount(0),"Сон")

func spoils():
	setup("feast")
	relocate(Vector2i.LEFT)
	lord.stats[1] = 25
	lord.hp -= 15
	wolf.hp = 1
	b.perform(w,"attack",wolf.cell)
	check(lord.hp==lord.max_hp-15+lord.talent.bonus,"Кровавый пир")
	w.turn = int(w.DAY/w.rules.minutes_per_turn)-1
	check(b.body_until>w.elapsed(),"Тело остаётся до конца суток")
	w.finish_turn()
	check(b.body_until<0 and b.perform(w,"extract",wolf.cell)!="","Ровно сутки с момента гибели")
	setup("loot")
	village()
	b.loot.heart.chance = 0
	check(not b.trophies(w,w.residents[0]).has("heart"),"Подчинённый не получает бонус лорда")
	jump(Vector2i(-20,1))
	b.strike(w,w.residents[0],wolf,200,0)
	w.inventory.add(w.inventory.create("berries",w.inventory.free_space(w)))
	check(b.perform(w,"extract",wolf.cell)=="" and w.inventory.ground.has(wolf.cell),"Переполнение")
	var total := 0
	for row in b.loot.values():
		total += row.maximum
	check(w.inventory.ground[wolf.cell].size()==total,"Все трофеи после чужого убийства")
	check(b.perform(w,"extract",wolf.cell)!="" and w.inventory.ground[wolf.cell].size()==total,"Повторное извлечение запрещено")

func casualties():
	setup()
	village()
	var p = w.residents[0]
	var other = w.residents[1]
	var hp: int = other.hp
	w.paths.set_point_solid(p.cell,false)
	p.cell = Vector2i(-15,1)
	w.paths.set_point_solid(p.cell)
	w.scout.reveal(w,p)
	relocate(Vector2i(-16,1))
	p.hp = 1
	p.logs = true
	p.cargo = 2
	w.store_group(1,[p,other])
	game.choose([p,other])
	game.command("wait_group")
	check(p.hp==0 and not p in w.residents and other.hp==hp,"Гибель одного жителя")
	check(w.wood.ground.get(p.cell,0)==2 and w.free_cell(p.cell),"Груз остался, клетка освободилась")
	check(game.selected==other and w.recall_group(1)==[other],"Группа без погибшего")
	check(not b.seen and w.summon_error()!="","Потерян обзор, повторный призыв закрыт")
	setup()
	relocate(Vector2i.LEFT)
	lord.stats[1] = 30
	wolf.ap = 0
	check(b.perform(w,"roll",Vector2i.DOWN)=="" and b.dodge,"Защита до следующей очереди")
	w.finish_turn()
	check(w.open_action(w.rules.attack_ap) and not b.dodge,"Неиспользованный перекат истёк")
	setup()
	relocate(Vector2i.LEFT)
	wolf.energy = 1
	var before: int = lord.hp
	w.finish_turn()
	check(b.rest and wolf.energy>1 and lord.hp==before,"Измотанный волк прекращает атаку")
	setup()
	relocate(Vector2i.LEFT)
	lord.stats[1] = 30
	check(b.perform(w,"strong",wolf.cell)=="" and wolf.max_hp-wolf.hp>20 and lord.max_energy-lord.energy==w.rules.strong_energy,"Сильный удар")
	wolf.hp = 1
	b.perform(w,"attack",wolf.cell)
	b.loot.heart.chance = 0
	b.perform(w,"extract",wolf.cell)
	check(w.inventory.count("hide")==1 and w.inventory.count("heart")==0,"Обычная добыча по шансам")

func journey():
	setup("wood")
	village()
	game.select_cell(Vector2i(-14,1))
	for i in 50:
		if game.route.is_empty():
			break
		game.cooldown = 0
		game._process(0.1)
	check(b.seen and lord.cell==Vector2i(-13,1),"Вышли из владения до встречи")
	game.walk(Vector2i(-14,1))
	for i in 5:
		if w.March.distance(lord.cell,wolf.cell)==1:
			break
		game.command("wait")
	check(w.March.distance(lord.cell,wolf.cell)==1,"Волк догнал лорда")
	for i in 6:
		if wolf.hp==0 or lord.hp==0:
			break
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = true
		event.position = game.field.to_global(game.field.wolf_position()-Vector2(0,20))
		game._input(event)
	check(wolf.hp==0 and lord.hp>0,"Мышью по волку до победы")
	game.command("extract")
	check(w.inventory.count("hide")==1 and b.body_until<0,"Верная добыча после похода")

func play():
	setup("loot")
	village()
	jump(Vector2i(-14,1))
	game.zoom = 1
	await frame("forest")
	game.open_desk("map")
	await frame("map")
	game.open_desk("")
	var ap: int = lord.ap
	lord.stats[1] = 8
	check(b.perform(w,"attack",wolf.cell)!="" and lord.ap==ap,"Без автоматического сближения")
	for i in 4:
		if w.March.distance(lord.cell,wolf.cell)==1:
			break
		w.finish_turn()
	check(w.March.distance(lord.cell,wolf.cell)==1 and wolf.energy<wolf.max_energy,"Погоня за лордом")
	await frame("battle")
	for i in 6:
		if wolf.hp<=0 or lord.hp<=0:
			break
		press("attack")
		await frame("strike")
	check(wolf.hp==0 and lord.hp>0 and b.body_until>0,"Волк повержен")
	await frame("trophies")
	press("extract")
	for row in b.loot.values():
		check(w.inventory.count(row.id)==row.maximum,"Добыча "+row.id)
	check(b.body_until<0,"Тело исчезло")
	await frame("win")

func run():
	exploration()
	await duel()
	spoils()
	casualties()
	journey()
	await play()
	print("Sortie checks: %d failures / %d checks" % [failures,checks])
	quit(1 if failures else 0)

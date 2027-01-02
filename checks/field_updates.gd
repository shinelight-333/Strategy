extends SceneTree

const Snapshot = preload("res://game/snapshot.gd")
const ROCK := Vector2i(-6,4)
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
	g = load("res://game/meadow.tscn").instantiate()
	root.add_child(g)
	g.command("auto")
	g.command("begin")
	w = g.world
	w.lord.prepare(w.talents[0])
	g._process(0.01)

func camera():
	setup()
	var start: Vector2 = g.focus
	var mouse := InputEventMouseButton.new()
	mouse.position = Vector2(640,300)
	mouse.button_index = MOUSE_BUTTON_MIDDLE
	mouse.pressed = true
	g._input(mouse)
	var move := InputEventMouseMotion.new()
	move.relative = Vector2(80,40)
	move.position = mouse.position+move.relative
	g._input(move)
	mouse.pressed = false
	g._input(mouse)
	g._process(0.1)
	check(g.lock_camera and g.focus.is_equal_approx(start-move.relative/g.field.scale),"Сдвиг при выбранном лорде")
	check(not g.dragging and w.turn==0 and w.lord.cell==Vector2i.ZERO,"Без приказа на движение")
	g.command("lord")
	g._process(0.1)
	check(not g.lock_camera and g.focus==start,"Портрет возвращает камеру")
	g.lock_camera = true
	g.focus = Vector2(100,50)
	var tab := InputEventKey.new()
	tab.pressed = true
	tab.physical_keycode = KEY_TAB
	g._input(tab)
	g._process(0.1)
	check(not g.lock_camera and g.focus==start and not g.territory,"Tab возвращает к лорду без дома")

func animals():
	setup()
	var boar = w.front.spawn(w,"boar",Vector2i(4,0))
	w.battle.observe(w)
	var origin: Vector2 = g.iso(boar.cell)
	check(boar in w.battle.visible and w.front.walk(w,boar,Vector2i(2,0)),"Шаг видимого кабана")
	var end: Vector2 = g.iso(boar.cell)
	check(origin!=end and g.field.person_position(boar)==origin,"Отрисовка начинается с прежней клетки")
	g.field.animate_steps(0.04)
	var mid: Vector2 = g.field.person_position(boar)
	check(mid!=origin and mid!=end and mid.distance_to(end)<origin.distance_to(end),"Промежуточный кадр")
	check(g.encounter_at(g.field.transform*(g.field.enemy_position(boar)-Vector2(0,20))).get("cell")==boar.cell,"Выбор движущейся цели")
	g.field.animate_steps(1.0)
	check(g.field.person_position(boar)==end and not g.field.trails.has(boar),"Завершение шага")

func mining():
	setup()
	w.lord.cell = ROCK+Vector2i.RIGHT
	g.pointer = g.field.transform*(g.iso(ROCK)-Vector2(0,14))
	check(g.resource_at()==ROCK,"Верхняя часть валуна доступна по ПКМ")
	g.select_or_walk()
	check(g.object_open and g.object_action()=="mine","Меню валуна до призыва")
	var energy: int = w.lord.energy
	g.object_command("personal")
	w.work_step()
	check(w.lord.energy==energy-w.rules.mining_energy and w.work.is_empty(),"Личная добыча без топора")
	check(not w.objects.has(ROCK) and not w.estate.s.deposits.has(ROCK) and w.free_cell(ROCK),"Валун исчез и освободил проход")
	w.inventory.collect(w)
	check(w.inventory.count("stone")==w.rules.deposit_stone and w.inventory.count("ore")==w.rules.deposit_ore,"Добыча подобрана ровно один раз")
	check(w.start_work("mine",ROCK)!="","Повторная добыча невозможна")
	var sites: Dictionary = w.estate.s.sites
	sites[Vector2i.ONE] = {"id":"quarry","done":true}
	sites[Vector2i.ZERO] = {"id":"quarry","done":false}
	var trade = w.realms.trade
	w.realms.produce(w)
	w.realms.s.day += 1
	w.realms.produce(w)
	check(trade.stock(w,"stone")==2*w.rules.quarry_stone,"Только завершённая каменоломня даёт камень")
	check(trade.stock(w,"clay")==0 and trade.stock(w,"salt")==0,"Нет глины и соли в обе смены")

func stacks():
	setup()
	check(w.place("house",Vector2i(-6,1))=="","Дом для обмена")
	var pack = w.inventory
	var item: Dictionary = pack.add(pack.create("fang",5))
	var other: Dictionary = pack.create("fang")
	other.rank = "iron"
	pack.add(other)
	pack.add(pack.create("fang",2))
	check(item.amount==7 and other.amount==1,"Совпадающие трофеи объединены по рангу")
	var part: Dictionary = pack.split(item.uid,3)
	pack.bind(1,part.uid)
	pack.merge(item.uid)
	check(item.amount==7 and pack.hotbar[1]==item.uid and pack.count("fang")==8,"Слияние сохраняет быстрый доступ")
	var cell := Vector2i(1,0)
	pack.drop(w,cell,{item.uid:4})
	check(item.amount==3 and pack.ground[cell][0].amount==4 and pack.ground[cell][0].uid!=item.uid,"Частичная выгрузка")
	pack.collect(w,pack.nearby(w).filter(func(p): return p.id=="fang")[0],2)
	check(item.amount==5 and pack.ground[cell][0].amount==2,"Частичный подбор")
	pack.exchange(w,item,4,false)
	pack.exchange(w,pack.house[0],2,true)
	check(item.amount==3 and pack.house[0].amount==2,"Обмен частью стопки с домом")
	pack.split(item.uid,1)
	var data: Dictionary = Snapshot.capture(g).duplicate(true)
	var restored = load("res://game/meadow.tscn").instantiate()
	check(Snapshot.restore(restored,data) and restored.world.inventory.find(item.uid).amount==2,"Разделённые стопки сохраняются")
	restored.free()
	data.erase("stacks")
	data.estate.deposits[ROCK].stone = 100
	data.estate.deposits[ROCK].new = false
	restored = load("res://game/meadow.tscn").instantiate()
	check(Snapshot.restore(restored,data) and restored.world.inventory.find(item.uid).amount==3,"Старые стопки собираются при загрузке")
	var old_rock: Dictionary = restored.world.estate.s.deposits[ROCK]
	check(old_rock.stone==w.rules.deposit_stone and not old_rock.new,"Старая залежь не даёт вторую книгу")
	restored.free()

func jobs():
	setup()
	w.place("house",Vector2i(-6,1))
	w.place("portal",Vector2i(0,-7))
	w.place("dome",Vector2i(6,1))
	w.summon()
	w.inventory.add(w.inventory.create("builder_book",2))
	w.estate.train(w,w.residents[0],"builder")
	g.command("filter")
	g.command("team:builder")
	check(g.members==[w.residents[0]] and g.filtered()==g.members,"Отбор всей профессии")
	g.open_estate("people")
	g.estate_action("jobs")
	g.command("team:farmer")
	check(g.list_entries().size()==w.residents.size()-1 and g.team()==g.list_entries(),"Выбор всех фермеров во владении")
	g.estate_action("jobs")
	g.command("job:")
	check(g.list_entries()==w.residents and g.team().size()==w.residents.size()-1,"Сброс фильтра сохраняет отметки")

func run():
	camera()
	animals()
	mining()
	stacks()
	jobs()
	print("Field updates checks=",checks," failures=",failures)
	quit(1 if failures else 0)

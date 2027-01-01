extends "res://game/painting.gd"

const World = preload("res://game/world.gd")
const SIZE := Vector2(1440,810)
const CENTER := Vector2(720,352)
const ZOOMS := [0.65, 1.0, 1.55]
const FRAME := Color("2188a2")
const NAVY := Color("07172df5")
const RED := Color("ff9980")
const Resident = preload("res://game/resident.gd")
var world := World.new()
var selected: Resident
var members := []
var arrivals := []
var targeting := false
var work_mode := ""
var zone_open := false
var draft := {}
var crew := []
var overlay := ""
var show_zones := false
var corner = null
var outlining := false
var naming := false
var zone_focus := Vector2.ZERO
var editor_zoom := 0.85
var disabled_categories := []
var zone_center := Vector2i.ZERO
var allow_outside := false
var journal_folded := false
var sprint := false
var preview := {}
var preview_text := ""
var context := Rect2()
var menu_target := Vector2i.ZERO
var menu_move := Vector2i.ZERO
var object_open := false
var auto_goal := ""
var folded := false
var results := false
var details := false
var arrival := -1.0
var modal := true
var remaining: int = world.rules.points
var zoom := 1
var grid := false
var running := false
var territory := false
var build := ""
var route: Array[Vector2i] = []
var buttons := {}
var notice := ""
var timeout := 0.0
var dev := false
var pointer := Vector2.ZERO
var field

func cursor_cell() -> Vector2i:
	return unproject(field.to_local(pointer))

func resource_at() -> Vector2i:
	var local: Vector2 = field.to_local(pointer)
	var cell := cursor_cell()
	for pile in world.wood.ground:
		if (local-field.pile_position(pile)).length()<=21:
			return pile
	for pile in world.food.ground:
		if (local-iso(pile)-Vector2(23,-1)).length()<=18:
			return pile
	if world.food.ripe.has(cell) or world.food.ground.has(cell) or world.wood.trees.has(cell) or world.wood.ground.has(cell):
		return cell
	for bush in world.food.ripe:
		var offset := local-iso(bush)
		if absf(offset.x)<=28 and offset.y>=-33 and offset.y<=7:
			return bush
	var best := INF
	for tree in world.wood.trees:
		var offset := local-iso(tree)
		if absf(offset.x)>31 or offset.y>7 or offset.y< -124:
			continue
		var t: Dictionary = world.wood.trees[tree]
		if t.stage!="fell" and offset.y< -26:
			continue
		var dist := (offset+Vector2(0,65 if t.stage=="fell" else 10)).length_squared()
		if dist<best:
			cell = tree
			best = dist
	return cell

func field_bottom() -> int:
	if world.residents.is_empty() or results or details or arrival >= 0:
		return 660
	return 619 if folded else 522

func over_field() -> bool:
	return pointer.y > 48 and pointer.y < field_bottom() and pointer.x >= 0 and pointer.x < SIZE.x

func panel(rect: Rect2):
	draw_rect(rect,NAVY)
	draw_rect(rect.grow(-2),FRAME,false,1)
	draw_rect(rect.grow(-6),Color("194263"),false,1)
	for x in [-1,1]:
		for y in [-1,1]:
			var p := rect.get_center()+(rect.size/2-Vector2(6,6))*Vector2(x,y)
			diamond(p,Vector2(4,4),ICE)
			draw_line(p,p-Vector2(21*x,0),ICE,1.3)
			draw_line(p,p-Vector2(0,13*y),ICE,1.3)

func button(id: String, rect: Rect2, title: String, active := false, enabled := true):
	active = active and enabled
	var hover := enabled and rect.has_point(pointer)
	if enabled:
		buttons[id] = rect
	draw_rect(rect,Color("155168") if active or hover else Color("102b47"))
	draw_rect(rect,ICE if active or hover else FRAME if enabled else Color("203551"),false,1.5)
	label(rect.get_center()+Vector2(0,6),title,17,GOLD if active else PALE if enabled else Color("7495a9"),true)

func _draw():
	buttons.clear()
	if modal:
		awakening()
		return
	var mins: int = world.rules.start_minutes + world.elapsed()
	panel(Rect2(0,0,1440,48))
	diamond(Vector2(30,24),Vector2(8,12),GOLD)
	var status := "Лесная поляна"
	if world.placed.has("house"):
		status = "Владение   /   " + world.ranks.wood.title + " ранг"
	if world.residents.is_empty() or arrival >= 0:
		label(Vector2(52,31),status,19,GOLD)
		label(Vector2(402,30),"Ядро   %d       Свитки   %d" % [world.inventory.count("core"),world.buildings.size()-world.placed.size()],18)
	else:
		var idle := world.residents.filter(func(p): return p.order=="").size()
		label(Vector2(48,21),"Владение",15,GOLD)
		label(Vector2(48,39),world.ranks.wood.title+" ранг",13,MUTED)
		label(Vector2(204,21),"Жители   %d" % world.residents.size(),15)
		label(Vector2(204,39),"Свободны   %d" % idle,13,ICE)
		supply_icon(2,Vector2(340,24),23)
		wood_icon(Vector2(340,33),0.72)
		for logs in [false,true]:
			var y := 20+18*int(logs)
			var stock := world.wood.stock if logs else world.food.stock
			var cap: int = world.rules.wood_capacity if logs else world.rules.house_capacity
			label(Vector2(360,y),"Дом  %d / %d" % [stock,cap],14,RED if stock>=cap else GOLD)
			label(Vector2(475,y),"У жителей  %d" % world.carried(logs),14)
			label(Vector2(595,y),"На земле  %d" % world.food.on_ground(logs),14,MUTED)
			label(Vector2(701,y),"Площадки  %d" % world.logistics.stored(logs),14,ICE)
	if world.dome_end > 0:
		var left := world.dome_end-world.elapsed()
		label(Vector2(827,30),"Купол   %d д. %02d:%02d" % [int(left/1440.0),int(left/60.0)%24,left%60],17,ICE)
	else:
		label(Vector2(827,30),"Защита истекла" if world.dome_end == 0 else "Купол не установлен",17,MUTED)
	label(Vector2(1030,30),"Ход  %d" % (world.turn+1),18)
	draw_circle(Vector2(1197,24),9,GOLD)
	label(Vector2(1220,31),"День %d     %02d:%02d" % [1+int(mins/1440.0),int(mins/60.0)%24,mins%60],21,GOLD)
	if zone_open or overlay=="yard":
		return
	panel(Rect2(0,660,276,150))
	minimap()
	panel(Rect2(276,660,571,150))
	draw_rect(Rect2(292,677,118,116),FRAME,false,1)
	sprite(PORTRAIT,Vector2(351,792),116)
	panel(Rect2(847,660,593,150))
	if selected and not details:
		buttons["lord"] = Rect2(292,677,118,116)
		draw_rect(buttons.lord,ICE,false,2)
		worker_panel()
	else:
		lord_panel()
	if dev and not details and not results and arrival < 0:
		panel(Rect2(10,60,355,112))
		label(Vector2(24,87),"Разработка   ·   %d FPS" % Engine.get_frames_per_second(),17,GOLD)
		label(Vector2(24,111),"F2   Талант       F3   +1 час",16)
		label(Vector2(24,134),"T  Телепорт    F4  Призыв    F6  Ягоды",15)
		label(Vector2(24,157),"F7   Древесина и топор",15)

func worker_panel():
	pass

func lord_panel():
	var lord := world.lord
	label(Vector2(427,691),"Лорд",22,GOLD)
	label(Vector2(510,690),world.ranks[lord.rank].title+" ранг",16,MUTED)
	bar(707,lord.hp,lord.max_hp,Color("83d859"),"Здоровье")
	bar(736,lord.energy,lord.max_energy,Color("37bcf0"),"Силы")
	label(Vector2(427,789),"ОД на ход   %d       Круг %d   ·   %d ОД" % [lord.ap,lord.round_number,lord.round_ap],17,ICE)
	label(Vector2(712,690),["Бодрый","В норме","Уставший","Измотан","Истощён"][lord.fatigue()],15)
	for i in world.buildings.size():
		if not world.residents.is_empty():
			break
		var id: String = world.buildings.keys()[i]
		var item: Dictionary = world.buildings[id]
		var r := Rect2(865+i*126,678,116,88)
		var done: bool = world.placed.has(id)
		var ready_to_call := done and id=="portal" and world.residents.is_empty()
		button(id,r,"",build==id or ready_to_call,not done or ready_to_call)
		var tint := Color(1,1,1,0.42 if done and not ready_to_call else 1.0)
		if id == "dome":
			beacon(r.position+Vector2(58,52),46,tint)
		else:
			sprite(item.texture,r.position+Vector2(58,59),57,tint)
		label(r.position+Vector2(58,80),"Призвать" if ready_to_call else item.title,16,GOLD if ready_to_call else MUTED if done else PALE,true)
		label(r.position+Vector2(10,19),"✓" if done and not ready_to_call else str(i+1),15,GOLD)
	button("wait",Rect2(1250,678,170,39),"Ждать   ·   Пробел")
	button("run",Rect2(1250,727,170,39),"Бег   ·   Shift" if running else "Шаг   ·   Shift",running)
	button("grid",Rect2(865,774,116,25),"Сетка   G",grid)
	button("view",Rect2(991,774,206,25),"К лорду   Tab" if territory else "Обзор из дома   Tab",territory, world.placed.has("house"))
	button("bag",Rect2(1207,774,152,25),"Инвентарь   E")
	label(Vector2(1390,792),["−","1×","+"][zoom],16,ICE,true)
	if arrival < 0 and not results and not details:
		hint()

func bar(y: int, amount: int, limit: int, color: Color, title: String):
	label(Vector2(427,y+13),title,16)
	draw_rect(Rect2(520,y,198,15),Color("173651"))
	draw_rect(Rect2(522,y+2,194.0*amount/limit,11),color)
	for i in range(1,10):
		draw_line(Vector2(522+i*19.4,y),Vector2(522+i*19.4,y+15),Color("07172888"),1)
	label(Vector2(733,y+13),"%d / %d" % [amount,limit],16)

func minimap():
	var mid := Vector2(138,736)
	var factor := 0.078
	diamond(mid,TILE*65*factor,Color("447d56"))
	for cell in world.objects:
		var color := Color("54d0fa") if world.objects[cell]=="~" else Color("195446")
		draw_circle(mid+iso(cell)*factor,2.4,color)
	diamond(mid,TILE*world.plot.size.x*factor,Color("adce6244"),ICE)
	for id in world.placed:
		if id != "dome" or world.dome_end > 0:
			diamond(mid+iso(world.placed[id])*factor,Vector2(4,4),Color.WHITE)
	for cell in world.logistics.yards:
		diamond(mid+iso(cell)*factor,Vector2(4,3),GOLD)
	if arrival < 0:
		for person in world.residents:
			draw_circle(mid+iso(person.cell)*factor,3,Color.WHITE if person in members else ICE)
	draw_circle(mid+iso(world.lord.cell)*factor,4,GOLD)
	var view := Rect2(mid+field.to_local(Vector2(0,48))*factor,Vector2(1440,field_bottom()-48)*factor/field.scale.x)
	draw_rect(view,Color("ffffff88"),false,1)

func hint():
	if object_open:
		return
	var line := "WASD   Шаг      ЛКМ   Маршрут      Колесо   Масштаб      I   Лорд"
	if not world.residents.is_empty():
		line = "ПКМ   Дерево или куст     ·     Топоры дома   %d     ·     У лорда   %d / %d" % [world.wood.axes,world.lord.axe,world.wood.tools.axe.durability]
	if not world.work.is_empty():
		var cell: Vector2i = world.work.cell
		if world.work.action=="gather":
			line = "Сбор ягод    ·    Осталось %d" % world.food.ripe[cell]
		elif world.wood.trees.has(cell):
			var t: Dictionary = world.wood.trees[cell]
			line = "%s   %d / %d    ·    Топор   %d / %d" % [world.wood.STAGES[t.stage],t.done,t.data[t.stage],world.lord.axe,world.wood.tools.axe.durability]
		line += "     ·     Esc или ПКМ   Прервать"
	if territory:
		line = "Средняя кнопка   Переместить камеру       Tab   К лорду"
	if not route.is_empty():
		line = "%s     ·     ПКМ   Остановиться" % travel_estimate(world.lord,route.size(),running)
	if build != "":
		var error := world.placement_error(build,cursor_cell())
		line = (error if error != "" else "ЛКМ   Установить бесплатно") + "      ПКМ   Отменить"
	for id in world.buildings:
		if buttons.has(id) and buttons[id].has_point(pointer):
			line = world.buildings[id].description
			if id == "portal" and world.placed.has(id):
				line = world.summon_error()
				if line == "":
					line = "Первый призыв   ·   %d фермеров   ·   Без расхода хода" % world.summon_count()
	if timeout > 0:
		line = notice
	var y := field_bottom()-49
	if line != "":
		draw_rect(Rect2(355,y,730,38),Color("07172bdb"))
		label(Vector2(720,y+25),line,17,GOLD if timeout>0 else PALE,true)
	if Input.is_physical_key_pressed(KEY_I) or Rect2(292,677,118,116).has_point(pointer):
		draw_set_transform(Vector2(0,field_bottom()-660))
		panel(Rect2(278,390,566,216))
		var t := world.lord.talent
		label(Vector2(301,427),t.title+"   ·   "+world.ranks[t.rank].title+" ранг",21,GOLD)
		label(Vector2(301,455),t.description,17)
		for i in world.lord.stats.size():
			label(Vector2(301+(i%2)*265,491+int(i/2.0)*27),"%s   %d" % [world.Actor.STATS[i],world.lord.stats[i]],17,ICE)
		draw_set_transform(Vector2.ZERO)

func travel_estimate(person, steps: int, fast: bool, turns := 0) -> String:
	if turns==0:
		turns = person.travel_turns(steps,fast)
	var duration := "ходов ≈ %d" % turns if turns>0 else "не хватит сил"
	return "%d шаг.   ·   %d ОД   ·   %s" % [steps,person.travel_cost(fast)*steps,duration]

func awakening():
	draw_rect(Rect2(Vector2.ZERO,SIZE),Color("03122766"))
	panel(Rect2(354,103,732,604))
	label(Vector2(720,149),"Пробуждение",31,GOLD,true)
	label(Vector2(720,186),"Вы попали в мир возможностей. Получите случайный талант",18,PALE,true)
	label(Vector2(720,214),"от деревянного до божественного ранга и начните создавать свою империю.",17,PALE,true)
	draw_rect(Rect2(385,239,670,109),Color("102d4b"))
	sprite(PORTRAIT,Vector2(452,346),110)
	var gift := world.lord.talent
	label(Vector2(530,274),gift.title,23,GOLD)
	label(Vector2(530,301),world.ranks[gift.rank].title+" ранг",17,ICE)
	label(Vector2(530,328),gift.description,17)
	label(Vector2(720,391),"Распределите очки характеристик     ·     Осталось %d" % remaining,20,PALE,true)
	for i in world.lord.stats.size():
		var p := Vector2(397+(i%2)*346,418+int(i/2.0)*46)
		label(p+Vector2(0,23),world.Actor.STATS[i],18)
		button("-"+str(i),Rect2(p+Vector2(180,0),Vector2(34,32)),"−",false,world.lord.stats[i]>world.rules.start_stat)
		label(p+Vector2(240,23),str(world.lord.stats[i]),19,GOLD,true)
		button("+"+str(i),Rect2(p+Vector2(266,0),Vector2(34,32)),"+",false,remaining>0)
	label(Vector2(720,621),"Здоровье   %d       Физические силы   %d       ОД на ход   %d" % [world.lord.hp,world.lord.energy,world.lord.ap],17,ICE,true)
	button("auto",Rect2(475,643,234,43),"Автораспределение" if remaining else "Сбросить очки")
	button("begin",Rect2(727,643,234,43),"Выйти на поляну",true,remaining==0)

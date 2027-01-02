extends "res://game/panels.gd"

const World = preload("res://game/world.gd")
const SIZE := Vector2(1440,810)
const CENTER := Vector2(720,352)
const ZOOMS := [0.65, 1.0, 1.55]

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
var object_selected := false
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
var preview_only := false
var notice := ""
var timeout := 0.0
var dev := false

var field
var ui_options := world.table("interface")
var ui := default_ui()
var desk := ""
var small_map
var big_map
var panel_buttons := {}
var saved_pointer := Vector2.ZERO
var lord_rect := Rect2()

func default_ui() -> Dictionary:
	var result := {}
	for row in ui_options.values():
		result[row.id] = row.value
	return result

func ui_scale(id: String) -> float:
	return ui[id]/100.0

func bottom_edge() -> int:
	return 810-roundi(150*maxf(ui_scale("info"),maxf(ui_scale("mini"),ui_scale("actions"))))

func pinned_hud() -> bool:
	return not (modal or results or details or arrival>=0 or zone_open or overlay!="" or context.has_area() or object_open or desk!="")

func header_y() -> float:
	return SIZE.y*(1.0-1.0/scale.y) if pinned_hud() else 0.0

func top_edge() -> int:
	return roundi(header_y()+48*ui_scale("header"))

func compact_hud() -> bool:
	return field_bottom()-top_edge() < (350 if world.lord.fogged else 300)

# Рисование, наведение и нажатие используют одно преобразование панели.
func start_panel(id: String, anchor: Vector2, shift := Vector2.ZERO):
	var factor := ui_scale(id)
	panel_transform = Transform2D(0,Vector2.ONE*factor,0,anchor*(1-factor)+shift)
	draw_set_transform_matrix(panel_transform)
	saved_pointer = pointer
	pointer = panel_transform.affine_inverse()*pointer
	panel_buttons = buttons
	buttons = {}

func end_panel():
	for id in buttons:
		panel_buttons[id] = panel_transform*buttons[id]
	buttons = panel_buttons
	pointer = saved_pointer
	panel_transform = Transform2D.IDENTITY
	draw_set_transform_matrix(panel_transform)

func on_map(point: Vector2) -> Vector2:
	return field.transform.affine_inverse()*point

func cursor_cell() -> Vector2i:
	return unproject(on_map(pointer))

func rock_at(cell: Vector2i) -> Vector2i:
	if world.estate.s.deposits.has(cell):
		return cell
	var local := on_map(pointer)
	for dir in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.ONE]:
		var rock: Vector2i = cell+dir
		if world.estate.s.deposits.has(rock) and world.scout.known.has(rock):
			var offset := local-iso(rock)+Vector2(2,5)
			if (offset/Vector2(20,12)).length_squared()<=1:
				return rock
	return cell

func resource_at() -> Vector2i:
	var local: Vector2 = on_map(pointer)
	var cell := cursor_cell()
	if not world.scout.known.has(cell):
		return world.MAP.end
	for pile in world.inventory.ground:
		if world.scout.known.has(pile) and world.food.has_minerals(world,pile) and (local-field.pile_position(pile)+Vector2(0,17)).length()<=18:
			return pile
	for pile in world.wood.ground:
		if not world.scout.known.has(pile):
			continue
		if (local-field.pile_position(pile)).length()<=21:
			return pile
	for pile in world.food.ground:
		if not world.scout.known.has(pile):
			continue
		if (local-iso(pile)-Vector2(23,-1)).length()<=18:
			return pile
	var rock := rock_at(cell)
	if world.food.has_minerals(world,rock):
		return rock
	if world.food.ripe.has(cell) or world.food.ground.has(cell) or world.wood.trees.has(cell) or world.wood.ground.has(cell):
		return cell
	for bush in world.food.ripe:
		if not world.scout.known.has(bush):
			continue
		var offset := local-iso(bush)
		if absf(offset.x)<=28 and offset.y>=-33 and offset.y<=7:
			return bush
	var best := INF
	for tree in world.wood.trees:
		if not world.scout.known.has(tree):
			continue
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
		return bottom_edge()
	return bottom_edge()-roundi((41 if folded else 138)*ui_scale("roster"))

func over_field() -> bool:
	return pointer.y > top_edge() and pointer.y < field_bottom() and Rect2(Vector2.ZERO,SIZE).has_point(to_global(pointer))
func _draw():
	buttons.clear()
	if modal:
		awakening()
		return
	start_panel("header",Vector2(720,0),Vector2(0,header_y()))
	header()
	end_panel()
	if zone_open or overlay=="yard":
		return
	start_panel("mini",Vector2(0,810))
	panel(Rect2(0,660,276,150))
	button("atlas",Rect2(208,670,56,28),"N  +",desk=="map")
	buttons["mini"] = Rect2(7,667,262,136)
	end_panel()
	var worker := selected!=null and not details
	var resource := (object_selected or object_open) and not worker and not details and not results
	start_panel("info",Vector2(561,810))
	panel(Rect2(276,660,571,150))
	lord_rect = panel_transform*Rect2(292,677,118,116)
	draw_rect(Rect2(292,677,118,116),ICE if worker else FRAME,false,1)
	sprite(PORTRAIT,Vector2(351,792),116)
	if resource:
		buttons["resource_object_close"] = Rect2(292,677,118,116)
		call("resource_panel")
	elif worker:
		buttons["lord"] = Rect2(292,677,118,116)
		worker_panel()
	else:
		buttons["lord"] = Rect2(292,677,118,116)
		lord_panel()
	end_panel()
	start_panel("actions",Vector2(1440,810))
	panel(Rect2(847,660,593,150))
	if resource:
		call("resource_actions")
	elif worker:
		worker_actions()
	else:
		lord_actions()
	end_panel()
	if not resource and not worker and arrival<0 and not results and not details and desk=="":
		hint()
	if dev and not details and not results and arrival < 0:
		panel(Rect2(10,60,355,161))
		label(Vector2(24,87),"Разработка   ·   %d FPS" % Engine.get_frames_per_second(),17,GOLD)
		label(Vector2(24,111),"F2   Талант       F3   +1 час",16)
		label(Vector2(24,134),"T  Телепорт    F4  Призыв    F6  Ягоды",15)
		label(Vector2(24,157),"F7   Древесина и топор",15)
		label(Vector2(24,180),"F8   Завершить строительство",15)
		label(Vector2(24,203),"F11   Монстр    F12   Вторжение",15)

func worker_panel():
	pass

func worker_actions():
	pass

func lord_panel():
	var lord := world.lord
	label(Vector2(427,691),"Лорд",22,GOLD)
	label(Vector2(510,690),world.ranks[lord.rank].title+" ранг",16,MUTED)
	bar(707,lord.hp,lord.max_hp,Color("83d859"),"Здоровье")
	bar(736,lord.energy,lord.max_energy,Color("37bcf0"),"Силы")
	label(Vector2(427,789),"ОД на ход   %d       Круг %d   ·   %d ОД" % [lord.ap,lord.round_number,lord.round_ap],17,ICE)
	label(Vector2(712,690),["Бодрый","В норме","Уставший","Измотан","Истощён"][lord.fatigue()],15)

func lord_actions():
	for i in world.buildings.size():
		if world.summoned:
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

func bar(y: int, amount: int, limit: int, color: Color, title: String):
	label(Vector2(427,y+13),title,16)
	draw_rect(Rect2(520,y,198,15),Color("173651"))
	draw_rect(Rect2(522,y+2,194.0*amount/limit,11),color)
	for i in range(1,10):
		draw_line(Vector2(522+i*19.4,y),Vector2(522+i*19.4,y+15),Color("07172888"),1)
	label(Vector2(733,y+13),"%d / %d" % [amount,limit],16)

func header():
	panel(Rect2(0,0,1440,48))
	var sky = world.cycle
	var settled := world.placed.has("house")
	var show_stock := settled and (not world.residents.is_empty() or world.placed.size()==world.buildings.size())
	var x := 22
	if ui.title or ui.rank:
		diamond(Vector2(x,24),Vector2(7,10),GOLD)
		if ui.title:
			label(Vector2(x+16,21),"Владение" if settled else "Лесная поляна",15,GOLD)
		if ui.rank:
			label(Vector2(x+16,39),world.ranks[world.estate.s.rank].title+" ранг",13,MUTED)
		x += 148
	if ui.people or ui.idle:
		if ui.people:
			label(Vector2(x,21),"Жители   %d" % world.residents.size(),15)
		if ui.idle:
			label(Vector2(x,39),"Свободны   %d" % world.residents.filter(func(p): return p.order=="").size(),14,ICE)
		x += 122
	if not show_stock:
		label(Vector2(x+30,30),"Ядро   %d       Свитки   %d" % [world.inventory.count("core"),world.buildings.size()-world.placed.size()],18)
	else:
		var both: bool = ui.logs and ui.berries
		for logs in [false,true]:
			if not ui["logs" if logs else "berries"]:
				continue
			var y := (20+18*int(logs)) if both else 30
			var stock := world.wood.stock if logs else world.food.stock
			var cap: int = world.rules.wood_capacity if logs else world.rules.house_capacity
			if logs:
				wood_icon(Vector2(x+14,y-5),0.70)
			else:
				supply_icon(2,Vector2(x+14,y+3),22)
			var empty: bool = ui.warning and stock==0
			label(Vector2(x+33,y),("! " if empty else "")+("Склад %d / %d" if world.estate.count("store") else "Дом  %d / %d") % [stock,cap],14,RED if empty or stock>=cap else GOLD)
			label(Vector2(x+155,y),"У жителей  %d" % world.carried(logs),14)
			label(Vector2(x+274,y),"На земле  %d" % world.food.on_ground(logs),14,MUTED)
			label(Vector2(x+379,y),"Площадки  %d" % world.logistics.stored(logs),14,ICE)
	if ui.dome:
		var left := world.dome_end-world.elapsed()
		var status := "Защита истекла" if world.dome_end==0 else "Купол не установлен"
		if world.dome_end>0:
			status = "Купол   %d д. %02d:%02d" % [int(left/1440.0),int(left/60.0)%24,left%60]
		label(Vector2(798,20),status,14,ICE if world.dome_end>0 else MUTED)
	if ui.turn:
		label(Vector2(798,39),"Ход  %d" % (world.turn+1),14,PALE)
	if ui.gold:
		label(Vector2(982,20),"Золото  %d" % world.supplies.gold,14,GOLD)
	if ui.water:
		label(Vector2(982,39),"Фляги  %d" % world.inventory.count("water"),14,ICE)
	if ui.magic:
		label(Vector2(1087,20),"Крист.  %d" % world.inventory.count("magic"),14,ICE)
	if ui.stone:
		label(Vector2(1087,39),"Камень  %d" % world.estate.s.stock.stone,14,PALE)
	if ui.day:
		var color := ICE if sky.night else GOLD
		draw_circle(Vector2(1204,14),8,color)
		if sky.night:
			draw_circle(Vector2(1209,11),7,NAVY)
		elif sky.phase!="День":
			draw_rect(Rect2(1192,16,24,8),NAVY)
			draw_line(Vector2(1193,17),Vector2(1216,17),color,2)
		label(Vector2(1224,20),"%s %d" % [sky.phase,sky.number()],15,color)
		var event: int = sky.rules.dawn_minutes if sky.night else sky.rules.dawn_minutes+sky.rules.daylight_minutes
		label(Vector2(1193,39),("Рассвет " if sky.night else "Ночь ")+sky.stamp(event),13,MUTED)
	if ui.time:
		label(Vector2(1300,30),sky.stamp(sky.minutes),20,GOLD)
	button("settings",Rect2(1377,8,48,32),"",desk=="settings")
	var pos := Vector2(1401,24)
	draw_circle(pos,8,GOLD,false,4,true)
	for i in 8:
		var d := Vector2.from_angle(i*PI/4)
		draw_line(pos+7*d,pos+13*d,GOLD,4,true)

func hint():
	if object_open:
		return
	var line := "WASD   Шаг      ЛКМ   Маршрут      Колесо   Масштаб      I   Лорд"
	if not world.residents.is_empty():
		line = "ПКМ   Дерево, валун или куст     ·     Топоры дома   %d     ·     У лорда   %d / %d" % [world.wood.axes,world.lord.axe,world.wood.tools.axe.durability]
	if not world.work.is_empty():
		var cell: Vector2i = world.work.cell
		if world.work.action=="gather":
			line = "Сбор ягод    ·    Осталось %d" % world.food.ripe[cell]
		elif world.work.action=="mine":
			line = "Добыча камня"
		elif world.wood.trees.has(cell):
			var t: Dictionary = world.wood.trees[cell]
			line = "%s   %d / %d    ·    Топор   %d / %d" % [world.wood.STAGES[t.stage],t.done,t.data[t.stage],world.lord.axe,world.wood.tools.axe.durability]
		line += "     ·     Esc или ПКМ   Прервать"
	if territory:
		line = "Мини-карта или средняя кнопка   ·   Сдвиг камеры       Tab   К лорду"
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
	if world.battle.seen and build=="" and not territory:
		line = "ЛКМ по цели   ·   Удар или выстрел       WASD   ·   Шаг       Пробел   ·   Ждать"
		if world.cycle.night and world.battle.protected_by_dome(world,world.lord.cell):
			line = "Под защитой купола   ·   За тонкой границей действует туман"
		if world.battle.last_hit!="":
			line = world.battle.last_hit+"      ·      ЛКМ  Удар      WASD  Шаг      Пробел  Ждать"
	elif world.battle.body_until>0:
		line = "Подойдите к телу и извлеките трофеи   ·   Осталось %d мин" % (world.battle.body_until-world.elapsed())
	elif not world.residents.is_empty() and world.battle.wolf.hp>0 and route.is_empty() and world.work.is_empty() and not territory:
		if world.cycle.night:
			line = "Ночью враги сильнее   ·   H  Отзыв выбранных жителей     N  Карта"
		elif world.cycle.phase=="Вечер":
			line = "Скоро ночь   ·   Выберите жителей и нажмите H для возвращения"
		else:
			line = "Следы ведут на северо-запад   ·   A  К лесу     R  Сон     N  Карта"
	if not territory and build=="" and not world.battle.seen and get("lock_camera"):
		line = "Свободный обзор   ·   Tab или портрет вернут камеру к лорду"
	if timeout > 0:
		line = notice
	var y := field_bottom()-49
	if line != "":
		var left := maxf(320,to_local(Vector2.ZERO).x+8)
		var right := minf(1110,to_local(SIZE).x-8)
		var width := minf(730,right-left)
		var mid := clampf(720,left+width/2,right-width/2)
		var line_width := ThemeDB.fallback_font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x
		var text_size := mini(17,floori(17*(width-14)/maxf(1,line_width)))
		draw_rect(Rect2(mid-width/2,y,width,38),Color("07172bdb"))
		label(Vector2(mid,y+25),line,text_size,GOLD if timeout>0 else PALE,true)
	if Input.is_physical_key_pressed(KEY_I) or lord_rect.has_point(pointer):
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

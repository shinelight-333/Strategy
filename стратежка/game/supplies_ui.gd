extends "res://game/orders_ui.gd"

const LEAF := Color("a1e675")

func _draw():
	super()
	if modal or details or results or arrival>=0 or context.has_area() or overlay!="":
		return
	if object_open:
		for id in buttons.keys():
			if not id.begins_with("resource_") and id!="return_object":
				buttons.erase(id)
		object_panel()
		return
	if zone_open:
		return
	if not compact_hud() and (not world.residents.is_empty() or world.battle.seen or world.battle.wolf.hp==0 or world.turn>0 or world.supplies.gold!=world.rules.initial_gold):
		start_panel("journal",Vector2(0,field_bottom()))
		draw_journal()
		end_panel()
	if over_field() and build=="" and not boxing and not dragging and not buttons.get("journal",Rect2()).has_point(pointer):
		var cell := resource_at()
		if world.estate.s.deposits.has(cell):
			var at := (pointer+Vector2(18,18)).clamp(Vector2(8,60),Vector2(1072,field_bottom()-82))
			panel(Rect2(at,Vector2(360,75)))
			label(at+Vector2(18,30),"Валун   ·   Камень ×%d" % world.estate.s.deposits[cell].stone,18,GOLD)
			label(at+Vector2(18,55),"ЛКМ   Назначить добычу" if selected else "ПКМ   Добыть лично" + ("     ЛКМ   Жители" if world.summoned else ""),16,ICE)
			return
		if world.wood.trees.has(cell) or world.wood.ground.has(cell):
			if Input.is_physical_key_pressed(KEY_ALT) or work_mode in ["chop","carry"] or cursor_cell()==cell:
				wood_info(cell)
			return
		if world.food.ripe.has(cell) or world.food.ground.has(cell):
			tooltip(cell,Input.is_physical_key_pressed(KEY_ALT))

func draw_journal():
	var rect := Rect2(9,field_bottom()-111,302,103)
	if journal_folded:
		rect = Rect2(9,field_bottom()-47,181,39)
	panel(rect)
	buttons["journal"] = Rect2(rect.position+Vector2(rect.size.x-72,0),Vector2(72,39))
	buttons["history"] = Rect2(rect.position,rect.size-Vector2(72,0))
	supply_icon(3,rect.position+Vector2(28,36),32)
	label(rect.position+Vector2(51,27),"Журнал  K" if not journal_folded else "Журнал",17,GOLD)
	label(rect.position+Vector2(rect.size.x-66,26),"J    +" if journal_folded else "J    −",16,ICE)
	if not journal_folded:
		draw_line(rect.position+Vector2(15,38),rect.position+Vector2(287,38),FRAME)
		var i := 0
		for entry in world.food.history:
			if entry.category in disabled_categories:
				continue
			var line: String = entry.clock+"   "+entry.text
			while ThemeDB.fallback_font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x>273:
				line = line.left(line.length()-2).strip_edges()+"…"
			label(rect.position+Vector2(15,62+24*i),line,15,PALE if i==0 else MUTED)
			i += 1
			if i==2:
				break

func tooltip(cell: Vector2i, expanded: bool):
	var food := world.food
	var bush := food.ripe.has(cell)
	var amount: int = food.ripe.get(cell,0)
	var loose: int = food.ground.get(cell,0)
	var distance := (selected.cell if selected else world.lord.cell).distance_to(cell)
	var height := 230 if expanded else 145
	var offset := Vector2(-323 if pointer.x>745 else 34,-height*0.68)
	var pos := (pointer+offset).clamp(Vector2(5,54),Vector2(1130,field_bottom()-height-6))
	panel(Rect2(pos,Vector2(299,height)))
	supply_icon(2 if bush else 0,pos+Vector2(33,46),37)
	label(pos+Vector2(62,34),"Ягодный куст" if bush else "Ягоды на земле",21,GOLD)
	if bush:
		label(pos+Vector2(18,64),"Созрело   %d / %d" % [amount,world.rules.berry_max],17)
		meter(pos+Vector2(18,76),261,10,amount,world.rules.berry_max,Color("fb625a"))
	else:
		label(pos+Vector2(18,70),"Можно подобрать   %d" % loose,17)
	label(pos+Vector2(18,110),"На земле   %d     ·     %.1f м" % [loose,distance],16)
	if not expanded:
		label(pos+Vector2(18,132),"Alt    Подробнее",14,ICE)
		return
	label(pos+Vector2(18,136),"Сбор   %d ОД    ·    Подбор   %d ОД" % [world.rules.gather_ap,world.rules.pickup_ap],15)
	label(pos+Vector2(18,161),"Вес единицы   %.1f кг" % world.rules.berry_weight,15)
	var state := "Полный урожай"
	if bush and amount<world.rules.berry_max:
		state = "До следующей ягоды   %d ход." % (world.rules.berry_growth_turns-food.growth[cell])
	label(pos+Vector2(18,186),state if bush else "C   Перенести домой",15,LEAF)
	label(pos+Vector2(18,211),"В пределах владения" if world.plot.has_point(cell) else "За границей владения",15,GOLD)



func wood_info(cell: Vector2i):
	var pos := (pointer+Vector2(-325 if pointer.x>745 else 34,-140)).clamp(Vector2(6,54),Vector2(1124,field_bottom()-240))
	panel(Rect2(pos,Vector2(308,230)))
	wood_icon(pos+Vector2(34,30),1.26)
	label(pos+Vector2(66,37),world.wood.title(cell),21,GOLD)
	if world.wood.trees.has(cell):
		var t: Dictionary = world.wood.trees[cell]
		label(pos+Vector2(18,70),"%s   ·   %d / %d" % [world.wood.STAGES[t.stage],t.done,t.data[t.stage]],17)
		meter(pos+Vector2(18,81),270,9,t.done,t.data[t.stage],GOLD)
		label(pos+Vector2(18,115),"Работники   %d / %d    ·    %d ОД" % [t.crew.size(),t.data.workers,world.rules.cut_ap],16)
		label(pos+Vector2(18,140),"Выход от %d   ·   Силы за удар %d" % [t.data.stump if t.stage=="root" else t.data.logs,world.rules.cut_energy],16)
	else:
		label(pos+Vector2(18,85),"C   Перенести домой",17)
	label(pos+Vector2(18,170),"На земле   %d    ·    по %.1f кг" % [world.wood.ground.get(cell,0),world.rules.log_weight],16,LEAF)
	label(pos+Vector2(18,206),"ПКМ   Действия" if world.plot.has_point(cell) else "За границей владения",16,ICE)

func object_action() -> String:
	if world.estate.s.deposits.has(menu_target):
		return "mine"
	if world.food.ripe.has(menu_target):
		return "gather"
	if world.wood.trees.has(menu_target):
		return "root" if world.wood.trees[menu_target].stage=="root" else "chop"
	return ""

func resource_panel():
	if object_action()=="mine":
		var rock: Dictionary = world.estate.s.deposits[menu_target]
		label(Vector2(436,703),"Валун",22,GOLD)
		label(Vector2(436,741),"Камень ×%d     ·     Руда ×%d" % [rock.stone,rock.ore],18)
		label(Vector2(436,780),"После добычи валун исчезнет",16,ICE)
		return
	var berries := object_action()=="gather"
	var x := 436
	var dist := world.lord.cell.distance_to(menu_target)
	label(Vector2(x,694),"Ягодный куст" if berries else world.wood.title(menu_target),21,GOLD)
	label(Vector2(752,694),"%.1f м" % dist,16,MUTED)
	if berries:
		var amount: int = world.food.ripe[menu_target]
		label(Vector2(x,725),"Созрело  %d / %d" % [amount,world.rules.berry_max],18)
		meter(Vector2(x,737),366,10,amount,world.rules.berry_max,RED)
		label(Vector2(x,780),"Сбор   %d ОД     ·     На земле   %d" % [world.rules.gather_ap,world.food.ground.get(menu_target,0)],17,ICE)
	elif world.wood.trees.has(menu_target):
		var t: Dictionary = world.wood.trees[menu_target]
		label(Vector2(x,725),"%s   %d / %d" % [world.wood.STAGES[t.stage],t.done,t.data[t.stage]],18)
		meter(Vector2(x,737),366,10,t.done,t.data[t.stage],GOLD)
		label(Vector2(x,780),"Удар   %d ОД    ·    Топор   %d / %d" % [world.rules.cut_ap,world.lord.axe,world.wood.tools.axe.durability],17,ICE)

func resource_actions():
	var action := object_action()
	var near := world.March.distance(world.lord.cell,menu_target)<=1
	var have := world.lord.axe>0
	if action=="mine":
		button("resource_approach",Rect2(869,682,261,45),"Подойти к валуну",false,not near)
		button("resource_miners",Rect2(1140,682,270,45),"Поручить жителям",false,world.summoned)
		button("resource_personal",Rect2(869,740,261,45),"Добыть камень",true,near)
		button("return_object",Rect2(1140,740,270,45),"К лорду   Esc")
		return
	var verb: String = {"gather":"Собрать ягоды","root":"Выкорчевать пень","chop":"Рубить дерево"}.get(action,"Нет работы")
	if world.wood.trees.get(menu_target,{}).get("stage","")=="process":
		verb = "Обработать ствол"
	button("resource_approach",Rect2(869,682,261,45),"Подойти к цели",false,not near)
	button("resource_axe",Rect2(1140,682,270,45),"Взять топор у дома",false,not have and world.wood.axes>0)
	button("resource_personal",Rect2(869,740,261,45),verb,true,near and world.can_work(action,menu_target) and (have or action=="gather"))
	button("return_object",Rect2(1140,740,270,45),"К лорду   Esc")

func rock_panel(pos: Vector2):
	var rock: Dictionary = world.estate.s.deposits[menu_target]
	var near := world.March.distance(world.lord.cell,menu_target)<=1
	panel(Rect2(pos,Vector2(402,381)))
	item_icon("stone",pos+Vector2(47,45),1.2)
	label(pos+Vector2(86,50),"Валун",24,GOLD)
	button("object_close",Rect2(pos+Vector2(342,17),Vector2(40,35)),"×")
	label(pos+Vector2(24,93),"Камень ×%d     ·     Железная руда ×%d" % [rock.stone,rock.ore],18)
	label(pos+Vector2(24,126),"Добыча   ·   %d ОД   ·   %d сил" % [world.rules.mining_ap,world.rules.mining_energy],17,ICE)
	label(pos+Vector2(24,160),"Валун исчезнет. Q — подобрать добычу.",15,MUTED)
	button("approach",Rect2(pos+Vector2(24,185),Vector2(354,46)),"Подойти к валуну",not near,not near)
	button("personal",Rect2(pos+Vector2(24,242),Vector2(354,46)),"Добыть камень",true,near)
	button("miners",Rect2(pos+Vector2(24,302),Vector2(354,46)),"Поручить жителям",false,world.summoned)

func object_panel():
	var berries := world.food.ripe.has(menu_target)
	var action := object_action()
	var near := world.March.distance(world.lord.cell,menu_target)<=1
	var ready := world.can_work(action,menu_target)
	var have := world.lord.axe>0
	var pos := Vector2(26 if (field.transform*iso(menu_target)).x>800 else 1014,63)
	if action=="mine":
		rock_panel(pos)
		return
	panel(Rect2(pos,Vector2(402,420)))
	var title := "Ягодный куст" if berries else world.wood.title(menu_target)
	if berries:
		supply_icon(0,pos+Vector2(43,65),45)
	else:
		wood_icon(pos+Vector2(43,39),1.6)
	label(pos+Vector2(86,47),title,24,GOLD)
	button("object_close",Rect2(pos+Vector2(342,17),Vector2(40,35)),"×")
	var amount: int = world.food.ground.get(menu_target,0) if berries else world.wood.ground.get(menu_target,0)
	var verb := "Собрать ягоды"
	if berries:
		var ripe: int = world.food.ripe[menu_target]
		label(pos+Vector2(24,92),"Созрело  %d / %d" % [ripe,world.rules.berry_max],18)
		meter(pos+Vector2(24,104),354,11,ripe,world.rules.berry_max,RED)
		label(pos+Vector2(24,146),"За сбор   %d ОД" % world.rules.gather_ap,17,ICE)
	elif ready:
		var t: Dictionary = world.wood.trees[menu_target]
		verb = {"fell":"Рубить","process":"Обработать ствол","root":"Выкорчевать пень"}[t.stage]
		label(pos+Vector2(24,92),"%s   %d / %d     ·     Мест   %d" % [world.wood.STAGES[t.stage],t.done,t.data[t.stage],t.data.workers],17)
		meter(pos+Vector2(24,104),354,11,t.done,t.data[t.stage],GOLD)
		label(pos+Vector2(24,146),"Удар   %d ОД    ·    %d сил    ·    Выход от %d" % [world.rules.cut_ap,world.rules.cut_energy,t.data.stump if action=="root" else t.data.logs],16,ICE)
	label(pos+Vector2(24,179),"На земле   %d     ·     До цели   %.1f м" % [amount,world.lord.cell.distance_to(menu_target)],17)
	label(pos+Vector2(24,210),"Топор   %d / %d    ·    В доме   %d" % [world.lord.axe,world.wood.tools.axe.durability,world.wood.axes],17,GOLD)
	button("axe",Rect2(pos+Vector2(24,229),Vector2(354,42)),"Взять топор у дома",false,not have and world.wood.axes>0)
	button("approach",Rect2(pos+Vector2(24,280),Vector2(354,42)),"Подойти к цели",not near,not near)
	button("personal",Rect2(pos+Vector2(24,331),Vector2(354,45)),verb if ready else "Нет работы",true,near and ready and (have or berries))
	var hint_text := "Лорд   ·   Esc для отмены"
	if not berries and not have:
		hint_text = "Сначала установите дом" if not world.placed.has("house") else "Возьмите топор в доме" if world.wood.axes else "В доме нет запасных топоров"
	elif not near:
		hint_text = "Для работы подойдите к цели"
	label(pos+Vector2(201,400),hint_text,15,MUTED,true)

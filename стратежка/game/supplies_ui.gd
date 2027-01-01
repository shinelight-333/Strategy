extends "res://game/orders_ui.gd"

const LEAF := Color("a1e675")

func _draw():
	super()
	if modal or details or results or arrival>=0 or world.residents.is_empty() or context.has_area():
		return
	if zone_open:
		buttons.clear()
		zone_panel()
		return
	draw_journal()
	if over_field() and not boxing and not dragging and not buttons.journal.has_point(pointer):
		var cell := resource_at()
		if world.food.ripe.has(cell) or world.food.ground.has(cell):
			tooltip(cell,Input.is_physical_key_pressed(KEY_ALT))

func draw_journal():
	var rect := Rect2(9,field_bottom()-111,302,103)
	if journal_folded:
		rect = Rect2(9,field_bottom()-47,181,39)
	panel(rect)
	buttons["journal"] = rect
	supply_icon(3,rect.position+Vector2(28,36),32)
	label(rect.position+Vector2(51,27),"Журнал",18,GOLD)
	label(rect.position+Vector2(rect.size.x-66,26),"J    +" if journal_folded else "J    −",16,ICE)
	if not journal_folded:
		draw_line(rect.position+Vector2(15,38),rect.position+Vector2(287,38),FRAME)
		for i in mini(2,world.food.journal.size()):
			label(rect.position+Vector2(15,62+24*i),world.food.journal[i],15,PALE if i==0 else MUTED)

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

func zone_panel():
	var zone := world.food.make_zone(zone_center,allow_outside)
	var count := 0
	var amount := 0
	var sources := world.food.ground.duplicate()
	if work_mode=="gather":
		sources.merge(world.food.ripe)
	for cell in sources:
		if world.food.inside(world,zone,cell) and world.food.available(work_mode,cell)>0:
			count += 1
			amount += world.food.available(work_mode,cell)
	var required := not world.plot.has_point(zone_center) or members.any(func(p): return not world.plot.has_point(p.cell))
	var allowed := allow_outside or not required
	var box := Rect2(1031,58,397,453)
	panel(box)
	label(Vector2(1055,100),"Рабочая зона",26,GOLD)
	button("zone_cancel",Rect2(1369,75,39,35),"×")
	draw_rect(Rect2(1053,121,353,62),Color("0f334c"))
	supply_icon(0 if work_mode=="gather" else 1,Vector2(1089,178),52)
	label(Vector2(1130,147),"Сбор ягод" if work_mode=="gather" else "Перенос ягод",19,PALE)
	label(Vector2(1130,170),"Временная   ·   радиус %d м" % zone.radius,15,ICE)
	label(Vector2(1056,217),"Участков с ягодами   %d    ·    Ягод   %d" % [count,amount],17)
	label(Vector2(1056,252),"Работники    ·    %d" % members.size(),18,GOLD)
	for i in mini(6,members.size()):
		var p = members[i]
		p.profession.art.portrait(self,p.look,Vector2(1081+i*51,290),43)
	if members.size()>6:
		label(Vector2(1360,297),"+%d" % (members.size()-6),17,GOLD)
	button("outside",Rect2(1055,330,348,40),"✓   Выход за границу разрешён" if allow_outside else "□   Разрешить выход за границу",allow_outside)
	var help := "Только внутри владения" if not allow_outside else "Разрешение только для этой зоны"
	if not allowed:
		help = "Цель или работник за границей"
	if timeout>0:
		help = notice
	draw_multiline_string(ThemeDB.fallback_font,Vector2(1057,398),help,HORIZONTAL_ALIGNMENT_LEFT,345,15,2,RED if not allowed or timeout>0 else MUTED)
	button("zone_apply",Rect2(1055,436,348,51),"Применить    ·    Enter",true,allowed)

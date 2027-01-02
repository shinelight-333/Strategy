extends "res://game/supplies_ui.gd"

const CATEGORIES := ["Поселение","Жители","Приказы","Добыча","Доставка","Проблемы","Потери","Инструменты","Инвентарь","Бой","Время","Потребности","Торговля"]
const ROWS := 8
var page := 0
var crew_start := 0
var original_name := ""
var rename_buffer := ""
var pending_remove := ""

func _draw():
	super()
	if zone_open or overlay!="":
		buttons.clear()
		if zone_open:
			zone_panel()
		elif overlay=="yard":
			place_panel()
		else:
			draw_rect(Rect2(Vector2.ZERO,SIZE),Color("00101c99"))
			if overlay=="history":
				history_panel()
			else:
				catalog()
	elif not modal and not details and not results and not object_open and not context.has_area() and not world.residents.is_empty() and arrival<0:
		if over_field() and world.logistics.yards.has(cursor_cell()):
			var yard: Dictionary = world.logistics.yards[cursor_cell()]
			var pos := (pointer+Vector2(25,-95)).clamp(Vector2(6,54),Vector2(1100,field_bottom()-130))
			panel(Rect2(pos,Vector2(320,121)))
			label(pos+Vector2(21,35),"Открытая площадка",21,GOLD)
			label(pos+Vector2(21,69),"Ягоды  %d    ·    Брёвна  %d" % [yard.berries,yard.logs],17)
			label(pos+Vector2(21,97),"Свободно  %d   ·   Z   Управление" % world.logistics.room(world,cursor_cell()),15,ICE)

func work_input(event) -> bool:
	if modal or details or results or object_open or context.has_area():
		return false
	if world.residents.is_empty() and overlay!="history" and not (event is InputEventKey and event.physical_keycode==KEY_K):
		return false
	if event is InputEventKey and event.pressed:
		var code: int = event.physical_keycode
		if naming:
			if code==KEY_ENTER or code==KEY_ESCAPE:
				if code==KEY_ESCAPE or rename_buffer.strip_edges()=="":
					draft.name = original_name
				else:
					draft.name = rename_buffer.strip_edges()
				naming = false
			elif code==KEY_BACKSPACE:
				rename_buffer = rename_buffer.left(maxi(0,rename_buffer.length()-1))
			elif event.unicode>=32 and event.unicode!=127 and rename_buffer.length()<19:
				rename_buffer += String.chr(event.unicode)
			return true
		if event.echo:
			return zone_open or overlay!=""
		if zone_open:
			if code==KEY_ESCAPE:
				work_command("zone_cancel")
			elif code==KEY_ENTER:
				work_command("zone_apply")
			return true
		if overlay!="":
			if code==KEY_ESCAPE or (code==KEY_K and overlay=="history") or (code==KEY_Z and overlay=="zones"):
				work_command("dismiss")
			elif code in [KEY_LEFT,KEY_RIGHT]:
				work_command("page_prev" if code==KEY_LEFT else "page_next")
			return true
		if not targeting:
			match code:
				KEY_Z: return work_command("zones")
				KEY_U: return work_command("show_zones")
				KEY_K: return work_command("history")
				KEY_P: return work_command("yard")
	if overlay=="" and not zone_open:
		return false
	if event is InputEventMouseMotion:
		pointer = event.position
		if zone_open and event.button_mask&MOUSE_BUTTON_MASK_MIDDLE:
			zone_focus = (zone_focus-event.relative/editor_zoom).clamp(-TILE*64,TILE*64)
		elif zone_open and corner!=null:
			set_rectangle()
	if not event is InputEventMouseButton:
		return true
	pointer = event.position
	if not event.pressed:
		if zone_open and corner!=null and event.button_index==MOUSE_BUTTON_LEFT:
			set_rectangle()
			corner = null
			outlining = false
		return true
	if event.button_index==MOUSE_BUTTON_RIGHT:
		work_command("zone_cancel" if zone_open else "dismiss")
	elif event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		var up: bool = event.button_index==MOUSE_BUTTON_WHEEL_UP
		if zone_open:
			editor_zoom = clampf(editor_zoom+(0.1 if up else -0.1),0.35,1.55)
		else:
			work_command("page_prev" if up else "page_next")
	elif event.button_index==MOUSE_BUTTON_LEFT:
		if naming:
			draft.name = original_name if rename_buffer.strip_edges()=="" else rename_buffer.strip_edges()
			naming = false
		for id in buttons:
			if buttons[id].has_point(pointer):
				work_command(id)
				return true
		if overlay=="yard" and pointer.y>48 and pointer.y<735:
			var error := world.logistics.add_yard(world,cursor_cell())
			if error!="":
				say(error)
			else:
				work_command("zones")
		elif zone_open and outlining and pointer.x<960 and pointer.y>48 and pointer.y<570 and world.MAP.has_point(cursor_cell()):
			corner = cursor_cell()
			set_rectangle()
	return true

func set_rectangle():
	var other := cursor_cell().clamp(world.MAP.position,world.MAP.end-Vector2i.ONE)
	draft.bounds = Rect2i(corner.min(other),(corner-other).abs()+Vector2i.ONE)

func entries() -> Array:
	var result := world.logistics.zones(world).values()
	for cell in world.logistics.yards:
		result.append({"yard":cell})
	return result

func filtered_events() -> Array:
	return world.food.history.filter(func(item): return item.category not in disabled_categories)

func edit_zone(zone: Dictionary):
	clear_orders_ui()
	overlay = ""
	draft = zone.duplicate(true)
	work_mode = draft.action
	zone_center = draft.center
	allow_outside = draft.outside
	crew = world.logistics.team(world,zone)
	if crew.is_empty():
		crew = members.duplicate()
		draft.porters = draft.porters.filter(func(uid): return crew.any(func(p): return p.uid==uid))
	zone_focus = iso(draft.bounds.get_center() if draft.bounds.has_area() else zone_center)
	editor_zoom = 0.85
	zone_open = true
	targeting = true
	timeout = 0

func cycle_role(p):
	if p not in crew:
		crew.append(p)
	elif p.uid not in draft.porters and work_mode not in ["logs","carry"]:
		draft.porters.append(p.uid)
	else:
		draft.porters.erase(p.uid)
		crew.erase(p)

func work_command(id: String) -> bool:
	if id.begins_with("open_bag_"):
		overlay = ""
		call("open_bag")
		return true
	if id in ["zones","history","yard"]:
		overlay = id
		pending_remove = ""
		page = 0
		timeout = 0
		dragging = false
		boxing = false
		buttons.clear()
		return true
	if id=="show_zones":
		show_zones = not show_zones
		return true
	if overlay=="" and not zone_open:
		return false
	timeout = 0
	var n := id.get_slice("_",1).to_int()
	if id in ["crew_prev","crew_next"]:
		crew_start += 10 if id=="crew_next" else -10
	elif id.begins_with("role_"):
		cycle_role(world.residents[n])
	elif id.begins_with("color_"):
		draft.color = n
	elif id.begins_with("filter_"):
		var key: String = CATEGORIES[n]
		if key in disabled_categories:
			disabled_categories.erase(key)
		else:
			disabled_categories.append(key)
		page = 0
	elif id.begins_with("entry_") or id.begins_with("eye_") or id.begins_with("remove_"):
		var item: Dictionary = entries()[n]
		if id.begins_with("entry_"):
			edit_zone(item)
		elif id.begins_with("eye_"):
			item.visible = not item.visible
		elif pending_remove==id:
			if item.has("yard"):
				world.logistics.remove_yard(world,item.yard)
			else:
				item.permanent = false
				world.logistics.saved.erase(item.id)
			pending_remove = ""
			page = 0
		else:
			pending_remove = id
	else:
		match id:
			"dismiss": overlay = ""
			"page_prev": page = maxi(0,page-1)
			"page_next":
				var count := filtered_events().size() if overlay=="history" else entries().size()
				if (page+1)*ROWS<count:
					page += 1
			"all_events":
				disabled_categories = CATEGORIES.duplicate() if disabled_categories.is_empty() else []
				page = 0
			"zone_cancel": clear_orders_ui()
			"zone_apply":
				if draft.name.strip_edges()=="":
					say("Введите имя зоны")
				elif crew.is_empty() and draft.permanent:
					if draft.id and not world.logistics.team(world,world.logistics.zones(world)[draft.id]).is_empty():
						say("Оставьте работника или остановите группу")
						return true
					world.logistics.start(world,draft)
					clear_orders_ui()
					work_command("zones")
				else:
					confirm_zone()
			"rename":
				naming = true
				original_name = draft.name
				rename_buffer = ""
			"permanent","temporary": draft.permanent = id=="permanent"
			"visible": draft.visible = not draft.visible
			"overload": draft.overload = not draft.overload
			"outside":
				allow_outside = not allow_outside
				draft.outside = allow_outside
			"outline": outlining = true
			"circle":
				outlining = false
				draft.bounds = Rect2i()
			"action":
				var jobs := world.food.WORK+["mine"]
				work_mode = jobs[(jobs.find(work_mode)+1)%jobs.size()]
				draft.action = work_mode
				draft.porters = []
				draft.condition = "none"
			"condition":
				var options := world.logistics.CONDITIONS.keys()
				if work_mode in ["carry","logs"]:
					options.erase("mine")
				draft.condition = options[(options.find(draft.condition)+1)%options.size()]
				draft.limit = (world.rules.start_minutes+world.elapsed()+60)%world.DAY if draft.condition=="time" else 10
			"minus","plus":
				var delta := 1 if id=="plus" else -1
				if draft.condition=="time":
					draft.limit = posmod(draft.limit+delta*world.rules.minutes_per_turn,world.DAY)
				else:
					draft.limit = clampi(draft.limit+delta,1,999)
	buttons.clear()
	return true

func tick_button(id: String, y: int, title: String, state: bool):
	button(id,Rect2(989,y,409,40),"",state)
	draw_rect(Rect2(1005,y+11,18,18),GOLD if state else FRAME,false,1.5)
	if state:
		label(Vector2(1006,y+26),"✓",17,GOLD)
	label(Vector2(1038,y+26),title,17,GOLD if state else PALE)

func zone_panel():
	var color: Color = world.logistics.COLORS[draft.color]
	panel(Rect2(967,57,457,742))
	label(Vector2(992,101),"Рабочая зона",28,GOLD)
	button("zone_cancel",Rect2(1358,76,40,36),"×")
	button("rename",Rect2(989,125,409,42),"",naming)
	diamond(Vector2(1011,146),Vector2(7,10),color)
	label(Vector2(1032,153),rename_buffer+"|" if naming else draft.name,19,PALE)
	label(Vector2(1377,152),"✎",19,ICE,true)
	for i in world.logistics.COLORS.size():
		var rect := Rect2(989+44*i,179,38,28)
		button("color_"+str(i),rect,"",i==draft.color)
		draw_rect(rect.grow(-5),world.logistics.COLORS[i])
	button("visible",Rect2(1214,179,184,28),"На карте   ✓" if draft.visible else "Скрыта",draft.visible)
	button("action",Rect2(989,222,409,43),"",false)
	if work_mode=="mine":
		item_icon("stone",Vector2(1014,243),1.0)
	elif work_mode in world.wood.JOBS:
		axe_icon(Vector2(1014,243),1.2)
	else:
		supply_icon(0,Vector2(1014,260),34)
	label(Vector2(1045,250),world.food.TITLES[work_mode],18)
	label(Vector2(1379,250),"›",22,ICE,true)
	button("temporary",Rect2(989,277,204,41),"Временная",not draft.permanent)
	button("permanent",Rect2(1194,277,204,41),"Постоянная",draft.permanent)
	label(Vector2(990,352),"Границы",19,GOLD)
	var area: Rect2i = draft.bounds
	var manual := area.has_area() or outlining
	button("circle",Rect2(989,366,199,39),"Радиус  %d м" % draft.radius,not manual)
	button("outline",Rect2(1198,366,200,39),"%d × %d м" % [area.size.x,area.size.y] if area.has_area() else "Нарисовать",manual)
	var amount := 0
	var sources := world.food.sources(work_mode,draft,world)
	for cell in sources:
		amount += world.food.mineral_count(world,cell,"stone") if work_mode=="mine" else world.food.available(work_mode,cell)
	label(Vector2(992,431),"Целей   %d     ·     %s %d" % [sources.size(),"Древесина от" if work_mode in world.wood.JOBS else "Камень" if work_mode=="mine" else "Ягоды",amount],16,ICE)
	label(Vector2(990,470),"Остановить приказ",19,GOLD)
	var limited: bool = draft.condition!="none"
	button("condition",Rect2(989,484,202 if limited else 409,42),world.logistics.CONDITIONS[draft.condition]+"    ›")
	if limited:
		button("minus",Rect2(1203,484,42,42),"−")
		button("plus",Rect2(1356,484,42,42),"+")
		var value := "%02d:%02d" % [int(draft.limit/60.0),draft.limit%60] if draft.condition=="time" else str(draft.limit)
		label(Vector2(1300,512),value,19,ICE,true)
	tick_button("outside",551,"Разрешить выход за границу",allow_outside)
	tick_button("overload",600,"Допустить перегруз до +%d %%" % world.rules.overload_percent,draft.overload)
	var help := "Сохранится до конца партии" if draft.permanent else "Действует только на время приказа"
	if first_source()==null:
		help = "В выбранных границах нет цели"
	if not allow_outside and ((not area.has_area() and not world.plot.has_point(zone_center)) or crew.any(func(p): return not world.plot.has_point(p.cell))):
		help = "Цель или работник за границей"
	if timeout>0:
		help = notice
	draw_multiline_string(ThemeDB.fallback_font,Vector2(993,675),help,HORIZONTAL_ALIGNMENT_LEFT,402,16,2,RED if timeout>0 else MUTED)
	button("zone_apply",Rect2(989,720,409,55),"Сохранить зону" if draft.permanent and crew.is_empty() else "Применить    ·    Enter",true)
	var tip := "Зажмите ЛКМ и растяните прямоугольник" if outlining else "Средняя кнопка   ·   Камера       Колесо   ·   Масштаб"
	draw_rect(Rect2(174,62,622,36),Color("061a32ed"))
	label(Vector2(485,86),tip,17,ICE,true)
	if preview_text!="":
		draw_rect(Rect2(177,538,606,38),Color("061a32ed"))
		label(Vector2(480,564),preview_text,17,GOLD,true)
	crew_panel()

func crew_panel():
	panel(Rect2(14,585,941,214))
	label(Vector2(38,620),"Работники   ·   %d" % crew.size(),21,GOLD)
	label(Vector2(258,619),"Щелчок по портрету    ·    Работа  /  Перенос  /  Исключить",16,ICE)
	var two := world.residents.size()>5
	var total := world.residents.size()
	crew_start = clampi(crew_start,0,floori(maxi(0,total-1)/10.0)*10)
	if total>10:
		if crew_start>0:
			button("crew_prev",Rect2(732,596,45,33),"‹")
		label(Vector2(830,619),"%d–%d / %d" % [crew_start+1,mini(crew_start+10,total),total],15,ICE,true)
		if crew_start+10<total:
			button("crew_next",Rect2(886,596,45,33),"›")
	for i in range(crew_start,mini(crew_start+10,total)):
		var p = world.residents[i]
		var y := 637+int((i-crew_start)/5.0)*75
		var x := 36+(i%5)*181
		var joined: bool = p in crew
		var carrier: bool = p.uid in draft.porters or work_mode in ["logs","carry"]
		button("role_"+str(i),Rect2(x,y,172,69 if two else 133),"",joined)
		var portrait := Vector2(x+35,y+33) if two else Vector2(x+86,y+40)
		p.profession.art.portrait(self,p.look,portrait,50 if two else 62)
		var offset := Vector2(x+69,y+28) if two else Vector2(x+86,y+93)
		label(offset,p.first_name,16,PALE if joined else MUTED,not two)
		label(offset+Vector2(0,23),"Перенос" if carrier and joined else "Работа" if joined else "—",15,ICE if carrier and joined else GOLD if joined else MUTED,not two)

func place_panel():
	panel(Rect2(283,65,874,73))
	label(Vector2(720,97),"Открытая площадка   ·   %d мест" % world.rules.yard_capacity,23,GOLD,true)
	label(Vector2(720,122),"ЛКМ   Выбрать свободную клетку внутри владения     ·     Esc   Отмена",16,ICE,true)
	panel(Rect2(262,736,916,62))
	label(Vector2(720,775),notice if timeout>0 else "Когда дом полон, жители отнесут излишки сюда. На воздухе запасы портятся быстрее.",17,RED if timeout>0 else PALE,true)

func window_title(title: String, count: int):
	panel(Rect2(125,69,1190,674))
	supply_icon(3,Vector2(173,133),48)
	label(Vector2(219,120),title,29,GOLD)
	button("dismiss",Rect2(1250,89,42,39),"×")
	draw_line(Vector2(151,148),Vector2(1290,148),FRAME)
	button("page_prev",Rect2(1004,683,54,39),"‹",false,page>0)
	button("page_next",Rect2(1230,683,54,39),"›",false,(page+1)*ROWS<count)
	label(Vector2(1144,709),"%d – %d  /  %d" % [page*ROWS+1 if count else 0,mini(count,(page+1)*ROWS),count],17,ICE,true)

func catalog():
	var items := entries()
	window_title("Рабочие зоны и доставка",items.size())
	button("yard",Rect2(927,89,294,39),"+   Открытая площадка   P",true)
	label(Vector2(156,180),"Участок",16,MUTED)
	label(Vector2(479,180),"Задание и условие",16,MUTED)
	label(Vector2(939,180),"Карта",16,MUTED)
	if items.is_empty():
		label(Vector2(720,394),"Создайте зону при выдаче приказа или назначьте площадку для излишков.",19,PALE,true)
	for i in range(page*ROWS,mini((page+1)*ROWS,items.size())):
		var y := 192+(i%ROWS)*59
		var item: Dictionary = items[i]
		var num := str(i)
		draw_rect(Rect2(152,y,1136,55),Color("0e3049") if i%2==0 else Color("092338"))
		if item.has("yard"):
			var yard: Dictionary = world.logistics.yards[item.yard]
			wood_icon(Vector2(182,y+26),1.15)
			label(Vector2(211,y+34),"Площадка  "+str(item.yard),18,GOLD)
			label(Vector2(479,y+34),"Ягоды  %d    ·    Брёвна  %d    ·    Свободно  %d" % [yard.berries,yard.logs,world.logistics.room(world,item.yard)],17)
			button("remove_"+num,Rect2(1084,y+9,194,37),"На землю?" if pending_remove=="remove_"+num else "Закрыть")
		else:
			var tint: Color = world.logistics.COLORS[item.color]
			draw_rect(Rect2(154,y+3,6,49),tint)
			label(Vector2(178,y+24),item.name,18,tint)
			var assigned := world.logistics.team(world,item).size()
			label(Vector2(178,y+45),("Постоянная" if item.permanent else "Временная")+"   ·   Жителей %d" % assigned,14,MUTED)
			label(Vector2(479,y+24),world.food.TITLES[item.action],17)
			label(Vector2(479,y+45),world.logistics.summary(item),14,ICE)
			button("eye_"+num,Rect2(917,y+9,100,37),"Видна" if item.visible else "Скрыта",item.visible)
			button("entry_"+num,Rect2(1027,y+9,125,37),"Изменить" if assigned else "Назначить")
			if item.permanent:
				button("remove_"+num,Rect2(1161,y+9,117,37),"Точно?" if pending_remove=="remove_"+num else "Открепить")
	button("show_zones",Rect2(151,682,233,41),"Все зоны   ·   U",show_zones)
	label(Vector2(409,709),"При закрытии площадки её запасы останутся на земле.",15,MUTED)

func history_panel():
	var events := filtered_events()
	window_title("Журнал событий",events.size())
	label(Vector2(995,119),"День %d    ·    Ход %d" % [world.cycle.number(),world.turn+1],18,ICE)
	button("all_events",Rect2(153,177,260,43),"✓    Все события" if disabled_categories.is_empty() else "Все события",disabled_categories.is_empty())
	for i in CATEGORIES.size():
		var on: bool = CATEGORIES[i] not in disabled_categories
		var y := 226+i*34
		button("filter_"+str(i),Rect2(153,y,260,32),"",on)
		label(Vector2(173,y+22),"✓" if on else "□",17,ICE)
		label(Vector2(211,y+22),CATEGORIES[i],16,PALE if on else MUTED)
	draw_line(Vector2(432,170),Vector2(432,660),FRAME)
	if events.is_empty():
		label(Vector2(853,421),"По этим фильтрам событий нет",19,MUTED,true)
	for i in range(page*ROWS,mini((page+1)*ROWS,events.size())):
		var event: Dictionary = events[i]
		var y := 175+(i%ROWS)*60
		var tint := RED if event.category in ["Проблемы","Потери"] else GOLD if event.category=="Приказы" else ICE
		draw_rect(Rect2(451,y,838,55),Color("10334b") if i%2==0 else Color("092337"))
		draw_rect(Rect2(451,y+2,4,51),tint)
		label(Vector2(472,y+24),event.clock,18,PALE)
		label(Vector2(472,y+44),"День %d" % event.day,13,MUTED)
		label(Vector2(557,y+34),event.category,16,tint)
		var font_size := 17 if event.text.length()<51 else 14
		label(Vector2(700,y+34),event.text,font_size)
		if event.get("inventory",false):
			button("open_bag_"+str(i),Rect2(1152,y+7,124,41),"Открыть")
	label(Vector2(155,710),"Фильтры действуют и в компактном журнале.   K   ·   Закрыть",16,MUTED)

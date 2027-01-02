extends "res://game/inventory_ui.gd"

const Atlas = preload("res://game/atlas.gd")
var map_paths := {}
var map_stamp := []
var worker_stamp := []
var pending_ui := {}
var scale_page := false
var scroll := {"top":0,"marks":0}
var map_drag := false
var map_hint := ""

func setup_maps():
	small_map = Atlas.new()
	small_map.attach(self,true)
	big_map = Atlas.new()
	big_map.attach(self,false)

func update_maps():
	small_map.layout()
	big_map.layout()
	if not small_map.area.visible or not ui.routes:
		return
	# Маршрут работника меняется при смене цели, загрузке и перемещении.
	var workers := [world.turn,world.wood.revision,world.scout.revision,world.placed.size(),
		world.food.history.front() if not world.food.history.is_empty() else null]
	for p in world.residents:
		workers.append([p.uid,p.cell,p.order,p.target,p.destination,p.cargo,p.delivering,p.fetching,p.zone.get("id",0)])
	var stamp := [world.lord.ap,world.lord.cell,route.duplicate(),workers]
	if stamp==map_stamp:
		return
	var reuse := not map_stamp.is_empty() and workers==worker_stamp
	worker_stamp = workers
	map_stamp = stamp
	small_map.queue_redraw()
	var previous := map_paths
	map_paths = {}
	if not route.is_empty():
		map_paths[world.lord] = route.duplicate()
	for p in world.residents:
		var slot := {}
		if world.food.working(p):
			# Только линия на карте. ИИ по-прежнему проверяет свой путь при действии.
			if reuse and previous.has(p) and world.lord.cell not in previous[p]:
				map_paths[p] = previous[p]
				continue
			slot = world.food.path_for(world,p)
		elif p.order in world.March.TRAVEL:
			slot = world.March.path_for(world,p)
		if not slot.get("path",[]).is_empty():
			map_paths[p] = slot.path

func open_desk(kind: String):
	desk = kind
	map_hint = ""
	map_drag = false
	dragging = false
	boxing = false
	buttons.clear()
	if kind=="settings":
		pending_ui = ui.duplicate()
		scale_page = false
		scroll = {"top":0,"marks":0}
	if kind=="map":
		map_stamp.clear()
		big_map.level = 1
		big_map.center = focus if absf(focus.x)>630 or absf(focus.y)>300 else Vector2.ZERO
	big_map.layout()

func center_camera(cell: Vector2i):
	if not world.MAP.has_point(cell):
		return
	focus = iso(cell)
	lock_camera = true

func map_click(at: Vector2):
	var p = big_map.person_at(at)
	if p:
		open_desk("")
		choose([p])
		return
	var cell: Vector2i = big_map.cell_at(at)
	if not world.MAP.has_point(cell):
		return
	if not territory:
		map_hint = "Для перемещения камеры включите обзор из дома" if world.placed.has("house") else "Обзор будет доступен после установки дома"
		return
	center_camera(cell)
	open_desk("")

func desk_input(event) -> bool:
	if modal or details or results or object_open or overlay!="" or zone_open or context.has_area() or bag_open:
		return false
	if event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.physical_keycode
		if desk!="":
			if code==KEY_ESCAPE or (code==KEY_N and desk=="map") or (code==KEY_O and desk=="settings"):
				open_desk("")
			elif code==KEY_ENTER and desk=="settings":
				desk_command("apply_ui")
			elif code==KEY_TAB and desk=="map":
				desk_command("to_lord")
			return true
		if not event.alt_pressed and code in [KEY_N,KEY_O]:
			open_desk("map" if code==KEY_N else "settings")
			return true
	if desk=="":
		return false
	if event is InputEventMouseMotion:
		pointer = event.position
		if map_drag:
			big_map.pan(-event.relative/big_map.factor)
	if event is InputEventMouseButton:
		pointer = event.position
		var on_map: bool = desk=="map" and big_map.area.get_rect().has_point(pointer)
		if event.button_index==MOUSE_BUTTON_MIDDLE:
			map_drag = event.pressed and on_map
		if not event.pressed:
			return true
		match event.button_index:
			MOUSE_BUTTON_RIGHT: open_desk("")
			MOUSE_BUTTON_LEFT:
				if on_map:
					map_click(pointer)
				else:
					for id in buttons:
						if buttons[id].has_point(pointer):
							desk_command(id)
							break
			MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN:
				var step := 1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1
				if on_map:
					big_map.zoom_at(step,pointer)
				elif desk=="settings" and not scale_page:
					scroll_options("top" if pointer.x<720 else "marks",-step)
	return true

func option_ids(section: String) -> Array:
	return ui_options.keys().filter(func(id): return ui_options[id].section==section)

func scroll_options(section: String, delta: int):
	scroll[section] = clampi(scroll[section]+delta,0,maxi(0,option_ids(section).size()-8))
	buttons.clear()

func desk_command(id: String) -> bool:
	match id:
		"atlas": open_desk("map")
		"settings": open_desk("settings")
		"mini":
			if territory:
				center_camera(small_map.cell_at(pointer))
			else:
				open_desk("map")
		"leave": open_desk("")
		"to_lord":
			open_desk("")
			call("return_to_lord")
		"survey":
			if not territory and world.placed.has("house"):
				call("cancel")
				call("return_to_lord")
				territory = true
				focus = iso(world.placed.house)
				map_hint = ""
		"closer","farther":
			big_map.zoom_at(1 if id=="closer" else -1,big_map.area.get_rect().get_center())
		"size_tab","display_tab":
			scale_page = id=="size_tab"
			buttons.clear()
		"reset_ui":
			for key in ui_options:
				if ui_options[key].section!="layers":
					pending_ui[key] = ui_options[key].value
		"apply_ui":
			ui = pending_ui.duplicate()
			open_desk("")
		_:
			var key := id.get_slice("_",1) if id.contains("_") else ""
			match id.get_slice("_",0):
				"layer": ui[key] = 1-ui[key]
				"toggle": pending_ui[key] = 1-pending_ui[key]
				"up","down": scroll_options(key,-1 if id.begins_with("up") else 1)
				"plus","minus":
					if desk!="settings" or not pending_ui.has(key):
						return false
					pending_ui[key] = clampi(pending_ui[key]+(5 if id.begins_with("plus") else -5),75,100)
				"bio":
					for p in world.residents:
						if p.uid==key.to_int():
							choose([p])
							details = true
							break
				_: return false
	return true

func _draw():
	super()
	if desk=="":
		if buttons.has("settings") and buttons.settings.has_point(pointer):
			var at: Vector2 = buttons.settings.get_center()
			panel(Rect2(at.x-254,52,280,48))
			label(Vector2(at.x-114,83),"Настройка интерфейса   O",17,GOLD,true)
		return
	buttons.clear()
	draw_rect(Rect2(0,48,1440,612),Color("00101c88"))
	if desk=="map":
		draw_atlas()
	else:
		draw_settings()

func window_heading(title: String):
	label(Vector2(720,106),title,30,GOLD,true)
	for side in [-1,1]:
		var start := Vector2(720+side*240,96)
		diamond(start,Vector2(7,7),ICE)
		draw_line(start,start+Vector2(183*side,0),FRAME,2)
	button("leave",Rect2(1319,76,43,39),"×")

func draw_atlas():
	panel(Rect2(55,59,1330,588))
	window_heading("Карта владения")
	panel(Rect2(74,124,941,469))
	panel(Rect2(1027,124,339,469))
	label(Vector2(1197,160),"Слои карты",23,GOLD,true)
	var y := 177
	for key in option_ids("layers"):
		var active: bool = ui[key]!=0
		var rect := Rect2(1045,y,303,40)
		button("layer_"+key,rect,"",active)
		var pos := Vector2(1072,y+20)
		match key:
			"buildings": sprite(world.buildings.house.texture,pos+Vector2(0,14),31)
			"residents":
				draw_circle(pos,9,INK)
				draw_circle(pos,7,ICE)
			"resources": item_icon("berries",pos,0.86)
			"enemies": item_icon("knife",pos,0.8)
			"border": diamond(pos,Vector2(15,8),INK,ICE,2)
			"areas": diamond(pos,Vector2(14,9),Color("977430"),GOLD,2)
			"routes":
				for i in 5:
					draw_circle(pos+Vector2(i-2,sin(i*1.3))*5,2.2,PALE)
		label(Vector2(1100,y+26),ui_options[key].title,17,PALE if active else MUTED)
		label(Vector2(1324,y+27),"✓" if active else "□",19,ICE if active else MUTED,true)
		y += 45
	button("survey",Rect2(1045,501,303,34),"Обзор из дома",territory,world.placed.has("house"))
	button("to_lord",Rect2(1045,541,173,35),"К лорду   Tab")
	button("farther",Rect2(1227,541,55,35),"−",false,big_map.level>0)
	button("closer",Rect2(1291,541,57,35),"+",false,big_map.level<2)
	var hint_text := "ЛКМ   Выбрать жителя" + (" или перенести камеру" if territory else "")+"      ·      Колесо   Масштаб      ·      Средняя кнопка   Сдвиг"
	label(Vector2(720,625),hint_text if map_hint=="" else map_hint,17,ICE if map_hint=="" else GOLD,true)

func draw_settings():
	panel(Rect2(55,59,1330,588))
	window_heading("Настройка интерфейса")
	button("display_tab",Rect2(402,125,313,39),"Показатели",not scale_page)
	button("size_tab",Rect2(725,125,313,39),"Масштаб панелей",scale_page)
	if scale_page:
		for i in option_ids("scale").size():
			var key: String = option_ids("scale")[i]
			var pos := Vector2(153+(i%2)*580,208+floori(i/2.0)*105)
			panel(Rect2(pos,Vector2(554,89)))
			label(pos+Vector2(23,54),ui_options[key].title,20,PALE)
			var value: int = pending_ui[key]
			button("minus_"+key,Rect2(pos+Vector2(310,23),Vector2(48,43)),"−",false,value>75)
			label(pos+Vector2(412,54),"%d %%" % value,21,GOLD,true)
			button("plus_"+key,Rect2(pos+Vector2(469,23),Vector2(48,43)),"+",false,value<100)
		label(Vector2(720,548),"Размеры панелей действуют до конца партии. Масштаб камеры задаётся отдельно.",17,ICE,true)
	else:
		options_column("top","Верхняя полоса",133)
		options_column("marks","Над персонажами",733)
	button("reset_ui",Rect2(432,583,260,43),"Сбросить")
	button("apply_ui",Rect2(732,583,276,43),"Применить   Enter",true)

func options_column(section: String,title: String,x: int):
	var keys := option_ids(section)
	var first: int = scroll[section]
	panel(Rect2(x,176,573,391))
	label(Vector2(x+281,210),title,22,GOLD,true)
	for i in 8:
		var key: String = keys[first+i]
		var y := 224+i*41
		var state: bool = pending_ui[key]!=0
		button("toggle_"+key,Rect2(x+21,y,483,37),"",state)
		label(Vector2(x+47,y+25),ui_options[key].title,18,PALE if state else MUTED)
		label(Vector2(x+475,y+26),"✓" if state else "□",19,ICE if state else MUTED,true)
	button("up_"+section,Rect2(x+513,224,40,37),"▲",false,first>0)
	button("down_"+section,Rect2(x+513,511,40,37),"▼",false,first+8<keys.size())
	var height := 234.0*8/keys.size()
	draw_rect(Rect2(x+529,268,8,234),INK)
	draw_rect(Rect2(x+529,268+234.0*first/keys.size(),8,height),FRAME)

extends "res://game/work_ui.gd"

const PER_PAGE := 6
var bag_open := false
var dropping := false
var basket := {}
var bag_tab := 0
var bag_page := 0
var bag_sort := 0
var bag_query := ""
var searching := false
var binding := -1
var giving := false
var quantity := 1
var chosen := {}
var awaiting_home_choice := false
var bag_note := ""
var pack = world.inventory

func open_bag():
	if selected:
		call("return_to_lord")
	bag_open = true
	dragging = false
	boxing = false
	bag_tab = 0
	bag_page = 0
	bag_query = ""
	bag_note = ""
	buttons.clear()

func close_bag():
	bag_open = false
	dropping = false
	giving = false
	searching = false
	binding = -1
	basket.clear()
	buttons.clear()

func quick_use(i: int):
	var item: Dictionary = pack.find(pack.hotbar[i])
	if item.is_empty():
		open_bag()
		bag_note = "Выберите вещь и нажмите на ячейку быстрого доступа"
	elif world.supplies.remaining.has(item.id):
		call("cancel")
		say(world.supplies.consume(world,item.id,item.uid))
	elif pack.catalog[item.id].slot!="none":
		call("cancel")
		say(pack.equip(world,item.uid))
	elif world.buildings.has(item.id):
		call("command",item.id)
	else:
		open_bag()
		select_item(item)
		bag_page = int(bag_rows().find(item)/float(PER_PAGE))

func bag_input(event) -> bool:
	if modal or details or results or object_open or overlay!="" or zone_open or context.has_area() or targeting:
		return false
	if event is InputEventKey and event.pressed:
		var code: int = event.physical_keycode
		if searching:
			if code in [KEY_ESCAPE,KEY_ENTER]:
				searching = false
			elif code==KEY_BACKSPACE:
				bag_query = bag_query.left(maxi(0,bag_query.length()-1))
			elif event.unicode>=32 and event.unicode!=127 and bag_query.length()<17:
				bag_query += String.chr(event.unicode)
			bag_page = 0
			buttons.clear()
			return true
		if event.echo:
			return bag_open
		if binding>=0:
			if code>=KEY_0 and code<=KEY_9 or code>=KEY_A and code<=KEY_Z:
				pack.rebind(binding,code)
			elif code!=KEY_ESCAPE:
				return true
			binding = -1
			return true
		if not bag_open and not selected and event.alt_pressed and code in pack.keys:
			quick_use(pack.keys.find(code))
			return true
		if code==KEY_E or (code==KEY_ESCAPE and bag_open):
			if not bag_open:
				open_bag()
			elif dropping or giving:
				dropping = false
				giving = false
				buttons.clear()
			else:
				close_bag()
			return true
		if code==KEY_Q and not selected and not dropping:
			bag_command("collect_all")
			return true
	if not bag_open:
		return false
	if event is InputEventMouseButton and event.pressed:
		pointer = event.position
		searching = false
		binding = -1
		if event.button_index==MOUSE_BUTTON_RIGHT:
			if giving or dropping:
				dropping = false
				giving = false
				buttons.clear()
			else:
				close_bag()
		elif event.button_index==MOUSE_BUTTON_LEFT:
			if dropping and over_field():
				var cell := cursor_cell()
				bag_note = pack.drop_error(world,cell,basket)
				if bag_note=="":
					call("cancel")
					bag_note = pack.drop(world,cell,basket)
					if bag_note.begins_with("Выгружено"):
						close_bag()
						say(bag_note)
				return true
			for id in buttons:
				if buttons[id].has_point(pointer):
					if id=="sell_home" and event.double_click:
						return true
					bag_command(id)
					break
		elif event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and not dropping:
			bag_page = maxi(0,bag_page+(-1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1))
	return true

func bag_rows() -> Array:
	var rows: Array
	match bag_tab:
		0: rows = pack.items.duplicate()
		1: rows = pack.nearby(world)
		2: rows = pack.at_home(world) if pack.linked(world) else []
	if bag_query!="":
		rows = rows.filter(func(a): return pack.catalog[a.id].title.to_lower().contains(bag_query.to_lower()))
	if bag_sort==1:
		rows.sort_custom(func(a,b): return pack.catalog[a.id].title<pack.catalog[b.id].title)
	elif bag_sort==2:
		rows.sort_custom(func(a,b): return pack.volume(a)>pack.volume(b))
	return rows

func select_item(item: Dictionary):
	awaiting_home_choice = false
	chosen = item
	quantity = 1
	giving = false

func bag_command(id: String) -> bool:
	if id=="bag":
		open_bag()
		return true
	if id.begins_with("quick_"):
		quick_use(id.get_slice("_",1).to_int())
		return true
	if id=="collect_all":
		buttons.clear()
		call("cancel")
		bag_note = pack.collect(world)
		if not bag_open:
			say(bag_note+"   ·   E  Инвентарь")
		return true
	if not bag_open:
		return false
	buttons.clear()
	bag_note = ""
	var n := id.get_slice("_",1).to_int() if id.contains("_") else 0
	if id.begins_with("row_"):
		select_item(bag_rows()[n])
	elif id.begins_with("tab_"):
		bag_tab = n
		bag_page = 0
		bag_query = ""
		select_item({})
	elif id.begins_with("slot_"):
		bag_tab = 0
		bag_query = ""
		select_item(pack.find(n))
		bag_page = int(bag_rows().find(chosen)/float(PER_PAGE))
	elif id.begins_with("bind_"):
		pack.bind(n,0 if pack.hotbar[n]==chosen.uid else chosen.uid)
	elif id.begins_with("key_"):
		binding = n
	elif id.begins_with("person_"):
		var p = world.residents[n]
		if world.March.distance(p.cell,world.lord.cell)>1:
			bag_note = world.issue([p],"meet")
			if bag_note=="":
				close_bag()
				say(p.first_name+(" подойдёт после доставки" if not p.replacement.is_empty() else " идёт за предметом"))
		else:
			call("cancel")
			bag_note = pack.give(world,chosen.uid,quantity,p)
			giving = false
			basket.clear()
	else:
		match id:
			"exit": close_bag()
			"search": searching = true
			"clear": bag_query = ""
			"sort": bag_sort = (bag_sort+1)%3
			"earlier": bag_page -= 1
			"later": bag_page += 1
			"less": quantity = maxi(1,quantity-1)
			"more": quantity = mini(chosen.amount,quantity+1)
			"max": quantity = chosen.amount
			"one": quantity = 1
			"sell_home":
				if bag_tab==2 and not chosen.is_empty():
					bag_note = world.supplies.sell_home(world,chosen,quantity)
					quantity = 1
					var rows := bag_rows()
					if rows.any(func(item): return item.id==chosen.id and item.uid==chosen.uid):
						sync_choice(rows)
					else:
						select_item({})
						awaiting_home_choice = true
			"consume":
				call("cancel")
				basket.clear()
				bag_note = world.supplies.consume(world,chosen.id,chosen.uid)
			"prefer": pack.prefer(chosen.uid)
			"give": giving = not giving
			"stage":
				if basket.has(chosen.uid):
					basket.erase(chosen.uid)
				else:
					basket[chosen.uid] = quantity
			"drop":
				territory = false
				dropping = true
			"reset": basket.clear()
			"split":
				basket.clear()
				select_item(pack.split(chosen.uid,quantity))
				bag_page = int(bag_rows().find(chosen)/float(PER_PAGE))
			"merge":
				basket.clear()
				pack.merge(chosen.uid)
			"use":
				close_bag()
				call("command",chosen.id)
			"equip","store","withdraw","pickup":
				call("cancel")
				basket.clear()
				match id:
					"equip": bag_note = pack.equip(world,chosen.uid)
					"store","withdraw": bag_note = pack.exchange(world,chosen,quantity,id=="withdraw")
					"pickup": bag_note = pack.collect(world,chosen,quantity)
	return true

func lord_actions():
	super()
	if world.residents.is_empty():
		return
	draw_keys(865,678,false)
	button("collect_all",Rect2(865,741,370,25),"Подобрать всё   Q    ·    %d ОД" % world.rules.pickup_ap)

func draw_keys(x: int, y: int, editing: bool):
	for i in pack.hotbar.size():
		var rect := Rect2(x+i*62,y,56,56)
		var entry: Dictionary = pack.find(pack.hotbar[i])
		button(("bind_" if editing else "quick_")+str(i),rect,"",editing and not entry.is_empty() and chosen==entry,not editing or (bag_tab==0 and not chosen.is_empty()))
		if not entry.is_empty():
			item_icon(entry.id,rect.get_center()+Vector2(0,0 if editing else -7),1.1)
		else:
			diamond(rect.get_center()+Vector2(0,0 if editing else -7),Vector2(4,5),FRAME)
		var key_name := "Alt+"+OS.get_keycode_string(pack.keys[i])
		if editing:
			button("key_"+str(i),Rect2(rect.position+Vector2(0,59),Vector2(56,29)),"",binding==i)
		label(Vector2(rect.get_center().x,y+(79 if editing else 51)),"…" if binding==i else key_name,14,ICE,true)

func _draw():
	super()
	if not bag_open:
		return
	buttons.clear()
	if dropping:
		panel(Rect2(269,55,902,58))
		label(Vector2(720,91),"Выберите клетку для выгрузки    ·    ПКМ  Вернуться" if bag_note=="" else bag_note,20,GOLD,true)
		return
	draw_rect(Rect2(Vector2.ZERO,SIZE),Color("00101caa"))
	panel(Rect2(40,34,1360,742))
	label(Vector2(720,85),"Инвентарь лорда",32,GOLD,true)
	label(Vector2(81,81),"Ход %d     ·     %d ОД" % [world.turn+1,world.lord.ap],18,ICE)
	button("exit",Rect2(1220,52,153,43),"Закрыть   Esc")
	for x in [453,962]:
		draw_line(Vector2(x,115),Vector2(x,710),FRAME)
	draw_line(Vector2(68,107),Vector2(1372,107),FRAME)
	draw_line(Vector2(68,719),Vector2(1372,719),FRAME)
	var rows := bag_rows()
	var pages := maxi(1,ceili(rows.size()/float(PER_PAGE)))
	bag_page = clampi(bag_page,0,pages-1)
	sync_choice(rows)
	draw_outfit()
	draw_contents(rows,pages)
	if not chosen.is_empty():
		draw_actions()
	else:
		label(Vector2(1178,349),"Выберите следующий предмет" if awaiting_home_choice and rows else "Нет выбранного предмета",20,ICE,true)
	var tip := "Нажмите на ячейку, чтобы закрепить предмет. Нажмите на сочетание под ней, чтобы сменить клавишу."
	if binding>=0:
		tip = "Нажмите букву или цифру для сочетания с Alt.   Esc   Отмена"
	elif bag_note!="":
		tip = bag_note
	elif bag_tab==2:
		tip = "Продажа из дома не требует места в инвентаре и не расходует ОД."
	elif bag_tab==1:
		tip = "Выберите предмет и количество или нажмите Q, чтобы подобрать всё, что поместится."
	label(Vector2(720,754),tip,fit_size(tip,1280,20),ICE if bag_note=="" else GOLD,true)

func sync_choice(rows: Array):
	if bag_tab==2 and awaiting_home_choice:
		return
	var current := rows.filter(func(e): return e.id==chosen.get("id","") and e.uid==chosen.uid and e.get("cell")==chosen.get("cell"))
	if current.is_empty():
		select_item({} if rows.is_empty() else rows[mini(bag_page*PER_PAGE,rows.size()-1)])
	else:
		chosen = current.front()
		quantity = clampi(quantity,1,chosen.amount)

func draw_outfit():
	label(Vector2(255,147),"Экипировка",23,GOLD,true)
	oval(Vector2(252,476),Vector2(83,27),Color("134566"))
	oval(Vector2(252,476),Vector2(70,20),INK)
	sprite(LORD,Vector2(252,484),158)
	label(Vector2(252,213),world.ranks[world.lord.rank].title,18,GOLD,true)
	label(Vector2(252,235),"ранг",15,MUTED,true)
	for i in pack.SLOTS.size():
		var slot: String = pack.SLOTS.keys()[i]
		var item: Dictionary = pack.equipped(slot)
		var rect := Rect2(77+245*int(i>=6),167+63*(i%6),111,57)
		var pos := rect.get_center()
		if item.is_empty():
			draw_rect(rect,Color("0c233c"))
			draw_rect(rect,Color("27506b"),false,1)
			diamond(pos-Vector2(0,9),Vector2(7,10),INK,FRAME)
		else:
			button("slot_"+str(item.uid),rect,"",bag_tab==0 and item==chosen)
			item_icon(item.id,pos-Vector2(0,10),1.0)
		label(pos+Vector2(0,20),pack.SLOTS[slot],14,MUTED if item.is_empty() else PALE,true)
	label(Vector2(254,586),"Быстрый доступ",21,GOLD,true)
	draw_keys(72,603,true)

func draw_contents(rows: Array, pages: int):
	for i in 3:
		button("tab_"+str(i),Rect2(475+i*158,124,150,43),["Инвентарь","Рядом","Дом"][i],bag_tab==i)
	button("search",Rect2(475,179,248,37),"",searching)
	label(Vector2(491,204),("Поиск предметов" if bag_query=="" and not searching else bag_query)+("│" if searching else ""),16,PALE if searching else MUTED)
	button("clear",Rect2(725,179,36,37),"×")
	button("sort",Rect2(770,179,171,37),["По порядку","По названию","По объёму"][bag_sort])
	var hover := {}
	for i in range(bag_page*PER_PAGE,mini((bag_page+1)*PER_PAGE,rows.size())):
		var item: Dictionary = rows[i]
		var rect := Rect2(475,228+(i%PER_PAGE)*58,466,54)
		var pos := rect.position
		button("row_"+str(i),rect,"",chosen==item)
		item_icon(item.id,pos+Vector2(30,27),1.12)
		var sub: String = world.ranks[item.rank].title+" ранг"
		if item.durability>=0:
			sub = "%d / %d" % [item.durability,world.wood.tools.axe.durability]
		if bag_tab==0:
			if item==pack.equipped(pack.catalog[item.id].slot):
				sub += "  ·  Надето"
			if item.uid==pack.preferred:
				sub += "  ·  Выбран"
			if basket.has(item.uid):
				sub = "К выгрузке   ×%d" % basket[item.uid]
		elif bag_tab==1:
			sub = (sub+"   ·   " if item.durability>=0 else "")+"Клетка   %d, %d" % [item.cell.x,item.cell.y]
		label(pos+Vector2(61,23),pack.catalog[item.id].title,18,GOLD if chosen==item else PALE)
		label(pos+Vector2(61,45),sub,fit_size(sub,245,16),ICE if basket.has(item.uid) else MUTED)
		label(pos+Vector2(327,34),"×%d" % item.amount,17,PALE,true)
		label(pos+Vector2(413,34),"%d л" % pack.volume(item),17,ICE,true)
		if rect.has_point(pointer) and pack.catalog[item.id].slot!="none":
			hover = item
	if rows.is_empty():
		var empty := "Ничего не найдено"
		if bag_query=="":
			empty = ["Инвентарь пуст","Поблизости нет предметов","Дом пуст" if pack.linked(world) else "Нужны дом и лорд внутри владения"][bag_tab]
		label(Vector2(705,391),empty,19,MUTED,true)
	button("earlier",Rect2(475,582,44,37),"‹",false,bag_page>0)
	button("later",Rect2(897,582,44,37),"›",false,bag_page+1<pages)
	label(Vector2(709,607),"Страница  %d / %d" % [bag_page+1,pages],17,MUTED,true)
	var cap: int = pack.capacity(world)
	var used: int = pack.used()
	label(Vector2(476,657),"Занято  %d / %d л" % [used,cap],18)
	label(Vector2(742,657),"Свободно  %d л" % (cap-used),18,GOLD)
	draw_rect(Rect2(475,674,466,14),INK)
	draw_rect(Rect2(475,674,466.0*used/cap,14),FRAME if used<cap else RED)
	draw_rect(Rect2(475,674,466,14),ICE,false,1)
	if not hover.is_empty():
		var other: Dictionary = pack.equipped(pack.catalog[hover.id].slot)
		if other!=hover:
			compare_items(hover,other)

func compare_items(item: Dictionary, other: Dictionary):
	panel(Rect2(67,278,373,155))
	label(Vector2(253,313),pack.catalog[item.id].title+"   ·   "+world.ranks[item.rank].title,18,GOLD,true)
	label(Vector2(253,344),"Слот свободен" if other.is_empty() else "Надето   ·   "+pack.catalog[other.id].title+"   ·   "+world.ranks[other.rank].title,16,PALE,true)
	var diff: int = pack.volume(item)-(0 if other.is_empty() else pack.volume(other))
	label(Vector2(253,375),"Разница в объёме   %+d л" % diff,17,ICE,true)
	if item.durability>=0:
		var detail := "Прочность   %d" % item.durability
		if other.get("durability",-1)>=0:
			detail += "    (%+d)" % (item.durability-other.durability)
		label(Vector2(253,406),detail,17,ICE,true)

func draw_actions():
	var data: Dictionary = pack.catalog[chosen.id]
	var r := world.rules
	item_icon(chosen.id,Vector2(1027,167),1.85)
	label(Vector2(1082,163),data.title,23,GOLD)
	label(Vector2(1082,193),"%s ранг    ·    %d л / шт." % [world.ranks[chosen.rank].title,pack.volume(chosen)/chosen.amount],16,ICE)
	label(Vector2(1178,236),data.description,16,PALE,true)
	if chosen.durability>=0:
		label(Vector2(1178,267),"Прочность   %d / %d" % [chosen.durability,world.wood.tools.axe.durability],17,MUTED,true)
	else:
		label(Vector2(1178,267),"Количество   %d    ·    Объём   %d л" % [chosen.amount,pack.volume(chosen)],17,MUTED,true)
	button("one",Rect2(988,288,76,41),"Один",false,quantity>1)
	button("less",Rect2(1072,288,45,41),"−",false,quantity>1)
	label(Vector2(1171,316),str(quantity),21,PALE,true)
	button("more",Rect2(1224,288,45,41),"+",false,quantity<chosen.amount)
	button("max",Rect2(1277,288,91,41),"Всё",false,quantity<chosen.amount)
	if bag_tab==1:
		button("pickup",Rect2(988,355,380,46),"Подобрать  ×%d    ·    %d ОД" % [quantity,r.pickup_ap],true)
		button("collect_all",Rect2(988,414,380,46),"Подобрать всё   Q    ·    %d ОД" % r.pickup_ap)
		label(Vector2(1178,498),"Радиус подбора   ·   %d кл." % r.inventory_radius,17,MUTED,true)
		return
	if bag_tab==2:
		var limit: int = mini(quantity,pack.exchange_limit(world,chosen,true))
		button("withdraw",Rect2(988,355,380,46),"В инвентарь  ×%d    ·    %d ОД" % [limit,r.exchange_ap],true,limit>0)
		if limit<quantity:
			label(Vector2(1178,444),"Не хватает места в инвентаре",17,RED,true)
		var price: int = world.supplies.home_price(chosen)
		draw_line(Vector2(988,470),Vector2(1368,470),FRAME)
		label(Vector2(990,510),"Системный магазин",19,GOLD)
		label(Vector2(1287,510),"%d зол." % world.supplies.gold,20,ICE,true)
		if price>0:
			label(Vector2(1178,548),"Цена за штуку   ·   %d зол." % price,20,PALE,true)
			button("sell_home",Rect2(988,566,380,49),"Продать из дома  ×%d   ·   +%d зол." % [quantity,quantity*price])
		else:
			label(Vector2(1178,556),"Система не покупает этот предмет",17,MUTED,true)
		return
	if giving:
		button("give",Rect2(988,345,380,39),"‹   К действиям     ·     Передача  %d ОД" % r.handoff_ap)
		for i in world.residents.size():
			var p = world.residents[i]
			var near: bool = world.March.distance(p.cell,world.lord.cell)<=1
			var rect := Rect2(988+194*(i%2),396+57*floori(i/2.0),186,51)
			button("person_"+str(i),rect,"",near)
			label(rect.get_center()+Vector2(0,-3),p.full_name,15,PALE,true)
			label(rect.get_center()+Vector2(0,17),"Передать" if near else "Позвать  ·  %d кл." % world.March.distance(p.cell,world.lord.cell),14,GOLD if near else ICE,true)
		return
	if data.slot!="none":
		var worn: bool = chosen.uid in pack.worn.values()
		button("equip",Rect2(988,349,380,44),("Снять" if worn else "Надеть")+"    ·    %d ОД" % r.equip_ap,false,chosen.durability!=0 or worn)
		if chosen.id=="axe":
			button("prefer",Rect2(988,402,380,44),"Выбран для работы" if pack.preferred==chosen.uid else "Выбрать для работы",pack.preferred==chosen.uid,chosen.durability>0)
	elif pack.stackable(chosen.id):
		button("split",Rect2(988,349,184,44),"Разделить",false,quantity<chosen.amount)
		button("merge",Rect2(1183,349,185,44),"Объединить",false,pack.items.any(func(other): return other.uid!=chosen.uid and pack.compatible(chosen,other)))
	elif world.buildings.has(chosen.id):
		button("use",Rect2(988,349,380,44),"Выбрать место",true)
	if world.supplies.remaining.has(chosen.id):
		button("consume",Rect2(988,402,380,44),("Съесть ягоды" if chosen.id=="berries" else "Выпить воду")+"   ×1   ·   %d ОД" % r.consume_ap,true)
	if pack.can_move(chosen):
		var amount := mini(quantity,pack.exchange_limit(world,chosen,false))
		button("store",Rect2(988,456,380,44),"В дом  ×%d    ·    %d ОД" % [amount,r.exchange_ap] if amount else "В дом   ·   недоступно",false,amount>0)
		if chosen.id in ["berries","logs","axe"]:
			button("give",Rect2(988,509,380,44),"Передать жителю…",false,not world.residents.is_empty() and chosen.durability!=0)
		button("stage",Rect2(988,562,380,44),"Убрать из выгрузки" if basket.has(chosen.uid) else "Добавить к выгрузке   ×%d" % quantity,basket.has(chosen.uid))
	draw_line(Vector2(988,626),Vector2(1368,626),FRAME)
	button("drop",Rect2(988,649,310,47),"Выгрузить  (%d)    ·    %d ОД" % [basket.size(),r.unload_ap],true,not basket.is_empty())
	button("reset",Rect2(1309,649,59,47),"×",false,not basket.is_empty())

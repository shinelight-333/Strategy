extends "res://game/sortie_ui.gd"

var stores = world.supplies
var until_dawn := 0
var wait_delay := 0.0
var shop_open := false
var product := "berries"
var buying := true
var units := 1
var trade_note := ""

func danger_alert():
	super()
	until_dawn = 0

func wait_problem() -> String:
	var urgent: String = stores.urgent()
	if urgent!="":
		return urgent+"  ·  F  Еда     V  Вода     B  Магазин"
	if not world.front.s.raid.is_empty():
		return "Сначала отразите нападение"
	if fight.seen and (not fight.protected_by_dome(world,world.lord.cell) or world.residents.any(func(p): return fight.near(world,p))):
		return "Враг рядом  ·  ожидание опасно"
	return ""

func advance_wait(delta: float):
	if until_dawn==0:
		return
	wait_delay -= delta
	if wait_delay>0:
		return
	wait_delay = 0.035
	world.finish_turn()
	if until_dawn==0 or world.lord.hp<=0:
		return
	var reason := wait_problem()
	if reason!="" or world.cycle.minutes>=until_dawn:
		until_dawn = 0
		say(reason if reason!="" else "Рассвет  ·  туман рассеялся")

func day_command(id: String) -> bool:
	if id not in ["berries_now","water_now","dawn","market"]:
		return false
	call("cancel")
	buttons.clear()
	if id=="market":
		shop_open = true
		trade_note = ""
		units = 1
		buying = true
		product = "berries"
	elif id=="dawn":
		var reason := wait_problem()
		if reason!="":
			say(reason)
		else:
			until_dawn = world.cycle.next_dawn()
			wait_delay = 0
	else:
		say(stores.consume(world,id.trim_suffix("_now")))
	return true

func day_input(event) -> bool:
	if until_dawn>0:
		if (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventMouseButton and event.pressed):
			until_dawn = 0
			say("Ожидание остановлено")
		return true
	if shop_open:
		if event is InputEventKey and event.pressed and not event.echo:
			match event.physical_keycode:
				KEY_ESCAPE,KEY_B: shop_command("exit")
				KEY_ENTER: shop_command("trade")
				KEY_LEFT: shop_command("less")
				KEY_RIGHT: shop_command("more")
		if event is InputEventMouseButton and event.pressed:
			if event.button_index==MOUSE_BUTTON_RIGHT:
				shop_command("exit")
			elif event.button_index==MOUSE_BUTTON_LEFT:
				for id in buttons:
					if buttons[id].has_point(event.position):
						shop_command(id)
						break
		return true
	if modal or call("inspecting") or object_open or context.has_area() or rolling or boxing:
		return false
	if event is InputEventKey and event.pressed and not event.alt_pressed and not event.echo:
		match event.physical_keycode:
			KEY_B: return day_command("market")
			KEY_Y: return day_command("dawn")
			KEY_F: return day_command("berries_now")
			KEY_V: return day_command("water_now")
	return false

func shop_command(id: String):
	trade_note = ""
	match id:
		"exit": shop_open = false
		"buy","sell":
			buying = id=="buy"
			units = 1
			if buying and stores.prices[product].buy==0:
				product = "berries"
		"less": units = maxi(1,units-1)
		"more": units = mini(99,units+1)
		"max": units = clampi(trade_limit(),1,99)
		"trade":
			trade_note = stores.trade(world,product,units,buying)
			if trade_note=="":
				trade_note = ("Куплено" if buying else "Продано")+"  ·  %s ×%d" % [pack.catalog[product].title,units]
				units = 1
		_:
			if id.begins_with("offer_"):
				product = id.trim_prefix("offer_")
				units = 1
	buttons.clear()

func trade_limit() -> int:
	if not buying:
		return stores.available(pack,product)
	var price: int = stores.prices[product].buy
	return mini(floori(float(stores.gold)/price),floori(float(pack.free_space(world))/pack.catalog[product].litres))

func shop():
	buttons.clear()
	draw_rect(Rect2(Vector2.ZERO,SIZE),Color("00101cb8"))
	panel(Rect2(113,64,1214,678))
	label(Vector2(171,126),"Системный магазин",31,GOLD)
	label(Vector2(710,122),"Золото   %d" % stores.gold,21,GOLD)
	label(Vector2(934,122),"Свободно   %d л" % pack.free_space(world),18,ICE)
	button("exit",Rect2(1140,88,154,50),"Закрыть   Esc")
	draw_line(Vector2(146,153),Vector2(1295,153),FRAME)
	button("buy",Rect2(154,178,320,49),"Покупка",buying)
	button("sell",Rect2(486,178,320,49),"Продажа",not buying)
	var i := 0
	for row in stores.prices.values():
		if buying and row.buy<=0:
			continue
		var x := 154+332*(i%2)
		var y := 236+41*floori(i/2.0)
		var active: bool = product==row.id
		button("offer_"+row.id,Rect2(x,y,320,39),"",active)
		item_icon(row.id,Vector2(x+30,y+21),1.04)
		label(Vector2(x+58,y+27),pack.catalog[row.id].title,16,PALE if active else ICE)
		label(Vector2(x+284,y+27),"%d" % (row.buy if buying else row.sell),18,GOLD,true)
		i += 1
	panel(Rect2(834,178,452,454))
	item_icon(product,Vector2(1060,247),2.65)
	label(Vector2(1060,315),pack.catalog[product].title,24,GOLD,true)
	label(Vector2(1060,348),pack.catalog[product].description,16,PALE,true)
	label(Vector2(1060,382),"Можно продать   %d     ·     %d л / шт." % [stores.available(pack,product),pack.catalog[product].litres],16,ICE,true)
	button("less",Rect2(872,407,58,43),"−",false,units>1)
	label(Vector2(986,437),str(units),20,PALE,true)
	button("more",Rect2(1045,407,58,43),"+",false,units<99)
	button("max",Rect2(1119,407,126,43),"Максимум")
	var price: int = stores.prices[product].buy if buying else stores.prices[product].sell
	label(Vector2(1060,496),"Итого   %d зол." % (price*units),23,GOLD,true)
	button("trade",Rect2(871,524,375,65),"Купить   ↵" if buying else "Продать   ↵",true)
	draw_line(Vector2(147,657),Vector2(1293,657),FRAME)
	label(Vector2(720,704),trade_note if trade_note!="" else "Цены за штуку в золотых монетах. Обмен мгновенный, из личного инвентаря.",18,GOLD if trade_note!="" else PALE,true)

func pinned_hud() -> bool:
	return super() and not bag_open and not shop_open

func _draw():
	if preview_only:
		return
	super()
	if world.lord.hp<=0:
		return
	if shop_open:
		shop()
		return
	if modal or call("inspecting") or object_open or context.has_area() or dev:
		return
	var y := top_edge()+9
	panel(Rect2(10,y,298,136))
	for i in 2:
		var id: String = ["berries","water"][i]
		var at := Vector2(22,y+12+i*40)
		var amount: int = stores.percent(id)
		var hue := RED if amount<=world.rules.warning_percent else GOLD if i==0 else ICE
		item_icon(id,at+Vector2(20,16),0.8)
		label(at+Vector2(43,15),("Сытость" if i==0 else "Вода")+"  %d%%" % amount,15,hue)
		meter(at+Vector2(44,23),108,6,amount,100,hue)
		button(id+"_now",Rect2(at+Vector2(164,0),Vector2(108,34)),"Есть   F" if i==0 else "Пить   V")
		if Rect2(at,Vector2(272,34)).has_point(pointer):
			panel(Rect2(318,y,314,79))
			label(Vector2(336,y+32),pack.catalog[id].title+"  ×%d     ·     %d ОД" % [pack.count(id),world.rules.consume_ap],16,GOLD)
			var minutes: int = maxi(0,stores.remaining[id])
			label(Vector2(336,y+60),"Запаса на %d ч %02d мин" % [floori(minutes/60.0),minutes%60] if minutes else "Истощение  ·  скоро потеря ОЗ",16,ICE)
	button("market",Rect2(22,y+93,124,32),"Магазин B")
	button("dawn",Rect2(153,y+93,141,32),"До утра   Y",until_dawn>0)
	var menu_y := y+141+(47 if world.lord.fogged and not compact_hud() else 0)
	button("pause",Rect2(22,menu_y,124,30),"Меню   F10")
	if world.summoned:
		button("estate",Rect2(153,menu_y,141,30),"Владение Home")
		button("harvest",Rect2(22,menu_y+36,272,34),"Добыча",true)
	if compact_hud() and not world.summoned:
		button("history",Rect2(166,menu_y,129,33),"Журнал   K")
	if world.lord.fogged:
		if compact_hud():
			label(Vector2(321,y+31),"Багровый туман",16,RED,false,true)
		else:
			panel(Rect2(10,y+140,298,43))
			label(Vector2(159,y+168),"Багровый туман   ·   штрафы",16,RED,true)
		if (Rect2(321,y+9,160,40) if compact_hud() else Rect2(10,y+140,298,43)).has_point(pointer):
			panel(Rect2(318,y+140,388,82))
			label(Vector2(336,y+171),"Обзор %d кл.     Шаг %d ОД     Бег %d ОД" % [world.cycle.visibility(world,world.lord),world.lord.travel_cost(false),world.lord.travel_cost(true)],16,PALE)
			label(Vector2(336,y+199),"Сила −%d%%     Восстановление −%d%%" % [roundi(100*(1-world.rules.mist_strength)),roundi(100*(1-world.rules.mist_recovery))],16,RED)
	if until_dawn>0:
		buttons.clear()
		panel(Rect2(419,field_bottom()-54,603,49))
		label(Vector2(720,field_bottom()-23),"До рассвета   %s    ·    Esc   Остановить" % world.cycle.stamp(until_dawn-world.cycle.minutes),18,ICE,true)

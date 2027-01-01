extends "res://game/management.gd"

var rolling := false
var fight = world.battle
var threat_banner := 0.0

func danger_alert():
	route.clear()
	auto_goal = ""
	object_selected = false
	object_open = false
	timeout = 0
	threat_banner = 2.4
	buttons.clear()

func lost_person(p):
	arrivals.erase(p)
	if p in members:
		choose(members.filter(func(person): return person.hp>0))
	buttons.clear()

func near_body() -> bool:
	return fight.body_until>0 and world.March.distance(world.lord.cell,fight.wolf.cell)<=1

func encounter_at(pos: Vector2) -> bool:
	if not fight.seen and fight.body_until<=0:
		return false
	if cursor_cell()==fight.wolf.cell:
		return true
	var d: Vector2 = field.to_local(pos)-field.wolf_position()
	return absf(d.x)<41 and d.y<9 and d.y>(-54 if fight.seen else -34)

func fight_command(id: String, destination := Vector2i.ZERO):
	call("cancel")
	buttons.clear()
	territory = false
	threat_banner = 0
	if id=="sleep":
		if fight.seen or world.lord.activity>0:
			say("Для сна нужен свободный ход без угрозы")
		else:
			world.finish_turn(true)
			if not fight.seen:
				say("Сон  ·  здоровье и силы восстановлены частично")
		return
	if id=="aim":
		rolling = true
		say("Перекат  ·  выберите подсвеченную клетку или нажмите WASD")
		return
	var error: String = fight.perform(world,id,destination if id=="roll" else fight.wolf.cell)
	if error!="":
		say(error)
	elif id=="extract":
		say("Трофеи извлечены  ·  K  Журнал      E  Инвентарь")
	elif fight.body_until>0:
		say("Волк повержен  ·  извлеките трофеи в течение суток")

func lord_actions():
	if not fight.seen and not near_body():
		super()
		return
	var r := world.rules
	if near_body():
		label(Vector2(868,699),"Тело лесного волка",22,GOLD)
		label(Vector2(868,726),"До исчезновения   %d мин" % (fight.body_until-world.elapsed()),16,PALE)
		button("extract",Rect2(867,742,346,45),"Извлечь трофеи   ·   %d ОД" % r.extract_ap,true)
		button("bag",Rect2(1227,679,190,49),"Инвентарь   E")
		button("wait",Rect2(1227,739,190,48),"Ждать   ·   Пробел")
		return
	var p := world.lord
	var close: bool = world.March.distance(p.cell,fight.wolf.cell)==1
	for i in 4:
		var action: String = ["attack","strong","block","roll"][i]
		var title: String = ["Удар","Сильный","Блок","Перекат"][i]
		var x := 865+i*140
		var drain: int = r[action+"_energy"]
		var weak := p.energy<drain
		var active: bool = [false,false,fight.guard>0,rolling or fight.dodge][i]
		var enabled: bool = [close,close and not weak,fight.weapon(world).guard>0,not weak][i]
		button("aim" if i==3 else action,Rect2(x,675,132,64),"",active,enabled)
		if weak and i in [0,2]:
			title = "Слабый удар" if i==0 else "Слабый блок"
		label(Vector2(x+66,700),title,17,GOLD if active else PALE if enabled else MUTED,true)
		label(Vector2(x+66,724),"%d ОД · %d сил" % [r[action+"_ap"],mini(drain,p.energy) if i in [0,2] else drain],14,RED if weak else ICE,true)
	button("wait",Rect2(865,750,182,43),"Ждать   ·   Пробел")
	button("run",Rect2(1055,750,159,43),"Бег   Shift" if running else "Шаг   Shift",running)
	button("bag",Rect2(1223,750,194,43),"Инвентарь   E")

func _draw():
	if world.lord.hp<=0:
		buttons.clear()
		draw_rect(Rect2(Vector2.ZERO,SIZE),Color("041426bb"))
		panel(Rect2(454,274,532,239))
		label(Vector2(720,341),"Лорд погиб",34,RED,true)
		label(Vector2(720,384),"Ход %d  ·  Сохранения появятся в 0.1.6" % (world.turn+1),18,PALE,true)
		button("restart",Rect2(551,419,338,59),"Начать новую партию   ↵",true)
		return
	super()
	if modal or bag_open or overlay!="" or zone_open or desk!="" or results or details or arrival>=0 or object_open or context.has_area():
		return
	if fight.seen:
		var wolf = fight.wolf
		var state := "Отдыхает" if fight.rest else "Охотится" if fight.can_act(world) else "Настороже"
		var pos := Vector2(1100,top_edge()+12)
		panel(Rect2(pos,Vector2(323,119)))
		label(pos+Vector2(19,31),"Лесной волк",20,RED)
		label(pos+Vector2(300,30)-Vector2(41,0),state,15,GOLD,true)
		label(pos+Vector2(19,57),"ОЗ   %d / %d     Силы   %d / %d" % [wolf.hp,wolf.max_hp,wolf.energy,wolf.max_energy],16)
		meter(pos+Vector2(19,67),282,8,wolf.hp,wolf.max_hp,Color("eb6653"))
		label(pos+Vector2(19,99),"Инициатива   %d     ·     Лорд   %d" % [wolf.initiative(),world.lord.initiative()],16,ICE)
		if threat_banner>0:
			draw_rect(Rect2(538,top_edge()+10,364,42),Color("471d28ef"))
			label(Vector2(720,top_edge()+38),"Замечен волк   ·   N  Карта",20,RED,true)
	if fight.wolf.hp==0 and (near_body() or encounter_at(pointer) or Input.is_physical_key_pressed(KEY_I)):
		var pos := Vector2(1045,top_edge()+15)
		panel(Rect2(pos,Vector2(374,62+fight.loot.size()*32)))
		label(pos+Vector2(20,33),"Лесной волк   ·   Трофеи",20,GOLD)
		var y := 62
		for row in fight.loot.values():
			item_icon(row.id,pos+Vector2(30,y-4),0.72)
			label(pos+Vector2(54,y),pack.catalog[row.id].title,15)
			var chance := "%s%%" % row.chance
			if world.lord.talent.id=="loot":
				chance = "100%%   ×%d" % row.maximum
			else:
				chance += "   ×1–%d" % row.maximum if row.maximum>1 else "   ×1"
			label(pos+Vector2(304,y),chance,15,ICE,true)
			y += 32

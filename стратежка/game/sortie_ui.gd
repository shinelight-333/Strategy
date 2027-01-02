extends "res://game/management.gd"

var rolling := false
var fight = world.battle
var threat_banner := 0.0

func danger_alert():
	if not selected and not territory:
		lock_camera = false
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
	return fight.body_until>0 and world.March.distance(world.lord.cell,fight.body_cell)<=1

func encounter_at(pos: Vector2) -> Dictionary:
	var cell := cursor_cell()
	var target = null
	var distance := INF
	for p in fight.visible:
		var d: Vector2 = on_map(pos)-field.enemy_position(p)
		var score := (d+Vector2(0,23)).length_squared()
		if absf(d.x)<34 and d.y<7 and d.y> -54 and score<distance:
			target = p
			distance = score
		elif not target and cell==p.cell:
			target = p
	if target:
		return {"id":"shoot" if fight.weapon(world).id=="bow" else "attack","cell":target.cell}
	for body in fight.bodies:
		var offset: Vector2 = on_map(pos)-field.encounter_position(body.cell)
		if cell==body.cell or (absf(offset.x)<41 and offset.y<9 and offset.y> -34):
			return {"id":"extract","cell":body.cell}
	return {}

func fight_command(id: String, destination := Vector2i.MAX):
	call("cancel")
	buttons.clear()
	territory = false
	lock_camera = false
	threat_banner = 0
	if id=="sleep":
		if world.supplies.urgent()!="":
			say(world.supplies.urgent()+"  ·  сначала еда и вода")
		elif fight.seen or not world.front.s.raid.is_empty() or world.lord.activity>0 or world.lord.effects.bleed or fight.near(world,world.lord):
			say("Для сна нужен свободный ход без угрозы")
		else:
			var before: int = world.lord.hp
			world.finish_turn(true)
			if not fight.seen:
				say("Сон  ·  %+d ОЗ    ·    Силы  %d / %d" % [world.lord.hp-before,world.lord.energy,world.lord.max_energy])
		return
	if id=="aim":
		rolling = true
		say("Перекат  ·  выберите подсвеченную клетку или нажмите WASD")
		return
	if destination!=Vector2i.MAX and fight.at(destination):
		fight.focus_id = fight.at(destination).uid
	var target: Vector2i = fight.body_cell if id=="extract" else fight.focus().cell
	var error: String = fight.perform(world,id,target if destination==Vector2i.MAX else destination)
	if error!="":
		say(error)
	elif id=="extract":
		say("Трофеи извлечены  ·  K  Журнал      E  Инвентарь")
	elif not fight.seen and fight.body_until>0:
		say("Враг повержен  ·  извлеките трофеи в течение суток")

func lord_actions():
	if not fight.seen and not near_body():
		super()
		return
	var r := world.rules
	if near_body() and not fight.seen:
		label(Vector2(868,699),"Трофеи противника",22,GOLD)
		label(Vector2(868,726),"До исчезновения   %d мин" % (fight.body_until-world.elapsed()),16,PALE)
		button("extract",Rect2(867,742,346,45),"Извлечь трофеи   ·   %d ОД" % r.extract_ap,true)
		button("bag",Rect2(1227,679,190,49),"Инвентарь   E")
		button("wait",Rect2(1227,739,190,48),"Ждать   ·   Пробел")
		return
	var p := world.lord
	var close: bool = world.March.distance(p.cell,fight.focus().cell)==1
	for i in 4:
		var action: String = ["attack","strong","block","roll"][i]
		var title: String = ["Удар","Сильный","Блок","Перекат"][i]
		var ranged: bool = i==0 and fight.weapon(world).id=="bow"
		if ranged:
			action = "shoot"
			title = "Выстрел ×%d" % world.army.s.arrows
		var x := 865+i*140
		var drain: int = r[action+"_energy"]
		var weak := p.energy<drain
		var active: bool = [false,false,fight.guard>0,rolling or fight.dodge][i]
		var enabled: bool = [close,close and not weak,fight.weapon(world).guard>0,not weak][i]
		button("aim" if i==3 else action,Rect2(x,675,132,64),"",active,enabled)
		if ranged:
			enabled = world.army.s.arrows>0 and not weak
		elif weak and i in [0,2]:
			title = "Слабый удар" if i==0 else "Слабый блок"
		label(Vector2(x+66,700),title,17,GOLD if active else PALE if enabled else MUTED,true)
		label(Vector2(x+66,724),"%d ОД · %d сил" % [r[action+"_ap"],mini(drain,p.energy) if i in [0,2] else drain],14,RED if weak else ICE,true)
	button("wait",Rect2(865,750,182,43),"Ждать   ·   Пробел")
	button("run",Rect2(1055,750,159,43),"Бег   ⇧" if running else "Шаг   ⇧",running)
	button("bag",Rect2(1223,750,194,43),"Инвентарь   E")

func _draw():
	if world.lord.hp<=0:
		buttons.clear()
		draw_rect(Rect2(Vector2.ZERO,SIZE),Color("041426bb"))
		panel(Rect2(454,274,532,239))
		label(Vector2(720,341),"Ядро разрушено" if not world.front.s.core else "Лорд погиб",34,RED,true)
		label(Vector2(720,384),"Ход %d" % (world.turn+1),18,PALE,true)
		button("restart",Rect2(551,419,338,59),"Начать новую партию   ↵",true)
		return
	super()
	if modal or bag_open or overlay!="" or zone_open or desk!="" or results or details or arrival>=0 or object_open or context.has_area():
		return
	if fight.seen:
		var wolf = fight.focus()
		var state := "Отдыхает" if fight.rest else "Отступает" if fight.retreat else "Охотится" if fight.can_act(world) else "У купола" if fight.siege else "Настороже"
		if wolf!=fight.wolf:
			state = "Гарнизон" if wolf.faction=="rival" else {"leader":"Вожак","normal":"Обычный","elite":"Элита"}[wolf.wild.grade]
		var pos := Vector2(1100,top_edge()+12)
		panel(Rect2(pos,Vector2(323,119)))
		label(pos+Vector2(19,31),wolf.full_name,18,RED)
		label(pos+Vector2(300,30)-Vector2(41,0),state,15,GOLD,true)
		label(pos+Vector2(19,57),"ОЗ   %d / %d     Силы   %d / %d" % [wolf.hp,wolf.max_hp,wolf.energy,wolf.max_energy],16)
		meter(pos+Vector2(19,67),282,8,wolf.hp,wolf.max_hp,Color("eb6653"))
		label(pos+Vector2(19,99),"Инициатива   %d     ·     Лорд   %d" % [wolf.initiative(),world.lord.initiative()],16,ICE)
		if wolf.wild.get("mods",[]):
			panel(Rect2(pos+Vector2(0,120),Vector2(323,35)))
			label(pos+Vector2(161,143)," · ".join(wolf.wild.mods.map(func(id): return world.front.TRAITS[id])),15,GOLD,true)
		if threat_banner>0:
			draw_rect(Rect2(538,top_edge()+10,364,42),Color("471d28ef"))
			label(Vector2(720,top_edge()+38),"Угроза   ×%d    ·    N  Карта" % fight.visible.size(),20,RED,true)
	if fight.kills>0 and not fight.seen and (near_body() or not encounter_at(pointer).is_empty() or Input.is_physical_key_pressed(KEY_I)):
		var pos := Vector2(1045,top_edge()+15)
		var body: Dictionary = fight.bodies[0] if not fight.bodies.is_empty() else {}
		var rows: Dictionary = fight.drops(world,body.get("night",false),body)
		panel(Rect2(pos,Vector2(374,62+rows.size()*32)))
		label(pos+Vector2(20,33),world.front.beasts[body.get("id","wolf")].title+"   ·   Трофеи",18,GOLD)
		var y := 62
		for row in rows.values():
			item_icon(row.id,pos+Vector2(30,y-4),0.72)
			label(pos+Vector2(54,y),pack.catalog[row.id].title,15)
			var chance := "%s%%" % row.chance
			if world.lord.has_gift("loot"):
				chance = "100%%   ×%d" % row.maximum
			else:
				chance += "   ×1–%d" % row.maximum if row.maximum>1 else "   ×1"
			label(pos+Vector2(304,y),chance,15,ICE,true)
			y += 32

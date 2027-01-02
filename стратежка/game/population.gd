extends "res://game/interface.gd"

const PAGE := 5
const EXIT_INTERVAL := 0.30
const CROSSING := 0.85
const STAT_FIRST_Y := 234
const STAT_STEP := 41
const FEATURES_Y := 391
const TRAITS_Y := 482
var roster_start := 0
var result_start := 0
var profession := ""

func arrival_progress(index: int) -> float:
	if arrival < 0:
		return 1.0
	return clampf((arrival-0.35-index*EXIT_INTERVAL)/CROSSING,0,1)

func filtered() -> Array:
	if profession.is_empty():
		return world.residents
	return world.residents.filter(func(person): return person.profession.id == profession)

func scroll_people(direction: int):
	if results:
		result_start = clampi(result_start+direction,0,maxi(0,world.newcomers.size()-PAGE))
	else:
		roster_start = clampi(roster_start+direction,0,maxi(0,filtered().size()-PAGE))

func _draw():
	super()
	if world.residents.is_empty() or zone_open or overlay=="yard":
		return
	if details or results or arrival >= 0:
		buttons.clear()
		if arrival < 0:
			buttons["lord"] = lord_rect
	if arrival >= 0:
		panel(Rect2(473,596,494,51))
		label(Vector2(720,629),"Призыв    ·    Из портала выходят жители",18,GOLD,true)
	elif details:
		dossier()
	elif results:
		summary()
	else:
		start_panel("roster",Vector2(720,660),Vector2(0,bottom_edge()-660))
		roster()
		end_panel()

func pager(y: int, height: int, start: int, total: int, inset: int):
	button("prev",Rect2(inset,y,39,height),"‹",false,start>0)
	button("next",Rect2(1401-inset,y,39,height),"›",false,start+PAGE<total)

func summary():
	panel(Rect2(154,280,1132,368))
	label(Vector2(720,320),"Призыв завершён",31,GOLD,true)
	for side in [-1,1]:
		diamond(Vector2(720+side*213,309),Vector2(7,9),GOLD)
		draw_line(Vector2(720+side*225,309),Vector2(720+side*352,309),GOLD,1)
	var count := world.newcomers.size()
	var subtitle := "Прибыло людей   ·   %d" % count
	if world.lord.has_gift("call"):
		subtitle += "     /     Двойной призыв"
	label(Vector2(720,351),subtitle,19,PALE,true)
	pager(372,184,result_start,count,178)
	for slot in mini(count,PAGE):
		var i := result_start+slot
		var person = world.newcomers[i]
		var x := 324+slot*198
		var r := Rect2(x-93,365,186,202)
		button("inspect_"+str(i),r,"",person in arrivals)
		var mark := Rect2(x-82,376,25,25)
		draw_rect(mark,ICE,false,1.5)
		if person in arrivals:
			label(Vector2(x-69,396),"✓",20,GOLD,true)
		buttons["inspect_"+str(i)] = Rect2(x-93,405,186,162)
		buttons["mark_"+str(i)] = Rect2(x-93,365,45,40)
		buttons["glass_"+str(i)] = Rect2(x-48,365,141,40)
		person.profession.art.portrait(self,person.look,Vector2(x,435),94)
		label(Vector2(x,525),person.full_name,18,GOLD,true)
		label(Vector2(x,549),person.profession.title+" · "+person.age_text(),14,PALE,true)
		draw_circle(Vector2(x+70,383),6,ICE,false,2,true)
		draw_line(Vector2(x+74,388),Vector2(x+81,395),ICE,2,true)
	button("all",Rect2(231,582,208,45),"Снять отметки" if arrivals.size()==count else "Выбрать всех")
	button("dispatch",Rect2(451,582,252,45),"Переместить  ·  %d" % arrivals.size(),false,not arrivals.is_empty())
	label(Vector2(849,612),"%d – %d  /  %d" % [result_start+1,mini(result_start+PAGE,count),count],18,ICE,true)
	button("close",Rect2(995,582,214,45),"К лорду   ·   Esc")

func roster():
	var people := filtered()
	roster_start = clampi(roster_start,0,maxi(0,people.size()-PAGE))
	var top := 619 if folded else 522
	panel(Rect2(0,top,1440,660-top))
	var y := top+8
	button("fold",Rect2(17,y,200,26),"Развернуть ленту" if folded else "Свернуть ленту")
	label(Vector2(239,y+20),"Жители   ·   %d" % people.size(),17,GOLD)
	if folded:
		return
	var title: String = "Все профессии" if profession=="" else world.professions[profession].title
	button("filter",Rect2(379,y,224,26),title+"    ▾",profession!="")
	button("zones",Rect2(614,y,116,26),"Зоны  Z")
	button("show_zones",Rect2(737,y,78,26),"Все  U",show_zones)
	for slot in 10:
		var n := (slot+1)%10
		var assigned := world.groups.has(n)
		var same: bool = assigned and members.size()==world.groups[n].size() and members.all(func(p): return p.uid in world.groups[n])
		button("group_"+str(n),Rect2(826+slot*38,y,33,26),str(n),same,assigned)
	label(Vector2(1330,y+20),"%d – %d  /  %d" % [mini(roster_start+1,people.size()),mini(roster_start+PAGE,people.size()),people.size()],17,ICE,true)
	pager(571,75,roster_start,people.size(),13)
	for slot in mini(people.size(),PAGE):
		var person: Resident = people[roster_start+slot]
		var x := 60+slot*266
		var glass := Rect2(x+5,569,27,25)
		buttons["bio_"+str(person.uid)] = glass
		button("pick_"+str(person.uid),Rect2(x,564,256,84),"",person in members)
		person.profession.art.portrait(self,person.look,Vector2(x+46,606),61)
		draw_circle(glass.get_center(),11,INK)
		draw_circle(glass.get_center()-Vector2(1,2),5,ICE,false,2,true)
		draw_line(glass.get_center()+Vector2(2,2),glass.get_center()+Vector2(7,7),ICE,2,true)
		label(Vector2(x+89,587),person.full_name,16,GOLD)
		label(Vector2(x+89,607),person.profession.title+" · "+world.ranks[person.mastery].title,13,PALE)
		label(Vector2(x+89,626),person.task,14,PALE)
		if person.cargo:
			label(Vector2(x+214,626),"×%d" % person.cargo,14,RED if person.load_ratio()>1 else GOLD)
		meter(Vector2(x+89,633),151,7,person.energy,person.max_energy,ICE)

static func meter_fill(value: int, limit: int) -> float:
	return clampf(float(value)/limit,0.0,1.0) if limit>0 else 0.0

func meter(p: Vector2, width: float, height: float, value: int, limit: int, tint: Color):
	draw_rect(Rect2(p,Vector2(width,height)),Color("284862"))
	draw_rect(Rect2(p,Vector2(width*meter_fill(value,limit),height)),tint)
	for i in range(1,10):
		var tick := p+Vector2(width*i/10,0)
		draw_line(tick,tick+Vector2(0,height),INK,1)

func job_title() -> String:
	return selected.profession.title+"   ·   "+world.ranks[selected.mastery].title+" ранг"

func worker_panel():
	var p := selected
	p.profession.art.portrait(self,p.look,Vector2(471,735),91)
	label(Vector2(540,691),p.full_name,20,GOLD)
	if members.size()>1:
		label(Vector2(769,691),"× %d" % members.size(),20,ICE)
	label(Vector2(540,713),job_title(),16)
	label(Vector2(540,738),"Силы",16)
	meter(Vector2(596,725),122,13,p.energy,p.max_energy,ICE)
	label(Vector2(732,738),"%d / %d" % [p.energy,p.max_energy],16)
	label(Vector2(540,762),p.task,16,ICE)
	if p.order=="mine" or p.life.load>0:
		label(Vector2(705,762),"Груз  %d" % p.life.load,16,GOLD)
	elif p.wood_load():
		wood_icon(Vector2(703,754),0.94)
	else:
		supply_icon(0,Vector2(703,771),27)
	if p.order!="mine" and p.life.load==0:
		label(Vector2(722,762),"%d / %d" % [p.cargo,p.load_limit()],16,GOLD)
	label(Vector2(540,787),"ОД   %d    ·    Круг %d   ·   %d ОД" % [p.ap,p.round_number,p.round_ap],16)

func dossier():
	var p := selected
	panel(Rect2(564,63,854,583))
	label(Vector2(991,108),p.full_name,30,GOLD,true)
	label(Vector2(991,137),job_title(),18,PALE,true)
	button("close",Rect2(1357,81,39,37),"×")
	label(Vector2(1263,137),"Alt  ·  Подсказки",16,ICE,true)
	if not p.military() and not results:
		button("profession_change",Rect2(587,88,201,43),"Сменить профессию")
	for rect in [Rect2(587,155,205,407),Rect2(800,155,250,407),Rect2(1058,155,336,407)]:
		draw_rect(rect,Color("06182d"))
		draw_rect(rect,FRAME,false,1)
	oval(Vector2(686,434),Vector2(76,15),Color("214852"))
	p.profession.art.figure(self,p.look,Vector2(680,436),258,p.held_tool(world.wood.tools))
	if world.lord.has_gift("eye"):
		label(Vector2(689,460),"Потенциал   %d%%" % roundi(p.potential*100),16,ICE,true)
	label(Vector2(689,480),("Женщина" if p.female else "Мужчина")+" · "+p.age_text(),17,GOLD,true)
	label(Vector2(689,515),p.equipment.clothes,16,PALE,true)
	label(Vector2(689,539),p.equipment.bag,16,PALE,true)
	label(Vector2(819,191),"Характеристики",22,GOLD)
	for i in p.stats.size():
		var y := STAT_FIRST_Y+STAT_STEP*i
		label(Vector2(819,y),p.STATS[i],18)
		label(Vector2(1017,y),str(p.stats[i]),20,ICE,true)
	label(Vector2(1076,191),"Состояние",22,GOLD)
	label(Vector2(1220,191),"Лояльность  %d" % p.loyalty,15,ICE)
	label(Vector2(1076,221),"Здоровье",17)
	label(Vector2(1270,221),"%d / %d" % [p.hp,p.max_hp],17)
	meter(Vector2(1076,231),292,11,p.hp,p.max_hp,Color("93de63"))
	label(Vector2(1076,270),"Физические силы",17)
	label(Vector2(1270,270),"%d / %d" % [p.energy,p.max_energy],17)
	meter(Vector2(1076,281),292,11,p.energy,p.max_energy,ICE)
	label(Vector2(1076,313),p.task,16,ICE)
	label(Vector2(1230,313),"ОД  %d  /  %d" % [p.round_ap,p.ap],16,GOLD)
	label(Vector2(1076,335),"%s   %d     ·     %.1f / %.1f кг" % ["Брёвна" if p.wood_load() else "Ягоды",p.cargo,p.cargo*p.unit_weight(),p.capacity()],16,GOLD)
	label(Vector2(1076,356),"%s  %d    ·    Топор  %s" % [p.equipment.tool,p.equipment.durability,("%d/%d" % [p.axe,world.wood.tools.axe.durability]) if p.axe else "сломан" if p.broken_axes else "—"],15)
	discoveries(FEATURES_Y,"Особенности",p.features)
	discoveries(TRAITS_Y,"Характер",p.traits)
	button("find",Rect2(588,579,139,46),"На карте")
	button("send_one",Rect2(735,579,145,46),"Переместить")
	button("harvest",Rect2(888,579,286,46),"Добыча",true)
	button("close_card",Rect2(1182,579,210,46),"К итогам призыва" if results else "Назад   ·   Esc")
	var hint := dossier_hint()
	if not hint.is_empty():
		draw_dossier_hint(hint)

func stat_explanation(id: String) -> String:
	var rules := world.rules
	match id:
		"strength": return "Определяет вес груза и силу удара."
		"agility": return "За единицу  +%d ОД за ход и +%d к инициативе." % [rules.ap_agility,rules.initiative_agility]
		"body": return "За единицу  +%d ОЗ и +%d к запасу сил." % [rules.hp_per_body,rules.energy_body]
		"endurance": return "За единицу  +%d к запасу сил и +%d ОД за ход." % [rules.energy_endurance,rules.ap_endurance]
		"perception": return "Повышает инициативу и точность стрельбы."
		"charisma": return "Умение располагать к себе людей."
		"leadership": return "Определяет размер отряда командира."
		"luck": return "Помогает получить больше при рубке деревьев."
	return ""

func dossier_hint() -> PackedStringArray:
	if not details or not (Input.is_physical_key_pressed(KEY_ALT) or Input.is_key_pressed(KEY_ALT)):
		return []
	var p := selected
	if Rect2(800,155,250,407).has_point(pointer):
		var i := floori((pointer.y-STAT_FIRST_Y+27)/STAT_STEP)
		if i<0 or i>=p.stats.size():
			return ["Характеристики","Наведите на название или значение параметра."]
		return [p.STATS[i]+"   ·   "+str(p.stats[i]),stat_explanation(p.ATTRIBUTES[i])]
	if not Rect2(1058,FEATURES_Y-25,336,562-(FEATURES_Y-25)).has_point(pointer):
		return []
	var features := pointer.y<TRAITS_Y-25
	var lines := PackedStringArray(["Особенности" if features else "Характер"])
	var eye := world.lord.has_gift("eye")
	for entry in (p.features if features else p.traits):
		if not entry.known and not eye:
			continue
		var data: Dictionary = entry.data
		if features:
			var stat: String = p.STATS[p.ATTRIBUTES.find(data.stat)]
			lines.append("%s   ·   %s +%d" % [data.title,stat,data.bonus])
		else:
			lines.append(data.title+" — "+world.traits[data.id].hint)
	if lines.size()==1:
		lines.append("Врождённые бонусы пока скрыты." if features else "Черты характера пока не проявились.")
	elif features:
		lines.append("Бонусы уже учтены в характеристиках.")
	return lines

func draw_dossier_hint(lines: PackedStringArray):
	var width := 0.0
	for line in lines:
		width = maxf(width,ThemeDB.fallback_font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x)
	width = clampf(width+42,265,468)
	var height := 47+25*(lines.size()-1)
	var edge := 788 if pointer.x<1050 else 1046
	var at := Vector2(edge-width,clampf(pointer.y-36,71,638-height))
	panel(Rect2(at,Vector2(width,height)))
	label(at+Vector2(20,30),lines[0],19,GOLD)
	for i in range(1,lines.size()):
		label(at+Vector2(20,30+25*i),lines[i],fit_size(lines[i],width-40,18),PALE)

func discoveries(y: int, title: String, entries: Array[Dictionary]):
	draw_line(Vector2(1076,y-25),Vector2(1374,y-25),FRAME)
	label(Vector2(1076,y),title,20,GOLD)
	draw_multiline_string(ThemeDB.fallback_font,Vector2(1076,y+25),selected.revealed(entries,world.lord.has_gift("eye")),HORIZONTAL_ALIGNMENT_LEFT,299,16,3,PALE)

extends "res://game/interface.gd"

const PAGE := 5
const EXIT_INTERVAL := 0.30
const CROSSING := 0.85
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
		result_start = clampi(result_start+direction,0,maxi(0,world.residents.size()-PAGE))
	else:
		roster_start = clampi(roster_start+direction,0,maxi(0,filtered().size()-PAGE))

func _draw():
	super()
	if world.residents.is_empty():
		return
	if details or results or arrival >= 0:
		buttons.clear()
		if arrival < 0:
			buttons["lord"] = Rect2(292,677,118,116)
	if arrival >= 0:
		panel(Rect2(473,596,494,51))
		label(Vector2(720,629),"Первый призыв    ·    Из портала выходят жители",18,GOLD,true)
	elif details:
		dossier()
	elif results:
		summary()
	else:
		roster()

func pager(y: int, height: int, start: int, total: int, inset: int):
	button("prev",Rect2(inset,y,39,height),"‹",false,start>0)
	button("next",Rect2(1401-inset,y,39,height),"›",false,start+PAGE<total)

func summary():
	panel(Rect2(154,280,1132,368))
	label(Vector2(720,320),"Призыв завершён",31,GOLD,true)
	for side in [-1,1]:
		diamond(Vector2(720+side*213,309),Vector2(7,9),GOLD)
		draw_line(Vector2(720+side*225,309),Vector2(720+side*352,309),GOLD,1)
	var count := world.residents.size()
	var subtitle := "Прибыло %d фермеров" % count
	if world.lord.talent.id == "call":
		subtitle += "     /     Двойной призыв"
	label(Vector2(720,351),subtitle,19,PALE,true)
	pager(372,184,result_start,count,178)
	for slot in mini(count,PAGE):
		var i := result_start+slot
		var person := world.residents[i]
		var x := 324+slot*198
		var r := Rect2(x-93,365,186,202)
		button("inspect_"+str(i),r,"",person==selected)
		person.profession.art.portrait(self,person.look,Vector2(x,435),94)
		label(Vector2(x,525),person.full_name,18,GOLD,true)
		label(Vector2(x,549),person.age_text(),16,PALE,true)
		draw_circle(Vector2(x+70,383),6,ICE,false,2,true)
		draw_line(Vector2(x+74,388),Vector2(x+81,395),ICE,2,true)
	label(Vector2(468,612),"Нажмите на портрет, чтобы открыть карточку",17,MUTED,true)
	label(Vector2(790,612),"%d – %d  /  %d" % [result_start+1,mini(result_start+PAGE,count),count],18,ICE,true)
	button("close",Rect2(924,582,266,45),"К лорду   ·   Esc",true)

func roster():
	var people := filtered()
	panel(Rect2(0,field_bottom(),1440,660-field_bottom()))
	var y := field_bottom()+8
	button("fold",Rect2(17,y,200,26),"Развернуть ленту" if folded else "Свернуть ленту")
	label(Vector2(239,y+20),"Жители   ·   %d" % people.size(),17,GOLD)
	if folded:
		return
	var title: String = "Все профессии" if profession=="" else world.professions[profession].title
	button("filter",Rect2(379,y,224,26),title+"    ›",profession!="")
	label(Vector2(637,y+20),"Колесо   ·   Прокрутка           ЛКМ   ·   Выбрать жителя",16,MUTED)
	label(Vector2(1330,y+20),"%d – %d  /  %d" % [roster_start+1,mini(roster_start+PAGE,people.size()),people.size()],17,ICE,true)
	pager(571,75,roster_start,people.size(),13)
	for slot in mini(people.size(),PAGE):
		var person: Resident = people[roster_start+slot]
		var x := 60+slot*266
		button("pick_"+str(person.uid),Rect2(x,564,256,84),"",person==selected)
		person.profession.art.portrait(self,person.look,Vector2(x+46,606),61)
		label(Vector2(x+89,587),person.full_name,16,GOLD)
		label(Vector2(x+89,607),person.profession.title+" · "+world.ranks[person.mastery].title,13,PALE)
		label(Vector2(x+89,626),person.task,14,PALE)
		meter(Vector2(x+89,633),151,7,person.energy,person.max_energy,ICE)

func meter(p: Vector2, width: float, height: float, value: int, limit: int, tint: Color):
	draw_rect(Rect2(p,Vector2(width,height)),Color("284862"))
	draw_rect(Rect2(p,Vector2(width*value/limit,height)),tint)
	for i in range(1,10):
		var tick := p+Vector2(width*i/10,0)
		draw_line(tick,tick+Vector2(0,height),INK,1)

func job_title() -> String:
	return selected.profession.title+"   ·   "+world.ranks[selected.mastery].title+" ранг"

func worker_panel():
	var p := selected
	p.profession.art.portrait(self,p.look,Vector2(471,735),91)
	label(Vector2(540,693),p.full_name,22,GOLD)
	label(Vector2(540,719),job_title(),17)
	label(Vector2(540,746),"Силы",16)
	meter(Vector2(596,733),122,13,p.energy,p.max_energy,ICE)
	label(Vector2(732,746),"%d / %d" % [p.energy,p.max_energy],16)
	label(Vector2(540,779),p.task,18,ICE)
	button("detail",Rect2(875,695,250,51),"Подробнее",true)
	button("lord_button",Rect2(1148,695,260,51),"К лорду   ·   Tab")
	label(Vector2(1140,779),"Осмотр жителя не расходует ход",16,MUTED,true)

func dossier():
	var p := selected
	panel(Rect2(564,63,854,583))
	label(Vector2(991,108),p.full_name,30,GOLD,true)
	label(Vector2(991,137),job_title(),18,PALE,true)
	button("close",Rect2(1357,81,39,37),"×")
	for rect in [Rect2(587,155,205,407),Rect2(800,155,250,407),Rect2(1058,155,336,407)]:
		draw_rect(rect,Color("06182d"))
		draw_rect(rect,FRAME,false,1)
	oval(Vector2(686,434),Vector2(76,15),Color("214852"))
	p.profession.art.figure(self,p.look,Vector2(680,436),258)
	label(Vector2(689,480),("Женщина" if p.female else "Мужчина")+" · "+p.age_text(),17,GOLD,true)
	label(Vector2(689,515),p.equipment.clothes,16,PALE,true)
	label(Vector2(689,539),p.equipment.bag,16,PALE,true)
	label(Vector2(819,191),"Характеристики",22,GOLD)
	for i in p.stats.size():
		var y := 234+41*i
		label(Vector2(819,y),p.STATS[i],18)
		label(Vector2(1017,y),str(p.stats[i]),20,ICE,true)
	label(Vector2(1076,191),"Состояние",22,GOLD)
	label(Vector2(1076,221),"Здоровье",17)
	label(Vector2(1270,221),"%d / %d" % [p.hp,p.max_hp],17)
	meter(Vector2(1076,231),292,11,p.hp,p.max_hp,Color("93de63"))
	label(Vector2(1076,270),"Физические силы",17)
	label(Vector2(1270,270),"%d / %d" % [p.energy,p.max_energy],17)
	meter(Vector2(1076,281),292,11,p.energy,p.max_energy,ICE)
	label(Vector2(1076,322),p.task,18,ICE)
	label(Vector2(1076,352),"%s    ·    Прочность   %d / %d" % [p.equipment.tool,p.equipment.durability,p.profession.durability],16)
	discoveries(391,"Особенности",p.features)
	discoveries(482,"Характер",p.traits)
	button("find",Rect2(682,579,274,46),"Найти на карте",true)
	button("close_card",Rect2(975,579,314,46),"К итогам призыва" if results else "Назад   ·   Esc")

func discoveries(y: int, title: String, entries: Array[Dictionary]):
	draw_line(Vector2(1076,y-25),Vector2(1374,y-25),FRAME)
	label(Vector2(1076,y),title,20,GOLD)
	draw_multiline_string(ThemeDB.fallback_font,Vector2(1076,y+25),selected.revealed(entries),HORIZONTAL_ALIGNMENT_LEFT,299,16,3,PALE)

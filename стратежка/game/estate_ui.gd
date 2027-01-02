extends "res://game/day_ui.gd"

const PAGES := {"overview":"Владение","people":"Жители","mine":"Добыча","works":"Стройка","army":"Гарнизон","defense":"Оборона  End","neighbors":"Соседи"}
const PER_LIST := 7
var estate = world.estate
var estate_page := ""
var estate_profession := ""
var estate_note := ""
var estate_hover := ""
var plan_id := ""
var plan_cells := []
var move_from := Vector2i.MAX
var mine_cell := Vector2i.MAX
var picked := []
var list_start := 0
var project_page := 0
var old_zoom := 1
var old_grid := false
var drawing := false

func open_estate(tab := "overview"):
	if not world.summoned:
		say("Сначала призовите первых жителей")
		return
	picked = members.map(func(p): return p.uid)
	estate_page = tab
	estate_profession = ""
	estate_note = ""
	list_start = 0
	buttons.clear()

func team(army := false) -> Array:
	return world.residents.filter(func(p): return p.uid in picked and p.military()==army)

func pinned_hud() -> bool:
	return estate_page=="" and plan_id=="" and super()

func estate_input(event) -> bool:
	if modal or arrival>=0 or shop_open or bag_open or desk!="" or zone_open or overlay!="" or object_open or context.has_area():
		return false
	var key: int = event.physical_keycode if event is InputEventKey and event.pressed and not event.echo else 0
	if estate_page=="" and plan_id=="":
		if key==KEY_HOME and not rolling and not results and not details and until_dawn==0:
			open_estate()
			return true
		return false
	if key in [KEY_ESCAPE,KEY_HOME] or (event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT):
		if plan_id!="":
			end_plan()
		else:
			estate_page = ""
			buttons.clear()
		return true
	if key==KEY_ENTER and plan_id=="wall" and move_from==Vector2i.MAX:
		commit_plan()
	if key==KEY_BACKSPACE and not plan_cells.is_empty():
		plan_cells.pop_back()
	if event is InputEventMouse:
		pointer = event.position
	if event is InputEventMouseMotion and plan_id!="":
		if dragging:
			focus = (focus-event.relative/field.scale).clamp(-TILE*64,TILE*64)
		elif drawing and pointer.y>72 and pointer.y<729:
			trace(cursor_cell())
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_MIDDLE and plan_id!="":
			dragging = event.pressed
		if event.button_index==MOUSE_BUTTON_LEFT:
			drawing = false
			if event.pressed:
				for id in buttons:
					if buttons[id].has_point(pointer):
						estate_action(id)
						return true
				if plan_id!="" and pointer.y>72 and pointer.y<729:
					if plan_id=="wall" and move_from==Vector2i.MAX:
						drawing = true
						trace(cursor_cell())
					else:
						plan_cells = [cursor_cell()]
						commit_plan()
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var d := 1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1
			if plan_id!="":
				zoom = clampi(zoom-d,0,2)
			else:
				page_by(d)
	return true

func page_by(d: int):
	var n := list_entries().size()
	list_start = clampi(list_start+d*PER_LIST,0,maxi(0,n-PER_LIST))
	buttons.clear()

func list_entries() -> Array:
	match estate_page:
		"people","army": return world.residents.filter(func(p): return p.military()==(estate_page=="army") and (estate_profession=="" or p.profession.id==estate_profession))
		"mine": return estate.s.deposits.keys().filter(func(c): return world.scout.known.has(c))
		"works": return estate.s.sites.keys()
	return []

func estate_action(id: String):
	estate_note = ""
	buttons.clear()
	var error := ""
	if id=="jobs":
		call("open_professions")
		return
	if id in PAGES:
		estate_profession = ""
		estate_page = id
		list_start = 0
		return
	if id.begins_with("pick:"):
		var uid := id.get_slice(":",1).to_int()
		if uid in picked:
			picked.erase(uid)
		else:
			picked.append(uid)
		return
	if id.begins_with("rock:"):
		mine_cell = list_entries()[id.get_slice(":",1).to_int()]
		return
	if id.begins_with("build:"):
		start_plan(id.get_slice(":",1))
		return
	if id.begins_with("move:"):
		var source: Vector2i = list_entries()[id.get_slice(":",1).to_int()]
		start_plan(estate.s.sites[source].id,source)
		return
	match id:
		"projects_prev","projects_next":
			project_page += -1 if id=="projects_prev" else 1
			return
		"close":
			estate_page = ""
			return
		"prior","next":
			page_by(-1 if id=="prior" else 1)
			return
		"clear":
			picked.clear()
			return
		"call":
			estate_page = ""
			call("first_summon")
			return
		"improve": error = estate.improve_portal(world)
		"upgrade": error = estate.upgrade(world)
		"deposit": error = estate.deposit(world)
		"well_plan","wall_plan": error = estate.study(world,id)
		"builder","farmer":
			error = estate.train(world,team()[0],id) if team().size()==1 else "Отметьте одного жителя"
		"workers":
			var builders := team().filter(func(p): return p.profession.id=="builder")
			if builders.is_empty():
				builders = world.residents.filter(func(p): return p.profession.id=="builder" and p.cargo==0 and not p.life.load)
			picked = builders.map(func(p): return p.uid)
			if picked.is_empty():
				error = "Нет свободных от груза строителей. Обучите жителя по книге."
			else:
				error = world.Duties.assign(world,team(),"construct")
		"mine_now":
			if team().is_empty() or not estate.s.deposits.has(mine_cell):
				return
			estate_page = ""
			choose(team())
			work_mode = "mine"
			inspect_zone(mine_cell)
			return
		"hire": error = estate.hire(world)
		"guard","escort","assault":
			error = world.army.command(world,team(true),id,"free",Vector2i.MAX,fight.focus().uid)
		"armour":
			error = estate.equip(world,team(true)[0]) if team(true).size()==1 else "Выберите одного бойца"
		"template":
			estate.s.template = not estate.s.template
			for p in estate.troops(world):
				if estate.s.template and not p.life.armour:
					estate.equip(world,p)
		"well_water":
			estate_note = stores.consume(world,"water")
			return
		"plan_ok":
			commit_plan()
			return
		"plan_back":
			end_plan()
			return
		"undo":
			plan_cells.pop_back()
			return
		"all_army":
			picked = list_entries().map(func(p): return p.uid)
			return
		"on_map":
			var chosen := team(estate_page=="army")
			if not chosen.is_empty():
				estate_page = ""
				choose(chosen)
			return
	estate_note = error if error!="" else "Готово  ·  "+{
		"improve":"портал улучшен","upgrade":"железный ранг! Изучите чертёж стены в разделе «Стройка»",
		"deposit":"материалы переданы","builder":"строитель обучен","farmer":"фермер обучен",
		"workers":"строители получили приказ. Закройте окно и продолжите ходы.",
		"hire":"мечник принят в гарнизон",
		"guard":"бойцы охраняют позицию","escort":"бойцы сопровождают лорда","assault":"цель указана",
		"well_plan":"чертёж колодца изучен","wall_plan":"чертёж частокола изучен",
		"template":"правило выдачи изменено","armour":"снаряжение изменено"
	}.get(id,"решение принято")
	if error=="" and id in ["workers","guard","escort","assault"]:
		call("return_to_lord")

func start_plan(id: String, source := Vector2i.MAX):
	call("cancel")
	call("return_to_lord")
	estate_page = ""
	plan_id = id
	plan_cells.clear()
	move_from = source
	drawing = false
	old_zoom = zoom
	old_grid = grid
	territory = true
	focus = iso(world.plot_center()) if source==Vector2i.MAX else iso(source)
	grid = true
	zoom = 0
	buttons.clear()

func end_plan():
	plan_id = ""
	plan_cells.clear()
	grid = old_grid
	zoom = old_zoom
	dragging = false
	drawing = false
	territory = false
	estate_page = "works"
	estate_note = ""
	buttons.clear()

func trace(cell: Vector2i):
	if not world.plot.has_point(cell):
		return
	var last: Vector2i = plan_cells.back() if not plan_cells.is_empty() else cell
	if plan_cells.is_empty():
		plan_cells.append(cell)
	while last!=cell:
		var step := cell-last
		if absi(step.x)>=absi(step.y):
			last.x += signi(step.x)
		else:
			last.y += signi(step.y)
		if last not in plan_cells:
			plan_cells.append(last)
	estate_note = ""

func commit_plan():
	var error: String = estate.build(world,plan_id,plan_cells) if move_from==Vector2i.MAX else estate.relocate(world,move_from,plan_cells[0])
	if error!="":
		estate_note = error
		return
	var moved := move_from!=Vector2i.MAX
	end_plan()
	estate_note = "Постройка перенесена" if moved else "Материалы списаны. Нажмите «Назначить строителей», если на стройке пока никого нет."

func draw_sites(c):
	var sites: Dictionary = estate.s.sites
	var anchors := sites.keys()
	anchors.sort_custom(func(a,b): return a.x+a.y<b.x+b.y)
	for cell in anchors:
		var site: Dictionary = sites[cell]
		var spec: Dictionary = estate.projects[site.id]
		var pos := iso(cell)
		if site.done:
			if site.id=="wall":
				var links := []
				for dir in [Vector2i.UP,Vector2i.LEFT,Vector2i.DOWN,Vector2i.RIGHT]:
					var adjacent: Dictionary = sites.get(cell+dir,{})
					if adjacent.get("id","")=="wall" and adjacent.done:
						links.append(iso(dir)*0.5)
				spec.sprite.palisade(c,pos,links)
			else:
				spec.sprite.paint(c,pos,world.cycle.night)
		else:
			c.diamond(pos,TILE*(2*spec.radius+1),Color("855438c9"),GOLD,2)
			for i in [-1,1]:
				c.draw_line(pos+Vector2(18*i,0),pos+Vector2(18*i,-28),Color("5a3829"),6)
			c.draw_line(pos+Vector2(-20,-26),pos+Vector2(20,-26),Color("ffba6f"),5)
			c.draw_rect(Rect2(pos-Vector2(21,40),Vector2(42,8)),INK)
			c.draw_rect(Rect2(pos-Vector2(19,38),Vector2(38.0*site.progress/spec.work,4)),GOLD)
			if site.id!="wall":
				c.label(pos-Vector2(0,49),spec.title,15,PALE,true,true)
	if plan_id!="":
		for cell in plan_cells:
			c.diamond(iso(cell),TILE,Color("65e9ff99"),ICE,2)
		var cursor := cursor_cell()
		var valid: bool = estate.validate(world,plan_id,[cursor],move_from!=Vector2i.MAX)==""
		var hue := ICE if valid else RED
		c.diamond(iso(cursor),TILE*estate.area(plan_id,cursor).size.x,Color(hue,0.5),hue,3)

func _draw():
	if estate_page=="" and plan_id=="":
		super()
		return
	buttons.clear()
	if plan_id!="":
		plan_ui()
		return
	draw_rect(Rect2(Vector2.ZERO,SIZE),Color("031224a0"))
	panel(Rect2(67,51,1306,706))
	label(Vector2(111,107),"Первая война",30,GOLD)
	label(Vector2(548,105),"%s ранг   ·   День %d   ·   %s" % [world.ranks[estate.s.rank].title,world.cycle.number(),world.cycle.stamp(world.cycle.minutes)],19,ICE)
	label(Vector2(1030,104),"Золото   %d" % stores.gold,18,GOLD)
	button("close",Rect2(1184,75,151,45),"Закрыть  Esc")
	for i in PAGES.size():
		var tab: String = PAGES.keys()[i]
		button(tab,Rect2(105+i*175,141,169,49),PAGES[tab],tab==estate_page)
	estate_hover = ""
	match estate_page:
		"overview": overview()
		"people","army": roster_page()
		"mine": mine_page()
		"works": works_page()
		"defense": call("defense_page")
		"neighbors": call("neighbors_page")
	draw_line(Vector2(107,684),Vector2(1330,684),FRAME)
	var hint: String = {
		"overview":"Книга строителя встречается на новых залежах и у волка. Чертёж колодца продаётся в магазине B.",
		"people":"Отметьте жителей для работы. За едой они идут сами дважды в сутки. До колодца оставляйте фляги в доме.",
		"mine":"В «Жителях» отметьте работников, затем выберите залежь. За границей купол не защищает.",
		"works":"Место выбирается на карте. После закладки назначьте строителей. На очереди они работают сообща.",
		"army":"Отметьте бойцов и откройте «Оборона» для управления отрядом, экипировкой и наймом.",
		"neighbors":"Выберите жителя для обучения или отряд в гарнизоне. После приказа закройте окно и продолжайте ходы.",
		"defense":"Выберите бойцов в гарнизоне или ученика в «Жителях». End возвращает на карту."
	}[estate_page]
	label(Vector2(720,723),estate_hover if estate_hover!="" else estate_note if estate_note!="" else hint,17,GOLD if estate_note!="" else MUTED,true)

func overview():
	var s: Dictionary = estate.s
	panel(Rect2(104,208,605,456))
	label(Vector2(135,253),"Железный ранг" if s.rank=="wood" else "Условия выполнены   ·   50 × 50 м",23,GOLD)
	for i in estate.iron.size():
		var row: Dictionary = estate.iron.values()[i]
		var n: int = estate.value(world,row.id)
		var y: int = 298+i*37
		label(Vector2(136,y),row.title,17)
		var ok: bool = n>=row.need or s.rank=="iron"
		meter(Vector2(350,y-12),171,10,row.need if s.rank=="iron" else n,row.need,GOLD if ok else ICE)
		label(Vector2(552,y),"%d / %d" % [n,row.need] if s.rank=="wood" else str(n),17,GOLD if ok else MUTED)
	button("upgrade",Rect2(135,586,538,53),"Повысить ранг дома лорда" if s.rank=="wood" else "Железный ранг достигнут",true,s.rank=="wood")
	panel(Rect2(727,208,606,456))
	var r := world.rules
	label(Vector2(755,253),"Портал   ·   "+world.ranks[s.portal].title+" ранг",23,GOLD)
	var remaining_minutes := maxi(0,s.next-world.elapsed())
	label(Vector2(755,292),"Зарядов   %d / %d      ·      Пополнение через %d ч %02d мин" % [s.charges,estate.portal_max(world),floori(remaining_minutes/60.0),remaining_minutes%60],18)
	button("call",Rect2(755,313,252,52),"Призвать   ×%d" % world.summon_count(),true,world.summon_error()=="")
	button("improve",Rect2(1019,313,282,52),"Улучшить   %d дер.   %d кам." % [r.portal_upgrade_logs,r.portal_upgrade_stone],false,s.portal=="wood")
	var soldiers: int = estate.troops(world).size()
	label(Vector2(755,410),"Гражданские   %d / %d     ·     Бойцы   %d / %d" % [world.residents.size()-soldiers,estate.capacity(world,false),soldiers,estate.capacity(world,true)],18,ICE)
	label(Vector2(755,447),"Жильё   %d мест     ·     Ягоды   %d / %d     ·     Вода   %s" % [estate.count("home")*r.home_beds,world.food.stock,r.house_capacity,"есть" if estate.count("well") else "фляги"],17)
	label(Vector2(755,485),"Хранилище   ·   древесина %d / %d" % [world.wood.stock,r.wood_capacity],17,GOLD)
	label(Vector2(755,521),"У лорда   ·   камень %d    руда %d    кристаллы %d" % [pack.count("stone"),pack.count("ore"),pack.count("magic")],17)
	button("deposit",Rect2(755,542,546,44),"Передать камень, руду и кристаллы в хранилище")
	button("well_water",Rect2(755,596,546,43),"Пить из колодца   ·   %d ОД" % r.consume_ap,false,estate.count("well")>0 and pack.linked(world) and stores.percent("water")<100)

func list_nav(n: int):
	button("prior",Rect2(115,605,82,45),"‹",false,list_start>0)
	button("next",Rect2(215,605,82,45),"›",false,list_start+PER_LIST<n)
	label(Vector2(322,635),"%d – %d   /   %d" % [mini(n,list_start+1),mini(n,list_start+PER_LIST),n],17,MUTED)

func roster_page():
	var army := estate_page=="army"
	var entries := list_entries()
	list_start = mini(list_start,maxi(0,entries.size()-1))
	button("jobs",Rect2(110,208,353,38),("Все профессии" if estate_profession=="" else world.professions[estate_profession].title)+"   ·   %d   ▾" % entries.size(),estate_profession!="")
	label(Vector2(493,237),"Занятие",17,GOLD)
	label(Vector2(690,237),"Жильё   ·   Быт   ·   Лояльность",16,GOLD)
	for i in mini(PER_LIST,entries.size()-list_start):
		var p = entries[i+list_start]
		var y: int = 253+i*48
		button("pick:"+str(p.uid),Rect2(110,y,830,44),"",p.uid in picked)
		p.profession.art.portrait(self,p.look,Vector2(139,y+21),28)
		label(Vector2(171,y+28),p.full_name,16)
		label(Vector2(347,y+28),"Герой" if p.unit.hero else p.profession.title,14 if p.profession.title.length()>14 else 16,GOLD if p.unit.hero else ICE)
		label(Vector2(493,y+28),p.task,16)
		var status := "Спит" if p.life.sleeping else "Жажда" if p.life.thirst else "Голод" if p.life.hunger else "Опасно" if not p.life.safe else "В норме"
		label(Vector2(688,y+28),"%s    ·    %s    ·    %d" % ["Дом" if p.life.housed else "Улица",status,p.loyalty],15,RED if status!="В норме" else MUTED)
	if entries.is_empty():
		label(Vector2(505,409),"Здесь пока никого нет",21,MUTED,true)
	list_nav(entries.size())
	button("clear",Rect2(498,605,181,45),"Снять отметки")
	button("on_map",Rect2(691,605,249,45),"На карту   ·   %d" % team(army).size(),false,not team(army).is_empty())
	panel(Rect2(956,211,377,452))
	if army:
		var r := world.rules
		var stock: int = estate.s.reserve
		label(Vector2(984,253),"Казарма   ·   %d / %d" % [stock,world.army.cap("sword")] if estate.count("barracks") else "Постройте казарму",21,GOLD)
		label(Vector2(984,284),"+%d ежедневно в %s" % [r.sword_daily*world.army.s.level,world.cycle.stamp(r.guard_daily_time)],16,MUTED)
		button("hire",Rect2(978,301,333,42),"Нанять мечника   ·   %d зол." % r.sword_price,true,stock>0 and stores.gold>=r.sword_price)
		button("all_army",Rect2(978,355,333,36),"Выбрать всех")
		for i in 3:
			button(["guard","escort","assault"][i],Rect2(978,401+i*43,333,37),["Охранять позицию","Следовать за лордом","Атаковать цель"][i],false,not team(true).is_empty())
		var single := team(true).size()==1
		button("armour",Rect2(978,537,333,43),"Снять броню" if single and team(true)[0].life.armour else "Выдать кожаную броню",false,single)
		button("template",Rect2(978,590,333,43),"Автовыдача   ·   "+("вкл." if estate.s.template else "выкл."),estate.s.template)
	else:
		label(Vector2(984,253),"Обучение по книге",22,GOLD)
		label(Vector2(984,290),"Прежняя профессия будет утрачена",16,RED)
		for i in 2:
			var id: String = ["builder","farmer"][i]
			var n: int = estate.supply_count(world,id+"_book")
			button(id,Rect2(979,317+i*60,330,49),world.professions[id].title+"   ·   книг %d" % n,false,n>0 and team().size()==1)
		label(Vector2(984,475),"Выбрано   ·   %d" % team().size(),18,ICE)
		button("mine",Rect2(979,511,330,51),"К залежам")
		button("works",Rect2(979,576,330,51),"К стройкам")

func mine_page():
	var cells := list_entries()
	label(Vector2(119,242),"Разведанные залежи",21,GOLD)
	label(Vector2(427,242),"Камень         Руда          Книга",17,ICE)
	for i in mini(PER_LIST,cells.size()-list_start):
		var cell: Vector2i = cells[i+list_start]
		var d: Dictionary = estate.s.deposits[cell]
		var y: int = 260+i*47
		button("rock:"+str(i+list_start),Rect2(111,y,682,42),"",cell==mine_cell)
		item_icon("stone",Vector2(144,y+22),0.92)
		label(Vector2(181,y+27),str(cell)+"   ·   "+("Владение" if world.plot.has_point(cell) else "За границей"),16)
		label(Vector2(446,y+27),str(d.stone),17,PALE)
		label(Vector2(556,y+27),str(d.ore),17,GOLD)
		label(Vector2(639,y+27),"%d%%" % estate.book_chance(world) if d.new else "Проверено",16,ICE if d.new else MUTED)
	list_nav(cells.size())
	panel(Rect2(815,215,513,437))
	label(Vector2(846,263),"Камень и железная руда",23,GOLD)
	label(Vector2(846,314),"Работников выбрано   ·   %d" % team().size(),18,ICE)
	label(Vector2(846,354),"Книга строителя может выпасть один раз",17)
	label(Vector2(846,380),"при первой добыче на каждой залежи.",17)
	label(Vector2(846,417),"Найденная книга поступит в дом лорда.",17,MUTED)
	label(Vector2(846,454),"ПКМ по валуну на карте — добыть лично.",17,MUTED)
	button("people",Rect2(844,493,455,53),"Выбрать работников")
	button("mine_now",Rect2(844,560,455,55),"Настроить зону добычи",true,mine_cell in cells and not team().is_empty())

func works_page():
	var s: Dictionary = estate.s
	label(Vector2(119,242),"Проект",19,GOLD)
	label(Vector2(351,242),"Дерево       Камень      Работа",16,ICE)
	var start := project_page*PER_LIST
	var projects: Array = estate.projects.keys().slice(start,start+PER_LIST)
	button("projects_prev",Rect2(228,211,42,33),"‹",false,start>0)
	button("projects_next",Rect2(297,211,42,33),"›",false,start+PER_LIST<estate.projects.size())
	label(Vector2(283,234),str(project_page+1),16,PALE,true)
	for i in projects.size():
		var id: String = projects[i]
		var spec: Dictionary = estate.projects[id]
		var y: int = 252+i*41
		var error: String = estate.requirement(world,id)
		button("build:"+id,Rect2(110,y,596,38),"",false,error=="")
		label(Vector2(133,y+25),spec.title,15,PALE if error=="" else MUTED)
		for j in 3:
			var n: int = spec.work if j==2 else estate.cost(world,id,["logs","stone"][j])
			label(Vector2(381+j*98,y+25),str(n),17,GOLD,true)
		label(Vector2(650,y+25),"+" if error=="" else "Закр.",16,ICE if error=="" else RED,true)
	for i in 2:
		var plan: String = ["well_plan","wall_plan"][i]
		var known: bool = plan in s.plans
		button(plan,Rect2(110+303*i,544,292,47),("Изучен" if known else "Изучить")+"   ·   "+("Колодец" if i==0 else "Частокол"),false,not known and estate.supply_count(world,plan)>0)
	var working: int = world.residents.filter(func(p): return p.order=="construct").size()
	button("workers",Rect2(110,602,596,50),"Назначить строителей   ·   на стройке %d" % working,true)
	label(Vector2(746,239),"Очередь и здания",20,GOLD)
	label(Vector2(1011,239),"Дер. %d     Кам. %d" % [world.wood.stock,s.stock.stone],17,ICE)
	var cells := list_entries()
	for i in mini(PER_LIST,cells.size()-list_start):
		var cell: Vector2i = cells[i+list_start]
		var site: Dictionary = s.sites[cell]
		var spec: Dictionary = estate.projects[site.id]
		var y: int = 259+i*46
		label(Vector2(748,y+27),spec.title+"  "+str(cell),13 if spec.title.length()>14 else 16)
		label(Vector2(981,y+27),"ОЗ %d" % site.hp if site.done else "%d / %d" % [site.progress,spec.work],16,GOLD if site.done else ICE)
		button("move:"+str(i+list_start),Rect2(1127,y,193,39),"Перенести")
	if cells.is_empty():
		label(Vector2(1020,393),"Выберите проект слева",19,MUTED,true)
	button("prior",Rect2(742,602,137,47),"‹",false,list_start>0)
	button("next",Rect2(1181,602,137,47),"›",false,list_start+PER_LIST<cells.size())
	label(Vector2(1030,634),"На карте   ·   %d" % cells.size(),17,ICE,true)
	if pointer.x>=110 and pointer.x<706:
		for id in projects:
			var i: int = projects.find(id)
			if Rect2(110,252+i*41,596,38).has_point(pointer):
				var reason: String = estate.requirement(world,id)
				if reason!="":
					estate_hover = reason
				else:
					var capacity := 0.0
					for worker in world.residents:
						if worker.profession.id=="builder":
							var actions := floori(float(worker.budget())/world.rules.building_ap)
							capacity += actions*maxi(1,roundi(world.rules.building_points*worker.performance()))
					estate_hover = "Около %d ходов всеми строителями без пути и отдыха" % ceili(estate.projects[id].work/capacity) if capacity>0 else "Сначала обучите строителя по книге"
					if id=="quarry":
						estate_hover += "   ·   +%d камня в хранилище за смену (%d мин)" % [world.rules.quarry_stone,world.rules.realm_shift]

func plan_ui():
	panel(Rect2(100,10,1240,61))
	var wall := plan_id=="wall" and move_from==Vector2i.MAX
	label(Vector2(132,49),estate.projects[plan_id].title,22,GOLD)
	label(Vector2(373,48),"Средняя кнопка   ·   камера      Колесо   ·   масштаб      ПКМ   ·   отмена",17,PALE)
	button("plan_back",Rect2(1150,18,164,45),"Отмена  Esc")
	panel(Rect2(100,732,1240,68))
	var hint := "Выберите свободное место внутри участка" if move_from==Vector2i.MAX else "Выберите новое место  ·  перенос бесплатный"
	if wall:
		hint = "ЛКМ рисует стену   ·   секций %d   ·   древесина %d" % [plan_cells.size(),estate.cost(world,"wall","logs",plan_cells.size())]
		button("undo",Rect2(837,745,196,43),"Убрать секцию",false,not plan_cells.is_empty())
		button("plan_ok",Rect2(1045,745,267,43),"Заложить стену   ↵",true,not plan_cells.is_empty())
	label(Vector2(132,773),estate_note if estate_note!="" else hint,18,RED if estate_note!="" else ICE)

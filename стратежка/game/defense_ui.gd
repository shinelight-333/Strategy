extends "res://game/estate_ui.gd"

const SECTIONS := {"hire":"Казарма","command":"Отряды","forge":"Снаряжение","fallen":"Раненые","walls":"Укрепления","scout":"Разведка"}
var section := "hire"
var formation := "line"
var unit_id := "archer"
var item_slot := "main"
var selected_body := 0
var choosing_trophies := false
var choice := Vector2i.MAX
var fort := Vector2i.MAX
var target_id := 0
var enemy_id := "wolf"
var barrack = world.army
var frontier = world.front
var defense_start := 0

func estate_input(event) -> bool:
	if event is InputEventKey and event.pressed and not event.echo and not modal and not rolling and not results and not details and arrival<0 and not shop_open and not bag_open and desk=="" and not zone_open and overlay=="" and not object_open and not context.has_area() and plan_id=="" and until_dawn==0:
		if event.physical_keycode==KEY_END:
			if estate_page=="defense":
				estate_page = ""
				buttons.clear()
			else:
				open_estate("defense")
			return true
		if event.ctrl_pressed and estate_page=="" and selected:
			var orders := {KEY_F:"escort",KEY_H:"guard",KEY_G:"border",KEY_A:"assault",KEY_R:"protect"}
			if orders.has(event.physical_keycode):
				var requested: String = orders[event.physical_keycode]
				var msg: String = barrack.command(world,members,requested,formation,Vector2i.MAX,fight.focus().uid)
				say(msg if msg!="" else barrack.ORDERS[requested])
				return true
	if estate_page=="defense" and event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		defense_start = maxi(0,defense_start+(1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1))
		return true
	return super(event)

func main_fighter():
	return team(true).front() if not team(true).is_empty() else null

func defense_action(id: String) -> String:
	var p = main_fighter()
	var people := team()
	var fighters := team(true)
	var key := id.get_slice(":",1)
	var available: Array = frontier.s.dens.keys().filter(func(c): return world.scout.known.has(c))
	match id.get_slice(":",0):
		"tab":
			choosing_trophies = false
			section = key
			defense_start = 0
		"unit": unit_id = key
		"form": formation = key
		"slot": item_slot = key
		"casualty": selected_body = int(key)
		"location": choice = available[int(key)]
		"post": fort = wall_list()[int(key)]
		"enemy":
			target_id = int(key)
			fight.focus_id = target_id
		"inspect": enemy_id = key
		"hire": return barrack.hire(world,unit_id)
		"upgrade": return barrack.upgrade(world)
		"arrows": return barrack.arrows(world)
		"scroll": return barrack.hire(world,unit_id,"unit_scroll")
		"hero": return barrack.hire(world,"captain","hero_scroll")
		"promote": return barrack.promote(world,p)
		"smith","medic": return estate.train(world,people.front() if people.size()==1 else null,id)
		"enlist","militia":
			if people.size()!=1:
				return "Отметьте одного жителя на вкладке «Жители»"
			return barrack.enlist(world,people[0],"militia" if id=="militia" else unit_id)
		"release": return barrack.enlist(world,p,"release")
		"collect_at":
			if int(key)>=fight.bodies.size():
				return "Тело исчезло"
			var result: String = barrack.command(world,fighters,"trophy",formation,fight.bodies[int(key)].cell)
			if result=="":
				choosing_trophies = false
				defense_start = 0
			return result
		"order":
			choosing_trophies = key=="trophy" and not choosing_trophies
			defense_start = 0
			if key=="trophy":
				return ""
			var target: Vector2i = choice if key=="raid" else Vector2i.MAX
			return barrack.command(world,fighters,key,formation,target,target_id)
		"collector":
			if not p:
				return "Выберите бойца в гарнизоне"
			p.unit.collect = not p.unit.collect
		"forge","enchant": return barrack.forge(world,p,item_slot,id=="enchant")
		"template":
			if p:
				var slots := []
				for slot in p.unit.gear:
					if p.unit.gear[slot].bonus:
						slots.append(slot)
				barrack.s.templates[p.profession.id] = slots
		"raise": return barrack.restore(world,selected_body)
		"loot": return barrack.salvage(world,selected_body,p)
		"carry": return barrack.command(world,fighters,"rescue",formation,Vector2i.MAX,selected_body)
		"heal":
			var row: Dictionary = barrack.s.fallen.get(selected_body,{})
			if row.is_empty() or row.dead or row.stable:
				return "Выберите тяжелораненого"
			for medic in world.residents:
				if medic.profession.id=="medic" and not medic.cargo and not medic.life.load and medic.cell.distance_to(world.lord.cell)<=world.rules.horn_range:
					return barrack.command_medic(world,medic,row)
			return "Нужен лекарь в пределах рога"
		"repair": return frontier.repair(world,fort)
		"upgrade_wall": return barrack.improve_wall(world,fort)
		"place": return barrack.station(world,p,fort)
		"open": return barrack.open_chest(world)
		"clear": return frontier.clear_den(world,choice,world.lord)
		"show":
			estate_page = ""
			call("return_to_lord")
			territory = true
			focus = iso(choice)
			lock_camera = true
		"prev": defense_start = maxi(0,defense_start-6)
		"next": defense_start += 6
		"all": picked = estate.troops(world).map(func(a): return a.uid)
	return ""

func estate_action(id: String):
	if not id.begins_with("war/"):
		super(id)
		return
	buttons.clear()
	estate_note = defense_action(id.trim_prefix("war/"))

func war_btn(id: String,x: int,y: int,width: int,title: String,highlight := false,enabled := true):
	button("war/"+id,Rect2(x,y,width,40),title,highlight,enabled)

func war_info(x: int,y: int,title: String,hue := PALE):
	label(Vector2(x,y),title,17,hue)

func wall_list() -> Array:
	var result := [world.placed.house]
	for cell in estate.s.sites:
		var site: Dictionary = estate.s.sites[cell]
		if site.id in ["wall","gate"] and site.done:
			result.append(cell)
	return result

func defense_page():
	var i := 0
	for tab in SECTIONS:
		war_btn("tab:"+tab,105+i*205,203,198,SECTIONS[tab],section==tab)
		i += 1
	panel(Rect2(105,257,642,406))
	panel(Rect2(760,257,568,406))
	var p = main_fighter()
	var r := world.rules
	var s: Dictionary = barrack.s
	var f: Dictionary = frontier.s
	match section:
		"hire":
			war_info(138,289,"Войска",GOLD)
			war_info(335,289,"Запас",GOLD)
			war_info(458,289,"Пополнение",GOLD)
			war_info(652,289,"Цена",GOLD)
			var n := 0
			for spec in barrack.types.values():
				if spec.id=="militia":
					continue
				var y := 302+43*n
				var opened: bool = barrack.available(spec.id)
				war_btn("unit:"+spec.id,120,y,608,"",unit_id==spec.id)
				war_info(137,y+26,spec.title,PALE if opened else MUTED)
				war_info(335,y+26,"%d / %d" % [barrack.stock(world,spec.id),barrack.cap(spec.id)] if opened else "Закрыто",ICE if opened else MUTED)
				war_info(458,y+26,"+%d   %s" % [spec.daily*s.level,world.cycle.stamp(spec.time)])
				war_info(662,y+26,str(spec.price),GOLD)
				n += 1
			var job: Dictionary = barrack.types[unit_id]
			war_info(783,292,"%s   ·   дальность %d   ·   %d ОД" % [job.title,job.reach,job.ap],GOLD)
			war_btn("hire",780,308,252,"Нанять   ·   %d зол." % job.price,true,barrack.stock(world,unit_id)>0)
			war_btn("upgrade",1041,308,267,"Казарма II   ·   %d + %d" % [r.barracks_logs,r.barracks_stone],false,s.level==1 and estate.count("barracks")>0)
			war_info(783,379,"Жителей отмечено  %d    ·    Военных книг  %d" % [team().size(),estate.supply_count(world,"war_book")])
			war_btn("enlist",780,394,252,"Обучить по книге")
			war_btn("militia",1041,394,267,"Фермера в ополчение")
			war_btn("release",780,442,252,"Распустить ополченца")
			war_btn("scroll",1041,442,267,"Свиток войск  ×%d" % estate.supply_count(world,"unit_scroll"))
			war_info(783,513,"Специалисты   ·   книги в магазине B",ICE)
			war_btn("medic",780,526,252,"Обучить лекаря")
			war_btn("smith",1041,526,267,"Обучить кузнеца")
			war_btn("hero",780,592,528,"Призвать героя   ·   свитков %d" % estate.supply_count(world,"hero_scroll"))
		"command":
			war_info(125,292,"Бойцов отмечено  %d   ·   выбор в гарнизоне" % team(true).size(),GOLD)
			war_btn("all",568,268,158,"Выбрать всех")
			i = 0
			for k in barrack.FORMS:
				war_btn("form:"+k,123+i*203,318,195,barrack.FORMS[k],formation==k)
				i += 1
			i = 0
			for order in barrack.ORDERS:
				if order in ["rescue","siege"]:
					continue
				war_btn("order:"+order,123+i%2*305,378+floori(i/2.0)*50,298,barrack.ORDERS[order],p!=null and p.order==order)
				i += 1
			war_btn("collector",123,600,298,"Сборщик   ·   "+("да" if p and p.unit.collect else "нет"),false,p!=null)
			war_btn("promote",428,600,298,"Сделать героем",false,p!=null)
			if choosing_trophies:
				war_info(784,291,"Центр сбора   ·   радиус %d кл." % r.den_radius,GOLD)
				var known := []
				for j in fight.bodies.size():
					if world.scout.known.has(fight.bodies[j].cell):
						known.append(j)
				for j in listing(known.size()):
					var body: Dictionary = fight.bodies[known[j]]
					var title: String = frontier.beasts[body.get("id","wolf")].title
					war_btn("collect_at:"+str(known[j]),780,313+(j-defense_start)*46,529,"%s    %s   ·   ещё %d мин" % [title,body.cell,body.expires-world.elapsed()])
				if known.is_empty():
					war_info(784,352,"На изученной территории нет тел.",MUTED)
				page_controls(known.size(),780)
				return
			war_info(784,291,"Цели в поле зрения   ·   %d" % fight.visible.size(),GOLD)
			if not fight.visible.any(func(e): return e.uid==target_id) and fight.seen:
				target_id = fight.focus().uid
			for j in listing(fight.visible.size()):
				var a = fight.visible[j]
				war_btn("enemy:"+str(a.uid),780,313+(j-defense_start)*46,529,"%s    %s    ·    %d ОЗ" % [a.full_name,a.cell,a.hp],target_id==a.uid)
			if not fight.seen:
				war_info(784,352,"Врагов поблизости нет.",MUTED)
				war_info(784,399,"Выберите логово в разделе «Разведка».")
				war_info(784,435,"Для дальнего похода включите командира.")
				war_info(784,481,"Ctrl + F   За лордом      Ctrl + G   К границе",ICE)
				war_info(784,515,"Ctrl + A   Атака             Ctrl + H   На позиции",ICE)
			page_controls(fight.visible.size(),780)
		"forge":
			war_info(126,292,"Боец   ·   "+(p.full_name if p else "Выберите бойца в гарнизоне"),GOLD)
			if p:
				if not p.unit.gear.has(item_slot):
					item_slot = "main"
				i = 0
				for slot in p.unit.gear:
					var item: Dictionary = p.unit.gear[slot]
					war_btn("slot:"+slot,123+i%2*305,316+floori(i/2.0)*49,298,"%s   +%d   ·   %d%%" % [pack.SLOTS[slot],item.bonus,item.durability],slot==item_slot)
					i += 1
				war_info(126,637,"Дух %d   ·   Опыт %d   ·   Победы %d   ·   Стрелы %d" % [p.unit.morale,p.unit.xp,p.unit.deeds,p.unit.arrows],ICE)
			war_info(780,292,"Мастерская   ·   дерево %d   ·   руда %d" % [world.wood.stock,estate.s.stock.ore],GOLD)
			war_btn("forge",780,314,530,"Улучшить   ·   %d дерева и %d руды" % [r.gear_logs,r.gear_ore],true,p!=null)
			war_btn("enchant",780,365,530,"Зачаровать   ·   %d крист." % r.enchant_magic,false,p!=null)
			war_btn("template",780,416,530,"Запомнить улучшения для новых бойцов",false,p!=null)
			if p and p.unit.gear.has(item_slot):
				war_info(782,483,"%s   ·   %s +%d" % [pack.SLOTS[item_slot],barrack.gear[item_slot].effect,p.unit.gear[item_slot].bonus],GOLD)
			war_info(782,511,"Кузнец чинит вещи бойцов во владении.",MUTED)
			war_info(782,542,"На складе стрел   ·   %d" % s.arrows,ICE)
			war_btn("arrows",780,569,530,"Сделать %d стрел   ·   %d дерева" % [r.arrow_batch,r.arrow_logs],true)
		"fallen":
			war_info(126,292,"Потери   ·   %d" % s.fallen.size(),GOLD)
			if not s.fallen.has(selected_body) and s.fallen:
				selected_body = s.fallen.keys()[0]
			for j in listing(s.fallen.size()):
				var a: Dictionary = s.fallen.values()[j]
				var state := "В доме" if a.home else "В пути" if a.carrier else "Погиб" if a.dead else "Стабилен" if a.stable else "Ранен"
				war_btn("casualty:"+str(a.uid),125,314+(j-defense_start)*46,598,"%s   ·   %s   ·   %s" % [a.full_name,state,a.cell],a.uid==selected_body)
			if not s.fallen:
				war_info(126,353,"Все в строю",ICE)
			page_controls(s.fallen.size(),124)
			var row: Dictionary = s.fallen.get(selected_body,{})
			war_info(785,292,"Помощь на поле боя",GOLD)
			if row:
				war_info(785,331,"Стабилен" if row.stable else "Осталось %d мин" % maxi(0,row.due-world.elapsed()),ICE)
			war_btn("heal",781,358,528,"Отправить лекаря",false,not row.is_empty())
			war_btn("carry",781,410,528,"Вынести силами отмеченного отряда",false,not row.is_empty())
			war_btn("loot",781,462,528,"Забрать броню или передать улучшение",false,not row.is_empty())
			war_btn("raise",781,514,528,"Воскресить   ·   %d зол." % barrack.cost(world,row) if row and row.dead else "Помочь рядом с лордом",true,not row.is_empty())
			war_info(785,611,"Для воскрешения нужны тело в доме и алтарь.",MUTED)
		"walls":
			var posts := wall_list()
			if fort not in posts:
				fort = posts.front()
			war_info(126,292,"Укрепления и ядро",GOLD)
			for j in listing(posts.size()):
				var pos: Vector2i = posts[j]
				var site: Dictionary = estate.s.sites.get(pos,{})
				var msg := "Дом лорда   ·   %d / %d" % [f.core,r.core_hp]
				if site:
					msg = "%s  %s    ·    ур. %d    ·    %d / %d" % [estate.projects[site.id].title,pos,site.get("level",1),site.hp,frontier.structure_max(world,site)]
				war_btn("post:"+str(j),124,313+(j-defense_start)*46,602,msg,fort==pos)
			page_controls(posts.size(),124)
			war_info(782,292,"Оборона   ·   очки достижений %d" % f.points,GOLD)
			war_info(782,328,raid_status(),RED if f.raid else ICE)
			war_btn("repair",780,351,530,"Ремонт   ·   %d дерева    %d ОД" % [r.repair_wood,r.building_ap],true)
			war_btn("upgrade_wall",780,402,530,"Усилить стену   ·   %d камня" % r.wall_price)
			war_btn("place",780,453,530,"Поставить стрелка на стену II")
			war_info(782,532,"При осаде ремонт вдвое медленнее.",MUTED)
			war_btn("open",780,584,530,"Открыть сундук    ×%d" % estate.supply_count(world,"chest_reward"))
		"scout":
			var dens: Array = f.dens.keys().filter(func(c): return world.scout.known.has(c))
			if choice not in dens:
				choice = dens.front() if dens else Vector2i.MAX
			war_info(125,290,"Разведано %d   ·   Ключ %s" % [dens.size(),f.key],GOLD)
			if not dens:
				war_info(125,355,"Разведайте дальний лес с лордом или отрядом.",MUTED)
				war_info(125,395,"Древний лес начинается у края карты.",ICE)
			for j in dens.size():
				var d: Dictionary = f.dens[dens[j]]
				var title: String = "Пещера" if d.cave else frontier.beasts[d.id].title
				var state := "Открыто" if not d.closed else "Закрыто на %d ч" % ceili((d.closed-world.elapsed())/60.0)
				war_btn("location:"+str(j),121,305+41*j,607,"%s   %s   ·   ур. %d   ·   %s" % [title,dens[j],d.level+1,state],dens[j]==choice)
			war_btn("show",121,611,175,"На карте",false,not dens.is_empty())
			war_btn("order:raid",303,611,198,"Послать отряд",false,not dens.is_empty())
			war_btn("clear",509,611,222,"Зачистить лично",false,not dens.is_empty())
			war_info(782,290,"Бестиарий    ·    открыто %d из %d" % [f.book.size(),frontier.beasts.size()],GOLD)
			i = 0
			for species in frontier.beasts.values():
				war_btn("inspect:"+species.id,777+i%3*179,306+floori(i/3.0)*44,175,species.title if f.book.has(species.id) else "?",enemy_id==species.id,f.book.has(species.id))
				i += 1
			if f.book.has(enemy_id):
				var y := 470
				for drop in fight.drops(world,false,{"id":enemy_id}).values():
					war_info(783,y,"%s    ·    %d%%   до %d" % [pack.catalog[drop.id].title,drop.chance,drop.maximum])
					y += 28
				war_info(783,640,"Днём   ·   обычный вид деревянного ранга",MUTED)
			else:
				war_info(782,490,"Список трофеев откроется после победы.",MUTED)

func listing(n: int):
	defense_start = clampi(defense_start,0,maxi(0,n-6))
	return range(defense_start,mini(defense_start+6,n))

func page_controls(n: int,x: int):
	if n>6:
		war_btn("prev",x,608,120,"‹",false,defense_start>0)
		war_info(x+145,634,"%d–%d / %d" % [defense_start+1,mini(n,defense_start+6),n])
		war_btn("next",x+320,608,120,"›",false,defense_start+6<n)

func raid_status() -> String:
	var s: Dictionary = frontier.s
	if s.raid:
		return "Волна %d / %d    ·    Врагов %d    ·    Ядро %d" % [s.raid.wave,s.raid.total,frontier.raiders().size(),s.core]
	if world.dome_end>0:
		return "Купол   ·   ещё %d ч" % ceili((world.dome_end-world.elapsed())/60.0)
	return s.report if s.report!="" else "Ждите вторжения ночью"

func _draw():
	super()
	if modal or estate_page!="" or plan_id!="" or world.lord.hp<=0 or call("inspecting") or dev or not world.summoned:
		return
	if frontier.s.raid or (threat_banner>0 and not fight.seen and frontier.s.report!=""):
		var y := top_edge()+60
		panel(Rect2(464,y,512,44))
		var status := raid_status()
		label(Vector2(704,y+29),status,fit_size(status,454,18),GOLD,true)
		key_icon("↘",Vector2(948,y+22),GOLD)

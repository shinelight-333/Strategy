extends RefCounted

const March = preload("res://game/march.gd")
const MODES := ["Обычный","Возрождение","Суровый"]
const REGIONS := ["Север","Запад","Юг","Восток","Северо-восток"]
const SITES := [Vector2i(-5,-49),Vector2i(-49,1),Vector2i(-6,49),Vector2i(49,2),Vector2i(46,-48)]
var trade := preload("res://game/embassy.gd").new()
var profiles: Dictionary
var guards := []
var s := {"towns":{},"capital":Vector2i.ZERO,"mode":0,"lives":0,"serial":0,"day":1,
	"berries":0,"production":0,"missions":{},"auto":{},"pairs":{},"victories":0,"xp":0}

func setup(w):
	profiles = w.table("lords")
	trade.goods = w.table("deals")
	s.lives = w.rules.realm_lives

func generate(w):
	if s.towns:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = (w.front.s.key+"/lords").hash()
	var roles := profiles.keys()
	var names: Array = w.names.values()
	s.day = w.cycle.number()
	for i in rng.randi_range(w.rules.realm_min,w.rules.realm_max):
		var at: Vector2i = SITES[i]+Vector2i(rng.randi_range(-2,2),rng.randi_range(-2,2))
		var cell := find_site(w,at)
		if cell==Vector2i.MAX:
			continue
		clear_site(w,cell)
		var role: String = roles.pop_at(rng.randi_range(0,roles.size()-1))
		var spec: Dictionary = profiles[role]
		var name: Dictionary = names.pop_at(rng.randi_range(0,names.size()-1))
		var gift: Dictionary = w.talents[rng.randi_range(0,w.talents.size()-1)]
		var stock := {}
		for row in trade.goods.values():
			stock[row.id] = row.stock
		var town := {"name":(name.male if i%2==0 else name.female)+" "+name.family,"role":role,
			"region":REGIONS[i],"cell":cell,"state":"free","contact":false,"trust":spec.attitude,
			"pact":0,"war":false,"ally":false,"aid":0,"gift":gift.id,"intruders":[],
			"core":w.rules.core_hp,"army":w.rules.realm_guards+spec.army,"deployed":false,
			"stock":stock,"gold":w.rules.initial_gold+spec.income,"people":w.rules.first_farmers,
			"policy":"tax","level":1,"wall":0,"shield":w.DAY*w.rules.shield_days,"last":""}
		for other in s.towns.values():
			s.pairs[pair_key(town,other)] = other.trust+town.trust
		s.towns[cell] = town

func pair_key(a,b) -> String:
	return str(mini(REGIONS.find(a.region),REGIONS.find(b.region)))+"-"+str(maxi(REGIONS.find(a.region),REGIONS.find(b.region)))

func find_site(w,at: Vector2i,portal := false) -> Vector2i:
	for d in range(10):
		for x in range(-d,d+1):
			for y in range(-d,d+1):
				var c := at+Vector2i(x,y)
				var rect: Rect2i = w.footprint("portal" if portal else "house",c).grow(1)
				if not w.MAP.encloses(rect) or (not portal and w.plot.intersects(rect)):
					continue
				if portal and (not w.plot.encloses(rect) or w.footprint("house",w.placed.house).intersects(rect)):
					continue
				var busy: bool = rect.has_point(w.lord.cell) or w.front.s.dens.keys().any(rect.has_point)
				for p in w.residents+w.front.enemies+guards+[w.battle.wolf]:
					busy = busy or rect.has_point(p.cell)
				for cells in [w.inventory.ground,w.wood.ground,w.food.ground,w.logistics.yards]:
					busy = busy or cells.keys().any(rect.has_point)
				if not busy:
					return c
	return Vector2i.MAX

func clear_site(w,cell: Vector2i,id := "house"):
	var area: Rect2i = w.footprint(id,cell)
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var c := Vector2i(x,y)
			for pool in [w.objects,w.wood.trees,w.food.ripe,w.food.growth,w.estate.s.deposits]:
				pool.erase(c)
	w.paths.fill_solid_region(area)
	w.wood.revision += 1

func contact(w,t):
	if t.contact:
		return
	t.contact = true
	t.trust += clampi(w.estate.troops(w).size()-t.army,-10,10)
	w.scout.known[t.cell] = true
	w.scout.rebuild(w.MAP)
	w.food.log_event(w,"Открыто владение  ·  "+t.name,"Поселение")

func blocked(w,cell: Vector2i) -> bool:
	for t in s.towns.values():
		if t.state=="free" and w.elapsed()<t.shield and March.distance(cell,t.cell)<=w.rules.realm_radius:
			return true
	return false

func explore(w,p,radius: int):
	for t in s.towns.values():
		if t.state!="free":
			continue
		var dist := March.distance(t.cell,p.cell)
		if dist<=w.rules.realm_radius+radius:
			contact(w,t)
		if dist>w.rules.realm_radius:
			t.intruders.erase(p.uid)
		elif not t.war and not t.ally and t.pact<=w.elapsed() and not p.uid in t.intruders and (p==w.lord or p.order!="envoy"):
			t.intruders.append(p.uid)
			t.trust -= w.rules.realm_trade
			w.food.log_event(w,"Нарушена граница  ·  "+t.name,"Поселение")
		if dist<=w.rules.realm_radius+radius:
			deploy(w,t)

func siege_error(w,cell: Vector2i) -> String:
	var t: Dictionary = s.towns.get(cell,{})
	if t.get("state")!="free" or not t.contact or not t.war:
		return "Сначала объявите войну"
	if t.shield>w.elapsed():
		return "Купол защищает ещё %d мин" % (t.shield-w.elapsed())
	return ""

func hostile(p) -> bool:
	return s.towns[p.wild.home].war

func deploy(w,t):
	if t.deployed or t.shield>w.elapsed():
		return
	t.deployed = true
	for i in t.army:
		var dir: Vector2i = w.front.DIRS[i%4]
		var cell: Vector2i = w.front.vacant(w,t.cell+dir*(w.buildings.house.radius+1),5)
		if cell==Vector2i.MAX:
			t.army -= 1
			continue
		var p = w.Actor.new(w.rules)
		s.serial += 1
		p.uid = -2000000-s.serial
		p.cell = cell
		p.kind = "sword"
		p.faction = "rival"
		p.full_name = t.name if i==0 else "Дружинник"
		p.stats[2] = w.rules.realm_guard_hp+t.level
		p.wild = {"home":t.cell,"grade":"normal","post":cell,"look":w.professions.sword.art.variant(false)}
		p.wild.look.role = "rival"
		p.prepare(w.talents.filter(func(g): return g.id==t.gift)[0] if i==0 else {})
		p.begin_round(w.lord.round_number)
		guards.append(p)
		w.paths.set_point_solid(cell)
	w.battle.observe(w)

func fallen(w,p):
	var t: Dictionary = s.towns[p.wild.home]
	t.army -= 1
	t.trust -= w.rules.realm_trade
	w.paths.set_point_solid(p.cell,false)
	guards.erase(p)
	w.food.log_event(w,p.full_name+" пал в бою","Бой")

func ready(w,p) -> bool:
	return hostile(p) and p.hp>0 and p.ap>=w.rules.walk_ap and p.energy>=w.rules.guard_energy and w.front.nearby(w,p,w.rules.realm_radius)

func act(w,p) -> bool:
	var moved := false
	while p.round_ap>=w.rules.walk_ap and p.energy>=w.rules.guard_energy and w.lord.hp>0:
		var target = null
		var dist: int = w.rules.realm_radius+1
		for a in [w.lord]+w.residents:
			var d := March.distance(p.cell,a.cell)
			if d<dist and a.hp>0 and March.distance(a.cell,p.wild.home)<=w.rules.realm_radius and not w.battle.protected_by_dome(w,a.cell):
				target = a
				dist = d
		if not target:
			break
		if dist<=1:
			if p.round_ap<w.rules.guard_ap:
				break
			p.exert(w.rules.guard_ap,w.rules.guard_energy)
			w.battle.strike(w,p,target,p.strength()+w.rules.sword_power,0)
		elif not w.front.walk(w,p,target.cell):
			break
		moved = true
	return moved

# Дальний приказ допускает путь в туман, открытие карты идёт только с шагами.
func advance(w,p,goal: Vector2i,radius: int) -> bool:
	var slots := []
	for x in range(-radius,radius+1):
		for y in range(-radius,radius+1):
			var c := goal+Vector2i(x,y)
			if w.free_cell(c) and c!=w.lord.cell and c!=p.cell:
				slots.append(c)
	slots.sort_custom(func(a,b): return p.cell.distance_squared_to(a)<p.cell.distance_squared_to(b))
	w.paths.set_point_solid(p.cell,false)
	w.paths.set_point_solid(w.lord.cell)
	var path := []
	for slot in slots:
		path = w.paths.get_id_path(p.cell,slot)
		if path.size()>1:
			break
	w.paths.set_point_solid(w.lord.cell,false)
	w.paths.set_point_solid(p.cell)
	p.blocked = path.size()<2
	return not p.blocked and March.take_step(w,p,path[1])

func assault(w,p,spec: Dictionary) -> bool:
	if siege_error(w,p.target)!="":
		p.set_order("guard",p.cell,p.cell,false)
		return false
	var t: Dictionary = s.towns[p.target]
	if March.distance(p.cell,p.target)>w.buildings.house.radius+1:
		return w.army.step_to(w,p,p.target,w.buildings.house.radius+1)
	deploy(w,t)
	if t.army>0 or not w.Duties.pay(p,spec.ap,w.rules.guard_energy):
		return false
	var damage := roundi(p.strength()+spec.power+w.army.bonus(p,"main"))
	if t.wall>0:
		t.wall = maxi(0,t.wall-damage)
	else:
		t.core = maxi(0,t.core-damage)
	if t.core==0:
		t.state = "fallen"
		for a in w.residents:
			if a.order=="siege" and a.target==t.cell:
				a.set_order("guard",a.cell,a.cell,false)
		w.food.log_event(w,"Ядро пало  ·  выберите судьбу владения в «Соседях»","Бой")
		w.battle.alerts += 1
		w.danger.emit()
	return true

func decide(w,t,keep: bool) -> String:
	if t.state!="fallen":
		return "Владение не захвачено"
	t.state = "owned" if keep else "ruins"
	t.deployed = false
	t.war = false
	s.victories += 1
	var gift: Dictionary = w.talents.filter(func(g): return g.id==t.gift)[0]
	var fresh: bool = not w.lord.has_gift(t.gift)
	w.lord.inherited.append(gift)
	if s.victories==1:
		w.food.log_event(w,"Достижение  ·  Завоеватель","Поселение")
	if fresh and gift.id=="body":
		var gain := roundi(w.lord.max_hp*gift.bonus/100.0)
		w.lord.max_hp += gain
		w.lord.hp += gain
	if fresh and gift.id=="commander":
		for a in w.estate.troops(w):
			for i in a.stats.size():
				a.stats[i] = roundi(a.stats[i]*(1+gift.bonus/100.0))
	if keep:
		t.core = w.rules.core_hp
		for y in range(-w.rules.realm_radius,w.rules.realm_radius+1):
			for x in range(-w.rules.realm_radius,w.rules.realm_radius+1):
				var c: Vector2i = t.cell+Vector2i(x,y)
				if w.MAP.has_point(c):
					w.scout.known[c] = true
		w.scout.rebuild(w.MAP)
	else:
		w.paths.fill_solid_region(w.footprint("house",t.cell),false)
		w.supplies.gold += t.gold
		w.estate.s.stock.stone += t.stock.stone
		w.wood.stock += t.stock.logs+w.rules.realm_pillage
		w.estate.s.stock.magic += t.stock.magic
		w.front.reward(w,"territory_core")
	var msg: String = ("Владение присоединено" if keep else "Ресурсы получены")+"  ·  талант «"+gift.title+"»"
	w.food.log_event(w,msg,"Поселение")
	return msg

func owned() -> Array:
	return s.towns.values().filter(func(t): return t.state=="owned")

func lose_capital(w):
	w.end_work()
	if owned().is_empty():
		w.lord.hp = 0
		w.food.log_event(w,"Последнее владение потеряно","Потери")
		return
	var t: Dictionary = owned()[0]
	if s.mode==2:
		s.lives = maxi(1,s.lives-1)
	if s.mode==1:
		w.wood.stock = maxi(0,w.wood.stock-w.rules.realm_transfer)
	for id in w.placed:
		if id!="dome" or w.dome_end>0:
			w.paths.fill_solid_region(w.footprint(id,w.placed[id]),false)
	for cell in w.estate.s.sites:
		w.paths.fill_solid_region(w.estate.area(w.estate.s.sites[cell].id,cell),false)
	w.estate.s.sites.clear()
	w.estate.s.reserve = 0
	w.estate.s.recruit_at = -1
	w.army.s.next.clear()
	w.army.s.stock.clear()
	w.placed = {"house":t.cell}
	t.state = "capital"
	s.capital = t.cell
	w.dome_end = 0
	w.front.s.core = t.core
	w.estate.resize(w)
	for y in range(w.plot.position.y,w.plot.end.y):
		for x in range(w.plot.position.x,w.plot.end.x):
			w.scout.known[Vector2i(x,y)] = true
	w.scout.rebuild(w.MAP)
	w.supplies.gold += t.gold
	for cell in w.logistics.yards.keys():
		if not w.plot.has_point(cell):
			w.logistics.yards.erase(cell)
	for a in w.residents+w.front.enemies+guards+[w.battle.wolf]:
		if a.hp>0:
			w.paths.set_point_solid(a.cell)
	# Место под портал освобождаем целиком, как при установке свитка.
	var portal := find_site(w,t.cell+Vector2i(0,6),true)
	if portal!=Vector2i.MAX:
		w.placed.portal = portal
		clear_site(w,portal,"portal")
	w.placed.dome = t.cell
	for enemy in w.front.raiders():
		enemy.wild.raid = false
		enemy.wild.flee = true
	w.front.s.raid.clear()
	w.battle.observe(w)
	w.food.log_event(w,"Новая столица  ·  "+t.region,"Поселение")
	w.danger.emit()

func passage(w,t) -> String:
	if t.state!="owned" or not w.estate.count("travel") or w.battle.combat(w):
		return "Нужен портал перехода и завершённый бой"
	var dest: Vector2i
	if w.plot.has_point(w.lord.cell):
		dest = t.cell
	elif March.distance(w.lord.cell,t.cell)<=w.rules.realm_radius:
		dest = w.placed.house
	else:
		return "Войдите в границы одного из двух владений"
	if w.estate.s.stock.magic<w.rules.realm_return_cost:
		return "Недостаточно кристаллов"
	var at: Vector2i = w.front.vacant(w,dest,w.rules.realm_radius)
	if at==Vector2i.MAX:
		return "Выход занят"
	if not w.open_action(w.rules.building_ap):
		return w.interruption()
	if not w.free_cell(at) or t.state!="owned" or w.estate.s.stock.magic<w.rules.realm_return_cost:
		return "Переход прерван"
	w.estate.s.stock.magic -= w.rules.realm_return_cost
	w.lord.exert(w.rules.building_ap,0)
	w.lord.cell = at
	w.scout.reveal(w,w.lord)
	w.close_action()
	return ""

func revive(w) -> bool:
	if w.front.s.core<=0 or s.mode==0 or (s.mode==2 and s.lives<=1):
		return false
	var at: Vector2i = w.front.vacant(w,w.placed.get("house",Vector2i.ZERO),w.rules.plot_side)
	if at==Vector2i.MAX:
		return false
	if s.mode==2:
		s.lives -= 1
	else:
		s.xp -= ceili(s.xp*w.rules.realm_loss/100.0)
		for item in w.inventory.items.duplicate():
			if w.inventory.can_move(item) and item.id!="horn" and w.inventory.catalog[item.id].group!="founding":
				w.inventory.take(item,ceili(item.amount*w.rules.realm_loss/100.0))
	w.lord.cell = at
	w.lord.hp = w.lord.max_hp
	w.lord.energy = w.lord.max_energy
	w.lord.effects.bleed = 0
	w.lord.effects.slow = 0
	for id in w.supplies.remaining:
		w.supplies.remaining[id] = w.supplies.limit(id)
	w.end_work()
	w.scout.reveal(w,w.lord)
	w.food.log_event(w,"Лорд вернулся к жизни","Поселение")
	w.danger.emit()
	return true

func in_combat(w) -> bool:
	for p in w.residents:
		if p.order=="siege" and March.distance(p.cell,p.target)<=w.rules.realm_radius:
			return true
	return false

func tick(w, duration := -1):
	trade.tick(w)
	if w.front.s.raid and w.estate.count("tower"):
		for cell in w.estate.s.sites:
			var site: Dictionary = w.estate.s.sites[cell]
			if site.done and site.id=="tower":
				for p in w.front.raiders():
					if March.distance(cell,p.cell)<=w.rules.realm_guard_range:
						p.change_health(-w.rules.realm_tower_power)
						if p.hp<=0:
							w.battle.finish_victim(w,null,p)
						break
	if s.towns.is_empty() and not w.estate.count("quarry"):
		return
	for t in s.towns.values():
		if t.state=="free" and t.contact and not t.deployed and t.shield<=w.elapsed() and w.front.nearby(w,t,w.rules.realm_radius):
			deploy(w,t)
	s.production += (w.rules.minutes_per_turn if duration<0 else duration)*(100+w.lord.gift_value("time"))
	if s.production>=w.rules.realm_shift*100:
		s.production -= w.rules.realm_shift*100
		produce(w)
	if s.day<w.cycle.number():
		s.day = w.cycle.number()
		for t in s.towns.values():
			develop(w,t)
		for a in s.towns.values():
			if a.state!="free" or a.deployed or a.shield>w.elapsed():
				continue
			for b in s.towns.values():
				if b==a or b.state!="free" or b.deployed or b.shield>w.elapsed():
					continue
				var key := pair_key(a,b)
				if w.front.rng.randi_range(1,100)<=profiles[a.role].aggression:
					s.pairs[key] -= w.rules.realm_trade
					if s.pairs[key]<-w.rules.realm_pledge and a.army>b.army:
						harm(w,b,(a.army-b.army)*w.rules.realm_defense)
					break

func withdraw(w,t):
	for guard in guards.duplicate():
		if guard.wild.home==t.cell:
			w.paths.set_point_solid(guard.cell,false)
			guards.erase(guard)
	t.deployed = false

func develop(w,t):
	if t.state not in ["free","owned"]:
		return
	if t.deployed:
		if not w.front.nearby(w,t,w.rules.realm_radius+w.rules.resident_sight):
			withdraw(w,t)
		elif t.war:
			return
	var r: Dictionary = w.rules
	var profile: Dictionary = profiles[t.role]
	var income: int = r.realm_income+profile.income
	t.gold += income
	t.stock.logs += r.realm_growth
	t.stock.berries += r.realm_supply-t.people
	if t.state=="owned" and t.policy=="tax":
		t.gold -= r.realm_tax
		w.supplies.gold += r.realm_tax
	elif not t.deployed and t.army<r.realm_limit and t.gold>=r.realm_recruit:
		t.gold -= r.realm_recruit
		t.army += 1
	if t.level<3 and t.stock.logs>=r.realm_tribute and s.day%r.realm_level_days==0:
		t.level += 1
		t.stock.logs -= r.realm_tribute
		t.wall += w.estate.projects.wall.hp
		t.people += 1
	if t.stock.berries<0:
		t.people = maxi(1,t.people-1)
		t.stock.berries = 0
		harm(w,t,r.realm_defense)
	if t.shield<=w.elapsed():
		var pressure: int = w.front.rng.randi_range(1,r.realm_danger)+s.day
		if posmod(s.day-r.shield_days-1,r.invasion_interval)==0:
			pressure += r.realm_danger
		harm(w,t,maxi(0,pressure-t.army*3)*r.realm_growth)

func harm(w,t,amount: int):
	if t.state not in ["owned","free"] or amount<=0:
		return
	var absorbed := mini(t.wall,amount)
	t.wall -= absorbed
	t.core = maxi(0,t.core-amount+absorbed)
	if not t.core:
		withdraw(w,t)
		t.state = "ruins"
		w.paths.fill_solid_region(w.footprint("house",t.cell),false)
		if t.contact:
			w.food.log_event(w,t.region+"  ·  владение погибло","Потери")

func charter(w):
	# Цель доски зависит от уже достигнутого этапа развития.
	if not w.estate.count("board"):
		return
	var task := "Постройте рынок"
	if w.estate.count("market"):
		task = "Отправьте дипломата"
	if s.towns.values().any(func(t): return t.contact):
		task = "Одержите первую победу"
	if s.victories:
		task = "Завоеватель  ·  выполнено"
	if task!=s.get("task",""):
		s.task = task
		w.food.log_event(w,"Доска заданий  ·  "+task,"Поселение")

func produce(w):
	charter(w)
	var e = w.estate
	var workers := {}
	for p in w.residents:
		if w.plot.has_point(p.cell) and not p.life.revolt:
			workers[p.profession.id] = true
	var food: int = roundi(e.count("farm")*w.rules.realm_supply*(1+w.lord.gift_value("soil")/100.0))
	food += e.count("fish")+e.count("pasture")+e.count("mill")
	if workers.has("cook"):
		food += e.count("camp")+e.count("hall")
	if food:
		w.food.stock += mini(food,maxi(0,w.rules.house_capacity-w.food.stock))
	if workers.has("carpenter") and e.count("sawmill") and w.wood.stock<w.rules.wood_capacity:
		w.wood.stock += 1
	if e.count("herbs"):
		trade.transfer(w,"herb",1)
		trade.transfer(w,"fiber",1)
	if e.count("hunt") and workers.has("hunter"):
		trade.transfer(w,"hide",1)
	var stone: int = e.count("quarry")*w.rules.quarry_stone
	if stone>0:
		trade.transfer(w,"stone",stone)
		w.food.log_event(w,"Каменоломня  ·  камень +%d" % stone,"Доставка")
	if e.count("mine") and workers.has("miner"):
		var pool := ["coal","copper","tin","silver","gold_ore","mithril","adamant"]
		for vein in e.s.deposits:
			if w.plot.has_point(vein) and e.s.deposits[vein].ore>0:
				e.s.deposits[vein].ore -= 1
				trade.transfer(w,pool[w.front.rng.randi_range(0,pool.size()-1)],1)
				break
	for recipe in [["tailor","tailor","fiber","clothes"],["tanner","tanner","hide","leather"],["shop","carpenter","rarewood","bow"],["smithy","smith","ore","knife"],["smelter","smith","gold_ore","gold_coin"],["alchemy","medic","herb","magic"],["talents","steward","magic","talent_shard"]]:
		if workers.has(recipe[1]) and e.count(recipe[0]) and trade.stock(w,recipe[2])>0:
			trade.transfer(w,recipe[2],-1)
			trade.transfer(w,recipe[3],1)
	if workers.has("treasurer"):
		w.supplies.gold += e.count("tavern")
	if e.count("range"):
		w.army.s.arrows += e.count("range")
	for p in w.residents:
		if not w.plot.has_point(p.cell):
			continue
		p.change_health(e.count("hospital")+e.count("temple"))
		if p.military() and e.count("drill"):
			w.army.experience(w,p,1)
		if e.count("academy") or e.count("library"):
			p.practice()

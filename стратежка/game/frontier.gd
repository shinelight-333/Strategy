extends RefCounted

const Actor = preload("res://game/actor.gd")
const March = preload("res://game/march.gd")
const DIRS = [Vector2i.LEFT,Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN]
const TRAITS = {"fast":"Быстрый","plate":"Бронированный","regen":"Регенерирующий","large":"Исполин"}
var beasts: Dictionary
var loot: Dictionary
var rng := RandomNumberGenerator.new()
var enemies := []
var s := {"key":"","dens":{},"serial":0,"core":0,"raid":{},"major":0,"last":0,"wins":0,"points":0,"book":{},"report":"","relocate":[]}
var far_actions := 0

func setup(w):
	beasts = w.table("beasts")
	loot = w.table("spoils")
	var wolf: Dictionary = beasts.wolf
	w.rules.merge({"wolf_body":wolf.body,"wolf_agility":wolf.agility,"wolf_perception":wolf.perception,
		"wolf_armour":wolf.armour,"bite_power":wolf.power})
	s.core = w.rules.core_hp

func ancient(w,cell: Vector2i) -> bool:
	return maxi(absi(cell.x),absi(cell.y))>=w.rules.ancient_edge

func expand(w):
	var radius: int = w.rules.world_radius
	w.MAP = Rect2i(-Vector2i.ONE*radius,Vector2i.ONE*(2*radius+1))
	w.paths.region = w.MAP
	w.paths.update()

# Ключ управляет только географией и существами. Броски характеристик лорда независимы.
func generate(w,key: String):
	if s.key!="":
		return
	s.key = key
	rng.seed = key.hash()
	expand(w)
	for cell in w.objects:
		w.paths.set_point_solid(cell)
	for name in w.placed:
		if name!="dome" or w.dome_end!=0:
			w.paths.fill_solid_region(w.footprint(name,w.placed[name]))
	w.estate.refresh_paths(w)
	for p in [w.battle.wolf]+w.residents:
		if p.hp>0:
			w.paths.set_point_solid(p.cell)
	# Чётные клетки оставляют сквозные тропы. Старое поле остаётся нетронутым.
	for y in range(w.MAP.position.y,w.MAP.end.y):
		for x in range(w.MAP.position.x,w.MAP.end.x):
			var cell := Vector2i(x,y)
			if maxi(absi(x),absi(y))<=32:
				continue
			if x in [w.bank(y),w.bank(y)+1]:
				w.objects[cell] = "~"
				w.paths.set_point_solid(cell)
			elif x%2==0 and y%2==0:
				var roll := rng.randi_range(0,99)
				if roll<9:
					w.objects[cell] = "R"
					w.estate.s.deposits[cell] = {"stone":w.rules.deposit_stone,"ore":w.rules.deposit_ore,"new":true}
					w.paths.set_point_solid(cell)
				elif roll<16:
					w.objects[cell] = "B"
					w.food.ripe[cell] = w.rules.berry_max
					w.food.growth[cell] = 0
					w.paths.set_point_solid(cell)
				elif roll<60 or (ancient(w,cell) and roll<79):
					var rare := ancient(w,cell) and roll>=60
					w.wood.plant(w,cell,"T" if roll%2==0 or rare else "O",rng.randi_range(1,3))
					if rare:
						w.wood.trees[cell].data = w.wood.species.A3
						w.wood.trees[cell].size = 3
	for i in 7:
		var side := -1 if i%2==0 else 1
		var cell := Vector2i(side*(rng.randi_range(36,43) if i<4 else rng.randi_range(51,58)),[-21,-16,16,24,-34,36,35][i]+rng.randi_range(-4,4))
		make_den(w,cell,["boar","wolf","goblin","kobold","dire","bear","bear"][i],i==6)
	w.scout.rebuild(w.MAP)
	w.realms.generate(w)

func vacant(w,at: Vector2i,radius: int,exterior := false) -> Vector2i:
	for d in range(radius+1):
		for i in range(-d,d+1):
			for j in range(-d,d+1):
				if maxi(absi(i),absi(j))!=d:
					continue
				var cell := at+Vector2i(i,j)
				if w.free_cell(cell) and cell!=w.lord.cell and not w.estate.s.sites.has(cell) and not s.dens.has(cell) and not (exterior and w.plot.has_point(cell)):
					return cell
	return Vector2i.MAX

func make_den(w,where: Vector2i,id: String,cave: bool):
	var cell := vacant(w,where,5,true)
	if cell==Vector2i.MAX:
		return
	var den := {"id":id,"cave":cave,"level":int(ancient(w,cell)),"next":w.elapsed()+w.rules.den_interval,
		"growth":w.cycle.number()+w.rules.den_growth,"closed":0,"limit":w.rules.den_limit,"leader":0}
	s.dens[cell] = den
	fill(w,cell,den)

func members(cell: Vector2i) -> Array:
	return enemies.filter(func(p): return p.hp>0 and p.wild.home==cell)

func fill(w,cell: Vector2i,den: Dictionary):
	for i in den.limit:
		var offset: Vector2i = [Vector2i(-2,3),Vector2i(3,-2),Vector2i(3,3),Vector2i(-3,-3)][i%4]
		var p = spawn(w,den.id,cell+offset,cell,"leader" if i==0 else "elite" if i==1 else "normal",den.level)
		if p and i==0:
			den.leader = p.uid

func modifiers(grade: String) -> Array:
	var pool := TRAITS.keys()
	var result := []
	for i in (2 if grade=="leader" else 1 if grade=="elite" else 0):
		result.append(pool.pop_at(rng.randi_range(0,pool.size()-1)))
	return result

func conclude(w,cleared: bool):
	if not s.raid or w.lord.hp<=0 or s.core<=0:
		return
	var big: bool = s.raid.big and cleared
	s.raid = {}
	s.wins += 1
	if big:
		s.report = "Все волны уничтожены   ·   +%d очков" % w.rules.major_points
		s.points += w.rules.major_points
		w.army.s.merit = true
		for pool in [["well_plan","wall_plan"],["builder_book","medic_book","smith_book","war_book"]]:
			reward(w,pool[rng.randi_range(0,pool.size()-1)])
		reward(w,"unit_scroll")
	else:
		reward(w,"chest_reward")
		w.estate.s.stock.magic += w.rules.night_chest
		s.report = "Оборона устояла   ·   сундук и %d крист." % w.rules.night_chest
	w.food.log_event(w,s.report,"Бой")
	w.danger.emit()

func spawn(w,id: String,where: Vector2i,home := Vector2i.MAX,grade := "normal",level := 0,raider := false):
	var cell := vacant(w,where,6,raider or w.dome_end>0)
	if cell==Vector2i.MAX:
		return null
	var spec: Dictionary = beasts[id]
	var p := Actor.new(w.rules)
	s.serial += 1
	p.uid = -1000000-s.serial
	p.kind = id
	p.faction = "wild"
	p.full_name = spec.title
	p.cell = cell
	p.rank = w.ranks.keys()[clampi(level,0,w.ranks.size()-1)]
	var mods := modifiers(grade)
	p.wild = {"home":home,"den":cell,"grade":grade,"mods":mods,"raid":raider,"flee":false,"focus":-1,"rest":false}
	p.stats[2] = spec.body+level*3+mods.size()*2+(4 if "large" in mods else 0)
	p.stats[1] = spec.agility+(6 if "fast" in mods else 0)
	p.stats[4] = spec.perception
	p.prepare()
	p.begin_round(w.lord.round_number)
	enemies.append(p)
	w.paths.set_point_solid(cell)
	return p

func clear_den(w,cell: Vector2i,who) -> String:
	if not s.dens.has(cell) or March.distance(who.cell,cell)>1:
		return "Подойдите к логову"
	var d: Dictionary = s.dens[cell]
	var pack := members(cell)
	if d.closed or pack.any(func(p): return p.uid==d.leader) or (d.cave and not pack.is_empty()):
		return "Зачистите пещеру" if d.cave else "Сначала победите вожака"
	for p in pack:
		p.wild.flee = true
		p.wild.home = Vector2i.MAX
	reward(w,"chest_reward",w.ranks.keys()[d.level])
	if d.cave:
		d.closed = w.elapsed()+w.rules.cave_days*w.DAY
		d.level = mini(w.ranks.size()-1,d.level+1)
		w.food.log_event(w,"Пещера зачищена  ·  ранг повышен","Бой")
	else:
		reward(w,"den_core",w.ranks.keys()[d.level])
		s.dens.erase(cell)
		s.relocate.append({"id":d.id,"due":w.elapsed()+w.rules.den_growth*w.DAY})
		w.food.log_event(w,"Логово уничтожено  ·  ядро и сундук в доме","Бой")
	return ""

func reward(w,id: String,rank := "wood"):
	var item: Dictionary = w.inventory.create(id)
	item.rank = rank
	w.inventory.put(w.inventory.house,item)

func ecology(w):
	for cell in s.dens:
		var d: Dictionary = s.dens[cell]
		if d.closed:
			if d.closed<=w.elapsed():
				d.closed = 0
				d.next = w.elapsed()+w.rules.den_interval
				fill(w,cell,d)
			continue
		if d.cave or d.next>w.elapsed():
			continue
		d.next += w.rules.den_interval
		var pack := members(cell)
		if w.cycle.number()>=d.growth:
			d.level = mini(w.ranks.size()-1,d.level+1)
			d.growth += w.rules.den_growth
			d.limit += 1
			for p in pack:
				p.rank = w.ranks.keys()[d.level]
				p.max_hp += w.rules.hp_per_body
				p.hp += w.rules.hp_per_body
		if pack.size()<d.limit:
			var leader := not pack.any(func(p): return p.uid==d.leader)
			var born = spawn(w,d.id,cell,cell,"leader" if leader else "normal",d.level)
			if born and leader:
				d.leader = born.uid
	for row in s.relocate.duplicate():
		if row.due<=w.elapsed():
			var x := rng.randi_range(50,59) if beasts[row.id].region=="ancient" else rng.randi_range(36,43)
			make_den(w,Vector2i(x if rng.randi()%2 else -x,rng.randi_range(-30,30)),row.id,false)
			s.relocate.erase(row)

func night(w,force := false):
	if not s.raid.is_empty() or not w.placed.has("house") or (not force and (w.dome_end!=0 or s.last==w.cycle.number())):
		return
	var day: int = w.cycle.number()
	var big: bool = force or not s.major or day>=s.major+w.rules.invasion_interval
	if big:
		s.major = day
	s.last = day
	s.raid = {"big":big,"wave":0,"total":w.rules.major_waves if big else 1,"due":w.elapsed(),"side":rng.randi_range(0,3),"slain":0}
	s.report = "Крупное вторжение" if big else "Ночной налёт"
	w.battle.alerts += 1
	w.end_work()
	w.danger.emit()
	w.food.log_event(w,s.report+"  ·  к оружию!","Бой")
	wave(w)

func wave(w):
	var raid: Dictionary = s.raid
	if raid.is_empty() or raid.wave>=raid.total or raid.due>w.elapsed():
		return
	var day: int = w.cycle.number()
	var side: Vector2i = DIRS[(raid.side+raid.wave)%4]
	var edge: Vector2i = w.plot.get_center()+side*(floori(w.plot.size.x*0.5)+w.rules.invasion_range)
	var level: int = floori((day-1)/w.rules.invasion_interval)
	var n: int = (w.rules.wave_size+raid.wave if raid.big else w.rules.raid_size)+level+int(ancient(w,edge))
	raid.wave += 1
	raid.due = w.elapsed()+w.rules.wave_gap
	for i in n:
		var id: String = ["mist","skeleton","shadow"][(raid.wave+i-1)%3]
		var at := edge+Vector2i(-side.y,side.x)*(i-floori(n*0.5))*2
		var grade := "normal"
		if raid.big and i==0:
			grade = "leader" if raid.wave==raid.total else "elite" if raid.wave>1 else "normal"
		spawn(w,id,at,Vector2i.MAX,grade,level,true)
	w.food.log_event(w,"Волна %d из %d  ·  %s  ·  %d" % [raid.wave,raid.total,["запад","север","восток","юг"][DIRS.find(side)],n],"Бой")
	w.battle.observe(w)

func raiders() -> Array:
	return enemies.filter(func(p): return p.hp>0 and p.wild.raid)

func dawn(w):
	var left := raiders()
	var cleared: bool = not s.raid.is_empty() and s.raid.wave==s.raid.total and left.is_empty()
	for p in left:
		p.wild.flee = true
		p.wild.raid = false
		p.wild.rest = false
	if not s.raid.is_empty():
		conclude(w,cleared)

func structure_max(w,site: Dictionary) -> int:
	return w.estate.projects[site.id].hp+(w.rules.gate_bonus if site.get("level",1)>1 else 0)

func damage_site(w,cell: Vector2i,value: int):
	if cell==w.placed.get("house",Vector2i.MAX):
		s.core = maxi(0,s.core-value)
		if not s.core:
			w.realms.lose_capital(w)
		return
	var site: Dictionary = w.estate.s.sites.get(cell,{})
	if site.is_empty():
		return
	site.hp -= value
	if site.hp<=0:
		w.estate.s.sites.erase(cell)
		if not w.residents.any(func(p): return p.cell==cell):
			w.paths.set_point_solid(cell,false)
		w.food.log_event(w,w.estate.projects[site.id].title+"  ·  пролом","Потери")

func wall_target(w,p) -> Vector2i:
	var best := INF
	var goal := Vector2i.MAX
	for cell in w.estate.s.sites:
		var site: Dictionary = w.estate.s.sites[cell]
		if site.id not in ["wall","gate"]:
			continue
		var d := March.distance(p.cell,cell)
		if d>7 or (d>1 and w.placed.house.distance_to(cell)>p.cell.distance_to(w.placed.house)):
			continue
		var score: float = d*9+site.hp*0.22-(20 if site.id=="gate" else 0)
		if d==1:
			score -= 50
		if score<best:
			best = score
			goal = cell
	return goal

func repair(w,cell: Vector2i) -> String:
	var core: bool = w.placed.get("house")==cell
	var site: Dictionary = w.estate.s.sites.get(cell,{})
	if not core and (not site.get("done",false) or site.hp>=structure_max(w,site)):
		return "Ремонт не требуется"
	if core and s.core>=w.rules.core_hp:
		return "Дом не повреждён"
	if w.wood.stock<w.rules.repair_wood or not w.inventory.linked(w):
		return "Нужны древесина и лорд во владении"
	if not w.open_action(w.rules.building_ap):
		return w.interruption()
	if not core and not w.estate.s.sites.has(cell):
		return "Здание разрушено"
	if w.wood.stock<w.rules.repair_wood:
		return "Закончилась древесина"
	var amount: int = w.rules.repair_hp if s.raid.is_empty() else floori(w.rules.repair_hp*0.5)
	w.wood.stock -= w.rules.repair_wood
	if core:
		s.core = mini(s.core+amount,w.rules.core_hp)
	else:
		site.hp = mini(site.hp+amount,structure_max(w,site))
	w.lord.exert(w.rules.building_ap,w.rules.building_energy)
	w.close_action()
	return ""

func nearby(w,p,dist: int) -> bool:
	if March.distance(p.cell,w.lord.cell)<=dist:
		return true
	for ally in w.residents:
		if March.distance(p.cell,ally.cell)<=dist:
			return true
	return false

func ready(w,p) -> bool:
	if p.hp<=0 or p.wild.rest or p.ap<w.rules.run_ap:
		return false
	if p.wild.raid or p.wild.flee:
		return true
	if p.wild.home!=Vector2i.MAX and s.dens.get(p.wild.home,{}).get("closed",0)>0:
		return false
	return nearby(w,p,w.rules.den_radius) or p.cell!=p.wild.den

func victim(w,p):
	var smart: bool = beasts[p.kind].smart>0 or p.wild.grade!="normal"
	var score := INF
	var target = null
	var leader := -1
	if p.wild.home!=Vector2i.MAX and s.dens.has(p.wild.home):
		leader = s.dens[p.wild.home].leader
	for other in enemies:
		if (other.uid==leader or (other.wild.raid and p.wild.raid and other.wild.grade=="leader")) and other.wild.focus!=-1:
			leader = other.wild.focus
			break
	for a in [w.lord]+w.residents:
		if a.hp<=0 or w.battle.protected_by_dome(w,a.cell):
			continue
		var dist := March.distance(a.cell,p.cell)
		if dist>w.rules.den_radius or (not p.wild.raid and March.distance(a.cell,p.wild.den)>w.rules.den_radius+2):
			continue
		var cost: float = dist*6.0+(float(a.hp)/a.max_hp*22.0 if smart else 0.0)-(12 if a.uid==leader else 0)
		if dist==1:
			cost -= 50
		if cost<score:
			score = cost
			target = a
	p.wild.focus = target.uid if target else -1
	return target

# Вдали незанятый шаг рассчитывается напрямую, препятствия обходятся по общей сетке.
func walk(w,p,to: Vector2i) -> bool:
	var fast: bool = p.energy>p.max_energy*0.4 and not p.needs_break(p.energy)
	if p.round_ap<p.travel_cost(fast) or to==p.cell:
		return false
	var next := Vector2i.MAX
	if March.distance(p.cell,w.lord.cell)>w.rules.far_range:
		var d: Vector2i = to-p.cell
		var step: Vector2i = Vector2i(signi(d.x),0) if absi(d.x)>absi(d.y) else Vector2i(0,signi(d.y))
		if w.free_cell(p.cell+step) and p.cell+step!=w.lord.cell and not w.estate.s.sites.has(p.cell+step):
			next = p.cell+step
			far_actions += 1
	if next==Vector2i.MAX:
		w.paths.set_point_solid(p.cell,false)
		w.paths.set_point_solid(w.lord.cell)
		var dest := to
		if not w.free_cell(dest) or dest==w.lord.cell:
			var best := INF
			for i in range(-3,4):
				for j in range(-3,4):
					var at := to+Vector2i(i,j)
					var score: float = March.distance(at,to)*10+p.cell.distance_to(at)
					if score<best and w.free_cell(at):
						best = score
						dest = at
		var path: Array = w.paths.get_id_path(p.cell,dest,true)
		w.paths.set_point_solid(w.lord.cell,false)
		w.paths.set_point_solid(p.cell)
		if path.size()<2:
			return false
		next = path[1]
	if w.estate.s.sites.get(next,{}).get("id","")=="gate":
		if p.round_ap<w.rules.bite_ap:
			return false
		p.exert(w.rules.bite_ap,w.rules.bite_energy)
		damage_site(w,next,beasts[p.kind].power)
		return true
	if w.battle.protected_by_dome(w,next):
		return false
	w.paths.set_point_solid(p.cell,false)
	var origin: Vector2i = p.cell
	p.move_to(next,fast)
	w.enemy_moved.emit(p,origin,next)
	w.paths.set_point_solid(p.cell)
	w.battle.observe(w)
	return true

func act(w,p) -> bool:
	var moved := false
	var spec: Dictionary = beasts[p.kind]
	while p.round_ap>=w.rules.run_ap and p.hp>0 and w.lord.hp>0:
		if p.fatigue()>=3:
			p.wild.rest = true
			break
		var dest: Vector2i = p.wild.den
		var hit := Vector2i.MAX
		var target = null if p.wild.flee else victim(w,p)
		var melee: bool = target and March.distance(p.cell,target.cell)<=spec.reach
		if target:
			dest = target.cell
		elif p.wild.raid and w.dome_end<=0:
			dest = w.placed.house
			if March.distance(p.cell,dest)<=w.buildings.house.radius+1:
				hit = dest
		if p.wild.flee and p.cell==dest:
			remove(w,p)
			return true
		if p.wild.raid and not melee and hit==Vector2i.MAX:
			var wall := wall_target(w,p)
			if wall!=Vector2i.MAX:
				dest = wall
				if March.distance(p.cell,dest)==1:
					hit = dest
		if melee or hit!=Vector2i.MAX:
			if p.round_ap<w.rules.bite_ap or p.energy<w.rules.bite_energy:
				break
			p.exert(w.rules.bite_ap,w.rules.bite_energy)
			var power: float = spec.power+2*p.wild.mods.size()+3*w.ranks.keys().find(p.rank)
			if w.cycle.night:
				power *= w.rules.night_power+(w.cycle.number()-1)*w.rules.night_growth
			if melee:
				w.battle.strike(w,p,target,power,0)
			else:
				damage_site(w,hit,roundi(power))
		elif not walk(w,p,dest):
			break
		moved = true
	return moved

func remove(w,p):
	w.paths.set_point_solid(p.cell,false)
	p.hp = 0
	enemies.erase(p)
	w.battle.observe(w)

func tick(w):
	if w.lord.hp<=0:
		return
	for p in enemies.duplicate():
		if p.fatigue()<=1:
			p.wild.rest = false
		if "regen" in p.wild.mods:
			p.change_health(3)
		if p.wild.flee and (not nearby(w,p,w.rules.den_radius) or not w.cycle.night and not w.plot.grow(3).has_point(p.cell)):
			remove(w,p)
	ecology(w)
	wave(w)
	if not s.raid.is_empty() and s.raid.wave==s.raid.total and raiders().is_empty():
		conclude(w,true)

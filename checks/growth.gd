extends SceneTree

# Партия без выдачи ресурсов, пропуска времени и подмены результатов призыва.
var g
var w
var e
var team := []
var stage := 0
var rank_day := 0
var sold := 0
var gui := DisplayServer.get_name()!="headless"

func _initialize():
	run.call_deferred()

func buy(id: String,n: int):
	if n>0:
		w.supplies.trade(w,id,n,true)

func sell(id: String,n: int):
	if n<=0:
		return
	w.inventory.exchange(w,w.inventory.row(id,n),n,true)
	if w.supplies.trade(w,id,n,false)=="":
		sold += n

func supply():
	if w.supplies.percent("water")<25:
		if not e.count("well"):
			buy("water",1)
		w.supplies.consume(w,"water")
	if w.supplies.percent("berries")<25:
		if w.food.stock:
			w.inventory.exchange(w,w.inventory.row("berries",1),1,true)
		else:
			buy("berries",1)
		w.supplies.consume(w,"berries")
	if w.food.stock>=48:
		sell("berries",27)
	if e.s.stock.stone>225:
		sell("stone",mini(90,e.s.stock.stone-190))

func place(id: String, origin: Vector2i) -> bool:
	for dx in [0,-1,1,-2,2]:
		for dy in [0,-1,1,-2,2]:
			var cell := origin+Vector2i(dx,dy)
			if e.build(w,id,[cell])=="":
				return true
	return false

func orders():
	var p = team[0]
	if not e.has_builder(w) and e.supply_count(w,"builder_book"):
		e.train(w,p,"builder")
	if e.has_builder(w):
		var quarries: int = e.s.sites.values().filter(func(site): return site.id=="quarry").size()
		if quarries<2:
			place("quarry",Vector2i(7,-6) if quarries==0 else Vector2i(-8,-5))
		if stage==0 and place("store",Vector2i(3,3)):
			stage = 1
		if stage==1 and place("well",Vector2i(-3,-4)):
			stage = 2
		if stage==2 and place("home",Vector2i(-3,7)):
			stage = 3
		if stage==3 and place("home",Vector2i(3,-5)):
			stage = 4
		if p.order=="" and e.s.sites.values().any(func(site): return not site.done):
			w.Duties.assign(w,[p],"construct")
	var rocks := [Vector2i(-6,4),Vector2i(-10,-10),Vector2i(0,12),Vector2i(12,0),Vector2i(2,-14)]
	var miners := team.slice(1,2)
	for worker in miners:
		if worker.order=="":
			for rock in rocks:
				if e.s.deposits.has(rock):
					w.issue([worker],"mine",rock,false,not w.plot.has_point(rock))
					break
	for worker in w.residents:
		if worker.military() or worker.order!="" or worker==p or worker in miners:
			continue
		var action := "gather" if worker==team[4] else "chop"
		if action=="gather" and w.food.stock>40:
			continue
		if action=="chop" and w.wood.stock>=w.rules.wood_capacity:
			continue
		var config = w.logistics.draft(w,action,Vector2i.ZERO)
		config.radius = 24
		config.outside = true
		var sources: Array = w.food.sources(action,config,w)
		sources.sort_custom(func(a,b): return a.length_squared()<b.length_squared())
		if sources.is_empty():
			continue
		if action=="chop" and worker.axe==0 and w.wood.axes==0 and w.supplies.gold>=14:
			buy("axe",1)
			w.inventory.exchange(w,w.inventory.items.back(),1,false)
		w.issue([worker],action,sources[0],false,true,config)

func rank_up():
	if w.summon_error()=="" and e.value(w,"people")<10:
		w.summon()
	if stage==4 and e.s.stock.magic<20 and w.supplies.gold>=480:
		buy("magic",20)
		e.deposit(w)
	if stage==4 and e.upgrade(w)=="":
		rank_day = w.cycle.number()
		print("Iron reached day ",rank_day," turn ",w.turn," people ",e.value(w,"people"))
		e.study(w,"wall_plan")
		stage = 5
	if stage==5:
		for y in range(7,18):
			var cells := []
			for x in range(-4,5):
				cells.append(Vector2i(x,y))
			if e.build(w,"wall",cells)=="":
				stage = 6
				break
	if stage==6 and place("barracks",Vector2i(7,-4)):
		stage = 7
	if stage==7 and e.count("barracks") and e.hire(w)=="":
		stage = 8

func run():
	seed(921)
	g = load("res://game/meadow.tscn").instantiate()
	root.add_child(g)
	w = g.world
	var invasion := "invasion" in OS.get_cmdline_user_args()
	if invasion:
		w.front.generate(w,"Дозор")
	e = w.estate
	g.command("auto")
	g.command("begin")
	w.lord.prepare(w.talents[0])
	w.battle.rolls.seed = 123
	w.place("house",Vector2i(-6,1))
	w.place("portal",Vector2i(0,-7))
	w.place("dome",Vector2i(6,1))
	w.summon()
	team = w.residents.duplicate()
	buy("well_plan",1)
	e.study(w,"well_plan")
	for i in 1152:
		if w.lord.hp<=0 or (stage==8 and e.count("wall")>=9):
			break
		supply()
		orders()
		rank_up()
		w.finish_turn()
		if i%144==0:
			print(w.turn," stage=",stage," berries=",w.food.stock," logs=",w.wood.stock," stock=",e.s.stock," gold=",w.supplies.gold," sold=",sold)
	var built: int = e.count("wall")
	if invasion and stage==8 and built==9:
		await stand()
		if not w.front.s.wins or w.lord.hp<=0 or w.front.s.core<=0 or w.front.s.major!=6:
			quit(1)
			return
	if invasion and "war" in OS.get_cmdline_user_args() and not campaign():
		quit(1)
		return
	if gui:
		g.field.trails.clear()
		g.field.positions.clear()
		g.territory = true
		g.timeout = 0
		g.zoom = 0
		g.folded = true
		g.focus = Vector2.ZERO
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/trial-victory.png" if invasion else "res://.godot/estate-growth.png")
	print("Growth stage=",stage," day=",w.cycle.number()," iron day=",rank_day," walls=",e.count("wall")," hp=",w.lord.hp)
	if stage<8 or rank_day<2 or rank_day>3 or w.lord.hp<=0 or built!=9:
		for p in w.residents:
			print(p.uid," ",p.task," ",p.cell," ",p.order," ",p.target," axe=",p.axe)
		quit(1)
	else:
		quit()

func stand():
	var assigned := false
	var pictured := false
	var ids := ["archer","spear","shield","sword"]
	for i in 1450:
		if w.lord.hp<=0 or w.front.s.wins:
			break
		supply()
		if w.food.stock<40:
			for worker in w.residents:
				if not worker.military() and worker.order=="" and worker.profession.id!="builder":
					var config: Dictionary = w.logistics.draft(w,"gather",Vector2i.ZERO)
					config.radius = 24
					var berries: Array = w.food.sources("gather",config,w)
					if berries:
						w.issue([worker],"gather",berries[0],false,false,config)
		if w.wood.stock>130 and w.supplies.gold<220:
			sell("logs",6)
		if w.supplies.gold>=35 and e.troops(w).size()<12:
			for job in ids:
				if w.army.hire(w,job)=="":
					break
		if w.army.s.arrows<60 and w.wood.stock>5:
			w.army.arrows(w)
		if not assigned and w.dome_end==0:
			var group: Array = e.troops(w)
			var n: int = w.army.limit(w,w.lord)
			print("Preparation day ",w.cycle.number()," guard=",group.size()," hp=",w.lord.hp," gold=",w.supplies.gold)
			if group:
				w.army.command(w,group.slice(0,n),"escort","wedge")
				if group.size()>n:
					w.army.command(w,group.slice(n),"border","free")
			assigned = true
		if w.battle.seen and w.front.s.raid and not pictured and gui:
			g.territory = true
			g.zoom = 0
			g.folded = true
			g.focus = g.iso(w.battle.focus().cell)*0.45
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://.godot/trial-siege.png")
			pictured = true
		if w.battle.seen and w.March.distance(w.lord.cell,w.battle.focus().cell)==1:
			w.battle.perform(w,"attack",w.battle.focus().cell)
		w.finish_turn()
		if i%w.turns_per_day()==0:
			print("Day ",w.cycle.number()," turn=",w.turn," troops=",e.troops(w).size()," stock=",w.food.stock," hp=",w.lord.hp," total=",w.residents.size())
	print("First trial day ",w.cycle.number()," hp=",w.lord.hp," core=",w.front.s.core," lost_walls=",9-e.count("wall")," result=",w.front.s.report," soldiers=",e.troops(w).size())

# Продолжение партии после победы над вторжением. Свиток получен за оборону.
func campaign() -> bool:
	var t: Dictionary = w.realms.s.towns.values().front()
	var trade = w.realms.trade
	var error: String = w.army.hire(w,"captain","unit_scroll")
	if error!="":
		print(error)
		return false
	var captain = w.residents.back()
	buy("diplomat_book",1)
	for p in w.residents:
		if p.profession.id!="builder" and e.train(w,p,"diplomat")=="":
			break
	if not trade.diplomat(w):
		print("Нет дипломата")
		return false
	print(trade.send(w,t))
	for i in 200:
		if t.contact and trade.diplomat(w) and not w.realms.s.missions:
			break
		supply()
		w.finish_turn()
	if not t.contact or not trade.diplomat(w):
		print("Нет контакта ",t," ",w.realms.s.missions)
		return false
	print(trade.negotiate(w,t,"war"))
	var squad := [captain]
	for p in e.troops(w):
		if p!=captain and w.March.distance(p.cell,captain.cell)<=w.rules.horn_range and squad.size()<w.army.limit(w,captain):
			squad.append(p)
	error = w.army.command(w,squad,"siege","wedge",t.cell)
	if error!="":
		print(error)
		return false
	print("Day ",w.cycle.number()," assault ",squad.size()," defenders ",t.army)
	for i in 120:
		if t.state=="fallen" or w.lord.hp<=0:
			break
		supply()
		w.finish_turn()
	if t.state!="fallen":
		print("Штурм не удался ",t," HP ",w.lord.hp)
		for p in squad:
			print(p.cell,p.hp,p.task,p.order)
		return false
	print("Day ",w.cycle.number()," turn ",w.turn," ",w.realms.decide(w,t,true))
	return w.lord.hp>0 and w.lord.inherited.size()==1 and w.lord.inherited[0].id==t.gift and w.realms.owned().size()==1

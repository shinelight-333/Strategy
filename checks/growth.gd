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
		root.get_texture().get_image().save_png("res://.godot/estate-growth.png")
	print("Growth stage=",stage," day=",w.cycle.number()," iron day=",rank_day," walls=",e.count("wall")," hp=",w.lord.hp)
	if stage<8 or rank_day<2 or rank_day>3 or w.lord.hp<=0 or e.count("wall")!=9:
		for p in w.residents:
			print(p.uid," ",p.task," ",p.cell," ",p.order," ",p.target," axe=",p.axe)
		quit(1)
	else:
		quit()

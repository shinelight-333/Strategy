extends "res://game/painting.gd"

var game
var world
var hero_pos := Vector2.ZERO
var step_start := Vector2.ZERO
var step_end := Vector2.ZERO
var step_duration := 0.0
var starting := false
var stopping := false
var stride := 0.0
var clock := 0.0
var trails := {}
var positions := {}

# Мир уже принял один шаг. Промежуточные кадры не двигают симуляцию.
func start_stride(duration: float, first: bool, last: bool):
	step_start = hero_pos
	step_end = iso(world.lord.cell)
	step_duration = duration
	starting = first
	stopping = last

func animate_lord(delta: float, remaining: float):
	var target := iso(world.lord.cell)
	if step_duration<=0 or target!=step_end:
		# Перекат и перенос лорда вне обычного маршрута.
		step_duration = 0.0
		stride = 0.0
		hero_pos = hero_pos.lerp(target,1.0-exp(-delta*19))
		if hero_pos.distance_squared_to(target)<0.001:
			hero_pos = target
		return
	var t := clampf(1.0-remaining/step_duration,0.0,1.0)
	# Нулевая скорость только на концах маршрута, единичная на стыках.
	var distance := t
	if starting:
		distance -= t*(1-t)*(1-t)
	if stopping:
		distance += t*t*(1-t)
	hero_pos = step_start.lerp(step_end,distance)
	stride = sin(PI*distance)*world.rules.stride_height
	if remaining<=0:
		hero_pos = step_end
		stride = 0.0
		step_duration = 0.0

func track_enemy(p, origin: Vector2i, destination: Vector2i):
	# Не показываем путь, пройденный в тумане войны.
	if p not in world.battle.visible or not world.scout.sees(world,destination):
		trails.erase(p)
		positions.erase(p)
		return
	track_step(p,origin,destination)

func track_step(p, origin: Vector2i, destination: Vector2i):
	if not trails.has(p):
		trails[p] = []
		positions[p] = iso(origin)
	trails[p].append(iso(destination))

func person_position(p) -> Vector2:
	return positions.get(p,iso(p.cell))

# Анимация следует уже рассчитанным шагам, не меняя состояние мира.
func animate_steps(delta: float):
	for p in trails.keys():
		var trail: Array = trails[p]
		var pixels := delta*maxf(215,trail.size()*75)
		while not trail.is_empty() and pixels>0:
			var next: Vector2 = trail.front()
			var length: float = positions[p].distance_to(next)
			positions[p] = positions[p].move_toward(next,pixels)
			pixels -= length
			if pixels>=0:
				trail.pop_front()
		if trail.is_empty():
			trails.erase(p)
			positions.erase(p)

func draw_routes():
	if game.details or game.results or game.context.has_area():
		return
	var anchors := {}
	for p in game.preview:
		var slot: Dictionary = game.preview[p]
		var anchor: Vector2i = slot.get("anchor",game.cursor_cell() if game.targeting else world.lord.cell if p.order=="follow" else p.target)
		anchors[anchor] = true
		var tint := GOLD if p==game.selected else ICE
		var last := iso(p.cell)
		for cell in slot.path:
			var point := iso(cell)
			var heading := (point-last).normalized()
			var mid := last.lerp(point,0.5)
			draw_line(last,point,Color(INK,0.6),4,true)
			draw_line(last,point,tint,1.8,true)
			for side in [-1,1]:
				draw_line(mid,mid-heading*5+heading.orthogonal()*side*4,tint,2,true)
			last = point
		diamond(last,TILE*0.68,Color(tint,0.26),tint,2)
	for anchor in anchors:
		diamond(iso(anchor),TILE,Color(GOLD,0.24),GOLD,3)

func draw_zone(zone: Dictionary):
	var r: int = zone.radius
	var tint: Color = world.logistics.COLORS[zone.color]
	var area: Rect2i = zone.bounds if zone.bounds.has_area() else Rect2i(zone.center-Vector2i.ONE*r,Vector2i.ONE*(2*r+1))
	for x in range(area.position.x,area.end.x):
		for y in range(area.position.y,area.end.y):
			var cell := Vector2i(x,y)
			if not world.MAP.has_point(cell) or not world.food.inside(world,zone,cell):
				continue
			var point := iso(cell)
			diamond(point,TILE,Color(tint,0.15),Color(tint,0.21))
			for dir in [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
				if not world.MAP.has_point(cell+dir) or not world.food.inside(world,zone,cell+dir):
					var edge := point+iso(dir)*0.5
					var side := Vector2(1,-1) if dir.x else Vector2.ONE
					draw_line(edge-side*TILE*0.5,edge+side*TILE*0.5,tint,2.4,true)
	var mark := iso(area.get_center())
	diamond(mark,TILE,Color(tint,0.2),tint,3)
	label(mark-Vector2(0,39),zone.name,18,tint,true,true)

func draw_yards():
	for cell in world.logistics.yards:
		var yard: Dictionary = world.logistics.yards[cell]
		var pos := iso(cell)
		diamond(pos,TILE,Color("734327"),GOLD,2)
		for i in range(-1,2):
			var v := Vector2(6,-3)*i
			draw_line(pos+v-Vector2(13,6),pos+v+Vector2(13,6),Color("cc9054"),3)
		draw_line(pos-Vector2(15,0),pos-Vector2(15,39),INK,4)
		draw_colored_polygon(PackedVector2Array([pos+Vector2(-14,-38),pos+Vector2(12,-32),pos+Vector2(-14,-23)]),ICE)
		if yard.logs:
			wood_icon(pos+Vector2(-3,-8),0.94)
		if yard.berries:
			supply_icon(0,pos+Vector2(7,3),23)
		label(pos+Vector2(0,27),"%d/%d" % [yard.berries+yard.logs,world.rules.yard_capacity],15,GOLD,true,true)

func draw_supplies():
	var food = world.food
	var hover: Vector2i = game.resource_at()
	if game.zone_open:
		draw_zone(game.draft)
		if game.outlining:
			diamond(iso(game.cursor_cell()),TILE,Color(ICE,0.24),ICE,3)
	elif game.overlay=="yard":
		diamond(iso(world.plot_center()),TILE*world.plot.size.x,Color(ICE,0.1),ICE,2)
		diamond(iso(game.cursor_cell()),TILE,Color(GOLD,0.6),GOLD,3)
	elif not game.details and not game.results and (game.selected or game.show_zones):
		for zone in world.logistics.zones(world).values():
			if zone.visible and (game.show_zones or game.members.any(func(p): return is_same(p.zone,zone))):
				draw_zone(zone)
	if game.work_mode=="mine" and not game.zone_open:
		for cell in food.mineral_cells(world):
			if world.scout.known.has(cell):
				diamond(iso(cell),TILE*1.35,Color("85ffe832"),GOLD if hover==cell else ICE,2)
	var offsets := [Vector2(-16,-11),Vector2(-5,-19),Vector2(9,-24),Vector2(18,-12),Vector2(2,-6)]
	for cell in food.ripe:
		if not world.scout.known.has(cell):
			continue
		var pos := iso(cell)
		if not Rect2(-90,-90,1620,1000).has_point(to_global(pos)):
			continue
		var amount: int = food.ripe[cell]
		spot(self,pos+Vector2(3,3),Vector2(33,9),Color("0e304b66"))
		for i in range(-2,3):
			var leaf := pos+Vector2(9*i,-18+absi(i)*5)
			spot(self,leaf,Vector2(14,14),Color("105342"))
			spot(self,leaf-Vector2(1,6),Vector2(10,10),Color("218657"))
			spot(self,leaf-Vector2(4,10),Vector2(5,5),Color("4cb054"))
		if game.work_mode=="gather" and amount>0 and not game.zone_open:
			diamond(pos,TILE*1.35,Color("85ffe832"),ICE,2)
		if game.over_field() and not game.zone_open and not game.modal and hover==cell:
			diamond(pos,TILE*1.42,Color("ffee7831"),GOLD,2)
		for i in ceili(float(amount)*offsets.size()/world.rules.berry_max):
			var dot: Vector2 = pos+offsets[i]
			spot(self,dot,Vector2(5,5),Color("ef3432"))
			spot(self,dot-Vector2(1,2),Vector2(1.8,1.8),Color("ff9866"))
	for cell in food.ground:
		if not world.scout.known.has(cell):
			continue
		var pos := iso(cell)+Vector2(24,12)
		supply_icon(0,pos,35)
		label(pos+Vector2(19,1),str(food.ground[cell]),16,GOLD,true,true)
	draw_timber(hover)

func draw_timber(hover: Vector2i):
	for cell in world.wood.trees:
		if not world.scout.known.has(cell):
			continue
		var pos := iso(cell)
		if not Rect2(-90,-90,1620,1000).has_point(to_global(pos)):
			continue
		var t: Dictionary = world.wood.trees[cell]
		if t.stage!="fell":
			oval(pos,Vector2(21,8),Color("34232c"))
			if not t.get("detached",false):
				draw_line(pos,pos-Vector2(0,13),Color("7d4125"),29)
				for i in 3:
					oval(pos-Vector2(0,13),Vector2(17,8)*(1.0-i*0.26),[Color("4b2a1c"),Color("ffcd75"),Color("c27a3c")][i])
			if t.stage=="process":
				var tip := pos+Vector2(32,8)
				draw_line(pos-Vector2(30,20),tip,Color("422619"),22,true)
				draw_line(pos-Vector2(30,22),tip-Vector2(0,2),Color("a25b35"),16,true)
				draw_line(pos-Vector2(30,26),tip-Vector2(0,6),Color("d8944b"),4,true)
				draw_circle(tip,10,Color("472117"))
				draw_circle(tip,8,Color("ffc377"))
				draw_circle(tip,5,Color("be7439"))
		if game.work_mode=="chop" and not game.zone_open:
			diamond(pos,TILE*1.14,Color("56fff424"),ICE,1.8)
		if (hover==cell and game.over_field() and not game.modal) or (game.object_open and cell==game.menu_target):
			diamond(pos,TILE*1.22,Color("ffdd552e"),GOLD,2.4)
		if t.done>0 or t.stage=="process":
			var bar_pos := pos+Vector2(-32,14)
			draw_rect(Rect2(bar_pos-Vector2(2,2),Vector2(68,10)),INK)
			draw_rect(Rect2(bar_pos,Vector2(64,6)),Color("284756"))
			draw_rect(Rect2(bar_pos,Vector2(64.0*t.done/t.data[t.stage],6)),GOLD)

func pile_position(cell: Vector2i) -> Vector2:
	var pos := iso(cell)
	var best := -1.0
	var offset := Vector2(26,-3)
	for direction in [Vector2(26,-3),Vector2(-30,-4),Vector2(35,12),Vector2(-36,10)]:
		var point: Vector2 = pos+direction
		var gap := point.distance_squared_to(hero_pos-Vector2(0,22))
		for p in world.residents:
			gap = minf(gap,point.distance_squared_to(person_position(p)-Vector2(0,18)))
		if gap>best:
			offset = direction
			best = gap
		if gap>42*42:
			break
	return pos+offset

func draw_piles():
	for cell in world.inventory.ground:
		if not world.scout.known.has(cell):
			continue
		var at := pile_position(cell)+Vector2(0,-17)
		diamond(at,Vector2(21,17),INK,GOLD)
		item_icon(world.inventory.ground[cell][0].id,at,0.8)
	for cell in world.wood.ground:
		if not world.scout.known.has(cell):
			continue
		var pos := pile_position(cell)
		wood_icon(pos,1.5)
		label(pos+Vector2(24,10),str(world.wood.ground[cell]),16,GOLD,true,true)

func _draw():
	var focus: Vector2i = game.cursor_cell()
	var build: String = game.build
	var land := TILE * float(world.plot.size.x)
	var center := iso(world.plot_center())
	var glow := 0.65 + 0.2 * sin(clock*2)
	var sunlight: Vector4 = world.cycle.light()
	var cast: Vector2 = world.cycle.shadow()
	var lamps := sunlight.w+sunlight.z*0.5
	var shadows := [hero_pos]
	for p in world.residents:
		shadows.append(person_position(p))
	for pos in shadows:
		var shadow := PackedVector2Array()
		for q in [Vector2(-10,0),Vector2(-6,0.36),Vector2(-15,0.57),Vector2(-7,0.68),Vector2(-6,0.81),Vector2(6,0.81),Vector2(7,0.68),Vector2(15,0.57),Vector2(6,0.36),Vector2(10,0),Vector2(0,0.25)]:
			shadow.append(pos+cast*q.y+Vector2(q.x,0))
		draw_colored_polygon(shadow,Color("150d403c"))
	for y in range(world.MAP.position.y,world.MAP.end.y):
		var water := Vector2i(world.bank(y),y)
		if world.scout.known.has(water) and world.objects.get(water)=="~":
			var glint := iso(water)+Vector2(9*sin(y*13.2),5*cos(y*3.1))
			var light := pow(maxf(0,sin(y*7.7+clock*2.7)),6)
			draw_line(glint,glint+Vector2(10,1),Color(PALE,light),2,true)
	if lamps>0.01:
		for i in 44:
			var at := iso(Vector2(sin(i*42.1)*10,cos(i*13.9)*10))+Vector2(sin(clock+i)*9,cos(clock*1.12+i)*6)
			var pulse := lamps*absf(sin(clock*0.9+i))
			draw_circle(at,6,Color("fee653",0.15*pulse))
			draw_circle(at,1.8,Color("fff994",pulse))
	if world.dome_end > 0:
		# Circumscribe the square, including the corners of the estate.
		draw_set_transform(center, 0, Vector2(1,0.5))
		for w in [36,24,14,7,3]:
			draw_circle(Vector2.ZERO,land.x,Color(0.1,1,1,glow*3/w),false,w,true)
		draw_circle(Vector2.ZERO,land.x,Color("d4ffff"),false,1.8,true)
		draw_set_transform(Vector2.ZERO)
	if world.cycle.night and not game.grid and build=="" and not game.territory and game.work_mode=="":
		# У кромки опасной зоны показываем точную границу клеток под аркой купола.
		diamond(center,land,Color.TRANSPARENT,Color("3ef3ff28"),6)
		diamond(center,land,Color.TRANSPARENT,Color("89f9ffc9"),1.4)
	if game.grid or build != "" or game.territory or game.work_mode!="":
		diamond(center, land, Color("a6ffec0d"), ICE, 2)
		if game.grid:
			for i in range(1,world.plot.size.x):
				var t: float = float(i)/world.plot.size.x
				for sign_x in [-1,1]:
					var start := center+Vector2(sign_x*land.x*(1-t),-land.y*t)
					draw_line(start,start+Vector2(-sign_x*land.x,land.y),Color("ccfff344"),1,true)
	draw_supplies()
	if game.dropping:
		var r: int = world.rules.inventory_radius
		for x in range(-r,r+1):
			for y in range(-r,r+1):
				var cell: Vector2i = world.lord.cell+Vector2i(x,y)
				if world.inventory.drop_error(world,cell,game.basket)=="":
					diamond(iso(cell),TILE,Color("53f7fc88") if cell==focus else Color("28d4ff33"),ICE,2)
	if game.over_field() and not game.modal and not game.zone_open and (not game.inspecting() or game.targeting):
		if build == "" and world.scout.known.has(focus):
			diamond(iso(focus),TILE,Color("e9ffef2d"),PALE if world.free_cell(focus) else Color.SALMON,1.5)
		elif build != "":
			var good: bool = world.placement_error(build,focus).is_empty()
			var col := Color("71ffb4") if good else Color("ff7566")
			diamond(iso(focus), TILE*float(world.footprint(build,focus).size.x),Color(col,0.35),col,3)
			structure(build,iso(focus),Color(col,0.72))
	for point in game.route:
		spot(self,iso(point),Vector2(5,3),GOLD)
	if not game.route.is_empty():
		diamond(iso(game.route.back()),TILE,Color.TRANSPARENT,GOLD,2)
	draw_routes()
	draw_yards()
	var order: Array = world.placed.keys()
	order.sort_custom(func(a,b): return iso(world.placed[a]).y < iso(world.placed[b]).y)
	for id in order:
		if id == "dome" and world.dome_end == 0:
			continue
		var point := iso(world.placed[id])
		var width: float = world.buildings[id].width
		oval(point+Vector2(5,4),Vector2(width*0.52,width*0.16), Color("092e4577"))
		var hidden := absf(hero_pos.x-point.x) < width*0.46 and hero_pos.y < point.y and hero_pos.y > point.y-width
		for p in world.residents:
			var offset := person_position(p)-point
			if absf(offset.x)<width*0.46 and offset.y<0 and offset.y>-width:
				hidden = true
				break
		if id!="dome":
			oval(point+cast*0.82,Vector2(width*0.46,width*0.17),Color("140f3c45"))
		var shade := Color.WHITE.lerp(Color("ffcea4"),sunlight.z).lerp(Color("9096cf"),sunlight.w)
		shade.a = 0.55 if hidden else 1.0
		structure(id,point,shade)
		if id=="house" and lamps>0.01:
			for window in [Vector2(-60,-46),Vector2(-29,-38),Vector2(13,-32),Vector2(65,-53)]:
				for radius in [38,22,12,6]:
					draw_circle(point+window,radius,Color(1,0.58,0.13,lamps*shade.a*3.1/radius))
		if id=="portal":
			for radius in [96,72,48,31]:
				draw_circle(point-Vector2(0,45),radius,Color(0.06,0.91,1,lamps*shade.a*6.0/radius))
		if id == "portal" or id == "dome":
			for i in 10:
				var pos := point+Vector2(sin(i*12.3)*width*0.38, -fmod(clock*23+i*17,width*0.72))
				diamond(pos,Vector2(2,4),Color(ICE,glow))
	game.draw_sites(self)
	for t in world.realms.s.towns.values():
		if not t.contact or t.state in ["capital","ruins"]:
			continue
		var pos := iso(t.cell)
		var hue := ICE if t.state=="owned" or t.ally else Color("ff715c") if t.war else GOLD
		diamond(pos,TILE*(2*world.rules.realm_radius+1),Color(hue,0.07),hue,2)
		structure("house",pos,Color.WHITE)
		label(pos-Vector2(0,169),t.region+"  ·  "+str(t.core)+" ОЗ",20,hue,true,true)
	for cell in world.front.s.dens:
		if world.scout.known.has(cell) and on_screen(iso(cell)):
			ENCOUNTERS.den(self,cell,world.front.s.dens[cell])
	for row in world.army.s.fallen.values():
		if row.home or row.carrier or not on_screen(iso(row.cell)):
			continue
		var point := iso(row.cell)
		var hue := GOLD if row.dead else Color("ff505d")
		oval(point,Vector2(19,10),INK)
		draw_line(point-Vector2(9,0),point+Vector2(9,0),hue,5)
		draw_line(point-Vector2(0,9),point+Vector2(0,9),hue,5)
		if world.army.s.fallen.size()<=3 or game.cursor_cell()==row.cell:
			label(point-Vector2(0,21),row.first_name,16,hue,true,true)
	if game.arrival >= 0:
		portal_light(iso(world.placed.portal)-Vector2(0,51))
	var people: Array = world.residents.duplicate()
	people.sort_custom(func(a,b): return iso(a.cell).y < iso(b.cell).y)
	var lord_drawn := false
	for person in people:
		if not on_screen(person_position(person)):
			continue
		if person == game.selected:
			continue
		if not lord_drawn and iso(person.cell).y > hero_pos.y:
			draw_lord()
			lord_drawn = true
		draw_resident(person)
	if not lord_drawn:
		draw_lord()
	if game.selected:
		draw_resident(game.selected)
	draw_piles()
	draw_encounter()
	if game.arrival<0 and (not game.results or game.details):
		draw_names(people)

func on_screen(point: Vector2) -> bool:
	return Rect2(Vector2(-150,-150),get_viewport_rect().size+Vector2(300,300)).has_point(to_global(point))

const ENCOUNTERS = preload("res://art/encounters.tres")
const WOLF_ART = preload("res://art/wolf.tres")

# Разводим силуэты в ближнем бою. Подсветка остаётся на точной клетке.
func wolf_position() -> Vector2:
	return enemy_position(world.battle.wolf)

func enemy_position(p) -> Vector2:
	var pos := person_position(p)
	var offset := pos-hero_pos
	# Плавно разводим силуэты у лорда, в том числе при смене стороны.
	var separation := 1.0-smoothstep(30.0,65.0,absf(offset.y))
	pos.x += clampf(offset.x/32.0,-1,1)*maxf(0,78-absf(offset.x))*separation
	return pos

func encounter_position(cell: Vector2i) -> Vector2:
	var pos := iso(cell)
	var delta := pos-hero_pos
	if absf(delta.x)<78 and absf(delta.y)<60:
		pos.x = hero_pos.x+(-78 if delta.x<=0 else 78)
	return pos

func draw_encounter():
	var fight = world.battle
	for body in fight.bodies:
		if not on_screen(iso(body.cell)):
			continue
		var at := encounter_position(body.cell)
		var anchor := iso(body.cell)
		if at!=anchor:
			draw_line(at,anchor,GOLD,2,true)
		diamond(anchor,TILE,Color(GOLD,0.22),GOLD,2)
		if body.get("id","wolf")=="wolf":
			WOLF_ART.figure(self,at,1 if hero_pos.x>=at.x else -1,true,clock)
		else:
			oval(at,Vector2(23,9),INK)
			diamond(at-Vector2(0,8),Vector2(12,10),GOLD,INK,2)
		if fight.bodies.size()<=3 or (not fight.seen and body==fight.bodies.front()):
			label(at-Vector2(0,51),"Трофеи",17,GOLD,true,true)
	for guard in world.realms.guards:
		if not world.realms.hostile(guard) and on_screen(iso(guard.cell)) and world.scout.sees(world,guard.cell):
			var at := iso(guard.cell)
			world.professions.sword.art.figure(self,guard.wild.look,at,74)
			label(at-Vector2(0,86),guard.full_name,15,GOLD,true,true)
	for wolf in fight.visible:
		var pos := enemy_position(wolf)
		if not on_screen(pos):
			continue
		var side := 1 if hero_pos.x>=pos.x else -1
		if trails.has(wolf):
			var next: Vector2 = trails[wolf].front()
			side = 1 if next.x>=person_position(wolf).x else -1
		var tint := GOLD if wolf.wild.get("grade")=="leader" else Color("ef9eff") if wolf.wild.get("grade")=="elite" else Color("ff715c")
		oval(pos,Vector2(39,12),Color("142530ae"))
		var anchor := person_position(wolf)
		if anchor!=pos:
			draw_line(pos,anchor,tint,2,true)
		diamond(anchor,TILE,Color(tint,0.24),tint,2)
		if wolf.faction=="rival":
			world.professions.sword.art.figure(self,wolf.wild.look,pos,74)
		else:
			ENCOUNTERS.figure(self,wolf,pos,side,clock)
		var head := pos+Vector2(-side*12,-104 if wolf.wild.get("grade")=="leader" else -80)
		if game.ui.hp:
			draw_rect(Rect2(head-Vector2(34,5),Vector2(68,10)),INK)
			draw_rect(Rect2(head-Vector2(32,3),Vector2(64.0*wolf.hp/wolf.max_hp,6)),tint)
		if game.ui.danger:
			if fight.visible.size()==1 or wolf==fight.focus():
				label(head-Vector2(0,13),wolf.full_name,16,tint,true,true)
	if game.rolling:
		for dir in [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
			var cell: Vector2i = world.lord.cell+dir
			if world.free_cell(cell):
				diamond(iso(cell),TILE,Color(ICE,0.48),ICE,2)

func portal_light(p: Vector2):
	var flash := exp(-game.arrival*3.0)+0.23
	for i in range(8,0,-1):
		draw_circle(p,19*i,Color(ICE,flash*0.15))
	for i in 24:
		var phase := fmod(game.arrival*1.6+i*0.13,1.0)
		if phase>0.95:
			continue
		var offset := Vector2.from_angle(i*2.4)*phase*135
		diamond(p+offset,Vector2(3,8)*(1.0-phase),Color.WHITE)

func draw_resident(person):
	var t: float = game.arrival_progress(world.newcomers.find(person)) if game.arrival>=0 and person in world.newcomers else 1.0
	if t <= 0:
		return
	var pos := person_position(person)
	if person.unit.wall:
		pos.y -= 33
	if person.unit.hero:
		diamond(pos-Vector2(0,87),Vector2(6,9),GOLD,INK)
	if t < 1:
		var origin := iso(world.placed.portal)-Vector2(0,18)
		var eased := smoothstep(0,1,t)
		pos = origin.lerp(pos,eased)-Vector2(0,36*sin(t*PI))
		for i in 6:
			diamond(pos+Vector2(sin(clock*6+i)*22,-fmod(clock*70+15*i,85)),Vector2(2,5),ICE)
	var active: bool = game.selected == person or person in game.members
	if active:
		oval(pos,Vector2(36,13),Color("42ffff55"))
		oval(pos,Vector2(31,10),ICE)
	oval(pos,Vector2(26,8),Color("173533aa"))
	var bob := absf(sin(clock*21))*4 if trails.has(person) else 0.0
	person.profession.art.figure(self,person.look,pos+Vector2(0,3-bob),78.0*minf(1,0.5+t*3),person.held_tool(world.wood.tools))
	if person.life.load>0:
		item_icon("stone",pos+Vector2(-12,-19),0.84)
	elif person.cargo>0 and person.logs:
		wood_icon(pos+Vector2(-10,-25-bob),1.2)
	elif person.cargo>0:
		supply_icon(0,pos+Vector2(-13,-12-bob),30)
	elif game.ui.fatigue and (person.recovering or person.order=="rest"):
		label(pos+Vector2(19,-61),"Z",17,GOLD,true,true)
	elif person.cutting!="" and person.axe>0:
		axe_icon(pos+Vector2(-20,-47),1.15)
	if game.ui.load and person.load_ratio()>1:
		label(pos+Vector2(26,-58),"!",25,Color("ff8768"),true,true)

func group_text(person) -> String:
	var numbers := PackedStringArray()
	if game.ui.group:
		for n in world.groups:
			if person.uid in world.groups[n]:
				numbers.append(str(n))
	return " ".join(numbers) if numbers.size()<=4 else numbers[0]+" +"+str(numbers.size()-1)

func work_ratio(cell: Vector2i) -> float:
	if world.wood.trees.has(cell):
		var tree: Dictionary = world.wood.trees[cell]
		return float(tree.done)/tree.data[tree.stage]
	if world.food.ripe.has(cell):
		return 1.0-float(world.food.ripe[cell])/world.rules.berry_max
	return 0.0

func work_bar(head: Vector2,cell: Vector2i):
	if game.ui.progress:
		draw_rect(Rect2(head+Vector2(-27,4),Vector2(54,6)),INK)
		draw_rect(Rect2(head+Vector2(-25,5),Vector2(50*work_ratio(cell),4)),ICE)

func status_lines(p) -> Array:
	var rows := []
	var ui: Dictionary = game.ui
	var group := group_text(p)
	var name_text: String = p.first_name if ui.name else ""
	if group!="":
		name_text += "  №"+group
	if name_text!="":
		rows.append(name_text)
	if ui.danger and world.battle.near(world,p):
		rows.append("Опасность!")
	if ui.danger and (p.life.hunger>0 or p.life.thirst>0):
		rows.append("Жажда" if p.life.thirst>0 else "Голод")
	if ui.job:
		rows.append(p.profession.title)
	if ui.action and p.order!="":
		rows.append(p.task)
	elif ui["free"] and p.order=="":
		rows.append("Свободен")
	if ui.fatigue and p.fatigue()>=2:
		rows.append("Устал" if p.fatigue()==2 else "Измотан")
	if ui.tool and (p.fetching or (p.order in ["chop","root"] and not p.delivering and world.wood.trees.has(p.target) and world.wood.tool_for(p,world.wood.trees[p.target].stage)=="")):
		rows.append("Нет топора")
	return rows

func draw_names(people: Array):
	var taken := [Rect2(hero_pos-Vector2(39,155),Vector2(78,163))]
	var hover = game.person_at(game.pointer) if game.over_field() and not game.details else null
	for p in people:
		taken.append(Rect2(person_position(p)-Vector2(21,77),Vector2(42,80)))
	for priority in [game.selected,hover]:
		if priority:
			people.erase(priority)
			people.push_front(priority)
	for person in people:
		var head := person_position(person)-Vector2(0,88)
		if game.zoom==0 and person!=hover and person!=game.selected:
			var group := group_text(person)
			if group!="":
				label(head,"№"+group,19,GOLD,true,true)
			continue
		var rows := status_lines(person)
		var line_height := 10+18*rows.size()
		var width := 88
		for row in rows:
			width = maxi(width,roundi(ThemeDB.fallback_font.get_string_size(row,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x)+8)
		var bounds := Rect2(head-Vector2(width*0.5,line_height),Vector2(width,line_height+10))
		if taken.any(func(rect): return rect.intersects(bounds)):
			var placed := false
			for offset in [Vector2(-22,0),Vector2(22,0),Vector2(0,-62),Vector2(-94,-48),Vector2(94,-48),Vector2(0,-115)]:
				var shifted := Rect2(bounds.position+offset,bounds.size)
				if (transform*shifted.position).y<game.top_edge():
					continue
				if not taken.any(func(rect): return rect.intersects(shifted)):
					draw_line(head,head+offset,Color(ICE,0.65),1.5,true)
					head += offset
					bounds = shifted
					placed = true
					break
			if not placed and person!=hover and person!=game.selected:
				continue
		taken.append(bounds)
		nameplate(person,head,person in game.members or person==game.selected,rows)

func nameplate(person, head: Vector2, active: bool, rows: Array):
	if game.ui.hp:
		draw_rect(Rect2(head-Vector2(27,4),Vector2(54,8)),INK)
		draw_rect(Rect2(head-Vector2(25,2),Vector2(50.0*person.hp/person.max_hp,4)),Color("97ed42"))
	if game.ui.grade:
		for i in world.ranks.keys().find(person.mastery)+1:
			diamond(head+Vector2(34+i*10,0),Vector2(5,6),GOLD,INK)
	for i in rows.size():
		var color := (ICE if active else Color.WHITE) if i==0 else GOLD
		label(head-Vector2(0,10+18*i),rows[i],16 if i==0 else 14,color,true,true)
	if (person.harvesting or person.cutting!="") and not person.delivering and world.March.distance(person.cell,person.target)<=1:
		work_bar(head,person.target)

func draw_lord():
	oval(hero_pos,Vector2(29,9),Color("16373499"))
	oval(hero_pos,Vector2(28,8),Color("ffe590"))
	oval(hero_pos,Vector2(25,6),Color("487561"))
	sprite(LORD,hero_pos+Vector2(0,5-stride),65)
	if not world.work.is_empty() and world.work.action in ["chop","root"]:
		var side := -1 if iso(world.work.cell).x<hero_pos.x else 1
		axe_icon(hero_pos+Vector2(side*29,-48+sin(clock*18)*5),1.35)
	var head := hero_pos-Vector2(0,103)
	if game.ui.hp:
		draw_rect(Rect2(head-Vector2(33,4),Vector2(66,9)),INK)
		draw_rect(Rect2(head-Vector2(31,2),Vector2(62.0*world.lord.hp/world.lord.max_hp,5)),Color("97ed42"))
	if not world.work.is_empty():
		work_bar(head,world.work.cell)
	if game.ui.fatigue and world.lord.fatigue()>=2:
		label(head+Vector2(-46,4),"Z",16,GOLD,true,true)
	if game.ui.name and game.zoom>0 and not game.results:
		label(head-Vector2(0,10),"Лорд",18,Color.WHITE,true,true)
	if game.ui.grade and game.zoom>0 and not game.results:
		for i in world.ranks.keys().find(world.lord.rank)+1:
			diamond(head+Vector2(40+10*i,0),Vector2(5,6),GOLD,INK)
	var crown := head-Vector2(0,41 if game.zoom and not game.results else 18)
	var pts := PackedVector2Array()
	for v in [Vector2(-12,-7),Vector2(-5,0),Vector2(0,-10),Vector2(5,0),Vector2(12,-7),Vector2(9,6),Vector2(-9,6),Vector2(-12,-7)]:
		pts.append(crown+v)
	draw_colored_polygon(pts,GOLD)
	draw_polyline(pts,Color("562b16"),2,true)

func structure(id: String, p: Vector2, tint: Color):
	var info: Dictionary = world.buildings[id]
	if id == "dome":
		beacon(p,info.width,tint)
	else:
		sprite(info.texture,p+Vector2(0,info.width*0.15),info.width,tint)

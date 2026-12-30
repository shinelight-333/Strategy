extends "res://game/painting.gd"

var game
var world
var hero_pos := Vector2.ZERO
var clock := 0.0

func _draw():
	var focus: Vector2i = game.cursor_cell()
	var build: String = game.build
	var land := TILE * float(world.plot.size.x)
	var glow := 0.65 + 0.2 * sin(clock*2)
	if world.dome_end > 0:
		# Circumscribe the square, including the corners of the estate.
		draw_set_transform(Vector2.ZERO, 0, Vector2(1,0.5))
		for w in [36,24,14,7,3]:
			draw_circle(Vector2.ZERO,land.x,Color(0.1,1,1,glow*3/w),false,w,true)
		draw_circle(Vector2.ZERO,land.x,Color("d4ffff"),false,1.8,true)
		draw_set_transform(Vector2.ZERO)
	if game.grid or build != "" or game.territory:
		diamond(Vector2.ZERO, land, Color("a6ffec0d"), ICE, 2)
		if game.grid:
			for i in range(1,world.plot.size.x):
				var t: float = float(i)/world.plot.size.x
				for sign_x in [-1,1]:
					var start := Vector2(sign_x*land.x*(1-t),-land.y*t)
					draw_line(start,start+Vector2(-sign_x*land.x,land.y),Color("ccfff344"),1,true)
	if game.over_field() and not game.modal and not game.inspecting():
		if build == "" and world.MAP.has_point(focus):
			diamond(iso(focus),TILE,Color("e9ffef2d"),PALE if world.free_cell(focus) else Color.SALMON,1.5)
		elif build != "":
			var good: bool = world.placement_error(build,focus).is_empty()
			var col := Color("71ffb4") if good else Color("ff7566")
			diamond(iso(focus), TILE*float(world.footprint(build,focus).size.x),Color(col,0.35),col,3)
			structure(build,iso(focus),Color(col,0.72))
	for point in game.route:
		oval(iso(point),Vector2(5,3),GOLD)
	if not game.route.is_empty():
		diamond(iso(game.route.back()),TILE,Color.TRANSPARENT,GOLD,2)
	var order: Array = world.placed.keys()
	order.sort_custom(func(a,b): return iso(world.placed[a]).y < iso(world.placed[b]).y)
	for id in order:
		if id == "dome" and world.dome_end == 0:
			continue
		var point := iso(world.placed[id])
		var width: float = world.buildings[id].width
		oval(point+Vector2(5,4),Vector2(width*0.52,width*0.16), Color("092e4577"))
		var hidden := absf(hero_pos.x-point.x) < width*0.46 and hero_pos.y < point.y and hero_pos.y > point.y-width
		structure(id,point,Color(1,1,1,0.55 if hidden else 1.0))
		if id == "portal" or id == "dome":
			for i in 10:
				var pos := point+Vector2(sin(i*12.3)*width*0.38, -fmod(clock*23+i*17,width*0.72))
				diamond(pos,Vector2(2,4),Color(ICE,glow))
	if game.arrival >= 0:
		portal_light(iso(world.placed.portal)-Vector2(0,51))
	var people: Array = world.residents.duplicate()
	people.sort_custom(func(a,b): return iso(a.cell).y < iso(b.cell).y)
	var lord_drawn := false
	for person in people:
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

func portal_light(p: Vector2):
	var flash := exp(-game.arrival*3.0)+0.23
	for i in range(8,0,-1):
		draw_circle(p,19*i,Color(ICE,flash*0.15))
	for i in 24:
		var phase := fmod(game.arrival*1.6+i*0.13,1.0)
		var offset := Vector2.from_angle(i*2.4)*phase*135
		diamond(p+offset,Vector2(3,8)*(1.0-phase),Color.WHITE)

func draw_resident(person):
	var t: float = game.arrival_progress(person.uid-1)
	if t <= 0:
		return
	var pos := iso(person.cell)
	if t < 1:
		var origin := iso(world.placed.portal)-Vector2(0,18)
		var eased := smoothstep(0,1,t)
		pos = origin.lerp(pos,eased)-Vector2(0,36*sin(t*PI))
		for i in 6:
			diamond(pos+Vector2(sin(clock*6+i)*22,-fmod(clock*70+15*i,85)),Vector2(2,5),ICE)
	var active: bool = game.selected == person
	if active:
		oval(pos,Vector2(36,13),Color("42ffff55"))
		oval(pos,Vector2(31,10),ICE)
	oval(pos,Vector2(26,8),Color("173533aa"))
	person.profession.art.figure(self,person.look,pos+Vector2(0,3),78.0*minf(1,0.5+t*3))
	if game.arrival >= 0 or ((game.zoom==0 or game.results) and not active):
		return
	var head := pos-Vector2(0,85)
	draw_rect(Rect2(head-Vector2(27,4),Vector2(54,8)),INK)
	draw_rect(Rect2(head-Vector2(25,2),Vector2(50.0*person.hp/person.max_hp,4)),Color("97ed42"))
	diamond(head+Vector2(34,0),Vector2(5,6),GOLD,INK)
	label(head-Vector2(0,10),person.first_name,16,ICE if active else Color.WHITE,true,true)

func draw_lord():
	oval(hero_pos,Vector2(29,9),Color("16373499"))
	oval(hero_pos,Vector2(28,8),Color("ffe590"))
	oval(hero_pos,Vector2(25,6),Color("487561"))
	var bob := absf(sin(clock*19))*4 if hero_pos.distance_to(iso(world.lord.cell)) > 1 else 0.0
	sprite(LORD,hero_pos+Vector2(0,5-bob),65)
	var head := hero_pos-Vector2(0,103)
	draw_rect(Rect2(head-Vector2(33,4),Vector2(66,9)),INK)
	draw_rect(Rect2(head-Vector2(31,2),Vector2(62.0*world.lord.hp/world.lord.max_hp,5)),Color("97ed42"))
	if game.zoom > 0 and not game.results:
		label(head-Vector2(0,10),"Лорд",18,Color.WHITE,true,true)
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

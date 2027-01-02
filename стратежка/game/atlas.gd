extends "res://game/painting.gd"

# Оба вида показывают одну и ту же карту с общей системой координат.
var game
var w
var small := false
var area: Control
var level := 0
var center := Vector2.ZERO
var factor := 1.0
var mid := Vector2.ZERO
var stamp := []
var ground := preload("res://game/painting.gd").new()
var ground_stamp := []
var frame := Node2D.new()
var view := Rect2()

func attach(owner_game, compact: bool):
	game = owner_game
	w = game.world
	small = compact
	area = Control.new()
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.clip_contents = true
	area.visible = false
	game.add_child(area)
	area.add_child(self)
	ground.show_behind_parent = true
	add_child(ground)
	ground.draw.connect(draw_ground)
	add_child(frame)
	frame.draw.connect(draw_view)

func invalidate():
	stamp.clear()

func layout():
	if small:
		area.visible = not (game.modal or game.bag_open or game.zone_open or game.shop_open or game.overlay!="" or game.estate_page!="" or game.plan_id!="" or w.lord.hp<=0)
		var s: float = game.ui_scale("mini")
		area.position = Vector2(7*s,810-143*s)
		area.size = Vector2(262,136)
		area.scale = Vector2.ONE*s
	else:
		area.visible = game.desk=="map"
		area.position = Vector2(82,132)
		area.size = Vector2(925,453)
	if area.visible:
		factor = minf(0.078,5.25/w.MAP.size.x) if small else [minf(0.275,18.0/w.MAP.size.x),0.58,0.94][level]
		mid = area.size*0.5-center*factor
		var upper := Vector2(game.to_local(Vector2.ZERO).x,game.top_edge())
		var next := Rect2(mid+game.on_map(upper)*factor,Vector2(1440/game.scale.x,game.field_bottom()-upper.y)*factor/game.field.scale.x)
		if next!=view:
			view = next
			frame.queue_redraw()
		var state := [w.turn,w.lord.cell,w.lord.ap,w.scout.revision,w.wood.revision,
			w.placed.size(),w.residents.size(),game.arrival>=0,game.route.size(),game.selected,game.ui.duplicate()]
		if not small or stamp!=state:
			stamp = state
			var background := [mid,factor,w.scout.revision,w.wood.revision,w.plot,game.ui.resources,game.ui.areas,game.ui.border]
			if game.ui.areas:
				for zone in w.logistics.zones(w).values():
					background.append([zone.visible,zone.center,zone.bounds,zone.radius,zone.outside,zone.color])
			if not small or background!=ground_stamp:
				ground_stamp = background
				ground.queue_redraw()
			queue_redraw()
	else:
		invalidate()

func draw_view():
	frame.draw_rect(view,Color("ffffff0b"),true)
	frame.draw_rect(view,Color("ffffffcc"),false,1 if small else 2)

func point(cell: Vector2i) -> Vector2:
	return mid+iso(cell)*factor

func cell_at(screen: Vector2) -> Vector2i:
	return unproject((to_local(game.to_global(screen))-mid)/factor)

func person_at(screen: Vector2):
	if not game.ui.residents or small:
		return null
	var near
	var best := 12.0
	for p in w.residents:
		var distance := point(p.cell).distance_to(to_local(game.to_global(screen)))
		if distance<best:
			best = distance
			near = p
	return near

func zoom_at(change: int, screen: Vector2):
	var before := (to_local(game.to_global(screen))-mid)/factor
	level = clampi(level+change,0,2)
	layout()
	var after := (to_local(game.to_global(screen))-mid)/factor
	pan(before-after)

func pan(delta: Vector2):
	var cell := unproject(center+delta)
	if level==0:
		center = Vector2.ZERO
	elif w.MAP.has_point(cell):
		center += delta
	else:
		center = iso(cell.clamp(w.MAP.position,w.MAP.end-Vector2i.ONE))
	layout()

func draw_ground():
	var ui: Dictionary = game.ui
	var land := TILE*float(w.MAP.size.x)*factor
	ground.diamond(mid,land,Color("22594e"),Color("266759"))
	for i in 12:
		ground.diamond(mid,land*(0.98-0.058*i),Color("22594e").lerp(Color("a7d452"),i/11.0))
	var river := PackedVector2Array()
	for y in range(w.MAP.position.y,w.MAP.end.y):
		river.append(point(Vector2i(w.bank(y),y))+TILE*0.5*factor)
	ground.draw_polyline(river,Color("32646c"),maxf(3,53*factor),true)
	ground.draw_polyline(river,Color("52cfdf"),maxf(2,42*factor),true)
	var bridge := point(Vector2i(w.bank(3),3))
	ground.draw_line(bridge-TILE*factor,bridge+TILE*factor*2,Color("96552d"),maxf(3,38*factor),true)
	ground.draw_line(bridge-TILE*factor,bridge+TILE*factor*2,Color("edb25e"),maxf(2,26*factor),true)
	w.scout.paint(ground,mid,factor)
	if ui.resources:
		terrain()
	if ui.areas:
		for zone in w.logistics.zones(w).values():
			if zone.visible:
				draw_area(zone)
	if ui.border:
		var border := TILE*float(w.plot.size.x)*factor
		var origin := mid+iso(w.plot_center())*factor
		ground.diamond(origin,border,Color.TRANSPARENT,ICE,1 if small else 2.5)
		if not small:
			for dir in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
				ground.diamond(origin+border*dir,Vector2(5,5),INK,ICE,2)

func _draw():
	var ui: Dictionary = game.ui
	if ui.resources:
		piles()
	if ui.routes:
		for p in game.map_paths:
			var last := point(p.cell)
			var color := GOLD if p==game.selected or p==w.lord else PALE
			for c in game.map_paths[p]:
				var next := point(c)
				draw_line(last,next,INK,2 if small else 4,true)
				draw_line(last,next,color,1 if small else 2,true)
				if not small:
					draw_circle(next,2.4,color)
				last = next
			diamond(last,Vector2(2,2) if small else Vector2(6,5),INK,color)
	if ui.buildings:
		for t in w.realms.s.towns.values():
			if t.contact and t.state not in ["ruins","capital"]:
				var tint := ICE if t.state=="owned" or t.ally else Color("ff715c") if t.war else GOLD
				diamond(point(t.cell),Vector2(5,5) if small else Vector2(14,11),tint,INK,2)
				if not small:
					label(point(t.cell)+Vector2(0,-16),t.region,15,tint,true)
		for cell in w.estate.s.sites:
			var site: Dictionary = w.estate.s.sites[cell]
			diamond(point(cell),TILE*factor*w.estate.area(site.id,cell).size.x,GOLD if site.done else MUTED)
		for id in w.placed:
			if id=="dome" and w.dome_end<=0:
				continue
			var pos := point(w.placed[id])
			if small:
				diamond(pos,Vector2(4,4),Color.WHITE,INK)
			elif id=="dome":
				beacon(pos,34)
			else:
				sprite(w.buildings[id].texture,pos+Vector2(0,5),clampf(125*factor,35,87))
		for cell in w.logistics.yards:
			diamond(point(cell),Vector2(4,3) if small else Vector2(10,6),Color("be7632"),GOLD)
	if ui.enemies:
		for body in w.battle.bodies:
			diamond(point(body.cell),Vector2(4,4) if small else Vector2(9,8),GOLD,INK)
	for cell in w.front.s.dens:
		if w.scout.known.has(cell):
			diamond(point(cell),Vector2(5,5) if small else Vector2(12,10),ICE if w.front.s.dens[cell].cave else GOLD,INK,2)
	for enemy in w.battle.visible:
		if not ui.enemies:
			break
		var marker := point(enemy.cell)
		var hue := Color("ff6655") if w.battle.seen else GOLD
		diamond(marker,Vector2(5,4) if small else Vector2(11,10),hue,INK,2)
		if not small:
			label(marker+Vector2(0,5),"!" if w.battle.seen else "×",16,INK,true)
	if ui.residents and game.arrival<0:
		for p in w.residents:
			var pos := point(p.cell)
			var active: bool = p in game.members
			draw_circle(pos,3 if small else 8,INK)
			draw_circle(pos,2.3 if small else 6,GOLD if active else ICE)
			if not small and active:
				draw_circle(pos,10,GOLD,false,1.5,true)
	if small:
		draw_circle(point(w.lord.cell),3.7,GOLD)
	else:
		sprite(LORD,point(w.lord.cell)+Vector2(0,3),32 if level>0 else 21)
	if small:
		return
	var hover = person_at(game.pointer)
	if hover:
		var at := (point(hover.cell)-Vector2(0,22)).clamp(Vector2(130,20),area.size-Vector2(130,16))
		label(at,hover.full_name+"   ·   "+hover.task,16,PALE,true,true)

func terrain():
	var size := clampf(30*factor,7,18)
	for cell in w.objects:
		var id: String = w.objects[cell]
		if id=="~" or not w.scout.known.has(cell):
			continue
		var p := point(cell)
		if not Rect2(-35,-35,area.size.x+70,area.size.y+70).has_point(p):
			continue
		var kind: String = w.wood.trees.get(cell,{}).get("stage","")
		if small:
			spot(ground,p,Vector2(2.4,2.4),Color("154f40") if kind=="fell" else Color("ad3744") if id=="B" else MUTED)
		elif id=="B":
			ground.draw_circle(p,6,Color("215639"))
			if w.food.ripe.get(cell,0)>0:
				for d in [Vector2(-3,1),Vector2(1,-3),Vector2(3,2)]:
					ground.draw_circle(p+d,2.4,Color("ff4141"))
		elif id=="R":
			ground.item_icon("rock",p,0.46)
		elif kind=="fell":
			var dark := Color("125042")
			var tint := Color("4d9d43") if id=="O" else Color("80b93e")
			tint = tint.lerp(dark,clampf((Vector2(cell).length()-13)*0.035,0,0.8))
			var crown := p-Vector2(0,size)
			ground.draw_line(p,crown,Color("6d3e2f"),size*0.48)
			for d in [Vector2(-0.49,0),Vector2(0.47,0),Vector2(0,-0.48)]:
				ground.draw_circle(crown+d*size,size*0.66,dark)
			for d in [Vector2(-0.49,0),Vector2(0.47,0),Vector2(0,-0.48)]:
				ground.draw_circle(crown+(d-Vector2(0,0.19))*size,size*0.58,tint)
			ground.draw_circle(crown-Vector2(0.26,0.77)*size,size*0.39,tint.lightened(0.18))
		elif kind=="process":
			ground.wood_icon(p,0.7)
		else:
			ground.draw_circle(p,4,Color("8b5132"))

func piles():
	for pile in [w.food.ground,w.wood.ground,w.inventory.ground]:
		for cell in pile:
			if not w.scout.known.has(cell):
				continue
			if small:
				diamond(point(cell),Vector2(3,3),GOLD)
			else:
				var id: String = "berries" if is_same(pile,w.food.ground) else "logs" if is_same(pile,w.wood.ground) else pile[cell][0].id
				item_icon(id,point(cell),0.66)

func draw_area(zone: Dictionary):
	var r: int = zone.radius
	var tint: Color = w.logistics.COLORS[zone.color]
	var bounds: Rect2i = zone.bounds if zone.bounds.has_area() else Rect2i(zone.center-Vector2i.ONE*r,Vector2i.ONE*(2*r+1))
	bounds = bounds.intersection(w.MAP if zone.outside else w.plot)
	for x in range(bounds.position.x,bounds.end.x):
		for y in range(bounds.position.y,bounds.end.y):
			var cell := Vector2i(x,y)
			if not w.food.inside(w,zone,cell):
				continue
			var pos := point(cell)
			ground.diamond(pos,TILE*factor,Color(tint,0.32))
			for dir in [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
				if not w.food.inside(w,zone,cell+dir):
					var edge := pos+iso(dir)*factor*0.5
					var side := (Vector2(1,-1) if dir.x else Vector2.ONE)*TILE*factor*0.5
					ground.draw_line(edge-side,edge+side,tint,1 if small else 2,true)
	if not small and level>0 and bounds.has_area():
		var anchor := point(bounds.get_center())
		var side := 1 if anchor.x>=mid.x else -1
		var at := anchor+Vector2(side*72,45)
		ground.draw_line(anchor,at-Vector2(0,16),tint,1.3,true)
		ground.label(at,zone.name,16,tint,true,true)

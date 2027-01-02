extends RefCounted

# Память об открытой земле и текущий обзор существ независимы.
var known := {}
var revision := 0
var mist := {}

func setup(w):
	var start: Rect2i = w.plot.grow(w.rules.initial_survey)
	for y in range(start.position.y,start.end.y):
		for x in range(start.position.x,start.end.x):
			known[Vector2i(x,y)] = true
	rebuild(w.MAP)

func reveal(w, actor):
	var radius: int = w.cycle.visibility(w,actor)
	w.realms.explore(w,actor,radius)
	var changed := {}
	for y in range(-radius,radius+1):
		var span := floori(sqrt(radius*radius-y*y))
		for x in range(-span,span+1):
			var cell: Vector2i = actor.cell+Vector2i(x,y)
			if w.MAP.has_point(cell) and not known.has(cell):
				known[cell] = true
				changed[cell.y] = true
	if not changed.is_empty():
		revision += 1
		for y in changed:
			rebuild_row(w.MAP,y)
	w.battle.observe(w)

func sees(w, cell: Vector2i) -> bool:
	if w.lord.hp>0 and w.lord.cell.distance_squared_to(cell)<=w.cycle.visibility(w,w.lord)**2:
		return true
	var limit: int = w.rules.resident_sight+2*w.rules.tracker_sight
	for p in w.residents:
		var distance: int = p.cell.distance_squared_to(cell)
		if distance<=limit*limit and p.hp>0 and distance<=w.cycle.visibility(w,p)**2:
			return true
	return false

# Полосы для поля и обеих карт обновляются только при открытии новой земли.
func rebuild(bounds: Rect2i):
	revision += 1
	mist.clear()
	for y in range(bounds.position.y,bounds.end.y):
		rebuild_row(bounds,y)

func rebuild_row(bounds: Rect2i, y: int):
	var strips: Array[Rect2i] = []
	var start := bounds.position.x
	for x in range(start,bounds.end.x+1):
		if x==bounds.end.x or known.has(Vector2i(x,y)):
			if x>start:
				strips.append(Rect2i(start,y,x-start,1))
			start = x+1
	mist[y] = strips

func paint(canvas, center: Vector2, factor: float):
	for y in mist:
		paint_row(canvas,center,factor,y)

func paint_row(canvas, center: Vector2, factor: float, y: int):
	for strip in mist[y]:
		var points := PackedVector2Array()
		var a := Vector2(strip.position)-Vector2(0.5,0.5)
		var b := a+Vector2(strip.size)
		for p in [a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)]:
			points.append(center+canvas.iso(p)*factor)
		canvas.draw_colored_polygon(points,Color("10283b"))
		points.append(points[0])
		canvas.draw_polyline(points,Color("10283b"),1.4)

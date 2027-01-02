extends "res://game/painting.gd"

var world
var rng := RandomNumberGenerator.new()
var revision := -1
var exploration := -1
var sun_step := -1
var lighting := ShaderMaterial.new()
var light_stamp := []
const Paint = preload("res://game/painting.gd")
var haze := Node2D.new()
var edges := Node2D.new()
var grove := Node2D.new()
var fog_rows := {}
var scenery := {}

func _ready():
	add_child(haze)
	add_child(edges)
	add_child(grove)
	grove.y_sort_enabled = true
	var layer := Polygon2D.new()
	layer.polygon = PackedVector2Array([Vector2(-3200,-2200),Vector2(3200,-2200),Vector2(3200,2200),Vector2(-3200,2200)])
	lighting.shader = preload("res://art/daylight.gdshader")
	layer.material = lighting
	add_child(layer)
	_process(0.0)

func update_light():
	var stamp := [world.cycle.minutes,world.placed.size(),world.dome_end>0,world.plot.size.x]
	if light_stamp==stamp:
		return
	light_stamp = stamp
	lighting.set_shader_parameter("sky",world.cycle.light())
	lighting.set_shader_parameter("crimson",world.cycle.night)
	lighting.set_shader_parameter("dome",world.dome_end>0)
	lighting.set_shader_parameter("boundary",TILE*world.plot.size.x)
	lighting.set_shader_parameter("plot_center",iso(world.plot_center()))
	for id in ["house","portal"]:
		lighting.set_shader_parameter(id,iso(world.placed[id]) if world.placed.has(id) else Vector2(5000,5000))

func _process(_delta):
	update_light()
	var angle := floori(world.cycle.minute()/30.0)
	if exploration!=world.scout.revision:
		update_fog()
	if sun_step!=angle or revision!=world.wood.revision or exploration!=world.scout.revision:
		update_scenery(angle)
		sun_step = angle
		exploration = world.scout.revision
		revision = world.wood.revision

func update_fog():
	var rows: Dictionary = world.scout.mist
	for y in rows:
		if not fog_rows.has(y):
			var cover := Paint.new()
			var edge := Node2D.new()
			haze.add_child(cover)
			edges.add_child(edge)
			cover.draw.connect(world.scout.paint_row.bind(cover,Vector2.ZERO,1.0,y))
			edge.draw.connect(mist_edge.bind(edge,y))
			fog_rows[y] = {"cover":cover,"edge":edge,"stamp":[]}
		var row: Dictionary = fog_rows[y]
		# На мягкую кромку влияют также две соседние строки.
		var stamp := [rows.get(y-1),rows[y],rows.get(y+1)]
		if row.stamp!=stamp:
			row.stamp = stamp
			row.cover.queue_redraw()
			row.edge.queue_redraw()

func update_scenery(angle: int):
	for cell in scenery.keys():
		if not world.objects.has(cell) or not world.scout.known.has(cell):
			scenery[cell].node.queue_free()
			scenery.erase(cell)
	var cells: Dictionary = world.objects if world.objects.size()<world.scout.known.size() else world.scout.known
	for cell in cells:
		var kind: String = world.objects.get(cell,"")
		if kind not in ["R","T","O"] or not world.scout.known.has(cell):
			continue
		var t: Dictionary = world.wood.trees.get(cell,{})
		var stamp := [kind,t.get("stage"),t.get("size"),angle if kind!="R" else 0]
		if not scenery.has(cell):
			var node := Paint.new()
			node.position = iso(cell)
			grove.add_child(node)
			node.draw.connect(draw_object.bind(node,cell))
			scenery[cell] = {"node":node,"stamp":[]}
		if scenery[cell].stamp!=stamp:
			scenery[cell].stamp = stamp
			scenery[cell].node.queue_redraw()

func _draw():
	# The forest fades to blue beyond the playable cells.
	rng.seed = 223
	var size: int = world.MAP.size.x
	for i in range(size+25,size-1,-1):
		var shade := Color("071727").lerp(Color("214945"), (size+25-i)/26.0)
		diamond(Vector2.ZERO, TILE*i, shade)
		for side_x in [-1,1]:
			for side_y in [-1,1]:
				for n in 10:
					var t := rng.randf()
					var p := Vector2(side_x*t,side_y*(1-t))*TILE*i
					spot(self,p,Vector2(45,28),shade.lightened(0.035))
	rng.seed = 417
	diamond(Vector2.ZERO, TILE*size, Color("254554"))
	diamond(Vector2.ZERO,TILE*(2*world.rules.ancient_edge-1),Color("296253"))
	# Soft patches of sunlight across the meadow.
	for i in range(56,0,-1):
		spot(self,Vector2(-36,0), Vector2(17,9)*i, Color("aee46b0b"))
	var grass := PackedVector2Array()
	var flowers := PackedVector2Array()
	for i in 1450:
		var cell := Vector2(rng.randf_range(-31,31),rng.randf_range(-31,31))
		var p := iso(cell)
		var s := rng.randf_range(5,31)
		spot(self,p, Vector2(s*1.7,s*0.57), Color("dcff700e") if i%2 else Color("074d550a"))
		if i%4 == 0:
			for j in range(-2,3):
				var tip := p+Vector2(j*4,-9+absi(j)*2)
				grass.append(p+Vector2(j*2,0))
				grass.append(tip)
				if i%28==0:
					flowers.append(tip)
	draw_multiline(grass,Color("cbe977aa"),4,true)
	for tip in flowers:
		spot(self,tip,Vector2(3,3),Color("ffd8e5"))
		spot(self,tip,Vector2.ONE,Color("ffb64b"))
	var trail := PackedVector2Array()
	for i in range(-65,66):
		var x := i*0.48
		trail.append(iso(Vector2(x, sin(x*0.45)*1.3+2)) + Vector2(0,rng.randf_range(-2,2)))
	draw_polyline(trail, Color("b18c5a60"), 24, true)
	draw_polyline(trail, Color("e5c187bf"), 17, true)
	stream()

func draw_object(canvas, cell: Vector2i):
	var kind: String = world.objects.get(cell,"")
	spot(canvas,Vector2(16,6),Vector2(38,11),Color("10394655"))
	if kind=="R":
		rock(canvas,Vector2.ZERO,1)
		return
	var t: Dictionary = world.wood.trees.get(cell,{})
	if t.get("stage")!="fell":
		return
	var cast: Vector2 = world.cycle.shadow()
	canvas.draw_line(Vector2.ZERO,cast,Color("14184249"),16,true)
	spot(canvas,cast,Vector2(44,17),Color("19134140"))
	tree(canvas,kind=="O",t.size)
	if t.data.id=="A3":
		canvas.diamond(Vector2(0,-89),Vector2(6,10),GOLD,ICE,2)

func mist_edge(canvas: Node2D, y: int):
	# У каждой строки свой шум. Разведка не сдвигает туман по всей карте.
	var fog := RandomNumberGenerator.new()
	fog.seed = 7134+y
	for strip in world.scout.mist[y]:
		for x in range(strip.position.x,strip.end.x):
			var cell := Vector2i(x,y)
			var pos := iso(cell)
			if fog.randf()<0.07:
				spot(canvas,pos,Vector2(49,15),Color("42779617"))
				spot(canvas,pos+Vector2(40,2),Vector2(32,9),Color("42779615"))
			for direction in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				if world.scout.known.has(cell+direction):
					var edge := pos+iso(direction)*0.35
					for i in 3:
						spot(canvas,edge+Vector2(fog.randf_range(-10,10),0),Vector2(40-i*7,20-i*4),Color("16334c50"))

func stream():
	var route := PackedVector2Array()
	for y in range(world.MAP.position.y,world.MAP.end.y):
		route.append(iso(Vector2(world.bank(y)+0.5,y)))
	draw_polyline(route,Color("3c6f63"),70,true)
	draw_polyline(route,Color("88dada"),54,true)
	draw_polyline(route,Color("218acc"),46,true)
	draw_polyline(route,Color("43b6e4"),27,true)
	var ripples := PackedVector2Array()
	for p in route:
		for j in 3:
			var a: Vector2 = p + Vector2(rng.randf_range(-12,12),rng.randf_range(-10,10))
			ripples.append(a)
			ripples.append(a+Vector2(12,-2))
		if rng.randf() < 0.72:
			rock(self,p+Vector2(14,27)*(1 if rng.randf() > 0.5 else -1),0.54)
	draw_multiline(ripples,Color("ccffffaa"),1.7,true)
	var bridge := iso(Vector2(world.bank(3)+0.5,3))
	for n in range(-5,6):
		var c := bridge+Vector2(9,4.5)*n
		draw_line(c-Vector2(33,-16),c+Vector2(33,-16),Color("60382a"),10,true)
		draw_line(c-Vector2(32,-16),c+Vector2(32,-16),Color("d79b5e"),6,true)

func tree(canvas: Node2D, birch: bool, tier: int):
	var p := Vector2.ZERO
	var scale_factor := 0.53+tier*0.24
	# Низкий подлесок перед кустом оставляет видимой землю у его основания.
	for bush in world.food.ripe:
		var gap := canvas.position-iso(bush)
		if gap.y<=0 or gap.y>164 or absf(gap.x)>98:
			continue
		var beside := maxf(0,(absf(gap.x)-31)/59.0)
		var below := maxf(0,(gap.y-9)/124.0)
		scale_factor = minf(scale_factor,maxf(0.34,maxf(beside,below)))
	var crown := p-Vector2(0,81)*scale_factor
	var wood := Color("dbdfda") if birch else Color("714030")
	var shade := Color("8ba1b3") if birch else Color("462c2b")
	var width := (10 if birch else 16)*scale_factor
	canvas.draw_line(p,crown,shade,width,true)
	canvas.draw_line(p-Vector2(2,0),crown-Vector2(2,0),wood,width*0.6,true)
	for side in [-1,1]:
		var start := p.lerp(crown,0.41)
		canvas.draw_line(start,start+Vector2(side*27,-31)*scale_factor,wood,width*0.54,true)
		canvas.draw_line(p-Vector2(0,9),p+Vector2(side*width,1),shade,4,true)
	if birch and scale_factor>0.65:
		for i in 4:
			canvas.draw_line(p-Vector2(4,8+i*12),p-Vector2(-1,7+i*12),shade,3)
	var hues := [Color("68ab48"),Color("429858"),Color("579b3f"),Color("85bb43")]
	var green: Color = hues[absi(int(canvas.position.x/24+canvas.position.y/6))%4]
	if canvas.position.length() > 650:
		green = green.lerp(Color("124d4c"),0.54)
	var s := scale_factor*(0.84 if birch else 1.1)
	var lobes := [Vector2(-34,1),Vector2(-21,-14),Vector2(1,-21),Vector2(22,-12),Vector2(35,3),Vector2(16,9),Vector2(-10,8)]
	for layer in 3:
		for v in lobes:
			var q: Vector2 = crown+v*s
			if layer == 0:
				spot(canvas,q+Vector2(0,7)*s,Vector2(19,16)*s,green.lerp(Color("064443"),0.63))
			elif layer == 1:
				spot(canvas,q,Vector2(19,16)*s,green)
			elif v.x < 5 and v.y < 4:
				spot(canvas,q-Vector2(5,6)*s,Vector2(13,10)*s,green.lerp(Color("ddf361"),0.55))
	spot(canvas,crown-Vector2(0,5)*s,Vector2(24,18)*s,green)

func rock(canvas: Node2D, p: Vector2, s: float):
	spot(canvas,p,Vector2(23,10)*s,Color("33485b"))
	spot(canvas,p-Vector2(2,5)*s,Vector2(20,12)*s,Color("7684a6"))
	spot(canvas,p-Vector2(6,10)*s,Vector2(13,8)*s,Color("b3bad0"))
	spot(canvas,p-Vector2(9,14)*s,Vector2(6,2)*s,Color("efebdc"))

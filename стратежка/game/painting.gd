extends Node2D

var panel_transform := Transform2D.IDENTITY

# Общая маска для листвы, ягод, тумана и отметок пути на всех масштабах.
static var disc: ImageTexture

static func make_disc() -> ImageTexture:
	var mask := Image.create_empty(128,128,false,Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var radius := Vector2(x-63.5,y-63.5).length()
			mask.set_pixel(x,y,Color(1,1,1,clampf(63.5-radius,0,1)))
	mask.generate_mipmaps()
	return ImageTexture.create_from_image(mask)

func spot(canvas: Node2D, p: Vector2, radius: Vector2, tint: Color):
	if disc==null:
		disc = make_disc()
	canvas.draw_texture_rect(disc,Rect2(p-radius,radius*2),false,tint)

const TILE := Vector2(24, 12)
const GOLD := Color("ffda80")
const ICE := Color("70f7ff")
const PALE := Color("e4f6ff")
const MUTED := Color("9bbed5")
const INK := Color("07172b")
const PORTRAIT = preload("res://art/portrait.tres")
const LORD = preload("res://art/lord.tres")
const SUPPLIES = preload("res://art/harvest.tres")

func supply_icon(i: int, bottom: Vector2, width: float):
	sprite(SUPPLIES.get_frame_texture("default",i),bottom,width)

func wood_icon(pos: Vector2, size: float):
	for d in [Vector2(-5,3),Vector2(4,5),Vector2(0,-3)]:
		var tip: Vector2 = pos+(d+Vector2(5,2))*size
		var base := tip-Vector2(13,6)*size
		draw_line(base,tip,Color("3a2020"),12*size,true)
		draw_line(base,tip,Color("975028"),9*size,true)
		draw_line(base-Vector2(0,3)*size,tip-Vector2(0,3)*size,Color("e59345"),2*size,true)
		for i in 3:
			draw_circle(tip,(5.8-i*1.6)*size,[Color("562b21"),Color("ffda84"),Color("cc7937")][i],true,-1,true)

func axe_icon(pos: Vector2, size: float):
	var top := pos+Vector2(6,-8)*size
	for i in 2:
		draw_line(pos+Vector2(-9,12)*size,top+Vector2(3,-4)*size,Color("40202a") if i==0 else Color("eda957"),(6-i*3)*size,true)
	var blade := PackedVector2Array()
	for v in [Vector2(-7,-6),Vector2(6,2),Vector2(4,11),Vector2(-8,6),Vector2(-12,1),Vector2(-7,-6)]:
		blade.append(top+v*size)
	draw_colored_polygon(blade,Color("99c8dc"))
	draw_polyline(blade,INK,2*size,true)
	draw_line(blade[2]-Vector2(0,2)*size,blade[3]-Vector2(0,2)*size,Color.WHITE,2*size,true)

func item_icon(id: String, p: Vector2, s: float):
	match id:
		"berries": supply_icon(0,p+Vector2(0,19)*s,37*s)
		"logs","trunk": wood_icon(p,s)
		"axe": axe_icon(p,s)
		"horn": sprite(preload("res://art/commands.tres").get_frame_texture("default",2),p+Vector2(0,17)*s,34*s)
		"bow":
			draw_arc(p-Vector2(6,0)*s,17*s,-1.35,1.35,12,GOLD,4*s,true)
			draw_line(p-Vector2(2,17)*s,p+Vector2(-2,17)*s,PALE,1.5*s)
			draw_line(p-Vector2(14,0)*s,p+Vector2(16,0)*s,PALE,2*s)
			diamond(p+Vector2(14,0)*s,Vector2(5,3)*s,ICE)
		"gold_coin":
			draw_circle(p,13*s,Color("be7632"))
			draw_circle(p,10*s,GOLD)
			diamond(p,Vector2(5,7)*s,Color("ac6429"))
		"chest_reward":
			draw_rect(Rect2(p-Vector2(16,11)*s,Vector2(32,23)*s),Color("ad6031"))
			draw_rect(Rect2(p-Vector2(16,11)*s,Vector2(32,23)*s),GOLD,false,2*s)
			draw_line(p-Vector2(16,3)*s,p+Vector2(16,-3)*s,INK,2*s)
			diamond(p,Vector2(5,6)*s,GOLD,INK)
		"knife":
			draw_line(p+Vector2(-12,12)*s,p,Color("be7843"),5*s,true)
			draw_colored_polygon(PackedVector2Array([p+Vector2(-6,1)*s,p+Vector2(14,-15)*s,p+Vector2(9,-3)*s,p+Vector2(-1,6)*s]),PALE)
			draw_line(p+Vector2(-10,-3)*s,p+Vector2(3,10)*s,GOLD,3*s,true)
		"clothes","leather":
			var shape := PackedVector2Array()
			for v in [Vector2(-5,-13),Vector2(-12,-10),Vector2(-17,0),Vector2(-10,4),Vector2(-8,0),Vector2(-9,13),Vector2(9,13),Vector2(8,0),Vector2(10,4),Vector2(17,0),Vector2(12,-10),Vector2(5,-13),Vector2(0,-6),Vector2(-5,-13)]:
				shape.append(p+v*s)
			draw_colored_polygon(shape,Color("2d7f9c") if id=="clothes" else Color("af5b33"))
			draw_polyline(shape,PALE,s,true)
			draw_line(p+Vector2(-8,5)*s,p+Vector2(8,5)*s,GOLD,3*s,true)
		"water":
			draw_circle(p+Vector2(0,3)*s,13*s,INK)
			draw_circle(p+Vector2(0,3)*s,11*s,Color("1276ba"))
			draw_circle(p+Vector2(-3,0)*s,5*s,ICE)
			draw_rect(Rect2(p-Vector2(5,14)*s,Vector2(10,9)*s),Color("b1e6f4"))
			draw_rect(Rect2(p-Vector2(6,16)*s,Vector2(12,5)*s),GOLD)
		"rock","stone":
			draw_colored_polygon(PackedVector2Array([p+Vector2(-15,8)*s,p+Vector2(-9,-9)*s,p+Vector2(5,-12)*s,p+Vector2(15,9)*s,p+Vector2(-4,12)*s]),MUTED)
			draw_line(p+Vector2(-9,-9)*s,p+Vector2(4,-11)*s,PALE,3*s,true)
		"core": diamond(p,Vector2(11,17)*s,ICE,PALE,2)
		"heart","magic","hero_heart","den_core":
			var hue := Color("fb795f") if id in ["heart","hero_heart"] else Color("65d9ff")
			diamond(p,Vector2(12,16)*s,hue,INK,2)
			diamond(p-Vector2(2,3)*s,Vector2(6,9)*s,hue.lightened(0.65))
		"hide","fang","tusk":
			var path := PackedVector2Array()
			var shape := [-14,-13,-4,-10,5,-10,15,-14,10,-3,14,12,4,9,0,15,-5,9,-14,12,-10,-3] if id=="hide" else [-8,-14,7,-11,6,0,-1,10,-12,16,-6,3]
			for i in range(0,shape.size(),2):
				path.append(p+Vector2(shape[i],shape[i+1])*s)
			draw_colored_polygon(path,MUTED if id=="hide" else GOLD)
			path.append(path[0])
			draw_polyline(path,PALE,1.6,true)
		_:
			draw_rect(Rect2(p-Vector2(10,13)*s,Vector2(20,26)*s),GOLD)
			for y in [-12,12]:
				draw_line(p+Vector2(-14,y)*s,p+Vector2(14,y)*s,Color("c98840"),4*s,true)
			diamond(p,Vector2(6,7)*s,Color("b8452d"),PALE)

static func iso(cell: Vector2) -> Vector2:
	return Vector2(cell.x - cell.y, cell.x + cell.y) * TILE

static func unproject(point: Vector2) -> Vector2i:
	var p := point / TILE
	return Vector2i(roundi((p.x + p.y) / 2), roundi((p.y - p.x) / 2))

func diamond(p: Vector2, radius: Vector2, fill: Color, edge := Color.TRANSPARENT, width := 1.0):
	var x := Vector2(radius.x, 0)
	var y := Vector2(0, radius.y)
	var points := PackedVector2Array([p-x,p-y,p+x,p+y])
	if fill.a > 0:
		draw_colored_polygon(points, fill)
	if edge.a > 0:
		points.append(p-x)
		draw_polyline(points, edge, width, true)

func oval(p: Vector2, size: Vector2, color: Color):
	draw_set_transform_matrix(panel_transform*Transform2D(0,Vector2(1,size.y/size.x),0,p))
	draw_circle(Vector2.ZERO, size.x, color, true, -1, true)
	draw_set_transform_matrix(panel_transform)

func sprite(texture: Texture2D, at: Vector2, width: float, tint := Color.WHITE):
	var size := texture.get_size() * width / texture.get_width()
	draw_texture_rect(texture, Rect2(at-size*Vector2(0.5,1), size), false, tint)

func label(at: Vector2, title: String, size := 18, color := PALE, centered := false, outline := false):
	var font := ThemeDB.fallback_font
	if centered:
		at.x -= font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / 2
	if outline:
		draw_string_outline(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, INK)
	draw_string(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func beacon(p: Vector2, size: float, tint := Color.WHITE):
	var r := size / 2
	for i in range(5, 0, -1):
		oval(p, Vector2(1,0.82)*r*i*0.4, Color("1afaff18") * tint)
	oval(p, Vector2(r,r*0.42), Color("253b5a") * tint)
	oval(p-Vector2(0,4), Vector2(r,r*0.42), Color("82bace") * tint)
	oval(p-Vector2(0,5), Vector2(r*0.83,r*0.31), Color("25385c") * tint)
	diamond(p-Vector2(0,r*0.9), Vector2(0.44,0.86)*r, Color("1cd9ff")*tint, ICE*tint, 2)
	diamond(p-Vector2(0,r), Vector2(0.17,0.49)*r, Color.WHITE*tint)

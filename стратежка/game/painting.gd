extends Node2D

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
	draw_set_transform(p, 0, Vector2(1, size.y / size.x))
	draw_circle(Vector2.ZERO, size.x, color, true, -1, true)
	draw_set_transform(Vector2.ZERO)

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

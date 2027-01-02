extends "res://game/painting.gd"

const FRAME := Color("2188a2")
const NAVY := Color("07172df5")
const RED := Color("ff9980")
var buttons := {}
var pointer := Vector2.ZERO

func _init():
	# При дробном масштабе окна тонкие штрихи букв не должны пропадать.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

func fit_size(title: String, width: float, size: int) -> int:
	var length := ThemeDB.fallback_font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	return clampi(floori(size*width/maxf(1.0,length)),1,size)

func panel(rect: Rect2):
	draw_rect(rect,NAVY)
	draw_rect(rect.grow(-2),FRAME,false,1)
	draw_rect(rect.grow(-6),Color("194263"),false,1)
	for x in [-1,1]:
		for y in [-1,1]:
			var p := rect.get_center()+(rect.size/2-Vector2(6,6))*Vector2(x,y)
			diamond(p,Vector2(4,4),ICE)
			draw_line(p,p-Vector2(21*x,0),ICE,1.3)
			draw_line(p,p-Vector2(0,13*y),ICE,1.3)

func button(id: String, rect: Rect2, title: String, active := false, enabled := true):
	active = active and enabled
	var hover := enabled and rect.has_point(pointer)
	if enabled:
		buttons[id] = rect
	draw_rect(rect,Color("155168") if active or hover else Color("102b47"))
	draw_rect(rect,ICE if active or hover else FRAME if enabled else Color("203551"),false,1.5)
	if title.is_empty():
		return
	var color := GOLD if active else PALE if enabled else Color("91aec1")
	var center := rect.get_center()
	var width := rect.size.x-10
	var symbol := title.right(1)
	if symbol in ["⇧","⇥","↖","↘","↵"]:
		title = title.left(-1).strip_edges().trim_suffix("·").strip_edges()
		width -= 28
		center.x -= 14
		key_icon(symbol,Vector2(rect.end.x-17,center.y),color)
	var size := fit_size(title,width,19 if rect.size.y>=30 else 17)
	label(center+Vector2(0,roundf(size*0.34)),title,size,color,true)

func shortcut_hint(at: Vector2, title: String, size: int, color: Color):
	var index := title.find("⇥")
	if index<0:
		label(at,title,size,color,true)
		return
	var font := ThemeDB.fallback_font
	var left := title.left(index)
	var right := title.substr(index+1)
	var before := font.get_string_size(left,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	var after := font.get_string_size(right,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	at.x -= (before+after+26)/2
	label(at,left,size,color)
	key_icon("⇥",at+Vector2(before+13,-size*0.34),color)
	label(at+Vector2(before+26,0),right,size,color)

# У шрифтов подстановки стрелки часто занимают лишь половину строки.
func key_icon(symbol: String, center: Vector2, color: Color):
	var path: PackedVector2Array
	match symbol:
		"⇧":
			path = PackedVector2Array([Vector2(-4,8),Vector2(-4,0),Vector2(-9,0),Vector2(0,-9),Vector2(9,0),Vector2(4,0),Vector2(4,8),Vector2(-4,8)])
		"⇥":
			draw_line(center+Vector2(9,-9),center+Vector2(9,9),color,2.5,true)
			path = PackedVector2Array([Vector2(-10,0),Vector2(4,0),Vector2(-2,-6),Vector2(4,0),Vector2(-2,6)])
		"↵":
			path = PackedVector2Array([Vector2(8,-7),Vector2(8,1),Vector2(-8,1),Vector2(-2,-5),Vector2(-8,1),Vector2(-2,7)])
		_:
			var d := 7 if symbol=="↖" else -7
			path = PackedVector2Array([Vector2(d,d),Vector2(-d,-d),Vector2(d,-d),Vector2(-d,-d),Vector2(-d,d)])
	for i in path.size():
		path[i] += center
	draw_polyline(path,color,2.5,true)

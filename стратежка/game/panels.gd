extends "res://game/painting.gd"

const FRAME := Color("2188a2")
const NAVY := Color("07172df5")
const RED := Color("ff9980")
var buttons := {}
var pointer := Vector2.ZERO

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
	label(rect.get_center()+Vector2(0,6),title,17,GOLD if active else PALE if enabled else Color("7495a9"),true)

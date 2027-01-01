extends Resource

# Силуэт смотрит вправо. Лапы дальней стороны темнее ближних.
func shape(c, coords: Array, color: String, edge := false):
	var points := PackedVector2Array()
	for i in range(0,coords.size(),2):
		points.append(Vector2(coords[i],coords[i+1]))
	c.draw_colored_polygon(points,Color(color))
	if edge:
		points.append(points[0])
		c.draw_polyline(points,Color("152339"),2.5,true)

func figure(c, at: Vector2, facing: int, fallen: bool, clock: float):
	var height := 0.62 if fallen else 1.0
	c.draw_set_transform(at,0,Vector2(facing,height))
	if not fallen:
		shape(c,[-24,-20,-12,-15,-19,-7,-13,-2,-24,-2,-28,-10],"35455b",true)
		shape(c,[9,-23,18,-22,14,-7,19,-3,9,-3,6,-14],"35455b",true)
	shape(c,[-19,-31,-32,-28,-43,-15,-50,-15,-43,-7,-34,-10,-21,-22],"50647c",true)
	shape(c,[-50,-15,-45,-9,-38,-9,-41,-14],"c3d7da")
	var breath := 0.0 if fallen else sin(clock*3.1)
	c.draw_set_transform(at+Vector2(0,breath),0,Vector2(facing,height))
	shape(c,[-32,-25,-26,-34,-11,-35,7,-36,18,-46,27,-43,32,-30,24,-14,18,-10,5,-15,-14,-19,-24,-12],"70869a",true)
	shape(c,[-30,-26,-21,-33,1,-35,16,-42,5,-29,-10,-25],"394b66")
	shape(c,[-10,-19,8,-21,23,-34,27,-22,19,-11,6,-15],"dbe2dc")
	if not fallen:
		shape(c,[-29,-28,-16,-26,-18,-17,-26,-10,-25,-5,-19,-3,-19,1,-31,1,-34,-11,-29,-19],"70869a",true)
		shape(c,[12,-28,20,-21,19,-8,26,-4,25,0,14,0,9,-15],"91a7b3",true)
		shape(c,[13,-8,19,-8,25,-2,15,-2],"dae2de")
		shape(c,[-30,-6,-25,-5,-20,-1,-30,-1],"c5d5da")
	else:
		shape(c,[-30,-15,-15,-13,0,-6,16,-9,34,-8,37,-3,11,-1,-13,-5,-32,-3],"8497ac",true)
	shape(c,[10,-35,18,-44,16,-58,28,-48,36,-52,36,-40,40,-32,49,-29,46,-22,31,-20,22,-24,13,-17,16,-29,6,-25],"869bae",true)
	shape(c,[19,-53,26,-45,21,-44],"413447")
	shape(c,[37,-34,43,-30,46,-23,30,-21,22,-26,20,-31,32,-29],"e2e8de")
	shape(c,[42,-30,50,-30,48,-24,45,-24],"192235")
	shape(c,[23,-41,36,-37,37,-32,30,-32],"223049")
	if not fallen:
		c.draw_circle(Vector2(33,-35),2.1,Color("ffb747"))
	c.draw_line(Vector2(36,-24),Vector2(46,-24),Color("223049"),1.8,true)
	c.draw_set_transform(Vector2.ZERO)

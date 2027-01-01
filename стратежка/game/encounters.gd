extends Resource

const WOLF = preload("res://art/wolf.tres")
const INK := Color("1e1528")
const FIRE := Color("ffac51")
const EYE := Color("fff096")

func shape(c,coords: Array,hue: Color):
	var pts := PackedVector2Array()
	for i in range(0,coords.size(),2):
		pts.append(Vector2(coords[i],coords[i+1]))
	c.draw_colored_polygon(pts,hue)
	pts.append(pts[0])
	c.draw_polyline(pts,INK,2,true)

func ellipse(c,p: Vector2,r: Vector2,hue: Color):
	var points := PackedVector2Array()
	for i in 18:
		points.append(p+Vector2.from_angle(i*TAU/18.0)*r)
	c.draw_colored_polygon(points,hue)

func oval(c,p: Vector2,r: Vector2,hue: Color):
	ellipse(c,p,r+Vector2(2,2),INK)
	ellipse(c,p,r,hue)
	ellipse(c,p-Vector2(1,r.y*0.25),r*Vector2(0.82,0.65),hue.lightened(0.13))

func figure(c,p,at: Vector2,side: int,time: float):
	var col := Color(c.world.front.beasts[p.kind].tint)
	var size := 1.24 if "large" in p.wild.get("mods",[]) else 1.0
	var bounce := 1.0+sin(time*3+p.uid)*0.024
	c.draw_set_transform(at,0,Vector2(side*size,size*bounce))
	match p.kind:
		"dire","wolf","mist":
			if p.kind!="wolf":
				for i in 6:
					c.draw_circle(Vector2(-35+i*12,-20+4*sin(i+time*3)),26,Color(col,0.24))
			c.draw_set_transform(Vector2.ZERO)
			WOLF.figure(c,at,side,false,time)
			c.draw_set_transform(at,0,Vector2(side*size,size))
			if p.kind!="wolf":
				for i in 3:
					c.draw_line(Vector2(-15+7*i,-34),Vector2(-24+7*i,-47),col,5,true)
				c.draw_line(Vector2(19,-38),Vector2(29,-40),col,3,true)
		"boar","bear":
			var bear: bool = p.kind=="bear"
			for x in [-22,-12,9,20]:
				oval(c,Vector2(x,-10),Vector2(7,11),col.darkened(0.4))
			oval(c,Vector2(-4,-26),Vector2(33,25 if bear else 19),col)
			if not bear:
				shape(c,[-32,-34,-23,-48,-19,-44,-10,-54,9,-45,16,-32],col.darkened(0.47))
			for x in [9,28]:
				oval(c,Vector2(x,-48 if bear else -40),Vector2(6,7),col.darkened(0.2))
			oval(c,Vector2(21,-31 if bear else -24),Vector2(20,19),col)
			oval(c,Vector2(36,-20),Vector2(11,8),col.lightened(0.27))
			c.draw_circle(Vector2(41,-22),3,INK)
			c.draw_circle(Vector2(23,-31),4,INK)
			c.draw_circle(Vector2(24,-32),2,EYE)
			if not bear:
				shape(c,[28,-14,23,-25,19,-34,19,-18,23,-12],EYE)
		_:
			var bone: bool = p.kind=="skeleton"
			for x in [-8,8]:
				c.draw_line(Vector2(x,-24),Vector2(x*1.35,-4),INK,10,true)
				c.draw_line(Vector2(x,-24),Vector2(x*1.35,-4),col,5,true)
				oval(c,Vector2(x*1.35,-3),Vector2(6,3),INK)
			shape(c,[-14,-39,12,-42,17,-15,-17,-12],col.darkened(0.54))
			for i in 3:
				c.draw_line(Vector2(-9,-32+i*6),Vector2(10,-33+i*6),col,3,true)
			if p.kind=="shadow":
				shape(c,[-14,-31,-32,-4,-12,-12,1,-1,13,-24],col.darkened(0.45))
				shape(c,[-20,-43,-9,-70,8,-76,22,-46,-6,-30],col)
			elif not bone:
				shape(c,[-9,-39,-31,-53,-15,-54,4,-47],col)
			oval(c,Vector2(3,-47),Vector2(17,15),INK if p.kind=="shadow" else col)
			for x in [-2,12]:
				c.draw_circle(Vector2(x,-48),5,INK)
				c.draw_line(Vector2(x-3,-48),Vector2(x+2,-47),EYE if not bone else FIRE,2.4)
			for x in [1,6,11]:
				c.draw_line(Vector2(x,-38),Vector2(x,-33),Color.WHITE,2)
			if p.kind=="kobold":
				c.draw_line(Vector2(17,-4),Vector2(28,-66),FIRE,4,true)
				shape(c,[23,-61,32,-78,33,-59],Color("a7c7cb"))
			else:
				shape(c,[15,-27,34,-53,31,-34,22,-23],Color("bed6da"))
			oval(c,Vector2(16,-23),Vector2(6,6),col)
	if "plate" in p.wild.get("mods",[]):
		shape(c,[-19,-32,-3,-30,-7,-13,-19,-14],Color("91aebb"))
	if p.wild.get("grade")=="leader":
		shape(c,[-12,-74,-16,-88,-6,-82,0,-94,6,-82,16,-88,12,-74],FIRE)
	c.draw_set_transform(Vector2.ZERO)

func den(c,cell: Vector2i,row: Dictionary):
	var at: Vector2 = c.iso(cell)
	c.draw_set_transform(at)
	ellipse(c,Vector2.ZERO,Vector2(58,21),Color("120e2499"))
	var col := Color("626985") if row.cave else Color("705641")
	shape(c,[-55,2,-44,-37,-16,-68,12,-62,26,-42,40,-43,59,3,15,12],col)
	shape(c,[-52,-6,-32,-37,-17,-63,-3,-53,-26,-2],col.lightened(0.22))
	shape(c,[-26,4,-18,-29,-3,-42,13,-33,22,-5,24,6],INK)
	if row.closed:
		for i in 4:
			oval(c,Vector2(13*i-19,-5-i%2*12),Vector2(11,10),col)
	else:
		for side in [-1,1]:
			c.draw_line(Vector2(10*side,-21),Vector2(4*side,-19),FIRE,3,true)
			c.draw_line(Vector2(37*side,2),Vector2(39*side,-25),INK,5,true)
			c.draw_circle(Vector2(39*side,-26),11,Color(FIRE,0.26))
			c.diamond(Vector2(39*side,-27),Vector2(5,9),FIRE)
	c.draw_set_transform(Vector2.ZERO)
	c.label(at-Vector2(0,78),("Пещера" if row.cave else "Логово")+"   "+str(row.level+1),17,EYE,true,true)

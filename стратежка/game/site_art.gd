extends Resource

@export var style: int
@export var roof: Color
const OUT := Color("251d32")
const WOOD := Color("753e2c")
const LIGHT := Color("ffc479")

func face(c, pos: Vector2, vertices: Array, color: Color):
	var points := PackedVector2Array()
	for i in range(0,vertices.size(),2):
		points.append(pos+Vector2(vertices[i],vertices[i+1]))
	c.draw_colored_polygon(points,color)
	points.append(points[0])
	c.draw_polyline(points,OUT,1.8,true)

func post(c, at: Vector2, h: float):
	face(c,at,[-5,1,-5,-h,0,-h-9,5,-h,5,0,0,3],WOOD)
	c.draw_line(at-Vector2(2,0),at-Vector2(2,h),LIGHT,2.4)
	c.draw_line(at-Vector2(4,h),at-Vector2(0,h+7),Color("fff1bd"),2)

func palisade(c, p: Vector2, links: Array):
	c.oval(p,Vector2(18,9),Color("10273c77"))
	if links.is_empty():
		links = [Vector2(-12,-6),Vector2(12,6)]
	for direction in links:
		post(c,p+direction*0.68,34)
	post(c,p,39)
	for direction in links:
		for y in [-7,-24]:
			var rail := p+Vector2(0,y)
			c.draw_line(rail,rail+direction,OUT,6)
			c.draw_line(rail,rail+direction,Color("c0824f"),3)
		c.draw_circle(p+Vector2(0,-24),2,Color("f1e4b7"))

func paint(c, p: Vector2, night: bool):
	if style==5:
		for side in [-1,1]:
			post(c,p+Vector2(17,8)*side,58)
		for y in [-43,-52]:
			c.draw_line(p+Vector2(-24,y-12),p+Vector2(24,y+12),OUT,8)
			c.draw_line(p+Vector2(-24,y-12),p+Vector2(24,y+12),LIGHT,4)
		c.diamond(p-Vector2(0,51),Vector2(7,11),Color("5ae0d7"),OUT,1)
		return
	if style==6:
		for h in 4:
			c.diamond(p-Vector2(0,h*6),Vector2(65-h*8,32-h*4),roof.darkened(0.55-h*0.1),OUT,2)
		for side in [-1,1]:
			var at := p+Vector2(35*side,-18)
			face(c,at,[-7,0,-6,-54,0,-69,6,-54,7,0],roof)
			c.draw_line(at,at-Vector2(0,53),Color("ace6ff"),3)
		c.draw_circle(p-Vector2(0,60),32,Color("53def342"))
		c.diamond(p-Vector2(0,60),Vector2(17,33),Color("50dbc4"),Color("e5fbff"),3)
		c.diamond(p-Vector2(0,60),Vector2(7,18),Color("eaffff"))
		return
	if style==2:
		c.oval(p,Vector2(35,15),Color("1a233577"))
		for y in [-4,-12,-20]:
			c.oval(p+Vector2(0,y),Vector2(26,12),OUT)
			c.oval(p+Vector2(0,y-1),Vector2(24,10),Color("8b95a7"))
		c.oval(p+Vector2(0,-20),Vector2(19,8),Color("153963"))
		c.oval(p+Vector2(1,-18),Vector2(15,5),Color("67e8ff"))
		for x in [-18,18]:
			post(c,p+Vector2(x,-20),37)
		c.draw_line(p+Vector2(-25,-43),p+Vector2(25,-43),WOOD,6)
		c.draw_line(p+Vector2(3,-43),p+Vector2(3,-22),LIGHT,2)
		face(c,p,[-35,-53,-9,-75,31,-63,9,-42],roof)
		face(c,p,[9,-42,31,-63,40,-47],roof.darkened(0.35))
		c.draw_line(p+Vector2(-35,-53),p+Vector2(9,-42),LIGHT,2)
		return
	c.oval(p,Vector2(79,35),Color("1a203960"))
	face(c,p,[-64,-49,3,-23,3,28,-64,0],Color("f7c178"))
	face(c,p,[3,-23,64,-51,64,0,3,28],Color("a26140"))
	for i in 5:
		var y := 22-i*10
		c.draw_line(p+Vector2(-64,y-28),p+Vector2(3,y),Color("c27746"),2)
		c.draw_line(p+Vector2(3,y),p+Vector2(64,y-28),WOOD,2)
	for x in [-63,3,63]:
		post(c,p+Vector2(x,26 if x==3 else 0),47)
	face(c,p,[20,18,20,-21,48,-34,48,5],WOOD)
	c.draw_line(p+Vector2(32,-24),p+Vector2(32,10),OUT,2)
	c.draw_circle(p+Vector2(38,-6),2.6,LIGHT)
	for x in [-46,-20]:
		var at := p+Vector2(x,(x+46)*0.4-18)
		face(c,at,[-9,-13,9,-6,9,10,-9,3],Color("ffea80") if night else Color("598ba0"))
		c.draw_line(at-Vector2(0,10),at+Vector2(0,7),WOOD,2)
		if night:
			c.draw_circle(at,17,Color("ffdd5730"))
	face(c,p,[-76,-48,-36,-96,36,-69,0,-17],roof)
	face(c,p,[0,-17,36,-69,75,-49],roof.darkened(0.37))
	for i in 6:
		var a := p+Vector2(-74+6*i,-49-7.5*i)
		c.draw_line(a,a+Vector2(73,29),roof.darkened(0.38),3)
		c.draw_line(a-Vector2(0,2),a+Vector2(73,27),roof.lightened(0.22),1)
	c.draw_line(p+Vector2(-36,-96),p+Vector2(37,-69),LIGHT,4)
	c.draw_line(p+Vector2(1,-19),p+Vector2(36,-68),LIGHT,3)
	c.draw_line(p+Vector2(36,-68),p+Vector2(73,-49),WOOD,4)
	if style==1:
		c.wood_icon(p+Vector2(-42,15),1.6)
		c.wood_icon(p+Vector2(-18,24),1.3)
	elif style==4:
		c.draw_line(p+Vector2(9,-77),p+Vector2(9,-125),OUT,4)
		face(c,p,[9,-125,45,-122,36,-111,44,-102,9,-104],Color("b02544"))
		c.diamond(p+Vector2(22,-114),Vector2(5,7),LIGHT)
		for x in [-44,-25]:
			c.diamond(p+Vector2(x,-13),Vector2(11,17),roof,LIGHT,2)
	else:
		face(c,p,[-33,-81,-33,-108,-20,-104,-20,-78],Color("b66145"))
		c.draw_line(p+Vector2(-36,-108),p+Vector2(-17,-104),OUT,5)

extends Resource

@export var sheet: Texture2D
@export var faces: Array[Rect2]
@export var hair: Array[Rect2]
@export var hair_top: Array[int]
@export var colors: Array[Color]
@export var beards: Array[Rect2]
@export var outfits: Array[Rect2]
@export var tools: Array[Rect2]

func variant(female: bool) -> Dictionary:
	var base := 2 if female else 0
	return {
		"face":base+randi_range(0,1), "hair":base+randi_range(0,1),
		"tint":colors.pick_random(), "beard":-1 if female else randi_range(-1,beards.size()-1),
		"outfit":base+randi_range(0,1), "tool":randi_range(0,tools.size()-1)
	}

func layer(canvas: CanvasItem, source: Rect2, top: Vector2, factor: float, tint := Color.WHITE):
	var size := source.size * factor
	canvas.draw_texture_rect_region(sheet,Rect2(top-Vector2(size.x/2,0),size),source,tint)

# Центрируем по полной высоте причёски и бороды внутри рамки.
func portrait(canvas: CanvasItem, look: Dictionary, center: Vector2, width: float):
	var top: float = hair_top[look.hair]
	var bottom := maxf(92,hair[look.hair].size.y-top)
	if look.beard >= 0:
		bottom = maxf(bottom,21+beards[look.beard].size.y)
	var k := minf(width/220.0,width*1.22/(top+bottom))
	face_layers(canvas,look,center+Vector2(0,(top-bottom)*0.5*k),k)

func face_layers(canvas: CanvasItem, look: Dictionary, center: Vector2, k: float):
	layer(canvas,faces[look.face],center-Vector2(0,90*k),k)
	layer(canvas,hair[look.hair],center-Vector2(0,hair_top[look.hair]*k),k,look.tint)
	if look.beard >= 0:
		layer(canvas,beards[look.beard],center+Vector2(0,21*k),k,look.tint)

func figure(canvas: CanvasItem, look: Dictionary, feet: Vector2, height: float):
	var k := height/460.0
	var job: String = look.get("role","farmer")
	var color: Color = {"rival":Color("f35e51"),"diplomat":Color("c89cf5"),"archer":Color("77c582"),"ranger":Color("6eb892"),"crossbow":Color("8996be"),"captain":Color("ffd074"),"shield":Color("75abe9"),"medic":Color("ffd9d9"),"sword":Color("87b4ec"),"miner":Color("91a1b7"),"logger":Color("73b785"),"builder":Color("efc36a")}.get(job,Color.WHITE)
	layer(canvas,outfits[look.outfit],feet-Vector2(0,320*k),k,color)
	if job=="farmer":
		layer(canvas,tools[look.tool],feet+Vector2(112,-256)*k,k)
	else:
		var hand := feet+Vector2(95,-141)*k
		var head := hand+Vector2(44,-143)*k
		var ink := Color("251d32")
		canvas.draw_line(hand-Vector2(11,-32)*k,head,ink,27*k,true)
		canvas.draw_line(hand-Vector2(11,-32)*k,head,Color("d99a52"),14*k,true)
		if job in ["sword","shield","captain","militia","rival"]:
			canvas.draw_line(hand,head,Color("ecfbff"),18*k,true)
			canvas.draw_line(hand+Vector2(-45,-20)*k,hand+Vector2(47,5)*k,Color("ffc34f"),19*k,true)
			var shield := feet+Vector2(-88,-146)*k
			canvas.draw_circle(shield,79*k,ink)
			canvas.draw_circle(shield,69*k,Color("eab665"))
			canvas.draw_circle(shield,55*k,Color("31537e"))
			canvas.draw_circle(shield,21*k,Color("ffe189"))
		elif job in ["archer","crossbow","ranger"]:
			var top := hand+Vector2(-13,-174)*k
			var foot := hand+Vector2(-13,140)*k
			canvas.draw_line(top,foot,Color("ffffce"),8*k,true)
			canvas.draw_polyline(PackedVector2Array([top,hand+Vector2(54,-94)*k,hand+Vector2(63,47)*k,foot]),Color("f6ae57"),23*k,true)
			if job=="crossbow":
				canvas.draw_line(hand-Vector2(140,0)*k,hand+Vector2(100,0)*k,ink,27*k,true)
		elif job=="spear":
			canvas.draw_line(hand+Vector2(-25,123)*k,hand+Vector2(69,-373)*k,Color("da9741"),17*k,true)
			canvas.diamond(hand+Vector2(69,-373)*k,Vector2(24,62)*k,Color("e4faff"),ink)
		elif job in ["logger","axeman"]:
			canvas.axe_icon(hand+Vector2(24,-74)*k,8*k)
		else:
			var size := 77 if job=="miner" else 48
			var width := 28 if job=="miner" else 57
			canvas.draw_line(head-Vector2(size,18)*k,head+Vector2(size,18)*k,ink,(width+12)*k,true)
			canvas.draw_line(head-Vector2(size,18)*k,head+Vector2(size,18)*k,Color("bdcfe1"),width*k,true)
	face_layers(canvas,look,feet-Vector2(0,361*k),0.65*k)

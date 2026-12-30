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
	layer(canvas,outfits[look.outfit],feet-Vector2(0,320*k),k)
	layer(canvas,tools[look.tool],feet+Vector2(112,-256)*k,k)
	face_layers(canvas,look,feet-Vector2(0,361*k),0.65*k)

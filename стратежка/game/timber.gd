extends RefCounted

const JOBS := ["chop","root","logs"]
const STAGES := {"fell":"Валка","process":"Обработка","root":"Корчевание"}
const TASKS := {"fell":"Рубит дерево","process":"Делит ствол","root":"Корчует пень"}
var species: Dictionary
var tools: Dictionary
var trees := {}
var ground := {}
var stock := 0
var rack: Array[Dictionary] = []
var next_id := -1
var axes: int:
	get:
		return rack.size()
	set(count):
		while rack.size()<count:
			rack.append({"uid":next_id,"id":"axe","amount":1,"rank":"wood","durability":tools.axe.durability})
			next_id -= 1
		while rack.size()>count:
			rack.pop_back()
var bonus_remainder := 0
var revision := 0

func setup(w):
	species = w.table("trees")
	tools = w.table("tools")

func populate(w):
	for cell in w.objects:
		if w.objects[cell] in ["T","O"]:
			plant(w,cell,w.objects[cell],1+absi(cell.x*17+cell.y*7)%3)

func plant(w, cell: Vector2i, kind: String, size: int):
	trees[cell] = {"data":species[kind+str(size)],"stage":"fell","done":0,"last":w.turn,"size":size,"crew":[],"round":[]}
	w.objects[cell] = kind
	w.paths.set_point_solid(cell)
	revision += 1

func title(cell: Vector2i) -> String:
	if not trees.has(cell):
		return "Брёвна"
	var t: Dictionary = trees[cell]
	if t.stage=="fell":
		return t.data.size+" "+t.data.title.to_lower()
	return ("Ствол" if t.stage=="process" else "Пень")+"  ·  "+t.data.title

func available(action: String, cell: Vector2i) -> int:
	var count: int = ground.get(cell,0)
	if action=="logs" or not trees.has(cell):
		return count
	var t: Dictionary = trees[cell]
	if action=="root":
		return count+(t.data.stump if t.stage=="root" else 0)
	return count+(t.data.logs if t.stage!="root" else 0)

func eligible(p, cell: Vector2i) -> bool:
	var t: Dictionary = trees[cell]
	return p.uid in t.crew or t.crew.size()<t.data.workers

func tool_for(p, stage: String) -> String:
	if p.axe>0:
		return "axe"
	if p.kind!="lord" and p.equipment.durability>0 and tools.hoe[stage]>0:
		return "hoe"
	return ""

func equip(w, p) -> bool:
	if p.axe>0 or axes<=0 or not w.placed.has("house") or w.March.distance(p.cell,w.placed.house)>w.buildings.house.radius+1:
		return false
	var item: Dictionary = rack.pop_back()
	if p.kind=="lord":
		w.inventory.add(item)
	else:
		p.axe = item.durability
	w.food.log_event(w,("Лорд" if p.kind=="lord" else p.first_name)+"  ·  взят топор","Инструменты")
	return true

func power(w, p, cell: Vector2i, tool: String) -> int:
	var t: Dictionary = trees[cell]
	var efficiency: int = 100 if p.kind=="lord" else p.profession.wood_percent
	if p.kind!="lord":
		efficiency = roundi(efficiency*p.performance())
	var others: int = t.crew.size()-int(p.uid in t.crew)
	var rate: int = maxi(1,100-others*w.rules.cooperation_penalty)
	return maxi(1,roundi(tools[tool][t.stage]*p.strength()*efficiency*rate/(w.rules.start_stat*10000.0)))

func yield_count(w, p, data: Dictionary, stage: String, tool: String) -> int:
	var count: int = data.stump if stage=="root" else data.logs
	if stage=="process":
		var extra := roundi(data.extra*float(p.stats[0]+p.stats[7])*tools[tool].process/(2*w.rules.start_stat*tools.axe.process))
		count += data.extra if p.kind=="lord" and p.has_gift("loot") else clampi(extra,0,data.extra)
	# Сохраняем доли бонуса между партиями, включая малые пни.
	if w.lord.has_gift("wood"):
		bonus_remainder += count*w.lord.gift_value("wood")
		count += floori(bonus_remainder/100.0)
		bonus_remainder %= 100
	return count

func strike(w, p, cell: Vector2i) -> bool:
	if not trees.has(cell) or w.March.distance(p.cell,cell)>1 or not eligible(p,cell):
		return false
	var t: Dictionary = trees[cell]
	var tool := tool_for(p,t.stage)
	if tool=="" or p.energy<w.rules.cut_energy or not w.food.spend(p,w.rules.cut_ap):
		return false
	p.energy -= w.rules.cut_energy
	p.activity = 2
	if p.uid not in t.crew:
		t.crew.append(p.uid)
	if p.uid not in t.round:
		t.round.append(p.uid)
	t.last = w.turn
	t.done += power(w,p,cell,tool)
	if p.kind!="lord":
		p.practice()
	if tool=="axe":
		p.axe -= 1
		if p.axe==0:
			p.broken_axes += 1
			w.food.log_event(w,("Лорд" if p.kind=="lord" else p.first_name)+"  ·  сломан топор","Инструменты")
	else:
		p.equipment.durability -= 1
		if p.equipment.durability==0:
			w.food.log_event(w,p.first_name+"  ·  сломана мотыга","Инструменты")
	if t.done<t.data[t.stage]:
		return true
	t.done = 0
	revision += 1
	if t.stage=="fell":
		t.stage = "process"
		w.food.log_event(w,"Дерево повалено")
		return true
	var amount := yield_count(w,p,t.data,t.stage,tool)
	ground[cell] = ground.get(cell,0)+amount
	if p.kind!="lord":
		w.logistics.record(p.zone,"mine",amount)
	w.food.log_event(w,"Древесина на земле +%d" % amount)
	if t.stage=="process" and not t.get("detached",false):
		t.stage = "root"
	else:
		trees.erase(cell)
		w.objects.erase(cell)
		w.paths.set_point_solid(cell,false)
	return true

func begin_round():
	for t in trees.values():
		if not t.crew.is_empty():
			t.crew = t.round
			t.round = []

func grow(w):
	var seeds: Array = []
	var spreading: bool = w.turn%w.rules.tree_spread==0
	for cell in trees.keys():
		var t: Dictionary = trees[cell]
		var age: int = w.turn-t.last
		if t.stage=="root" and age>=w.rules.tree_regrow:
			plant(w,cell,w.objects[cell],1)
		elif t.stage=="fell":
			if age>=w.rules.tree_heal_delay:
				t.done = maxi(0,t.done-w.rules.tree_heal)
			if t.size<3 and age>=w.rules.tree_regrow and t.done==0:
				plant(w,cell,w.objects[cell],t.size+1)
			elif spreading and t.size>=2 and t.done==0:
				seeds.append(cell)
	if not spreading:
		return
	seeds.shuffle()
	var planted := 0
	for parent in seeds:
		for dir in [Vector2i.RIGHT,Vector2i.UP,Vector2i.LEFT,Vector2i.DOWN]:
			var target: Vector2i = parent+dir*2
			if not w.free_cell(target) or target==w.lord.cell or ground.has(target) or w.food.ground.has(target) or w.logistics.yards.has(target) or w.inventory.ground.has(target):
				continue
			if w.battle.has_body(target):
				continue
			if target.x in [w.bank(target.y),w.bank(target.y)+1]:
				continue
			plant(w,target,w.objects[parent],1)
			planted += 1
			break
		if planted>=w.rules.tree_seeds:
			break

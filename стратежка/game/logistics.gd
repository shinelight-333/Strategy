extends RefCounted

const COLORS := [Color("ffda80"),Color("67edff"),Color("9ce477"),Color("fc9279"),Color("bd9bff")]
const CONDITIONS := {"none":"Без условия","mine":"Добыть","deliver":"Доставить","turns":"Ходов","time":"До времени"}
var saved := {}
var yards := {}
var serial := 0
var ages := {}

func draft(w, action: String, center: Vector2i) -> Dictionary:
	var title := "Залежи" if action=="mine" else "Роща" if action in w.wood.JOBS else "Ягодник"
	return {"id":0,"name":title+" "+str(serial+1),"action":action,"center":center,"radius":w.rules.work_radius,
		"bounds":Rect2i(),"outside":false,"permanent":false,"visible":true,"color":serial%COLORS.size(),
		"overload":false,"porters":[],"condition":"none","limit":10,"progress":0,"deadline":-1,"closed":false}

func zones(w) -> Dictionary:
	var result := saved.duplicate()
	for p in w.residents:
		for zone in [p.zone,p.replacement.get("area",{})]:
			if zone.has("id") and not zone.closed:
				result[zone.id] = zone
	return result

func team(w, zone: Dictionary) -> Array:
	return w.residents.filter(func(p): return is_same(p.zone,zone) or is_same(p.replacement.get("area",{}),zone))

func update_display(w, config: Dictionary, members: Array) -> bool:
	var zone: Dictionary = zones(w).get(config.id,{})
	if zone.is_empty():
		return false
	var current := team(w,zone)
	if current.is_empty() or current.size()!=members.size() or not current.all(func(p): return p in members):
		return false
	for key in ["bounds","outside","action","condition","limit","porters","overload"]:
		if zone[key]!=config[key]:
			return false
	for key in ["permanent","visible","name","color"]:
		zone[key] = config[key]
	if zone.permanent:
		saved[zone.id] = zone
	else:
		saved.erase(zone.id)
	return true

func start(w, config: Dictionary) -> Dictionary:
	var zone := config.duplicate(true)
	if zone.id==0:
		serial += 1
		zone.id = serial
	zone.progress = 0
	zone.closed = false
	zone.deadline = -1
	if zone.condition=="turns":
		zone.deadline = w.turn+zone.limit
	elif zone.condition=="time":
		var delta := posmod(zone.limit-w.rules.start_minutes-w.elapsed(),w.DAY)
		zone.deadline = w.turn+ceili(float((delta if delta else w.DAY)+w.partial_minutes)/w.rules.minutes_per_turn)
	if zone.permanent:
		saved[zone.id] = zone
	else:
		saved.erase(zone.id)
	return zone

func summary(zone: Dictionary) -> String:
	var mode: String = zone.condition
	if mode=="none":
		return CONDITIONS[mode]
	if mode=="time":
		return "До %02d:%02d" % [int(zone.limit/60.0),zone.limit%60]
	return "%s  %d / %d" % [CONDITIONS[mode],zone.progress,zone.limit]

func record(zone: Dictionary, kind: String, amount: int):
	if zone.get("condition","none")==kind:
		zone.progress += amount

func check_end(w, zone: Dictionary):
	if zone.is_empty() or zone.closed or zone.condition=="none":
		return
	if zone.deadline>=0:
		if zone.condition=="turns":
			zone.progress = maxi(0,zone.limit-zone.deadline+w.turn)
		if w.turn<zone.deadline:
			return
	elif zone.progress<zone.limit:
		return
	zone.closed = true
	w.food.log_event(w,zone.name+"  ·  "+summary(zone)+"  ·  приказ завершён","Приказы")
	for p in w.residents:
		if is_same(p.replacement.get("area",{}),zone):
			p.replacement.clear()
		if is_same(p.zone,zone):
			w.food.end_work(p)

func same_team(p, other) -> bool:
	return p!=other and is_same(p.zone,other.zone) and other.hp>0

func has_porter(w, p) -> bool:
	if p.order in ["logs","carry"] or p.zone.porters.is_empty():
		return false
	for other in w.residents:
		if same_team(p,other) and other.order in ["logs","carry"] and not other.blocked:
			return true
	return false

func awaiting(w, p) -> bool:
	if p.order not in ["logs","carry"]:
		return false
	for other in w.residents:
		if same_team(p,other) and other.order in ["gather","chop","root"]:
			return true
	return false

func add_yard(w, cell: Vector2i) -> String:
	if not w.plot.has_point(cell) or not w.free_cell(cell) or w.lord.cell==cell or yards.has(cell) or w.food.ground.has(cell) or w.wood.ground.has(cell) or w.inventory.ground.has(cell):
		return "Выберите свободную клетку внутри владения"
	yards[cell] = {"berries":0,"logs":0}
	w.food.log_event(w,"Открыта площадка  "+str(cell),"Поселение")
	return ""

func remove_yard(w, cell: Vector2i):
	if not yards.has(cell):
		return
	var yard: Dictionary = yards[cell]
	if yard.berries:
		w.food.ground[cell] = w.food.ground.get(cell,0)+yard.berries
	if yard.logs:
		w.wood.ground[cell] = w.wood.ground.get(cell,0)+yard.logs
	yards.erase(cell)
	w.food.log_event(w,"Площадка закрыта  ·  остатки на земле","Поселение")

func room(w, cell: Vector2i) -> int:
	var yard: Dictionary = yards[cell]
	return w.rules.yard_capacity-yard.berries-yard.logs

func stored(logs: bool) -> int:
	var total := 0
	for yard in yards.values():
		total += yard.logs if logs else yard.berries
	return total

func has_room(w) -> bool:
	for cell in yards:
		if room(w,cell)>0:
			return true
	return false

func yard_route(w, p) -> Dictionary:
	var best := {}
	for cell in yards:
		if room(w,cell)<=0:
			continue
		var candidate: Dictionary = w.food.approach(w,p,cell,false)
		if not candidate.is_empty() and (best.is_empty() or candidate.path.size()<best.path.size()):
			best = candidate
	return best

# Один таймер для каждой стопки. Пополнение не омолаживает старый запас.
func loss(w, key: String, count: int, logs: bool, place: String) -> int:
	if count<=0:
		ages.erase(key)
		return 0
	var interval: int = w.rules[("logs_" if logs else "berries_")+place+"_turns"]
	if not ages.has(key):
		ages[key] = w.turn
	if w.turn-ages[key]+1<interval:
		return 0
	ages.erase(key)
	return mini(count,ceili(count*w.rules.spoil_percent/100.0))

func tick(w):
	# Срок действует только для выданного приказа, даже если его выполнение отложено.
	for p in w.residents:
		check_end(w,p.zone)
		check_end(w,p.replacement.get("area",{}))
	var active := {}
	for logs in [false,true]:
		var kind := "logs" if logs else "berries"
		var resource = w.wood if logs else w.food
		var spoiled := 0
		for cell in resource.ground.keys():
			var key := kind+str(cell)
			active[key] = true
			var amount := loss(w,key,resource.ground[cell],logs,"ground")
			resource.ground[cell] -= amount
			spoiled += amount
			if resource.ground[cell]==0:
				resource.ground.erase(cell)
		for cell in yards:
			var key := "yard"+kind+str(cell)
			active[key] = true
			var amount := loss(w,key,yards[cell][kind],logs,"yard")
			yards[cell][kind] -= amount
			spoiled += amount
		for p in w.residents:
			if p.cargo==0 or p.logs!=logs:
				continue
			var key := "bag"+kind+str(p.uid)
			active[key] = true
			var amount := loss(w,key,p.cargo,logs,"cargo")
			p.cargo -= amount
			spoiled += amount
			if p.cargo==0:
				p.delivering = false
				p.logs = false
		active[kind] = true
		var decay := loss(w,kind,resource.stock,logs,"house")
		resource.stock -= decay
		spoiled += decay
		if spoiled:
			w.food.log_event(w,("Древесина" if logs else "Ягоды")+"  ·  порча −%d" % spoiled,"Потери")
	for key in ages.keys():
		if not active.has(key):
			ages.erase(key)

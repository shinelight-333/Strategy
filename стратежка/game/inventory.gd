extends RefCounted

# Единица объёма — литр. У каждой вещи и каждой разделённой стопки свой номер.
const SLOTS := {"head":"Шлем","chest":"Нагрудник","gloves":"Перчатки","pants":"Штаны","boots":"Обувь","ring1":"Кольцо I",
	"cape":"Плащ","belt":"Пояс","main":"Оружие","off":"Щит / оружие","amulet":"Амулет","ring2":"Кольцо II"}
const GOODS := ["berries","logs"]
var catalog: Dictionary
var items: Array[Dictionary] = []
var house: Array[Dictionary] = []
var ground := {}
var worn := {}
var preferred := 0
var active_tool := 0
var serial := 0
var hotbar := [0,0,0,0,0,0]
var keys := [KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6]

func setup(w):
	catalog = w.table("items")
	for id in ["clothes","knife","horn","core"]+w.buildings.keys():
		var item := create(id)
		add(item)
		if catalog[id].slot!="none":
			worn[catalog[id].slot] = item.uid
	hotbar[0] = worn.main

func create(id: String, amount := 1) -> Dictionary:
	serial += 1
	return {"id":id,"uid":serial,"amount":amount,"rank":"wood","durability":-1}

func size() -> int:
	return items.size()

func find(uid: int) -> Dictionary:
	for item in items:
		if item.uid==uid:
			return item
	return {}

func count(id: String) -> int:
	var total := 0
	for item in items:
		if item.id==id:
			total += item.amount
	return total

func volume(item: Dictionary) -> int:
	return catalog[item.id].litres*item.get("size",1)*item.amount

func used() -> int:
	var total := 0
	for item in items:
		total += volume(item)
	return total

func capacity(w) -> int:
	var space: int = w.ranks[w.lord.rank].litres
	for uid in worn.values():
		space += find(uid).get("extra_space",0)
	return space

func free_space(w) -> int:
	return capacity(w)-used()

func stackable(id: String) -> bool:
	return catalog[id].group in ["resource","material","trophy","drink","book","plan"]

func compatible(a: Dictionary, b: Dictionary) -> bool:
	if a.id!=b.id or not stackable(a.id) or a.size()!=b.size():
		return false
	for key in a:
		if key not in ["amount","uid"] and (not b.has(key) or a[key]!=b[key]):
			return false
	return true

func put(storage: Array, item: Dictionary) -> Dictionary:
	if stackable(item.id):
		for stack in storage:
			if compatible(stack,item):
				stack.amount += item.amount
				return stack
	storage.append(item)
	return item

func add(item: Dictionary) -> Dictionary:
	return put(items,item)

# При переносе части стопки у остатка остаётся исходный номер.
func portion(item: Dictionary, n: int) -> Dictionary:
	var part := item.duplicate(true)
	if n<item.amount:
		serial += 1
		part.uid = serial
	part.amount = n
	return part

func withdraw_part(storage: Array, item: Dictionary, n: int) -> Dictionary:
	if n==item.amount:
		storage.erase(item)
		return item
	var part := portion(item,n)
	item.amount -= n
	return part

func remove_from(storage: Array, item: Dictionary, n: int):
	item.amount -= n
	if item.amount==0:
		storage.erase(item)

func compact_legacy():
	for storage in [items,house]:
		var old: Array = storage.duplicate()
		storage.clear()
		for item in old:
			var kept := put(storage,item)
			if kept.uid!=item.uid and is_same(storage,items):
				redirect(item.uid,kept.uid)

func redirect(old: int, uid: int):
	for i in hotbar.size():
		if hotbar[i]==old:
			hotbar[i] = 0 if uid in hotbar else uid

func take(item: Dictionary, amount: int):
	item.amount -= amount
	if item.amount==0:
		items.erase(item)
		if preferred==item.uid:
			preferred = 0
		for i in hotbar.size():
			if hotbar[i]==item.uid:
				hotbar[i] = 0

func consume(id: String):
	for item in items:
		if item.id==id:
			take(item,1)
			return

func split(uid: int, amount: int) -> Dictionary:
	var item := find(uid)
	if item.is_empty() or not stackable(item.id) or amount<=0 or amount>=item.amount:
		return {}
	var part := portion(item,amount)
	item.amount -= amount
	items.append(part)
	return part

func merge(uid: int):
	var item := find(uid)
	if item.is_empty() or not stackable(item.id):
		return
	for other in items.duplicate():
		if other.uid!=uid and compatible(item,other):
			item.amount += other.amount
			redirect(other.uid,uid)
			items.erase(other)

func equipped(slot: String) -> Dictionary:
	return find(active_tool if slot=="main" and active_tool!=0 else worn.get(slot,0))

func tool() -> Dictionary:
	if active_tool:
		return find(active_tool)
	for uid in [preferred,worn.get("main",0)]:
		var candidate := find(uid)
		if candidate.get("id","")=="axe" and candidate.durability>0:
			return candidate
	var best := {}
	for item in items:
		if item.id=="axe" and item.durability>best.get("durability",0):
			best = item
	return best

func prefer(uid: int):
	var item := find(uid)
	if item.get("id","")=="axe" and item.durability>0:
		preferred = 0 if preferred==uid else uid

func bind(index: int, uid: int):
	for i in hotbar.size():
		if hotbar[i]==uid:
			hotbar[i] = 0
	hotbar[index] = uid if not find(uid).is_empty() else 0

func rebind(index: int, key: int):
	var previous := keys.find(key)
	if previous>=0:
		keys[previous] = keys[index]
	keys[index] = key

func finish(w, cost: int, message: String) -> String:
	var paid: bool = w.food.spend(w.lord,cost)
	assert(paid)
	w.food.log_event(w,message,"Инвентарь")
	w.close_action()
	return message

func overflow(w, amount: int) -> String:
	var text := "Не хватает места  ·  принято %d" % amount
	w.food.log_event(w,text,"Проблемы",true)
	return text

func equip(w, uid: int) -> String:
	var item := find(uid)
	if item.is_empty() or (item.durability==0 and uid not in worn.values()) or active_tool:
		return "Смена недоступна"
	var slot: String = catalog[item.id].slot
	if slot=="none":
		return "Нет подходящего слота"
	var remove: bool = worn.get(slot,0)==uid
	if not remove and w.ranks.keys().find(w.lord.rank)<w.ranks.keys().find(item.rank):
		return "Недостаточный ранг лорда"
	var previous := equipped(slot)
	if free_space(w)-previous.get("extra_space",0)+(0 if remove else item.get("extra_space",0))<0:
		return "Недостаточно места для смены экипировки"
	if not w.open_action(w.rules.equip_ap):
		return w.interruption()
	if remove:
		worn.erase(slot)
	else:
		worn[slot] = uid
	return finish(w,w.rules.equip_ap,("Снято  ·  " if remove else "Надето  ·  ")+catalog[item.id].title)

func in_range(w, cell: Vector2i) -> bool:
	var r: int = w.rules.inventory_radius
	return w.MAP.has_point(cell) and w.lord.cell.distance_squared_to(cell)<=r*r

func nearby(w) -> Array:
	var result := []
	var radius: int = w.rules.inventory_radius
	for x in range(-radius,radius+1):
		for y in range(-radius,radius+1):
			var cell: Vector2i = w.lord.cell+Vector2i(x,y)
			if not in_range(w,cell):
				continue
			for id in GOODS:
				var resource = w.food if id=="berries" else w.wood
				if resource.ground.has(cell):
					result.append(row(id,resource.ground[cell],cell))
			for item in ground.get(cell,[]):
				var copy: Dictionary = item.duplicate()
				copy.cell = cell
				result.append(copy)
			if w.objects.get(cell)=="R":
				result.append(row("rock",1,cell))
			elif w.wood.trees.has(cell) and w.wood.trees[cell].stage=="process":
				var tree: Dictionary = w.wood.trees[cell]
				var log := row("trunk",1,cell)
				log.size = tree.size
				log.species = w.objects[cell]
				log.progress = tree.done
				result.append(log)
	result.sort_custom(func(a,b): return w.lord.cell.distance_squared_to(a.cell)<w.lord.cell.distance_squared_to(b.cell))
	return result

func row(id: String, amount: int, cell := Vector2i.ZERO) -> Dictionary:
	return {"id":id,"amount":amount,"cell":cell,"uid":0,"rank":"wood","durability":-1}

func fits(w, item: Dictionary) -> int:
	return floori(float(free_space(w))/(catalog[item.id].litres*item.get("size",1)))

func collect(w, choice := {}, amount := 1) -> String:
	var entries := nearby(w)
	if not choice.is_empty():
		entries = entries.filter(func(e): return e.cell==choice.cell and e.id==choice.id and e.uid==choice.uid)
	if entries.is_empty() or amount<=0:
		return "В радиусе подбора нет предметов"
	if not entries.any(func(e): return fits(w,e)>0):
		return overflow(w,0)
	if not w.open_action(w.rules.pickup_ap):
		return w.interruption()
	var taken := 0
	var left := false
	# Быстрый работник мог подобрать груз или обработать ствол в своей очереди.
	for entry in nearby(w):
		if not entries.any(func(e): return e.cell==entry.cell and e.id==entry.id and e.uid==entry.uid):
			continue
		var cell: Vector2i = entry.cell
		var wanted := mini(amount,entry.amount) if not choice.is_empty() else int(entry.amount)
		var n := mini(wanted,fits(w,entry))
		left = left or n<wanted
		if n<=0:
			continue
		if entry.id in GOODS:
			var resource = w.food if entry.id=="berries" else w.wood
			resource.ground[cell] -= n
			if resource.ground[cell]==0:
				resource.ground.erase(cell)
				w.logistics.ages.erase(entry.id+str(cell))
			add(create(entry.id,n))
		elif entry.id in ["rock","trunk"]:
			var item := create(entry.id)
			if entry.id=="rock" and w.estate.s.deposits.has(cell):
				item.deposit = w.estate.s.deposits[cell]
				w.estate.s.deposits.erase(cell)
			if entry.id=="trunk":
				var tree: Dictionary = w.wood.trees[cell]
				item.merge({"size":entry.size,"species":entry.species,"progress":entry.progress})
				if not tree.get("detached",false):
					tree.stage = "root"
					tree.done = 0
					tree.last = w.turn
					tree.crew.clear()
					tree.round.clear()
				else:
					w.wood.trees.erase(cell)
			if not w.wood.trees.has(cell):
				w.objects.erase(cell)
				w.paths.set_point_solid(cell,false)
			w.wood.revision += 1
			add(item)
		else:
			var pile: Array = ground[cell]
			for item in pile:
				if item.uid==entry.uid:
					add(withdraw_part(pile,item,n))
					break
			if pile.is_empty():
				ground.erase(cell)
		taken += n
	if taken==0:
		return "Предмет уже забрали"
	var message := finish(w,w.rules.pickup_ap,"Подобрано  ·  %d" % taken)
	return overflow(w,taken) if left else message

func can_move(item: Dictionary) -> bool:
	return not item.is_empty() and item.uid not in worn.values() and item.uid!=active_tool and catalog[item.id].group!="founding"

func drop_error(w, cell: Vector2i, basket: Dictionary) -> String:
	if not in_range(w,cell) or not w.free_cell(cell) or w.logistics.yards.has(cell):
		return "Выберите свободную клетку в радиусе выгрузки"
	var large := 0
	for uid in basket:
		var item := find(uid)
		if not can_move(item) or basket[uid]<=0 or basket[uid]>item.amount:
			return "Изменился состав выгрузки"
		if catalog[item.id].group=="large":
			large += 1
	if large and (large>1 or cell==w.lord.cell or basket.size()!=1 or ground.has(cell) or w.wood.ground.has(cell) or w.food.ground.has(cell)):
		return "Для крупного предмета нужна отдельная клетка"
	return "Выберите предметы" if basket.is_empty() else ""

func drop(w, cell: Vector2i, basket: Dictionary) -> String:
	var error := drop_error(w,cell,basket)
	if error!="":
		return error
	if not w.open_action(w.rules.unload_ap):
		return w.interruption()
	error = drop_error(w,cell,basket)
	if error!="":
		return error
	var total := 0
	for uid in basket:
		var item := find(uid)
		var n: int = basket[uid]
		if item.id in GOODS:
			var resource = w.food if item.id=="berries" else w.wood
			resource.ground[cell] = resource.ground.get(cell,0)+n
		elif item.id=="rock":
			w.objects[cell] = "R"
			if item.has("deposit"):
				w.estate.s.deposits[cell] = item.deposit
			w.paths.set_point_solid(cell)
			w.wood.revision += 1
		elif item.id=="trunk":
			w.wood.plant(w,cell,item.species,item.size)
			var tree: Dictionary = w.wood.trees[cell]
			tree.stage = "process"
			tree.detached = true
			tree.done = item.progress
		else:
			if not ground.has(cell):
				ground[cell] = []
			put(ground[cell],portion(item,n))
		total += n
		take(item,n)
	return finish(w,w.rules.unload_ap,"Выгружено  ·  %d" % total)

func linked(w) -> bool:
	return w.placed.has("house") and w.plot.has_point(w.lord.cell)

func at_home(w) -> Array:
	var result := []
	for id in GOODS:
		var resource = w.food if id=="berries" else w.wood
		if resource.stock>0:
			result.append(row(id,resource.stock))
	for id in w.estate.s.stock:
		if w.estate.s.stock[id]>0:
			result.append(row(id,w.estate.s.stock[id]))
	result.append_array(w.wood.rack)
	result.append_array(house)
	return result

func exchange_limit(w, item: Dictionary, withdraw: bool) -> int:
	if not linked(w) or item.is_empty():
		return 0
	if withdraw:
		for stored in at_home(w):
			if stored.id==item.id and stored.uid==item.uid:
				return mini(stored.amount,fits(w,stored))
		return 0
	if not can_move(item) or find(item.uid).is_empty():
		return 0
	if item.id=="berries":
		return mini(item.amount,w.rules.house_capacity-w.food.stock)
	if item.id=="logs":
		return mini(item.amount,w.rules.wood_capacity-w.wood.stock)
	return find(item.uid).amount

# И перенос, и продажа списывают именно выбранную стопку или экземпляр.
func remove_home(w, item: Dictionary, amount: int) -> Dictionary:
	if not linked(w) or amount<1:
		return {}
	for stored in at_home(w):
		if stored.id!=item.id or stored.uid!=item.uid or stored.amount<amount:
			continue
		if stored.uid!=0:
			var storage: Array = w.wood.rack if stored in w.wood.rack else house
			return withdraw_part(storage,stored,amount)
		if stored.id in GOODS:
			var resource = w.food if stored.id=="berries" else w.wood
			resource.stock -= amount
			if resource.stock==0:
				w.logistics.ages.erase(stored.id)
		else:
			w.estate.s.stock[stored.id] -= amount
		return create(stored.id,amount)
	return {}

func exchange(w, item: Dictionary, amount: int, withdraw: bool) -> String:
	if not linked(w):
		return "Нужны дом и лорд внутри владения"
	if amount<1 or exchange_limit(w,item,withdraw)==0:
		return "Нет места или предмет недоступен"
	if not w.open_action(w.rules.exchange_ap):
		return w.interruption()
	var n := mini(amount,exchange_limit(w,item,withdraw))
	if n==0:
		return "Остаток в доме изменился"
	var id: String = item.id
	if withdraw:
		add(remove_home(w,item,n))
	else:
		item = find(item.uid)
		if w.estate.s.stock.has(id):
			w.estate.s.stock[id] += n
		elif id in GOODS:
			var resource = w.food if id=="berries" else w.wood
			resource.stock += n
		else:
			var storage: Array = w.wood.rack if id=="axe" and item.durability>0 else house
			put(storage,portion(item,n))
		take(item,n)
	return finish(w,w.rules.exchange_ap,"%s  ·  %s ×%d" % ["Из дома" if withdraw else "В дом",catalog[id].title,n])

func give_error(w, item: Dictionary, amount: int, p) -> String:
	if not can_move(item) or amount<1 or amount>item.amount:
		return "Выберите доступный предмет"
	if p not in w.residents or p.hp<=0 or w.March.distance(p.cell,w.lord.cell)>1:
		return "Подойдите к жителю или позовите его"
	if item.id=="axe":
		if item.durability<=0 or p.axe>0:
			return "Сломанный топор или у жителя уже есть топор"
	elif item.id in GOODS:
		if p.cargo and p.logs!=(item.id=="logs"):
			return "Житель несёт другой ресурс"
		var weight: float = w.rules.log_weight if item.id=="logs" else w.rules.berry_weight
		if (p.cargo+amount)*weight>p.capacity():
			return "Превышена грузоподъёмность"
	else:
		return "Житель может принять топор, ягоды или брёвна"
	return ""

func give(w, uid: int, amount: int, p) -> String:
	var item := find(uid)
	var error := give_error(w,item,amount,p)
	if error!="":
		return error
	if not w.open_action(w.rules.handoff_ap):
		return w.interruption()
	error = give_error(w,item,amount,p)
	if error!="":
		return error
	if item.id=="axe":
		p.axe = item.durability
		p.fetching = false
	else:
		p.logs = item.id=="logs"
		p.cargo += amount
		if p.order in w.food.WORK or p.order=="home":
			p.delivering = true
	take(item,amount)
	return finish(w,w.rules.handoff_ap,"%s  ·  получено  %s ×%d" % [p.first_name,catalog[item.id].title,amount])

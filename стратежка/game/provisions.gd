extends RefCounted

# Запас выражен в игровых минутах. Отрицательный остаток измеряет
# длительность голодания, чтобы урон не зависел от границы часа.
var rules: Dictionary
var remaining := {}
var prices: Dictionary
var gold: int


func setup(w):
	rules = w.rules
	prices = w.table("market")
	gold = rules.initial_gold
	for id in ["berries","water"]:
		remaining[id] = limit(id)

func limit(id: String) -> int:
	return rules.food_minutes if id=="berries" else rules.water_minutes

func percent(id: String) -> int:
	return clampi(ceili(100.0*remaining[id]/limit(id)),0,100)

func urgent() -> String:
	for id in ["water","berries"]:
		if percent(id)<=rules.warning_percent:
			return "Лорд хочет пить" if id=="water" else "Лорд голоден"
	return ""

func tick(w, duration := -1):
	for id in remaining:
		var old: int = remaining[id]
		var before := percent(id)
		remaining[id] -= rules.minutes_per_turn if duration<0 else duration
		if before>rules.warning_percent and percent(id)<=rules.warning_percent:
			w.food.log_event(w,"Сильная жажда" if id=="water" else "Сильный голод","Потребности")
		if remaining[id]<=0:
			var interval: int = rules.starve_interval
			var hits := floori(float(-remaining[id])/interval)-floori(float(maxi(0,-old))/interval)
			if old>0:
				w.food.log_event(w,"Вода на исходе  ·  скоро урон" if id=="water" else "Силы на исходе  ·  скоро урон","Потребности")
			if hits>0:
				var loss: int = -w.lord.change_health(-hits*rules.starve_damage)
				w.food.log_event(w,("Жажда" if id=="water" else "Голод")+"  −%d ОЗ" % loss,"Потребности")
				if w.lord.hp==0:
					w.end_work()
					w.food.log_event(w,"Лорд погибает от "+("жажды" if id=="water" else "голода"),"Потери")
					return

func consume(w, id: String, uid := 0) -> String:
	if not remaining.has(id) or w.lord.hp<=0:
		return "Недоступно"
	if remaining[id]>=limit(id):
		return "Лорд не хочет пить" if id=="water" else "Лорд сыт"
	var pack = w.inventory
	var item: Dictionary = pack.find(uid)
	if uid==0:
		for candidate in pack.items:
			if candidate.id==id:
				item = candidate
				break
	var well: bool = id=="water" and uid==0 and pack.linked(w) and w.estate.count("well")>0
	if not well and item.get("id")!=id:
		return "Нет воды  ·  B  Магазин" if id=="water" else "Нет ягод  ·  B  Магазин"
	if not w.open_action(rules.consume_ap):
		return w.interruption()
	var gain: int = rules.flask_minutes if id=="water" else rules.berry_minutes
	remaining[id] = mini(limit(id),maxi(0,remaining[id])+gain)
	if not well:
		pack.take(item,1)
	var note := ("Вода из колодца" if well else "Выпита вода" if id=="water" else "Съедены ягоды")+"  ·  %d%%" % percent(id)
	w.lord.exert(rules.consume_ap,0)
	w.food.log_event(w,note,"Потребности")
	w.close_action()
	return note

func available(pack, id: String) -> int:
	var count := 0
	for item in pack.items:
		if item.id==id and pack.can_move(item) and item.durability!=0:
			count += item.amount
	return count

func home_price(item: Dictionary) -> int:
	if item.is_empty() or item.durability==0:
		return 0
	return prices.get(item.id,{}).get("sell",0)

func sell_home(w, choice: Dictionary, quantity: int) -> String:
	var pack = w.inventory
	if not pack.linked(w) or w.lord.hp<=0:
		return "Для продажи из дома лорд должен быть во владении"
	for item in pack.at_home(w):
		if item.id!=choice.get("id") or item.uid!=choice.get("uid"):
			continue
		var price := home_price(item)
		if price<=0:
			return "Система не покупает этот предмет"
		if pack.remove_home(w,item,quantity).is_empty():
			break
		gold += price*quantity
		var note := "Продано из дома  ·  %s ×%d  ·  +%d зол." % [pack.catalog[item.id].title,quantity,price*quantity]
		w.food.log_event(w,note,"Торговля")
		return note
	return "Проверьте количество и остаток в доме"

func trade(w, id: String, quantity: int, buying: bool) -> String:
	if not prices.has(id) or quantity<1 or w.lord.hp<=0:
		return "Сделка недоступна"
	var pack = w.inventory
	var data: Dictionary = pack.catalog[id]
	var price: int = prices[id].buy if buying else prices[id].sell
	if price<=0:
		return "Система только скупает этот товар"
	if buying:
		if quantity>floori(float(gold)/price):
			return "Не хватает золота"
		if quantity>floori(float(pack.free_space(w))/data.litres):
			return "Недостаточно места в инвентаре"
		if pack.stackable(id):
			pack.add(pack.create(id,quantity))
		else:
			for i in quantity:
				var item: Dictionary = pack.create(id)
				if id=="axe":
					item.durability = w.wood.tools.axe.durability
				pack.add(item)
	else:
		if quantity>available(pack,id):
			return "Недостаточно свободных предметов"
		var left := quantity
		for item in pack.items.duplicate():
			if item.id==id and pack.can_move(item) and item.durability!=0:
				var amount := mini(left,item.amount)
				pack.take(item,amount)
				left -= amount
				if left==0:
					break
	gold += (-price if buying else price)*quantity
	w.food.log_event(w,"%s  ·  %s ×%d  ·  %+d зол." % ["Куплено" if buying else "Продано",data.title,quantity,(-price if buying else price)*quantity],"Торговля")
	return ""

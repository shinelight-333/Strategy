extends RefCounted

var goods: Dictionary

func diplomat(w):
	for p in w.residents:
		if p.profession.id=="diplomat" and not p.life.revolt and p.hp>0 and not p.life.load and not p.cargo and not w.realms.s.missions.has(p.uid) and w.plot.has_point(p.cell):
			return p
	return null

func category(w,t) -> String:
	if t.war:
		return "Война"
	if t.ally:
		return "Военный союз"
	if t.pact>w.elapsed():
		return "Ненападение · %d ч" % ceili((t.pact-w.elapsed())/60.0)
	if t.trust>=w.rules.realm_pledge:
		return "Дружба"
	if t.trust>=w.rules.realm_trust:
		return "Симпатия"
	return "Недоверие" if t.trust<0 else "Нейтралитет"

func negotiate(w,t,action: String) -> String:
	if t.state!="free" or not t.contact or (t.war and action!="peace"):
		return "Переговоры недоступны"
	if not diplomat(w):
		return "Нужен свободный дипломат в столице"
	var r: Dictionary = w.rules
	match action:
		"gift":
			if w.supplies.gold<r.realm_gift:
				return "Не хватает золота"
			w.supplies.gold -= r.realm_gift
			t.gold += r.realm_gift
			t.trust += r.realm_trade
		"pact":
			if t.pact>w.elapsed() or t.ally:
				return "Уже есть договор"
			if t.trust<r.realm_trust:
				return "Лорд отказал. Помогут подарки и торговля"
			t.pact = w.elapsed()+r.pact_days*w.DAY
		"ally":
			if t.trust<r.realm_pledge:
				return "Недостаточно доверия для союза"
			t.ally = true
			t.pact = 0
		"aid":
			if not t.ally or t.aid>w.elapsed():
				return "Помощь доступна союзнику раз в сутки"
			t.aid = w.elapsed()+w.DAY
			if t.stock.logs<r.realm_help or w.front.rng.randi_range(1,100)>w.realms.profiles[t.role].aid:
				return "Союзник отказал в помощи"
			t.stock.logs -= r.realm_help
			w.wood.stock += r.realm_help
			return "Помощь союзника  ·  древесина +%d" % r.realm_help
		"war":
			if t.ally or t.pact>w.elapsed():
				t.trust -= r.realm_breach
			t.pact = 0
			t.ally = false
			t.war = true
			t.trust -= r.realm_trust
			w.realms.s.auto.erase(t.cell)
			if w.front.nearby(w,t,r.realm_radius):
				w.realms.deploy(w,t)
			w.battle.observe(w)
		"peace":
			if not t.war or t.deployed:
				return "Во время осады мир невозможен"
			t.war = false
		_:
			return "Неизвестный договор"
	var msg: String = t.name+"  ·  "+category(w,t)
	w.food.log_event(w,msg,"Поселение")
	return msg

func stock(w,id: String) -> int:
	match id:
		"logs": return w.wood.stock
		"berries": return w.food.stock
	if w.estate.s.stock.has(id):
		return w.estate.s.stock[id]
	var n := 0
	for item in w.inventory.house:
		if item.id==id:
			n += item.amount
	return n

func transfer(w,id: String,n: int):
	match id:
		"logs": w.wood.stock += n
		"berries": w.food.stock += n
		_:
			if w.estate.s.stock.has(id):
				w.estate.s.stock[id] += n
			elif n>0:
				for i in n:
					var item: Dictionary = w.inventory.create(id)
					if id=="axe":
						item.durability = w.wood.tools.axe.durability
					w.inventory.put(w.inventory.house,item)
			else:
				for item in w.inventory.house.duplicate():
					if item.id==id and n<0:
						var count := mini(item.amount,-n)
						n += count
						item.amount -= count
						if not item.amount:
							w.inventory.house.erase(item)

func send(w,t,id := "",amount := 1,price := 0,buy := true) -> String:
	var p = diplomat(w)
	if not p or t.state!="free" or t.war:
		return "Нужны мир и свободный дипломат в столице"
	if id!="":
		if not t.contact or not w.estate.count("market"):
			return "Нужны контакт и построенный рынок"
		if not goods.has(id) or amount<1 or amount*goods[id].weight>p.capacity():
			return "Груз превышает возможности дипломата"
		if price<1 or (buy and price<goods[id].price) or (not buy and price>goods[id].price):
			return "Лорд отказался от этой цены"
		if (t.stock[id] if buy else stock(w,id))<amount or (w.supplies.gold if buy else t.gold)<amount*price:
			return "Не хватает товара или золота у одной из сторон"
		if buy:
			w.supplies.gold -= amount*price
		else:
			transfer(w,id,-amount)
	p.mimic = false
	p.set_order("envoy",t.cell,t.cell,false)
	w.realms.s.missions[p.uid] = {"cell":t.cell,"id":id,"n":amount,"cost":price*amount,"buy":buy,"back":false,"done":false}
	return "Посланник в пути  ·  "+p.full_name

func return_goods(w,m):
	if m.id=="":
		return
	if m.buy==m.done:
		transfer(w,m.id,m.n)
	else:
		w.supplies.gold += m.cost

func travel(w,p) -> bool:
	var missions: Dictionary = w.realms.s.missions
	if not missions.has(p.uid):
		p.stop()
		return false
	var m: Dictionary = missions[p.uid]
	var t: Dictionary = w.realms.s.towns[m.cell]
	var goal: Vector2i = w.placed.house if m.back else t.cell
	if w.March.distance(p.cell,goal)>w.buildings.house.radius+1:
		return w.army.step_to(w,p,goal,w.buildings.house.radius+1)
	if not w.Duties.pay(p,w.rules.unload_ap):
		return false
	if m.back:
		return_goods(w,m)
		missions.erase(p.uid)
		p.stop()
		w.food.log_event(w,"Дипломат вернулся  ·  "+m.get("report",t.last),"Торговля")
		return true
	m.back = true
	m.report = "Сделка отменена"
	t.last = m.report
	if t.state!="free" or t.war:
		return true
	w.realms.contact(w,t)
	if m.id=="":
		t.last = "Контакт установлен"
	elif (t.stock[m.id]>=m.n if m.buy else t.gold>=m.cost):
		t.stock[m.id] += -m.n if m.buy else m.n
		t.gold += m.cost if m.buy else -m.cost
		m.done = true
		t.trust += w.rules.realm_trade
		t.last = "%s ×%d · %d зол." % [w.inventory.catalog[m.id].title,m.n,m.cost]
	m.report = t.last
	return true

func tick(w):
	var s: Dictionary = w.realms.s
	for uid in s.missions.keys():
		var person: Array = w.residents.filter(func(p): return p.uid==uid)
		if person.is_empty() or person[0].order!="envoy":
			var m: Dictionary = s.missions[uid]
			if not person.is_empty():
				if not w.plot.has_point(person[0].cell) and person[0].order=="home":
					continue
				return_goods(w,m)
			w.food.log_event(w,"Миссия прервана"+("  ·  груз потерян" if person.is_empty() else ""),"Торговля")
			s.missions.erase(uid)
	for cell in s.auto.keys():
		var t: Dictionary = s.towns[cell]
		if t.state!="free" or t.war:
			s.auto.erase(cell)
			continue
		var order: Dictionary = s.auto[cell]
		if w.elapsed()>=order.due and diplomat(w):
			order.due = w.elapsed()+w.DAY
			t.last = send(w,t,order.id,order.n,order.price,order.buy)

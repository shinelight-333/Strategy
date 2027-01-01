extends SceneTree

const Meadow = preload("res://game/meadow.tscn")
const Snapshot = preload("res://game/snapshot.gd")
var g
var w
var failed := 0
var checks := 0

func _initialize():
	run.call_deferred()

func check(ok: bool,msg: String):
	checks += 1
	if not ok:
		failed += 1
		push_error(msg)

func restore_copy():
	var copy = Meadow.instantiate()
	check(Snapshot.restore(copy,bytes_to_var(var_to_bytes(Snapshot.capture(g)))),"Восстановление")
	return copy

func deliver():
	for i in 80:
		if not w.realms.s.missions:
			break
		w.finish_turn()
	check(w.realms.s.missions.is_empty(),"Возвращение дипломата")

func run():
	seed(259)
	g = Meadow.instantiate()
	w = g.world
	w.front.generate(w,"Первый поход")
	root.add_child(g)
	g.command("auto")
	g.command("begin")
	w.lord.prepare(w.talents[0])
	w.battle.rolls.seed = 109
	w.place("house",Vector2i(-6,1))
	w.place("portal",Vector2i(0,-7))
	w.place("dome",Vector2i(6,1))
	check(w.summon()=="","Основание")
	var realms = w.realms
	var towns: Array = realms.s.towns.values()
	check(towns.size() in [3,4,5] and realms.profiles.size()==8,"Число соседей и характеров")
	check(w.estate.projects.size()+w.buildings.size()==43 and w.professions.size()-w.army.types.size()==15 and w.talents.size()==14,"Содержание")
	var legacy = Meadow.instantiate()
	var data: Dictionary = bytes_to_var(var_to_bytes(Snapshot.capture(g)))
	for id in ["realms","inherited","guards"]:
		data.erase(id)
	check(Snapshot.restore(legacy,data) and legacy.world.realms.s.mode==0 and legacy.world.realms.s.towns.size()==towns.size(),"Переход из 0.3")
	legacy.free()
	var clone = Meadow.instantiate()
	clone.world.front.generate(clone.world,w.front.s.key)
	check(towns==clone.world.realms.s.towns.values(),"Повторяемость")
	clone.free()
	var t: Dictionary = towns[0]
	check(not t.contact and not w.scout.known.has(t.cell),"Туман")
	var other: Dictionary = towns[1]
	var gold: int = other.gold
	realms.develop(w,other)
	check(other.gold!=gold,"Развитие без контакта")
	g.open_estate("neighbors")
	g.picked = [w.residents[0].uid]
	check(w.supplies.trade(w,"diplomat_book",1,true)=="","Книга")
	g.estate_action("realm/learn")
	var trade = realms.trade
	check(trade.diplomat(w)!=null,"Обучение")
	await process_frame
	await process_frame
	check(g.buttons.has("realm/visit"),"Окно соседей")
	g.estate_action("realm/visit")
	check(realms.s.missions.size()==1,"Отправка")
	w.finish_turn()
	var clone2 = restore_copy()
	check(clone2.world.realms.s.missions==realms.s.missions,"Миссия в сохранении")
	clone2.free()
	deliver()
	check(t.contact and w.scout.known.has(t.cell),"Контакт")
	await process_frame
	await process_frame
	var price: int = trade.goods.stone.price
	gold = w.supplies.gold
	trade.send(w,t,"stone",1,price)
	check(not realms.s.missions and w.supplies.gold==gold,"Требуется рынок")
	w.estate.s.sites[Vector2i(8,-7)] = {"id":"market","done":true,"hp":100,"progress":75}
	trade.send(w,t,"stone",30,price)
	trade.send(w,t,"stone",1,price-1)
	check(not realms.s.missions and w.supplies.gold==gold,"Груз и отказ в цене")
	trade.send(w,t,"stone",2,price)
	check(w.supplies.gold==gold-2*price and w.estate.s.stock.stone==0,"Оплата без мгновенной доставки")
	deliver()
	check(w.estate.s.stock.stone==2 and t.stock.stone==trade.goods.stone.stock-2,"Доставка со склада соседа")
	trade.send(w,t,"stone",1,price,false)
	deliver()
	check(w.estate.s.stock.stone==1 and w.supplies.gold==gold-price,"Продажа")
	g.estate_action("realm/auto")
	w.finish_turn()
	check(realms.s.missions.size()==1,"Запуск автоматической покупки")
	g.estate_action("realm/auto")
	deliver()
	check(w.estate.s.stock.stone==2 and realms.s.auto.is_empty(),"Отмена будущих сделок сохраняет текущую")
	w.supplies.gold = 200
	var trust: int = other.trust
	for i in 8:
		trade.negotiate(w,t,"gift")
	trade.negotiate(w,t,"pact")
	check(t.pact==w.elapsed()+7*w.DAY and other.trust==trust,"Договор на семь дней, парные отношения")
	trade.negotiate(w,t,"ally")
	check(t.ally,"Союз")
	trade.negotiate(w,t,"aid")
	check(t.aid>w.elapsed(),"Решение союзника")
	g.estate_action("realm/war")
	check(not t.war,"Подтверждение войны")
	g.estate_action("realm/war")
	check(t.war and not t.ally and not t.pact,"Разрыв союза")
	check(realms.siege_error(w,t.cell)!="","Купол")
	t.shield = w.elapsed()
	var cells: Array = w.gathering(9)
	for i in cells.size():
		w.spawn_person("captain" if i==0 else "sword",cells[i],false,w.names.values()[i],w.names.values()[i],[])
	var troops: Array = w.estate.troops(w)
	check(w.army.command(w,troops.slice(1),"siege","line",t.cell)!="","Обязательный командир")
	check(w.army.command(w,troops,"siege","line",t.cell)=="","Приказ об осаде")
	var deployed := false
	var home: Vector2i = w.lord.cell
	for i in 90:
		w.finish_turn()
		if realms.guards:
			deployed = true
		if t.state=="fallen":
			break
	print("Siege turn=",w.turn," defenders=",t.army," core=",t.core," troops=",w.estate.troops(w).size())
	check(deployed and t.army==0 and t.state=="fallen" and w.lord.cell==home,"Поход и штурм без лорда")
	if t.state!="fallen":
		for p in troops:
			print(p.cell,p.order,p.hp,p.task)
		quit(1)
		return
	await process_frame
	await process_frame
	check(g.buttons.has("realm/keep"),"Выбор судьбы")
	var burned = restore_copy()
	var bw = burned.world
	var captured: Dictionary = bw.realms.s.towns[t.cell]
	gold = bw.supplies.gold
	bw.realms.decide(bw,captured,false)
	check(bw.lord.inherited.size()==1 and bw.lord.inherited[0].id==t.gift and bw.supplies.gold>gold and bw.free_cell(t.cell),"Разрушение и талант")
	burned.free()
	g.estate_action("realm/keep")
	realms.decide(w,t,false)
	gold = w.supplies.gold
	realms.develop(w,t)
	check(w.supplies.gold==gold+w.rules.realm_tax,"Налог после осады")
	t.policy = "guard"
	realms.develop(w,t)
	check(t.army==1,"Новый гарнизон после осады")
	check(realms.owned().size()==1 and w.lord.inherited.size()==1 and w.lord.inherited[0].id==t.gift,"Управление и однократное наследование")
	for mode in 3:
		var saved = restore_copy()
		var v = saved.world
		v.realms.s.mode = mode
		v.wood.stock = 50
		v.front.damage_site(v,v.placed.house,9999)
		check(v.lord.hp>0 and v.placed.house==t.cell and v.plot.has_point(t.cell) and v.placed.has("portal") and v.plot.encloses(v.footprint("portal",v.placed.portal)),"Перенос столицы")
		var after = Meadow.instantiate()
		check(Snapshot.restore(after,bytes_to_var(var_to_bytes(Snapshot.capture(saved)))) and after.world.plot==v.plot and after.world.placed==v.placed,"Загрузка новой столицы")
		after.free()
		check(v.wood.stock==(50-v.rules.realm_transfer if mode==1 else 50) and v.realms.s.lives==(2 if mode==2 else 3),"Цена переноса")
		v.lord.hp = 0
		check(v.realms.revive(v)==(mode!=0),"Смерть лорда")
		if mode==2:
			v.lord.hp = 0
			check(not v.realms.revive(v),"Исчерпание жизней")
		v.lord.hp = 1
		v.front.damage_site(v,v.placed.house,9999)
		check(v.lord.hp==0 and not v.realms.revive(v),"Последний дом")
		saved.free()
	var menu = load("res://game/session.tscn").instantiate()
	menu.folder = "user://war-test-"+str(Time.get_ticks_usec())
	root.add_child(menu)
	menu.select_action("difficulty")
	menu.new_party()
	menu.game.command("auto")
	menu.game.command("begin")
	check(menu.save_slot(0),"Слот возрождения")
	menu.game.world.front.s.core = 0
	menu.game.world.lord.hp = 0
	menu.tick(0)
	check(menu.page=="defeat" and not menu.load_slot(0),"Закрытие завершённой партии")
	menu.select_action("resume")
	check(menu.game.world.supplies.gold==w.rules.initial_gold+w.rules.realm_bonus,"Перерождение с бонусом")
	print("War checks=",checks," failures=",failed)
	quit(int(failed>0))

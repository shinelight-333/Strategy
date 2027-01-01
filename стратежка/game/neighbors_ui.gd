extends "res://game/defense_ui.gd"

var realms = world.realms
var envoy = realms.trade
var region := 0
var offer := 0
var volume := 1
var coins := 0
var purchasing := true
var confirming := ""

func estate_action(id: String):
	if not id.begins_with("realm/"):
		confirming = ""
		super(id)
		return
	buttons.clear()
	estate_note = realm_action(id.trim_prefix("realm/"))

func realm_action(action: String) -> String:
	var t: Dictionary = realms.s.towns.values()[region]
	var row: Dictionary = envoy.goods.values()[offer]
	var approved := confirming==action
	confirming = ""
	if action.begins_with("select"):
		region = action.trim_prefix("select").to_int()
		return ""
	if action in ["war","burn"] and not approved:
		confirming = action
		return "Нажмите ещё раз для подтверждения. Выбор другого действия отменит решение."
	match action:
		"learn":
			if team().size()!=1:
				return "Отметьте одного жителя в разделе «Жители»"
			var error: String = estate.train(world,team()[0],"diplomat")
			return error if error!="" else "Обучен дипломат"
		"visit": return envoy.send(world,t)
		"keep","burn": return realms.decide(world,t,action=="keep")
		"siege":
			var error: String = barrack.command(world,team(true),"siege",formation,t.cell)
			return error if error!="" else "Отряд выступил  ·  "+t.region
		"tax","guard":
			t.policy = action
			return "Приказ управляющему передан"
		"travel":
			var error: String = realms.passage(world,t)
			if error=="":
				estate_page = ""
			return error
		"repair":
			if t.core>=world.rules.core_hp or world.wood.stock<world.rules.repair_wood:
				return "Дом цел или не хватает древесины"
			world.wood.stock -= world.rules.repair_wood
			t.core = mini(world.rules.core_hp,t.core+world.rules.repair_hp)
		"prev","next":
			offer = posmod(offer+(1 if action=="next" else -1),envoy.goods.size())
			coins = 0
			volume = 1
		"buy","sell":
			purchasing = action=="buy"
		"less","more": volume = maxi(1,volume+(1 if action=="more" else -1))
		"lower","higher": coins = maxi(1,(coins if coins else row.price)+(1 if action=="higher" else -1))
		"send": return envoy.send(world,t,row.id,volume,coins if coins else row.price,purchasing)
		"auto":
			if realms.s.auto.erase(t.cell):
				return "Регулярная сделка отменена"
			realms.s.auto[t.cell] = {"id":row.id,"n":volume,"price":coins if coins else row.price,"buy":purchasing,"due":world.elapsed()}
			return "Предложение будет отправляться раз в сутки"
		_: return envoy.negotiate(world,t,action)
	return ""

func option(id: String,x: int,y: int,width: int,title: String,on := false,enabled := true):
	button("realm/"+id,Rect2(x,y,width,40),title,on,enabled)

func neighbors_page():
	var s: Dictionary = realms.s
	if not s.towns:
		war_info(120,260,"Начните партию с картой мира")
		return
	var t: Dictionary = s.towns.values()[region]
	var row: Dictionary = envoy.goods.values()[offer]
	var r := world.rules
	var rep = envoy.diplomat(world)
	var eligible: bool = rep!=null and not t.war
	panel(Rect2(105,208,334,459))
	panel(Rect2(450,208,424,459))
	panel(Rect2(885,208,444,459))
	war_info(127,246,"Владения  ·  "+realms.MODES[s.mode]+("  ×%d" % s.lives if s.mode==2 else ""),GOLD)
	for i in s.towns.size():
		var land: Dictionary = s.towns.values()[i]
		var status: String = "?" if not land.contact and land.state!="ruins" else {"capital":"Столица","free":envoy.category(world,land),"fallen":"Выбор","owned":"Ваше","ruins":"Руины"}[land.state]
		option("select"+str(i),119,266+i*49,306,land.region+"  ·  "+status,i==region)
	war_info(127,535,"В пути  ·  %d     Книг  ·  %d" % [s.missions.size(),estate.supply_count(world,"diplomat_book")],ICE)
	option("learn",119,551,306,"Обучить дипломата",false,team().size()==1)
	war_info(127,623,"Книга дипломата  ·  магазин B")
	war_info(127,649,"Лорд  ·  опыт %d  ·  побед %d" % [s.xp,s.victories],MUTED)
	war_info(474,247,t.name if t.contact else t.region,GOLD)
	if t.state=="ruins":
		war_info(474,305,"Остались только руины",RED)
	elif not t.contact:
		war_info(474,299,"Откройте границы в разведке")
		war_info(474,329,"или отправьте дипломата.")
		option("visit",470,373,384,"Отправить посланника",true,eligible and t.state=="free")
		war_info(474,470,"Путь туда и обратно занимает ходы.",MUTED)
		war_info(474,502,"В лесу возможны нападения.",MUTED)
	else:
		war_info(474,281,"%s   ·   %s" % [realms.profiles[t.role].title,t.cell] if t.state=="free" else t.region,ICE)
		war_info(474,315,"Дом %d   ·   Стена %d   ·   Войска %d" % [t.core,t.wall,t.army])
		if t.state=="fallen":
			war_info(474,367,"Захват завершён. Решите судьбу дома.",GOLD)
			war_info(474,402,"Талант  ·  "+world.talents.filter(func(g): return g.id==t.gift)[0].title,ICE)
			option("keep",470,447,384,"Оставить под управлением",true)
			option("burn",470,500,384,"Подтвердить разрушение" if confirming=="burn" else "Разрушить ради ресурсов")
		elif t.state=="owned":
			war_info(474,365,"Население %d  ·  Золото %d" % [t.people,t.gold])
			option("tax",470,399,384,"Собирать налог  ·  %d зол. в сутки" % r.realm_tax,t.policy=="tax")
			option("guard",470,449,384,"Пополнять гарнизон",t.policy=="guard")
			option("repair",470,499,384,"Ремонт  ·  %d древесины" % r.repair_wood)
			option("travel",470,549,384,"Переход  ·  %d крист." % r.realm_return_cost,false,estate.count("travel")>0)
		elif t.state=="free":
			var left: int = maxi(0,t.shield-world.elapsed())
			war_info(474,348,"Купол  ·  ещё %d мин" % left if left else "Купол исчез",ICE)
			if t.war:
				war_info(474,395,"Выбрано бойцов  ·  %d" % team(true).size())
				option("siege",470,422,384,"Начать осаду",true,left==0)
				option("peace",470,475,384,"Предложить мир",false,not t.deployed)
				war_info(474,558,"Для похода нужен командир или герой.",MUTED)
			else:
				option("gift",470,371,384,"Подарок  ·  %d зол." % r.realm_gift,false,eligible)
				option("pact",470,419,384,"Ненападение  ·  %d дней" % r.pact_days,t.pact>world.elapsed(),eligible and not t.ally)
				option("ally",470,467,384,"Военный союз",t.ally,eligible and not t.ally)
				option("aid",470,515,384,"Просить древесину",false,eligible and t.ally)
				option("war",470,563,384,"Подтвердить войну" if confirming=="war" else "Объявить войну",false,eligible)
			war_info(474,640,"Дипломат  ·  "+(rep.first_name if rep else "нет свободного"),ICE)
	if not t.contact or t.state!="free" or t.war:
		war_info(909,247,"Таланты лорда",GOLD)
		var gifts: Array = [world.lord.talent]+world.lord.inherited
		for i in gifts.size():
			war_info(909,299+i*56,gifts[i].title,ICE)
			label(Vector2(909,320+i*56),gifts[i].description,14,PALE)
		return
	war_info(909,247,"Прямая торговля  ·  "+("рынок" if estate.count("market") else "нужен рынок"),GOLD)
	option("buy",905,269,199,"Купить",purchasing)
	option("sell",1111,269,199,"Продать",not purchasing)
	option("prev",905,319,45,"‹")
	option("next",1264,319,45,"›")
	label(Vector2(1107,346),pack.catalog[row.id].title,17,ICE,true)
	war_info(909,390,"У соседа %d    ·    Дома %d    ·    Цена %d" % [t.stock[row.id],envoy.stock(world,row.id),row.price])
	option("less",905,407,45,"−")
	option("more",1059,407,45,"+")
	option("lower",1111,407,45,"−")
	option("higher",1264,407,45,"+")
	label(Vector2(1004,433),"%d шт." % volume,16,PALE,true)
	label(Vector2(1210,433),"%d зол." % (coins if coins else row.price),16,PALE,true)
	war_info(909,480,"Вес %d / %d    ·    Итого %d зол." % [volume*row.weight,floori(rep.capacity()) if rep else 0,volume*(coins if coins else row.price)],ICE)
	option("send",905,502,404,"Отправить предложение",true,eligible and estate.count("market")>0)
	option("auto",905,552,404,"Отменить ежедневную сделку" if s.auto.has(t.cell) else "Отправлять ежедневно",s.auto.has(t.cell),s.auto.has(t.cell) or estate.count("market")>0)
	label(Vector2(909,633),t.last.left(39) if t.last!="" else "Доставка после возвращения дипломата",16,MUTED)

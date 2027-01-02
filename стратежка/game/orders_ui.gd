extends "res://game/population.gd"

const ICONS = preload("res://art/commands.tres")
const ACTIONS := ["move","follow","home","stop","rest","detail","gather","carry","chop","repeat"]
const TITLES := ["Переместить","За лордом","Домой","Стоп","Отдых","Подробнее","Собирать ягоды","Перенести","Рубить","Повторять за лордом"]
const SHORTCUTS := [KEY_M,KEY_F,KEY_H,KEY_X,KEY_R,KEY_ENTER,KEY_B,KEY_C,KEY_L,KEY_V]
const LETTERS := ["M","F","H","X","R","↵","B","C","L","V"]
const COMPACT := {
	"move":"Идти", "follow":"Следом", "home":"Домой", "stop":"Стоп",
	"rest":"Отдых", "detail":"Осмотр", "carry":"Нести", "repeat":"Повтор"
}
var box_start := Vector2.ZERO
var boxing := false
var focus := Vector2.ZERO
var dragging := false
var lock_camera := false
var preview_key := []

func say(message: String):
	notice = message
	timeout = 2.4

func clear_orders_ui():
	context = Rect2()
	targeting = false
	work_mode = ""
	zone_open = false
	draft = {}
	crew = []
	naming = false
	corner = null
	outlining = false
	allow_outside = false
	preview.clear()
	preview_key.clear()
	preview_text = ""
	boxing = false
	buttons.clear()

func choose(people: Array, center := true):
	object_open = false
	object_selected = false
	auto_goal = ""
	clear_orders_ui()
	route.clear()
	dragging = false
	build = ""
	timeout = 0
	results = false
	details = false
	territory = false
	members = people.duplicate()
	selected = members.front() if not members.is_empty() else null
	lock_camera = not center and selected != null
	if selected and center:
		folded = false
		if not filtered().has(selected):
			profession = ""
		var list := filtered()
		var i := list.find(selected)
		if i<roster_start or i>=roster_start+PAGE:
			roster_start = mini(i,maxi(0,list.size()-PAGE))

func toggle_member(p, additive: bool, center: bool):
	var list := members.duplicate() if additive else []
	if p in list:
		list.erase(p)
	else:
		list.append(p)
	choose(list,center)

func use_group(number: int, save: bool):
	if save and not members.is_empty():
		world.store_group(number,members)
		say("Группа %d сохранена   ·   Жителей %d" % [number,members.size()])
		return
	var list := world.recall_group(number)
	if list.is_empty():
		say("Выберите жителей и нажмите Ctrl + %d" % number)
	else:
		choose(list)

func person_at(point: Vector2):
	var best := INF
	var hit
	for p in world.residents:
		var delta: Vector2 = on_map(point)-field.person_position(p)
		if absf(delta.x)<=24 and delta.y>=-80 and delta.y<=8:
			var score := (delta+Vector2(0,34)).length_squared()
			if score<best:
				hit = p
				best = score
	return hit

func pick_map(additive: bool, double: bool):
	var bounds := Rect2(box_start,pointer-box_start).abs()
	boxing = false
	var list := members.duplicate() if additive else []
	var hit = person_at(pointer)
	if bounds.size.length()>6 or (double and hit):
		for p in world.residents:
			var point: Vector2 = field.transform*(field.person_position(p)-Vector2(0,35))
			if point.y<top_edge() or point.y>=field_bottom() or point.x<0 or point.x>=SIZE.x:
				continue
			if (double and hit and p.profession.id==hit.profession.id) or bounds.has_point(point):
				if p not in list:
					list.append(p)
		choose(list,false)
		return true
	if hit:
		toggle_member(hit,additive,false)
		return true
	return false

func open_menu():
	var hit = person_at(pointer)
	var resource := resource_at()
	if hit and hit not in members and (not selected or not world.food.has_minerals(world,resource)):
		choose([hit],false)
	if not selected:
		return
	menu_move = cursor_cell()
	menu_target = menu_move
	if world.food.has_minerals(world,resource) or world.wood.trees.has(resource) or world.wood.ground.has(resource) or world.food.ripe.has(resource) or world.food.ground.has(resource):
		menu_target = resource
	var size := Vector2(286,440)
	var pos := (pointer+Vector2(14,0)).clamp(Vector2(6,54),Vector2(1434,field_bottom()-6)-size)
	context = Rect2(pos,size)
	buttons.clear()

func issue_order(action: String, cell := Vector2i.ZERO):
	var direct := context.has_area() and (world.food.available(action,menu_target)>0 or (action=="carry" and world.wood.ground.has(menu_target)) or (action=="chop" and world.wood.trees.has(menu_target)))
	if action=="mine":
		direct = context.has_area() and world.food.has_minerals(world,menu_target)
	context = Rect2()
	buttons.clear()
	if action in world.food.WORK or action=="mine":
		clear_orders_ui()
		work_mode = action
		targeting = true
		timeout = 0
		if direct:
			inspect_zone(menu_target)
		return
	work_mode = ""
	if action=="move" and not targeting:
		targeting = true
		timeout = 0
		preview_key.clear()
		return
	if action=="detail":
		clear_orders_ui()
		details = true
		return
	var problem := world.issue(members,action,cell,sprint)
	if problem!="":
		say(problem)
		return
	clear_orders_ui()
	say("%s    ·    Жителей %d    ·    Пробел — следующий ход" % [TITLES[ACTIONS.find(action)],members.size()])

func inspect_zone(cell: Vector2i):
	if work_mode=="carry" and world.inventory.ground.has(cell) and world.food.has_minerals(world,cell):
		work_mode = "mine"
	if work_mode=="mine" and not world.food.has_minerals(world,cell):
		say("Укажите валун, камень или руду на земле")
		return
	if work_mode=="gather" and world.food.ground.has(cell) and not world.food.ripe.get(cell,0):
		work_mode = "carry"
	if work_mode=="chop" and world.wood.ground.has(cell) and not world.wood.trees.has(cell):
		work_mode = "logs"
	if work_mode=="chop":
		if not world.wood.trees.has(cell):
			say("Укажите дерево, поваленный ствол или пень")
			return
		if world.wood.trees[cell].stage=="root":
			work_mode = "root"
	if work_mode=="carry" and world.wood.ground.has(cell):
		work_mode = "logs"
	if work_mode=="gather" and not world.food.ripe.has(cell):
		say("Укажите ягодный куст")
		return
	if work_mode!="mine" and world.food.available(work_mode,cell)==0:
		say("Выберите ягоды или брёвна на земле" if work_mode=="carry" else "На кусте нет спелых ягод")
		return
	zone_center = cell
	draft = world.logistics.draft(world,work_mode,cell)
	zone_focus = iso(cell)
	editor_zoom = 0.85
	crew = members.duplicate()
	zone_open = true
	dragging = false
	timeout = 0
	buttons.clear()

func confirm_zone():
	draft.outside = allow_outside
	if world.logistics.update_display(world,draft,crew):
		choose(crew)
		say("Зона обновлена   ·   Приказ продолжается")
		return
	if not draft.bounds.has_area() and not allow_outside and not world.plot.has_point(zone_center):
		say("Нужно разрешение на выход за границу")
		return
	var source = first_source()
	if source==null:
		say("Нет подходящей цели в границах зоны")
		return
	var error := world.issue(crew,work_mode,source,sprint,allow_outside,draft)
	if error!="":
		say(error)
		return
	choose(crew)
	lock_camera = false
	say("Приказ принят    ·    Пробел — следующий ход")

func first_source():
	if not draft.bounds.has_area() and not allow_outside and not world.plot.has_point(zone_center):
		return null
	var options := world.food.sources(work_mode,draft,world)
	if work_mode not in ["logs","carry","mine"]:
		options = options.filter(func(cell): return world.can_work(work_mode,cell))
	if zone_center in options:
		return zone_center
	if not options.is_empty():
		options.sort_custom(func(a,b): return zone_center.distance_squared_to(a)<zone_center.distance_squared_to(b))
		return options[0]
	return null

func refresh_preview():
	if zone_open:
		var source = first_source()
		var stamp := ["zone",source,allow_outside,crew.duplicate(),draft.porters.duplicate(),work_mode]
		if preview_key==stamp:
			return
		preview_key = stamp
		preview.clear()
		preview_text = ""
		if source==null:
			return
		var longest := -1
		for p in crew:
			if p.uid in draft.porters:
				continue
			var tool: bool = work_mode in ["chop","root"] and world.wood.tool_for(p,world.wood.trees[source].stage)==""
			var slot := world.food.approach(world,p,world.placed.house if tool else source,tool,draft)
			if slot.is_empty():
				continue
			preview[p] = slot
			var count: int = slot.path.size()
			if count>longest:
				longest = count
				preview_text = ("За топором   ·   " if tool else "До цели   ·   ")+travel_estimate(p,count,sprint)
		return
	if not selected or details or results:
		return
	var key := [targeting,cursor_cell() if targeting else null,world.turn,sprint,over_field() if targeting else false]
	if key==preview_key:
		return
	preview_key = key
	preview = {}
	preview_text = ""
	if work_mode!="":
		return
	if targeting:
		if over_field():
			preview = world.March.plan(world,members,"move",cursor_cell())
			if preview.is_empty():
				preview_text = "Нет свободного пути"
	else:
		for p in members:
			if world.food.working(p):
				var work_path := world.food.path_for(world,p)
				if not work_path.is_empty():
					preview[p] = work_path
			elif p.order in world.March.TRAVEL:
				var slot := world.March.path_for(world,p)
				if not slot.is_empty():
					preview[p] = slot
	var longest := -1
	var max_cost := 0
	for p in preview:
		var length: int = preview[p].path.size()
		if length==0:
			continue
		var fast: bool = sprint if targeting else p.sprint
		var cost: int = length*p.travel_cost(fast)
		var duration: int = p.travel_turns(length,fast,not targeting and p.recovering)
		if duration>longest or (duration==longest and cost>max_cost):
			longest = duration
			max_cost = cost
			preview_text = p.first_name+"    "+travel_estimate(p,length,fast,duration)

func _draw():
	super()
	if results or details or modal or arrival>=0 or world.residents.is_empty() or zone_open or overlay=="yard":
		return
	if boxing:
		var rect := Rect2(box_start,pointer-box_start).abs()
		draw_rect(rect,Color(ICE,0.12))
		draw_rect(rect,ICE,false,1.5)
	if selected and not zone_open:
		if not targeting and not dev:
			button("estate",Rect2(18,top_edge()+10,144,34),"Владение  ↖")
		var hint_text := "Ctrl + цифра   ·   Записать группу       Пробел   ·   Ждать       ⇥   ·   К лорду"
		if preview_text!="":
			hint_text = preview_text+"       Пробел   ·   Ждать"
		if not selected.replacement.is_empty():
			var pending: String = world.food.TITLES.get(selected.replacement.action,TITLES[ACTIONS.find(selected.replacement.action)])
			if selected.replacement.action=="meet":
				pending = "Подойти за предметом"
			hint_text = "После доставки    ·    "+pending+"       Пробел   ·   Ждать       H   ·   Срочно домой"
		if targeting:
			hint_text = "ЛКМ   ·   Цель      ПКМ   ·   Отмена      "+preview_text
			if work_mode!="":
				hint_text = ("Укажите дерево, ствол или пень" if work_mode=="chop" else "Выберите ягодный куст" if work_mode=="gather" else "Укажите валун, камень или руду" if work_mode=="mine" else "Укажите груз на земле")+"    ·    Средняя кнопка — камера    ·    ПКМ — отмена"
		if timeout>0:
			hint_text = notice
		var y := field_bottom()-41
		draw_rect(Rect2(317,y,806,34),Color("061a32ed"))
		shortcut_hint(Vector2(720,y+23),hint_text,17,GOLD if timeout>0 or targeting else PALE)
	if context.has_area():
		buttons.clear()
		panel(context)
		var heading := selected.full_name if members.size()==1 else "Жители   ·   "+str(members.size())
		if world.wood.trees.has(menu_target):
			heading = world.wood.title(menu_target)
		if world.food.has_minerals(world,menu_target):
			button("mine_here",Rect2(context.position+Vector2(12,9),Vector2(262,34)),"Добыть камень" if world.estate.s.deposits.has(menu_target) else "Собрать камень и руду",true)
		else:
			label(context.position+Vector2(136,34),heading,20,GOLD,true)
		for i in ACTIONS.size():
			action_button(i,Rect2(context.position+Vector2(12,46+i*38),Vector2(262,36)),true)

func action_button(i: int, r: Rect2, menu: bool):
	var action: String = ACTIONS[i]
	var active := (action==("move" if work_mode=="" else work_mode)) if targeting else selected.order==action
	if not targeting:
		active = active or (action=="repeat" and selected.mimic) or (action=="chop" and selected.order=="root") or (action=="carry" and selected.order=="logs")
	button(action,r,"",active)
	var origin := r.position+Vector2(0,r.size.y/2)
	var icon_pos := origin+(Vector2(21,17) if menu else Vector2(16,14))
	if i==8:
		axe_icon(origin+Vector2(17,0),1.0)
	elif i==9:
		label(origin+Vector2(16,7),"↻",24,ICE,true)
	elif i>=6:
		supply_icon(i-6,icon_pos,34 if menu else 28)
	else:
		sprite(ICONS.get_frame_texture("default",i),icon_pos,34 if menu else 28)
	var title: String = TITLES[i] if menu else COMPACT[action]
	if menu and action=="move" and world.free_cell(menu_move) and menu_move!=world.lord.cell:
		title = "Идти сюда"
	if menu and action=="chop" and world.wood.trees.has(menu_target):
		title = {"fell":"Рубить дерево","process":"Обработать ствол","root":"Выкорчевать пень"}[world.wood.trees[menu_target].stage]
	label(origin+Vector2(41 if menu else 35,5),title,16 if menu else 14,PALE)
	if SHORTCUTS[i]==KEY_ENTER:
		key_icon("↵",origin+Vector2(r.size.x-16,0),GOLD)
	else:
		label(origin+Vector2(r.size.x-12,6),LETTERS[i],16,GOLD,true)

func worker_actions():
	super()
	var slot := 0
	for action in COMPACT:
		var rect := Rect2(862+(slot%4)*142,673+int(slot/4.0)*43,137,40)
		action_button(ACTIONS.find(action),rect,false)
		slot += 1
	button("harvest",Rect2(862,762,128,35),"Добыча",true)
	button("pace",Rect2(995,762,119,35),"Бег  ⇧" if sprint else "Шаг  ⇧",sprint)
	button("wait_group",Rect2(1119,762,159,35),"Ждать  Пробел",false,not targeting)
	button("lord_button",Rect2(1283,762,141,35),"К лорду  ⇥")

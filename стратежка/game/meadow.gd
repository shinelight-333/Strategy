extends "res://game/neighbors_ui.gd"

const Forest = preload("res://game/forest.gd")
const Field = preload("res://game/field.gd")
const KEYS := {KEY_W:Vector2i.UP, KEY_A:Vector2i.LEFT, KEY_S:Vector2i.DOWN, KEY_D:Vector2i.RIGHT}
var cooldown := 0.0
var follow_lord := false
var hud_stamp := []
var debug_index := 0
var professions_open := false

func _ready():
	field = Field.new()
	field.game = self
	field.world = world
	world.resident_moved.connect(field.track_step)
	world.enemy_moved.connect(field.track_enemy)
	world.danger.connect(danger_alert)
	world.resident_lost.connect(lost_person)
	field.z_index = -1
	field.hero_pos = iso(world.lord.cell)
	field.position = CENTER-field.hero_pos
	var forest := Forest.new()
	forest.world = world
	forest.show_behind_parent = true
	field.add_child(forest)
	add_child(field)
	setup_maps()

func _process(delta: float):
	pointer = get_local_mouse_position()
	threat_banner = maxf(0,threat_banner-delta)
	if world.lord.hp<=0:
		small_map.area.hide()
		big_map.area.hide()
		queue_redraw()
		return
	advance_wait(delta)
	if rolling and not fight.seen:
		rolling = false
	if object_selected and object_action()=="":
		object_selected = false
	timeout = maxf(0,timeout-delta)
	var continuing: bool = field.step_duration>0 and not field.stopping
	cooldown = maxf(0.0,cooldown)-delta
	field.animate_lord(delta,cooldown)
	if not inspecting() and cooldown<=0 and not world.work.is_empty():
		var message := world.work_step()
		if message!="":
			say(message)
		cooldown = 0.34
	if not inspecting() and not boxing and not route.is_empty() and cooldown <= 0:
		var goal: Vector2i = route.back()
		if not world.free_cell(route.front()) or not world.free_cell(goal) or world.lord.cell.distance_squared_to(route.front())!=1:
			route = world.route(goal)
		if route.is_empty():
			say("Маршрут перекрыт")
		else:
			var next: Vector2i = route.pop_front()
			var remainder := -cooldown if continuing else 0.0
			walk(next,continuing)
			# Переносим долю кадра, не исполняя несколько действий за раз.
			if field.step_duration>0:
				remainder = minf(remainder,cooldown)
				cooldown -= remainder
				field.animate_lord(remainder,cooldown)
			if not fight.seen and not world.free_cell(next) and threat_banner<=0:
				route = world.route(goal)
	if auto_goal!="" and route.is_empty() and not inspecting():
		finish_approach()
	field.clock += delta
	field.animate_steps(delta)
	if arrival >= 0:
		arrival += delta
		if arrival_progress(world.newcomers.size()-1) == 1:
			arrival = -1
			results = true
	if selected and (not lock_camera or details):
		focus = field.person_position(selected)
	elif not selected and not territory and not lock_camera:
		if follow_lord:
			focus = focus.lerp(field.hero_pos,1.0-exp(-delta*1000.0/world.rules.camera_follow_ms))
			if focus.distance_squared_to(field.hero_pos)<0.0025:
				focus = field.hero_pos
		else:
			focus = field.hero_pos
	follow_lord = not selected and not territory and not lock_camera and not zone_open and overlay!="yard" and arrival<0 and not results and not details
	field.scale = Vector2.ONE*ZOOMS[zoom]
	var center := CENTER
	if zone_open:
		focus = zone_focus
		center = Vector2(480,327)
		field.scale = Vector2.ONE*editor_zoom
	elif overlay=="yard":
		focus = iso(world.plot_center())
		center = Vector2(720,394)
		field.scale = Vector2.ONE*0.94
	elif arrival >= 0:
		frame_group(true)
		center.y = 322
	elif details:
		center = Vector2(280,355)
	elif results:
		frame_group(false)
		center.y = 164
	elif not world.residents.is_empty() and not folded:
		center.y = 253+(field_bottom()-522)*0.5
	if pinned_hud() and scale.y!=1.0:
		center.y = to_global(Vector2(0,(top_edge()+field_bottom())*0.5)).y
	field.scale /= scale
	field.position = to_local(center)-focus*field.scale
	refresh_preview()
	update_maps()
	field.queue_redraw()
	refresh_hud()

func refresh_hud():
	# Ввод и действия меняют панели. Между шагами меняются только подсказки.
	var stamp := [pointer,global_transform,world.turn,world.lord.cell,world.lord.ap,
		route.size(),notice,timeout>0,threat_banner>0,arrival>=0,until_dawn,lock_camera,world.lord.hp,
		selected,desk,build,zoom,modal,results,object_open,object_selected,buttons.is_empty()]
	if over_field():
		stamp.append(cursor_cell())
		stamp.append(resource_at())
	if hud_stamp!=stamp or dev or inspecting() or boxing or dragging or fight.seen or fight.body_until>0:
		hud_stamp = stamp
		queue_redraw()

func frame_group(with_portal: bool):
	var bounds := Rect2(iso(world.lord.cell)-Vector2(0,146),Vector2(0,155))
	if with_portal:
		bounds = bounds.merge(Rect2(iso(world.placed.portal)-Vector2(0,147),Vector2(0,170)))
	for person in world.newcomers:
		bounds = bounds.merge(Rect2(iso(person.cell)-Vector2(0,86),Vector2(0,100)))
	focus = bounds.get_center()
	var height := 510.0 if with_portal else 215.0
	field.scale = Vector2.ONE*minf(height/bounds.size.y,1.0)

func walk(to: Vector2i, continuing := false):
	var error := world.step(to,running)
	cooldown = (world.rules.run_step_ms if running else world.rules.walk_step_ms)/1000.0
	if error != "":
		route.clear()
		say(error)
	else:
		lock_camera = false
		field.start_stride(cooldown,not continuing,route.is_empty())

func inspecting() -> bool:
	return professions_open or estate_page!="" or plan_id!="" or arrival >= 0 or results or selected != null or zone_open or overlay!="" or bag_open or desk!="" or shop_open or wait_open

func _input(event):
	if not event is InputEventMouseMotion:
		hud_stamp.clear()
		small_map.invalidate()
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_MIDDLE and not event.pressed:
		dragging = false
	if world.lord.hp<=0:
		if (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_ENTER) or (event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and buttons.get("restart",Rect2()).has_point(event.position)):
			get_tree().reload_current_scene()
		return
	if professions_open:
		if event is InputEventKey and event.pressed and event.physical_keycode==KEY_ESCAPE:
			close_professions()
		if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
			if event.button_index==MOUSE_BUTTON_LEFT:
				for id in buttons:
					if buttons[id].has_point(event.position):
						command(id)
						return
			close_professions()
		return
	if (not wait_open and estate_input(event)) or day_input(event):
		return
	if rolling:
		if event is InputEventMouseButton and event.pressed:
			pointer = event.position
			if event.button_index==MOUSE_BUTTON_LEFT and over_field():
				fight_command("roll",cursor_cell())
			elif event.button_index==MOUSE_BUTTON_RIGHT:
				cancel()
		elif event is InputEventKey and event.pressed and not event.echo:
			if event.physical_keycode==KEY_ESCAPE:
				cancel()
			elif event.physical_keycode in KEYS:
				fight_command("roll",world.lord.cell+KEYS[event.physical_keycode])
		return
	if arrival >= 0:
		return
	if desk_input(event) or bag_input(event) or work_input(event):
		return
	if object_open:
		if (event is InputEventKey and event.pressed and event.physical_keycode==KEY_ESCAPE) or (event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT):
			object_open = false
			buttons.clear()
		elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
			for id in buttons:
				if buttons[id].has_point(event.position):
					object_command(id.trim_prefix("resource_"))
					break
		return
	if event is InputEventMouseMotion:
		pointer = event.position
		if dragging and not modal and not details and not results:
			lock_camera = true
			focus = (focus-event.relative/field.scale).clamp(-TILE*world.MAP.size.x,TILE*world.MAP.size.x)
	if event is InputEventMouseButton:
		pointer = event.position
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			dragging = event.pressed and over_field()
		if not event.pressed:
			if boxing and event.button_index==MOUSE_BUTTON_LEFT:
				if selected and not event.ctrl_pressed and over_field() and box_start.distance_to(pointer)<=6:
					var cell := resource_at()
					if world.food.has_minerals(world,cell):
						issue_order("mine")
						inspect_zone(cell)
						return
				if not pick_map(event.ctrl_pressed,false) and over_field() and not selected:
					select_or_walk()
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			for id in buttons:
				if buttons[id].has_point(pointer):
					if event.ctrl_pressed and id.begins_with("pick_"):
						var uid: int = id.get_slice("_",1).to_int()
						for person in world.residents:
							if person.uid==uid:
								toggle_member(person,true,false)
								return
					command(id)
					return
		if zone_open:
			return
		if not modal and not inspecting() and build=="" and over_field() and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
			var hit := encounter_at(pointer)
			if not hit.is_empty():
				if event.button_index==MOUSE_BUTTON_RIGHT:
					cancel()
					say("ЛКМ по телу  ·  извлечь трофеи" if hit.id=="extract" else "Выберите действие на панели")
				else:
					fight_command(hit.id,hit.cell)
				return
		if modal:
			return
		if context.has_area():
			context = Rect2()
			buttons.clear()
			return
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if not world.work.is_empty() or not route.is_empty():
				cancel()
				return
			if not inspecting() and build=="" and over_field():
				object_selected = false
				menu_target = resource_at()
				if object_action()!="":
					object_open = true
					buttons.clear()
					return
			if not results and not details and not targeting and build=="" and over_field() and (selected or person_at(pointer)):
				open_menu()
			else:
				back()
			return
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_LEFT,MOUSE_BUTTON_WHEEL_RIGHT]:
			if details:
				return
			if results or (not folded and pointer.y >= field_bottom() and pointer.y < bottom_edge()):
				scroll_people(-1 if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_LEFT] else 1)
				return
		if results or details:
			return
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: zoom = mini(2,zoom+1)
			MOUSE_BUTTON_WHEEL_DOWN: zoom = maxi(0,zoom-1)
			MOUSE_BUTTON_LEFT:
				if over_field():
					if work_mode!="":
						inspect_zone(resource_at())
					elif targeting:
						issue_order("move",cursor_cell())
					elif not world.residents.is_empty():
						box_start = pointer
						boxing = true
						if event.double_click:
							pick_map(event.ctrl_pressed,true)
					elif build=="" and portal_hit():
						first_summon()
					else:
						select_or_walk()
	if event is InputEventKey and event.pressed:
		var code: int = event.physical_keycode
		if modal:
			if code == KEY_ENTER and not event.echo:
				command("begin" if remaining==0 else "auto")
			return
		if not world.residents.is_empty() and not details and not results and not event.echo:
			if code==KEY_J:
				journal_folded = not journal_folded
				return
			if code>=KEY_0 and code<=KEY_9:
				use_group(code-KEY_0,event.ctrl_pressed)
				return
			if selected:
				if code in SHORTCUTS:
					var action: String = ACTIONS[SHORTCUTS.find(code)]
					if action!="move" or not targeting or work_mode!="":
						if action=="move":
							targeting = false
						issue_order(action)
					return
				match code:
					KEY_SPACE:
						if not targeting and not context.has_area():
							command("wait_group")
						return
					KEY_SHIFT: command("pace")
					KEY_G: grid = not grid
		if inspecting():
			if event.echo:
				return
			match code:
				KEY_ESCAPE: back()
				KEY_TAB: return_to_lord()
				KEY_ENTER:
					if selected:
						details = true
				KEY_LEFT,KEY_RIGHT:
					if not details:
						scroll_people(-1 if code==KEY_LEFT else 1)
			return
		if KEYS.has(code) and not territory:
			if not event.echo or (cooldown <= 0 and not fight.seen and threat_banner<=0):
				cancel()
				walk(world.lord.cell+KEYS[code])
			return
		if event.echo:
			return
		match code:
			KEY_ESCAPE: cancel()
			KEY_G: command("grid")
			KEY_SHIFT: command("run")
			KEY_SPACE: command("wait")
			KEY_R: fight_command("sleep")
			KEY_TAB:
				if lock_camera and not territory:
					return_to_lord()
				else:
					command("view")
			KEY_1,KEY_2,KEY_3:
				var id: String = world.buildings.keys()[code-KEY_1]
				if not world.placed.has(id) or (id=="portal" and world.residents.is_empty()):
					command(id)
			KEY_F1:
				if OS.is_debug_build():
					dev = not dev
			_:
				if dev:
					developer_action(code)

func portal_hit() -> bool:
	if not world.placed.has("portal") or not world.residents.is_empty():
		return false
	var local: Vector2 = on_map(pointer)-iso(world.placed.portal)
	var width: float = world.buildings.portal.width
	return ((local+Vector2(0,width*0.32))/(Vector2(0.31,0.42)*width)).length_squared() <= 1.0

func return_to_lord():
	choose([])
	arrivals.clear()

func back():
	if context.has_area() or targeting or boxing:
		clear_orders_ui()
	elif details:
		details = false
		if results:
			selected = null
		buttons.clear()
	elif inspecting():
		return_to_lord()
	else:
		cancel()

func first_summon(skip_animation := false):
	cancel()
	var error := world.summon()
	if error != "":
		say(error)
		return
	return_to_lord()
	result_start = 0
	if skip_animation:
		results = true
	else:
		arrival = 0.0

func population_command(id: String):
	if id.begins_with("group_"):
		use_group(id.get_slice("_",1).to_int(),false)
		return
	if id.begins_with("mark_"):
		var p = world.newcomers[id.get_slice("_",1).to_int()]
		if p in arrivals:
			arrivals.erase(p)
		else:
			arrivals.append(p)
		return
	if id.begins_with("pick_") or id.begins_with("inspect_") or id.begins_with("glass_"):
		var index := id.get_slice("_",1).to_int()
		if not id.begins_with("pick_"):
			results = true
			details = true
			selected = world.newcomers[index]
			buttons.clear()
		else:
			for person in world.residents:
				if person.uid == index:
					choose([person])
					break
		return
	if id in ACTIONS:
		var direct := id=="move" and context.has_area() and world.free_cell(menu_move) and menu_move!=world.lord.cell
		if id=="move":
			targeting = direct
		issue_order(id,menu_move if id=="move" else menu_target)
		return
	match id:
		"chop_one":
			choose([selected])
			issue_order("chop")
		"berries","berries_one":
			choose(arrivals if id=="berries" else [selected])
			issue_order("gather")
		"outside":
			allow_outside = not allow_outside
			timeout = 0
		"zone_apply": confirm_zone()
		"zone_cancel": clear_orders_ui()
		"all":
			if arrivals.size()==world.newcomers.size():
				arrivals.clear()
			else:
				arrivals.assign(world.newcomers)
		"dispatch","send_one":
			choose(arrivals if id=="dispatch" else [selected])
			issue_order("move")
		"pace": sprint = not sprint
		"wait_group":
			if not targeting:
				timeout = 0
				world.finish_turn()
		"close","close_card": back()
		"lord","lord_button": return_to_lord()
		"find":
			choose([selected])
		"prev","next": scroll_people(-1 if id=="prev" else 1)
		"fold": folded = not folded
		"filter": open_professions()
	buttons.clear()

func object_command(id: String):
	object_open = false
	object_selected = false
	buttons.clear()
	if id in ["object_close","return_object"]:
		return
	cancel()
	timeout = 0
	territory = false
	if id=="miners":
		open_estate("mine",menu_target)
		return
	if id=="personal":
		var error := world.start_work(object_action(),menu_target)
		if error!="":
			say(error)
		return
	auto_goal = id
	var house := id=="axe"
	var target: Vector2i = world.placed.house if house else menu_target
	var radius: int = world.buildings.house.radius+1 if house else 1
	route = world.approach_path(target,radius)
	if route.is_empty():
		finish_approach()

func finish_approach():
	var goal := auto_goal
	auto_goal = ""
	var error := ""
	if goal=="axe":
		error = world.take_axe()
	elif world.March.distance(world.lord.cell,menu_target)>1:
		error = "Нет прохода к цели"
	if error!="":
		say(error)
	elif object_action()!="":
		object_open = true
		buttons.clear()

func cancel():
	until_dawn = 0
	rolling = false
	object_selected = false
	auto_goal = ""
	world.end_work()
	route.clear()
	build = ""
	timeout = 0

func command(id: String):
	if professions_open:
		if id.begins_with("job:") or id.begins_with("team:"):
			apply_profession(id.get_slice(":",1),id.begins_with("team:"))
		close_professions()
		return
	if id=="profession_change" and selected:
		open_estate("people")
		picked = [selected.uid]
		list_start = floori(list_entries().find(selected)/float(PER_LIST))*PER_LIST
		return
	if id=="mine_here":
		issue_order("mine")
		return
	if id=="harvest":
		clear_orders_ui()
		open_estate("mine")
		return
	if id=="estate":
		open_estate()
		return
	if day_command(id):
		return
	if id in ["attack","strong","block","aim","extract","shoot"]:
		fight_command(id)
		return
	if id.begins_with("resource_") or id=="return_object":
		object_command(id.trim_prefix("resource_"))
		return
	if desk_command(id) or bag_command(id) or work_command(id):
		return
	if id=="journal":
		journal_folded = not journal_folded
		return
	if modal:
		if id == "begin" and remaining == 0:
			modal = false
			say("Выберите свиток внизу справа или нажмите 1, 2, 3")
		elif id == "auto":
			if remaining == 0:
				world.lord.stats.fill(world.rules.start_stat)
				remaining = world.rules.points
			else:
				for i in remaining:
					world.lord.stats[i%world.lord.stats.size()] += 1
				remaining = 0
		elif id.begins_with("+") or id.begins_with("-"):
			var index := id.substr(1).to_int()
			var change := 1 if id[0]=="+" else -1
			if remaining >= change and world.lord.stats[index]+change >= world.rules.start_stat:
				world.lord.stats[index] += change
				remaining -= change
		world.lord.prepare(world.lord.talent)
		return
	timeout = 0
	if inspecting() or id in ["lord","fold","filter","prev","next"] or id.begins_with("pick_") or id.begins_with("group_"):
		population_command(id)
		return
	if id=="portal" and world.placed.has(id):
		first_summon()
		return
	if world.buildings.has(id) and not world.placed.has(id):
		object_selected = false
		world.end_work()
		auto_goal = ""
		route.clear()
		build = "" if build==id else id
		return
	match id:
		"wait":
			cancel()
			world.finish_turn()
		"grid": grid = not grid
		"run": running = not running
		"view":
			if not world.placed.has("house"):
				say("Сначала установите дом лорда")
				return
			cancel()
			lock_camera = false
			territory = not territory
			if territory:
				zoom = 0
				focus = iso(world.placed.house)
			else:
				zoom = 1

func select_or_walk():
	var cell := cursor_cell()
	if build=="" and not world.scout.known.has(cell):
		say("Неизведанная земля  ·  подойдите ближе")
		return
	if build=="":
		cell = rock_at(cell)
	if build=="" and (world.wood.trees.has(cell) or world.food.ripe.has(cell)):
		cancel()
		menu_target = cell
		object_selected = true
		buttons.clear()
		return
	select_cell(cell)

func select_cell(cell: Vector2i):
	object_selected = false
	world.end_work()
	auto_goal = ""
	timeout = 0
	if build=="" and not world.summoned and estate.s.deposits.has(cell):
		cancel()
		menu_target = cell
		object_open = true
		buttons.clear()
		return
	if build=="" and world.summoned:
		for anchor in estate.s.sites:
			if estate.area(estate.s.sites[anchor].id,anchor).has_point(cell):
				open_estate("army" if estate.s.sites[anchor].id=="barracks" else "works")
				return
		if world.food.has_minerals(world,cell):
			open_estate("mine",cell)
			return
	if build != "":
		var error := world.place(build,cell)
		if error != "":
			say(error)
			return
		say("Поселение основано" if build=="house" else world.buildings[build].title+" · Готово")
		build = ""
		if world.placed.size() == world.buildings.size():
			say("Нажмите на портал или клавишу 2, чтобы призвать фермеров")
		return
	for id in world.placed:
		if id == "dome" and world.dome_end == 0:
			continue
		if world.footprint(id,world.placed[id]).has_point(cell):
			if id == "house":
				command("view")
			elif id == "portal":
				first_summon()
			else:
				say(world.buildings[id].description)
			return
	if territory:
		return
	if fight.seen and world.lord.cell.distance_squared_to(fight.focus().cell)<=world.cycle.visibility(world,world.lord)**2:
		walk(cell)
		return
	route = world.route(cell)
	if route.is_empty() and cell != world.lord.cell:
		say("Сюда нельзя пройти")

func developer_action(code: int):
	cancel()
	match code:
		KEY_F2:
			world.lord.prepare(world.talents[debug_index])
			debug_index = (debug_index+1)%world.talents.size()
			say(world.lord.talent.title)
		KEY_F3:
			for i in int(60.0/world.rules.minutes_per_turn):
				if fight.seen:
					break
				world.finish_turn()
		KEY_F4:
			first_summon(true)
		KEY_F11:
			world.front.spawn(world,"goblin",world.lord.cell+Vector2i.LEFT*4)
			fight.observe(world)
		KEY_F12:
			if world.placed.has("house"):
				if world.dome_end>0:
					world.paths.fill_solid_region(world.footprint("dome",world.placed.dome),false)
				world.dome_end = 0
				world.front.night(world,true)
		KEY_F8:
			var built := 0
			for cell in world.estate.s.sites:
				if not world.estate.s.sites[cell].done:
					world.estate.finish(world,cell)
					built += 1
			say("Завершено построек   ·   %d" % built)
		KEY_F7:
			if world.placed.has("house"):
				world.wood.stock = mini(world.rules.wood_capacity,world.wood.stock+world.rules.debug_wood)
				world.wood.axes += 1
				say("Древесина   %d    ·    Топоры   %d" % [world.wood.stock,world.wood.axes])
		KEY_F6:
			if world.placed.has("house"):
				var amount := mini(world.rules.debug_berries,world.rules.house_capacity-world.food.stock)
				world.food.stock += amount
				world.food.log_event(world,"В дом добавлено %d" % amount)
				say("Ягод в доме   %d" % world.food.stock)
		KEY_T:
			if world.free_cell(cursor_cell()):
				world.lord.cell = cursor_cell()
				world.scout.reveal(world,world.lord)

func open_professions():
	dragging = false
	boxing = false
	professions_open = true
	buttons.clear()

func close_professions():
	professions_open = false
	buttons.clear()

func profession_pool() -> Array:
	if estate_page in ["people","army"]:
		return world.residents.filter(func(p): return p.military()==(estate_page=="army"))
	return world.residents

func apply_profession(job: String, select_group: bool):
	var pool := profession_pool()
	var people := pool.filter(func(p): return job=="" or p.profession.id==job)
	if estate_page!="":
		estate_profession = job
		list_start = 0
		if select_group:
			picked = people.map(func(p): return p.uid)
	else:
		profession = job
		roster_start = 0
		if select_group:
			choose(people)

func _draw():
	super()
	if not professions_open:
		return
	buttons.clear()
	draw_rect(Rect2(Vector2.ZERO,SIZE),Color("031224a0"))
	var pool := profession_pool()
	var counts := {"":pool.size()}
	for p in pool:
		var job: String = p.profession.id
		counts[job] = counts.get(job,0)+1
	var jobs := counts.keys()
	jobs.erase("")
	jobs.sort_custom(func(a,b): return world.professions[a].title<world.professions[b].title)
	jobs.push_front("")
	var rows := ceili(jobs.size()/2.0)
	var top := 405-(rows*51+130)/2.0
	panel(Rect2(255,top,930,rows*51+130))
	label(Vector2(289,top+44),"Отбор по профессии",25,GOLD)
	button("close_jobs",Rect2(1027,top+16,126,37),"Закрыть")
	label(Vector2(289,top+80),"Название фильтрует список. «Выбрать» отмечает всю группу и снимает прежние отметки.",16,ICE)
	var current := profession if estate_page=="" else estate_profession
	for i in jobs.size():
		var job: String = jobs[i]
		var pos := Vector2(288+441*(0 if i<rows else 1),top+98+51*(i%rows))
		var title: String = "Все профессии" if job=="" else world.professions[job].title
		button("job:"+job,Rect2(pos,Vector2(292,43)),title+"   ·   "+str(counts[job]),current==job)
		button("team:"+job,Rect2(pos+Vector2(300,0),Vector2(124,43)),"Выбрать",false,counts[job]>0)

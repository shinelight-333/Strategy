extends "res://game/session_ui.gd"

const Meadow = preload("res://game/meadow.tscn")
var folder := "user://saves"
var seconds := 0.0
var retry := 0.0
var pan := Vector2.ZERO
var last_tick := 0
var pinned := false

func _ready():
	get_tree().auto_accept_quit = false
	archive = Archive.new(folder)
	var config := ConfigFile.new()
	if config.load(folder.path_join("screen.cfg"))==OK:
		var mode = config.get_value("screen","mode",0)
		var size = config.get_value("screen","scale",0)
		if mode is int and mode>=0 and mode<MODES.size():
			screen_mode = mode
		if size in SCALE_OPTIONS:
			percent = size
	apply_screen()
	var preview = Meadow.instantiate()
	preview.preview_only = true
	install(preview)
	open("home")
	last_tick = Time.get_ticks_msec()

func apply_screen():
	var win := get_window()
	if DisplayServer.get_name()!="headless":
		var changed: bool = win.mode!=MODES[screen_mode]
		if changed:
			win.mode = MODES[screen_mode]
		if screen_mode==0 and (changed or not game):
			var area := DisplayServer.screen_get_usable_rect(win.current_screen)
			var ratio := minf(1.0,minf(area.size.x/1200.0,area.size.y/720.0))
			win.size = Vector2i(Vector2(1152,648)*ratio)
			win.move_to_center()
	pan = Vector2.ZERO
	pinned = false
	if game:
		position_ui(0)

func settings():
	apply_screen()
	var config := ConfigFile.new()
	config.set_value("screen","mode",screen_mode)
	config.set_value("screen","scale",percent)
	if DirAccess.make_dir_recursive_absolute(archive.directory)!=OK or config.save(folder.path_join("screen.cfg"))!=OK:
		note = "Не удалось записать настройки экрана."

func position_ui(delta: float):
	var factor := ui_factor()
	var hud: bool = game.pinned_hud()
	if game.modal:
		factor = minf(factor,1.3)
	if hud!=pinned:
		pan = Vector2(MID.x*maxf(0,factor-1) if hud else 0,0)
		pinned = hud
	if factor>1 and not game.modal and page=="" and delta>0 and get_window().has_focus():
		var p := get_local_mouse_position()
		var edge := Vector2(26,26)
		if Rect2(Vector2.ZERO,MID*2).has_point(p):
			var speed := ((edge-p).max(Vector2.ZERO)-(edge+p-MID*2).max(Vector2.ZERO))/edge
			var limit := MID*(factor-1)
			pan = (pan+speed*delta*940).clamp(-limit,limit)
	game.scale = Vector2.ONE*factor
	game.position = MID*(1.0-factor)+pan
	if hud:
		game.position.y = MID.y*2*(1.0-factor)

func install(next):
	if game:
		remove_child(game)
		game.queue_free()
	game = next
	game.z_index = -10
	add_child(game)
	game.set_process_input(false)
	pan = Vector2.ZERO
	pinned = false
	position_ui(0)
	game.field.scale = Vector2.ONE*game.ZOOMS[game.zoom]/game.scale
	game.field.position = game.to_local(game.CENTER)-game.field.hero_pos*game.field.scale
	game.update_maps()
	toast_time = 0
	retry = 0

func open(target: String):
	editing_key = false
	page = target
	if target in ["home","pause","defeat"]:
		home = target
	note = ""
	buttons.clear()
	game.process_mode = Node.PROCESS_MODE_INHERIT if page=="" else Node.PROCESS_MODE_DISABLED
	if page=="":
		last_tick = Time.get_ticks_msec()
	else:
		game.dragging = false
		game.boxing = false
		game.map_drag = false
	queue_redraw()

func new_party(bonus := 0):
	var next = Meadow.instantiate()
	next.world.realms.s.mode = difficulty
	next.world.supplies.gold += bonus
	next.world.front.generate(next.world,world_key if world_key!="" else str(randi()))
	editing_key = false
	world_key = ""
	install(next)
	party = str(Time.get_unix_time_from_system())+"-"+str(randi())
	seconds = 0
	home = "pause"
	open("")

func inform(message: String):
	if page=="":
		toast = message
		toast_time = 2.8
	else:
		note = message
	queue_redraw()

func save_slot(i: int) -> bool:
	if party=="" or game.modal or game.world.lord.hp<=0:
		inform("Сохранение доступно живому лорду на поляне.")
		return false
	if game.fight.combat(game.world):
		inform("Во время боя сохранение недоступно.")
		return false
	var elapsed := 0.0 if i in Archive.AUTO else seconds
	if not archive.write_slot(i,game,party,elapsed):
		inform("Не удалось записать файл. Проверьте свободное место.")
		return false
	seconds = elapsed
	inform("Игра сохранена   ·   "+archive.title(i))
	return true

func load_slot(i: int) -> bool:
	if i<0:
		return false
	var record: Dictionary = archive.read_slot(i)
	if not record.has("meta"):
		archive.refresh()
		inform(record.get("error","Слот пока пуст"))
		return false
	var next = Meadow.instantiate()
	if not Archive.Snapshot.restore(next,record.data):
		next.free()
		inform("Не удалось восстановить партию.")
		return false
	install(next)
	difficulty = next.world.realms.s.mode
	party = record.meta.party
	seconds = record.meta.seconds
	home = "pause"
	# Маршрут, работа и ожидание могут менять мир уже на первом кадре.
	var moving: bool = game.until_dawn>0 or not game.route.is_empty() or not game.world.work.is_empty() or game.auto_goal!=""
	open("pause" if moving else "")
	inform("Игра загружена   ·   "+archive.title(i))
	return true

func interval() -> float:
	return game.world.rules.autosave_minutes*60.0

func defeat():
	var w = game.world
	if w.realms.revive(w):
		game.route.clear()
		game.auto_goal = ""
		game.until_dawn = 0
		inform("Лорд воскрес  ·  "+w.realms.MODES[w.realms.s.mode])
		return
	open("defeat")
	if w.realms.s.mode!=0 and not archive.end_party(party):
		inform("Не удалось отметить завершённую партию на диске")

func tick(delta: float):
	if page!="" or game.modal or get_tree().paused:
		return
	if game.world.lord.hp<=0:
		defeat()
		return
	if not game.inspecting() and not game.object_open and not game.context.has_area() and not game.dev:
		seconds = minf(interval(),seconds+delta)
		retry = maxf(0,retry-delta)
	if seconds>=interval() and retry<=0 and not game.fight.combat(game.world):
		if not save_slot(archive.next_auto()):
			retry = 30

func _process(delta: float):
	var had_toast := toast_time>0
	toast_time = maxf(0,toast_time-delta)
	var now := Time.get_ticks_msec()
	tick((now-last_tick)/1000.0)
	last_tick = now
	if page=="":
		position_ui(delta)
		if had_toast and toast_time<=0:
			queue_redraw()
	else:
		pointer = menu_transform().affine_inverse()*get_local_mouse_position()
		queue_redraw()

func request_exit():
	if not game or game.modal or game.world.lord.hp<=0:
		get_tree().quit()
		return
	if game.fight.combat(game.world) or not save_slot(Archive.EXIT):
		open("leave")
		return
	get_tree().quit()

func _notification(what):
	if what==NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree():
		request_exit()

func back():
	if page=="pause":
		open("")
	elif page=="overwrite":
		open("save")
	else:
		open(home)

func select_action(id: String):
	if id.begins_with("mode"):
		screen_mode = id.trim_prefix("mode").to_int()
		settings()
	elif id.begins_with("size"):
		percent = SCALE_OPTIONS[id.trim_prefix("size").to_int()]
		settings()
	elif id.begins_with("slot"):
		pending = id.trim_prefix("slot").to_int()
		if page=="load":
			load_slot(pending)
		elif page=="save" and pending<Archive.QUICK:
			if not archive.slots[pending].is_empty():
				open("overwrite")
			elif save_slot(pending):
				open("pause")
				inform("Игра сохранена   ·   "+archive.title(pending))
	else:
		match id:
			"difficulty":
				difficulty = (difficulty+1)%game.world.realms.MODES.size()
				queue_redraw()
			"resume":
				if page=="defeat" and game.world.realms.s.mode==1:
					difficulty = 1
					new_party(game.world.rules.realm_bonus)
				elif page=="pause":
					open("")
				else:
					load_slot(archive.latest(party if page=="defeat" else ""))
			"back": back()
			"exit": request_exit()
			"seed":
				editing_key = true
				queue_redraw()
			"new":
				if home=="pause" and not game.modal:
					open("restart")
				else:
					new_party()
			"yes":
				match page:
					"leave": get_tree().quit()
					"restart": new_party()
					"overwrite":
						open("save")
						if save_slot(pending):
							open("pause")
							inform("Игра сохранена   ·   "+archive.title(pending))
			"save","load","screen":
				archive.refresh()
				open(id)

func idle() -> bool:
	return not game.inspecting() and not game.object_open and not game.context.has_area() and not game.rolling and not game.boxing and game.build=="" and game.route.is_empty() and not game.object_selected and game.world.work.is_empty() and game.until_dawn==0 and game.auto_goal=="" and game.estate_page=="" and game.plan_id==""

func _input(event):
	if not game:
		return
	# При вводе без скан-кода Windows может передать Pause для любой клавиши.
	# Если физический код достоверен, сохраняем привязки независимо от раскладки.
	if event is InputEventKey and event.physical_keycode in [KEY_NONE,KEY_UNKNOWN,KEY_PAUSE] and event.keycode not in [KEY_NONE,KEY_UNKNOWN]:
		event = event.duplicate()
		event.physical_keycode = event.keycode
	if page=="" and game.world.lord.hp<=0:
		defeat()
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode
		if editing_key:
			if key in [KEY_ESCAPE,KEY_ENTER]:
				if key==KEY_ESCAPE:
					world_key = ""
				editing_key = false
			elif key==KEY_BACKSPACE:
				world_key = world_key.left(-1)
			elif event.unicode>32 and world_key.length()<14:
				world_key += String.chr(event.unicode)
			queue_redraw()
			return
		if page not in ["leave","overwrite","restart"]:
			if key==KEY_F5:
				save_slot(Archive.QUICK)
				return
			if key==KEY_F9:
				load_slot(Archive.QUICK)
				return
		if page!="":
			if key in [KEY_ESCAPE,KEY_F10]:
				back()
			elif key==KEY_ENTER and page in ["home","pause","defeat"]:
				if page=="defeat" and game.world.realms.s.mode==1:
					select_action("resume")
				elif page!="pause" and archive.latest(party if page=="defeat" else "")<0:
					new_party()
				else:
					select_action("resume")
			return
		if key==KEY_F10 or (key==KEY_ESCAPE and idle()):
			open("pause")
			return
	if page!="":
		if event is InputEventMouseButton and event.pressed:
			if event.button_index==MOUSE_BUTTON_RIGHT:
				back()
			elif event.button_index==MOUSE_BUTTON_LEFT:
				var pos: Vector2 = menu_transform().affine_inverse()*event.position
				for id in buttons:
					if buttons[id].has_point(pos):
						select_action(id)
						break
		return
	var local_event = event.xformed_by(game.global_transform.affine_inverse()) if event is InputEventMouse else event
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and game.buttons.get("pause",Rect2()).has_point(local_event.position):
		open("pause")
	else:
		game._input(local_event)

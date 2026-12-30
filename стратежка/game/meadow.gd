extends "res://game/interface.gd"

const Forest = preload("res://game/forest.gd")
const Field = preload("res://game/field.gd")
const KEYS := {KEY_W:Vector2i.UP, KEY_A:Vector2i.LEFT, KEY_S:Vector2i.DOWN, KEY_D:Vector2i.RIGHT}
var focus := Vector2.ZERO
var cooldown := 0.0
var dragging := false
var debug_index := 0

func _ready():
	field = Field.new()
	field.game = self
	field.world = world
	field.z_index = -1
	field.position = CENTER
	var forest := Forest.new()
	forest.world = world
	forest.show_behind_parent = true
	field.add_child(forest)
	add_child(field)

func _process(delta: float):
	pointer = get_local_mouse_position()
	timeout = maxf(0,timeout-delta)
	cooldown -= delta
	if not route.is_empty() and cooldown <= 0:
		walk(route.pop_front())
	var speed := 1.0-exp(-delta*19)
	field.clock += delta
	field.hero_pos = field.hero_pos.lerp(iso(world.lord.cell),speed)
	if not territory:
		focus = field.hero_pos
	field.scale = Vector2.ONE*ZOOMS[zoom]
	field.position = CENTER-focus*field.scale
	field.queue_redraw()
	queue_redraw()

func say(message: String):
	notice = message
	timeout = 2.4

func walk(to: Vector2i):
	var error := world.step(to,running)
	if error != "":
		route.clear()
		say(error)
	cooldown = 0.095 if running else 0.16

func _input(event):
	if event is InputEventMouseMotion:
		pointer = event.position
		if dragging and territory:
			focus = (focus-event.relative/field.scale).clamp(-TILE*25,TILE*25)
	if event is InputEventMouseButton:
		pointer = event.position
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			dragging = event.pressed and over_field()
		if not event.pressed:
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			for id in buttons:
				if buttons[id].has_point(pointer):
					command(id)
					return
		if modal:
			return
		match event.button_index:
			MOUSE_BUTTON_RIGHT: cancel()
			MOUSE_BUTTON_WHEEL_UP: zoom = mini(2,zoom+1)
			MOUSE_BUTTON_WHEEL_DOWN: zoom = maxi(0,zoom-1)
			MOUSE_BUTTON_LEFT:
				if over_field():
					select_cell(cursor_cell())
	if event is InputEventKey and event.pressed:
		var code: int = event.physical_keycode
		if modal:
			if code == KEY_ENTER and not event.echo:
				command("begin" if remaining==0 else "auto")
			return
		if KEYS.has(code) and not territory:
			if not event.echo or cooldown <= 0:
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
			KEY_TAB: command("view")
			KEY_1,KEY_2,KEY_3: command(world.buildings.keys()[code-KEY_1])
			KEY_F1:
				if OS.is_debug_build():
					dev = not dev
			_:
				if dev:
					developer_action(code)

func cancel():
	route.clear()
	build = ""
	timeout = 0

func command(id: String):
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
	if world.buildings.has(id) and not world.placed.has(id):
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
			territory = not territory
			if territory:
				zoom = 0
				focus = iso(world.placed.house)
			else:
				zoom = 1

func select_cell(cell: Vector2i):
	timeout = 0
	if build != "":
		var error := world.place(build,cell)
		if error != "":
			say(error)
			return
		say("Поселение основано" if build=="house" else world.buildings[build].title+" · Готово")
		build = ""
		if world.placed.size() == world.buildings.size():
			say("Все свитки использованы. Поселение готово к первому призыву")
		return
	for id in world.placed:
		if id == "dome" and world.dome_end == 0:
			continue
		if world.footprint(id,world.placed[id]).has_point(cell):
			if id == "house":
				command("view")
			else:
				say(world.buildings[id].description)
			return
	if territory:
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
				world.finish_turn()
		KEY_T:
			if world.free_cell(cursor_cell()):
				world.lord.cell = cursor_cell()

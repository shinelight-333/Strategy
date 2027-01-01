extends SceneTree

var failures := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, subject: String):
	if not ok:
		failures += 1
		push_error(subject)

func capture(name: String):
	if DisplayServer.get_name() == "headless":
		return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	check(img.save_png("res://.godot/" + name + ".png") == OK, name)

func click(game, point: Vector2):
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.pressed = true
	game._input(event)

func key(game, code: Key):
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	game._input(event)

func run():
	var game = load("res://game/meadow.tscn").instantiate()
	root.add_child(game)
	var headless := DisplayServer.get_name() == "headless"
	var w = game.world
	var hero = w.lord
	var gift = hero.talent
	await capture("awaken")
	await process_frame
	if headless:
		game.command("auto")
	else:
		click(game, Vector2(585,660))
	await process_frame
	await process_frame
	if headless:
		game.command("begin")
	else:
		click(game, Vector2(810,660))
	check(not game.modal and hero.talent == gift and w.talents.size() == 14, "Пробуждение")
	await capture("initial")
	for t in w.talents:
		hero.prepare(t)
		check(hero.max_hp == hero.stats[2]*(12 if t.id=="body" else 10), t.title)
	hero.prepare(gift)
	check(w.place("house", Vector2i.ZERO) != "", "Лорд на месте строительства")
	check(w.place("house", Vector2i(12,0)) != "", "Граница участка")
	key(game, KEY_1)
	key(game, KEY_G)
	await capture("grid")
	key(game, KEY_G)
	click(game, game.field.to_global(game.iso(Vector2(-6,1))))
	check(w.placed.has("house"), "Дом")
	check(w.place("house", Vector2i(4,4)) != "", "Повторная установка")
	check(w.place("portal", Vector2i(-6,1)) != "", "Пересечение зданий")
	if headless:
		key(game, KEY_2)
	else:
		click(game, Vector2(1050,710))
	click(game, game.field.to_global(game.iso(Vector2(0,-7))))
	check(w.placed.has("portal"), "Портал")
	key(game, KEY_SPACE)
	key(game, KEY_3)
	click(game, game.field.to_global(game.iso(Vector2(6,1))))
	check(w.placed.has("dome"), "Купол")
	check(w.turn == 1 and w.inventory.size() == 3, "Бесплатная установка и расход свитков")
	game.timeout = 0
	for i in 3:
		game.zoom = i
		await capture("view" + str(i))
	check(w.turn == 1, "Осмотр без расхода хода")
	var ap = hero.ap
	var energy = hero.energy
	key(game, KEY_D)
	check(hero.ap == ap - w.rules.walk_ap and hero.energy == energy, "Шаг")
	game.walk(Vector2i.ZERO)
	check(hero.round_number == 2 and w.turn == 1, "Лимит круга")
	game.command("run")
	game.walk(Vector2i(1,0))
	check(hero.energy < energy and hero.ap == ap-2*w.rules.walk_ap-w.rules.run_ap, "Бег")
	game.command("run")
	var path = w.route(Vector2i(-10,1))
	check(not path.is_empty(), "Путь за дом")
	for cell in path:
		check(w.step(cell,false) == "", "Обход препятствия")
	check(hero.cell == Vector2i(-10,1) and w.turn > 1, "Маршрут через несколько ходов")
	check(w.route(Vector2i(-6,1)).is_empty(), "Дом непроходим")
	game.select_cell(Vector2i.ZERO)
	game.cancel()
	check(game.route.is_empty(), "Отмена")
	var deadline = 1 + 5*1440/w.rules.minutes_per_turn
	# Изолируем срок купола от голода. Смерть останавливает время.
	for i in range(deadline+2*w.rules.shield_days):
		if w.turn>=deadline-1 or hero.hp<=0:
			break
		w.supplies.remaining.berries = w.supplies.limit("berries")
		w.supplies.remaining.water = w.supplies.limit("water")
		w.finish_turn()
	check(w.dome_end > 0 and not w.free_cell(Vector2i(6,1)), "Последний ход защиты")
	w.finish_turn()
	check(w.dome_end == 0 and w.free_cell(Vector2i(6,1)), "Купол исчез через пять суток")
	print("Founding checks: ", failures, " failures")
	quit(failures)

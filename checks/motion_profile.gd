extends SceneTree

# Один и тот же прямой отрезок в игровой сцене, без меню и автосохранений.
const CASES := ["walk", "run", "explore", "workers"]
const REPEATS := 3
var samples := {}

func _initialize():
	run.call_deferred()

func setup(kind: String):
	var game = load("res://game/meadow.tscn").instantiate()
	game.world.front.generate(game.world,"Дозор")
	root.add_child(game)
	game.command("auto")
	game.command("begin")
	var w = game.world
	w.lord.prepare(w.talents[0])
	if kind=="workers":
		w.place("house",Vector2i(-6,1))
		w.place("portal",Vector2i(0,-7))
		w.place("dome",Vector2i(6,1))
		game.first_summon(true)
		game.choose(w.residents.slice(0,3))
		game.issue_order("chop")
		game.inspect_zone(Vector2i(-10,8))
		game.confirm_zone()
		game.choose(w.residents.slice(3,5))
		game.issue_order("gather")
		game.inspect_zone(Vector2i(2,8))
		game.confirm_zone()
		game.return_to_lord()
	game.running = kind=="run"
	w.lord.cell = Vector2i(2 if kind=="explore" else -6,-3)
	game.field.hero_pos = game.iso(w.lord.cell)
	return game

func measure(kind: String) -> bool:
	var game = setup(kind)
	var w = game.world
	var workers: int = w.residents.filter(func(p): return w.food.working(p)).size()
	for i in 20:
		await process_frame
	var start: Vector2i = w.lord.cell
	var goal := start+Vector2i(12,0)
	var revealed: int = w.scout.known.size()
	var data: Dictionary = samples[kind]
	game.route = w.route(goal)
	var before := Time.get_ticks_usec()
	var last := before
	while Time.get_ticks_usec()-before<6000000:
		var hero: Vector2 = game.field.hero_pos
		var camera: Vector2 = game.focus
		var clock: float = game.field.clock
		await process_frame
		var now := Time.get_ticks_usec()
		var dt: float = game.field.clock-clock
		data.frames.append((now-last)/1000.0)
		last = now
		var x: int = w.lord.cell.x-start.x
		if x>=3 and x<=10 and dt>0:
			data.hero.append(hero.distance_to(game.field.hero_pos)/dt)
			data.camera.append(camera.distance_to(game.focus)/dt)
		if game.route.is_empty() and game.cooldown<=0:
			break
	var ok: bool = w.lord.cell==goal and (kind!="workers" or workers==5)
	print(kind," end=",w.lord.cell," workers=",workers," revealed=",w.scout.known.size()-revealed," time_ms=",(last-before)/1000.0)
	game.free()
	return ok

func variation(values: Array) -> float:
	var mean: float = values.reduce(func(a,b): return a+b,0.0)/values.size()
	var variance := 0.0
	for value in values:
		variance += (value-mean)**2
	return 100.0*sqrt(variance/values.size())/mean

func run():
	Engine.max_fps = 60
	print(DisplayServer.get_name()," ",root.size," ",RenderingServer.get_video_adapter_name())
	for kind in CASES:
		var data := {"frames":[],"hero":[],"camera":[]}
		samples[kind] = data
		for i in REPEATS:
			if not await measure(kind):
				push_error("Неполный маршрут или состав группы")
				quit(1)
				return
		var frames: Array = data.frames
		frames.sort()
		var mean: float = frames.reduce(func(a,b): return a+b,0.0)/frames.size()
		print("%s n=%d mean=%.2f p95=%.2f p99=%.2f max=%.2f over25=%d speed_cv=%.2f%% camera_cv=%.2f%%" % [
			kind,frames.size(),mean,frames[ceili(frames.size()*0.95)-1],frames[ceili(frames.size()*0.99)-1],
			frames.back(),frames.filter(func(t): return t>25).size(),variation(data.hero),variation(data.camera)])
	quit()

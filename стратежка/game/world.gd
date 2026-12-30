extends RefCounted

const Actor = preload("res://game/actor.gd")
const MAP := Rect2i(-32, -32, 65, 65)
const DAY := 1440
var rules := {}
var ranks: Dictionary
var talents: Array[Dictionary]
var buildings: Dictionary
var objects := {}
var placed := {}
var inventory := ["Обычная одежда", "Нож", "Сигнальный рог", "Ядро территории"]
var plot: Rect2i
var lord: Actor
var turn := 0
var dome_end := -1
var paths := AStarGrid2D.new()

func table(name: String) -> Dictionary:
	var f := FileAccess.open("res://data/" + name + ".csv", FileAccess.READ)
	var header := f.get_csv_line()
	var records := {}
	while not f.eof_reached():
		var values := f.get_csv_line()
		if values.size() == 1 and values[0].is_empty():
			continue
		if values.size() != header.size() or values.has("") or records.has(values[0]):
			push_error("Ошибка строки %s: %s" % [name, values])
			continue
		var record := {}
		for i in header.size():
			record[header[i]] = values[i].to_int() if values[i].is_valid_int() else values[i]
		records[values[0]] = record
	return records

func _init():
	for entry in table("rules").values():
		rules[entry.id] = float(entry.value) if entry.value is String else entry.value
	ranks = table("ranks")
	talents.assign(table("talents").values())
	buildings = table("buildings")
	for b in buildings.values():
		inventory.append("Свиток «%s»" % b.title)
		if b.id != "dome":
			b.texture = load("res://art/%s.tres" % b.id)
			if not b.texture:
				push_error("Нет графики для " + b.id)
	plot = Rect2i(-Vector2i.ONE * int(rules.plot_side / 2.0), Vector2i.ONE * rules.plot_side)
	lord = Actor.new(rules)
	var weights := PackedFloat32Array()
	for gift in talents:
		gift.description = gift.description.format(gift)
		weights.append(ranks[gift.rank].weight)
	var random := RandomNumberGenerator.new()
	random.randomize()
	lord.prepare(talents[random.rand_weighted(weights)])
	paths.region = MAP
	paths.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	paths.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	paths.update()
	var rows := FileAccess.get_file_as_string("res://data/glade.txt").strip_edges().split("\n")
	for y in rows.size():
		for x in rows[y].strip_edges().length():
			var symbol := rows[y][x]
			if symbol != ".":
				var p := MAP.position + Vector2i(x, y) * 2
				objects[p] = symbol
				paths.set_point_solid(p)
	for y in range(MAP.position.y, MAP.end.y):
		for x in range(bank(y), bank(y) + 2):
			var p := Vector2i(x, y)
			objects.erase(p)
			if abs(y - 3) > 1:
				objects[p] = "~"
				paths.set_point_solid(p)
			else:
				paths.set_point_solid(p, false)

func bank(y: int) -> int:
	return 16 + roundi(2 * sin(y * 0.27))

func free_cell(p: Vector2i) -> bool:
	return MAP.has_point(p) and not paths.is_point_solid(p)

func route(target: Vector2i) -> Array[Vector2i]:
	if not free_cell(target):
		return []
	var result := paths.get_id_path(lord.cell, target)
	result.pop_front()
	return result

func footprint(id: String, p: Vector2i) -> Rect2i:
	return Rect2i(p, Vector2i.ONE).grow(buildings[id].radius)

func placement_error(id: String, p: Vector2i) -> String:
	if placed.has(id):
		return "Свиток уже использован"
	var area := footprint(id, p)
	if not plot.encloses(area):
		return "Выберите место внутри границ участка"
	if area.has_point(lord.cell):
		return "Здесь стоит лорд"
	for x in range(area.position.x, area.end.x):
		for y in range(area.position.y, area.end.y):
			if not free_cell(Vector2i(x, y)):
				return "Место занято"
	return ""

func place(id: String, p: Vector2i) -> String:
	var error := placement_error(id, p)
	if error != "":
		return error
	placed[id] = p
	inventory.erase("Свиток «%s»" % buildings[id].title)
	paths.fill_solid_region(footprint(id, p))
	if id == "house":
		inventory.erase("Ядро территории")
	if id == "dome":
		dome_end = elapsed() + DAY * rules.shield_days
	return ""

func elapsed() -> int:
	return turn * rules.minutes_per_turn

func finish_turn():
	lord.recover()
	turn += 1
	lord.begin_turn()
	if dome_end > 0 and elapsed() >= dome_end:
		paths.fill_solid_region(footprint("dome", placed.dome), false)
		dome_end = 0

func step(target: Vector2i, running: bool) -> String:
	if not free_cell(target) or (lord.cell - target).length_squared() != 1:
		return "Проход закрыт"
	if running and lord.energy < rules.run_energy + lord.fatigue():
		return "Мало сил для бега. Перейдите на шаг или отдохните"
	# Один участник до первого призыва. Новый круг не двигает часы.
	if lord.ap < (rules.run_ap if running else rules.walk_ap):
		finish_turn()
	lord.move_to(target, running)
	if lord.ap < mini(rules.run_ap, rules.walk_ap):
		finish_turn()
	return ""

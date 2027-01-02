extends RefCounted

# Только изменяемые данные. Таблицы, графика, сигналы и пути создаются заново.
const ACTOR := "uid kind full_name faction cell stats rank talent hp max_hp energy max_energy ap round_ap round_number activity tie_break broken_axes"
const PERSON := ACTOR+" first_name female age loyalty mastery features traits potential equipment look order target destination sprint recovering blocked cargo logs fetching waiting mimic cutting delivering harvesting finish_source axe"
const FIELDS := {
	"map":"objects placed turn dome_end lord_active groups summoned work",
	"lord":ACTOR, "wolf":ACTOR,
	"food":"ripe growth ground stock journal history",
	"wood":"trees ground stock rack next_id bonus_remainder revision",
	"logistics":"yards serial ages",
	"inventory":"items house ground worn preferred active_tool serial hotbar keys",
	"supplies":"remaining gold", "scout":"known",
	"battle":"seen alerts rest dodge guard bodies retreat den kills siege last_hit",
	"view":"zoom running folded grid ui route auto_goal menu_target until_dawn disabled_categories journal_folded show_zones sprint"
}

static func parts(g) -> Dictionary:
	var w = g.world
	return {"map":w,"lord":w.lord,"wolf":w.battle.wolf,"food":w.food,"wood":w.wood,
		"logistics":w.logistics,"inventory":w.inventory,"supplies":w.supplies,
		"scout":w.scout,"battle":w.battle,"view":g}

static func collect(source, fields: String) -> Dictionary:
	var data := {}
	for key in fields.split(" "):
		data[key] = source.get(key)
	return data

static func apply_fields(target, fields: String, data) -> bool:
	if not data is Dictionary:
		return false
	for key in fields.split(" "):
		var current = target.get(key)
		if not data.has(key) or typeof(current)!=typeof(data[key]):
			return false
		if current is Array:
			current.assign(data[key])
		else:
			target.set(key,data[key])
	return true

# Зоны с одним номером до и после замены приказа могут быть разными объектами.
static func index_zone(pool: Array, zone: Dictionary) -> int:
	for i in pool.size():
		if is_same(pool[i],zone):
			return i
	pool.append(zone)
	return pool.size()-1

static func capture(g) -> Dictionary:
	var w = g.world
	var data := {"estate":w.estate.s,"zones":[],"saved":{},"people":[],"random":w.battle.rolls.state}
	data.stacks = true
	data.minutes_per_turn = w.rules.minutes_per_turn
	data.partial_minutes = w.partial_minutes
	data.realms = w.realms.s
	data.inherited = w.lord.inherited
	data.guards = []
	for p in w.realms.guards:
		data.guards.append(collect(p,ACTOR+" wild effects"))
	data.front = w.front.s
	data.army = w.army.s
	data.rng = w.front.rng.state
	data.enemies = []
	data.effects = [w.lord.effects,w.battle.wolf.effects]
	for p in w.front.enemies:
		data.enemies.append(collect(p,ACTOR+" wild effects"))
	var objects := parts(g)
	for key in FIELDS:
		data[key] = collect(objects[key],FIELDS[key])
	for id in w.logistics.saved:
		data.saved[id] = index_zone(data.zones,w.logistics.saved[id])
	for p in w.residents:
		var record := collect(p,PERSON)
		record.job = p.profession.id
		record.life = p.life
		record.unit = p.unit
		record.effects = p.effects
		record.zone = index_zone(data.zones,p.zone)
		record.replacement = p.replacement.duplicate()
		if record.replacement.has("area"):
			record.replacement.area = index_zone(data.zones,record.replacement.area)
		data.people.append(record)
	return data

static func actor_ok(w, p) -> bool:
	return w.MAP.has_point(p.cell) and p.stats.size()==p.STATS.size()

static func valid_zone(data: Dictionary, i) -> bool:
	return i is int and i>=0 and i<data.zones.size() and data.zones[i] is Dictionary

# В версиях 1–4 ход занимал пять минут. Все абсолютные даты уже в минутах.
static func restore_clock(w, data: Dictionary) -> bool:
	var step: int = w.rules.minutes_per_turn
	var previous = data.get("minutes_per_turn",5)
	var part = data.get("partial_minutes",0)
	if not previous is int or previous<=0 or not part is int or part<0 or part>=previous or w.turn<0:
		return false
	var old_turn: int = w.turn
	var elapsed: int = old_turn*previous+part
	@warning_ignore("integer_division")
	w.turn = elapsed/step
	w.partial_minutes = elapsed%step
	if previous==step:
		return true
	var ratio := float(previous)/step
	for t in w.wood.trees.values():
		t.last = w.turn-floori((old_turn-t.last)*ratio)
	for cell in w.food.growth:
		w.food.growth[cell] = floori(w.food.growth[cell]*ratio)
	var ages: Dictionary = w.logistics.ages
	for key in ages:
		ages[key] = w.turn+1-floori((old_turn+1-ages[key])*ratio)
	for zone in data.zones:
		if not zone is Dictionary:
			return false
		if zone.get("deadline",-1)>=0:
			zone.deadline = ceili(zone.deadline*ratio)
			if zone.condition=="turns":
				zone.limit = ceili(zone.limit*ratio)
				zone.progress = clampi(zone.limit-zone.deadline+w.turn,0,zone.limit)
	for p in [w.lord,w.battle.wolf]+w.residents+w.front.enemies:
		for effect in ["bleed","slow"]:
			p.effects[effect] = ceili(p.effects[effect]*ratio)
	for row in data.get("guards",[]):
		if not row is Dictionary or not row.get("effects") is Dictionary:
			return false
		for effect in ["bleed","slow"]:
			row.effects[effect] = ceili(row.effects.get(effect,0)*ratio)
	return true

# Всегда разворачиваем в новой сцене. При ошибке действующая партия остаётся на месте.
static func restore(g, data: Dictionary) -> bool:
	if not (data.get("zones") is Array and data.get("saved") is Dictionary and data.get("people") is Array and data.get("random") is int):
		return false
	var w = g.world
	if data.get("minutes_per_turn",5)!=w.rules.minutes_per_turn:
		data = data.duplicate(true)
	var objects := parts(g)
	for key in FIELDS:
		if not apply_fields(objects[key],FIELDS[key],data.get(key)):
			return false
	if not data.get("stacks",false):
		w.inventory.compact_legacy()
	if data.has("front"):
		if not data.front is Dictionary or not data.front.has_all(w.front.s.keys()) or not data.get("army") is Dictionary or not data.army.has_all(w.army.s.keys()) or not data.get("enemies") is Array or not data.get("rng") is int or not data.get("effects") is Array or data.effects.size()!=2:
			return false
		w.front.s = data.front
		w.front.rng.state = data.rng
		w.army.s = data.army
		w.lord.effects = data.effects[0]
		w.battle.wolf.effects = data.effects[1]
		if w.front.s.key!="":
			w.front.expand(w)
		for row in data.enemies:
			var monster = w.Actor.new(w.rules)
			if not apply_fields(monster,ACTOR+" wild effects",row) or not actor_ok(w,monster) or not w.front.beasts.has(monster.kind) or monster.faction!="wild" or monster.hp<=0:
				return false
			w.front.enemies.append(monster)
	if not actor_ok(w,w.lord) or not actor_ok(w,w.battle.wolf) or w.lord.hp<=0 or w.battle.seen or w.turn<0:
		return false
	if not w.lord.talent.has_all(["id","title","description","rank","bonus"]) or not g.ui.has_all(g.ui_options.keys()) or g.zoom not in [0,1,2]:
		return false
	for id in data.saved:
		if not valid_zone(data,data.saved[id]):
			return false
		w.logistics.saved[id] = data.zones[data.saved[id]]
	for record in data.people:
		var p = w.Resident.new(w.rules)
		if not apply_fields(p,PERSON,record) or not actor_ok(w,p) or not w.professions.has(record.get("job")):
			return false
		if record.has("life"):
			p.life.merge(record.life,true)
		p.cycle = w.cycle
		p.profession = w.professions[record.job]
		p.effects.merge(record.get("effects",{}),true)
		if record.has("unit"):
			p.unit.merge(record.unit,true)
		elif p.military():
			w.army.issue_kit(w,p)
		if not valid_zone(data,record.get("zone")) or not record.get("replacement") is Dictionary:
			return false
		p.zone = data.zones[record.zone]
		p.replacement = record.replacement.duplicate()
		if p.replacement.has("area"):
			if not valid_zone(data,p.replacement.area):
				return false
			p.replacement.area = data.zones[p.replacement.area]
		w.residents.append(p)
	w.battle.rolls.state = data.random
	if not restore_clock(w,data):
		return false
	w.cycle.minutes = w.rules.start_minutes+w.elapsed()
	w.scout.rebuild(w.MAP)
	w.paths.fill_solid_region(w.MAP,false)
	for cell in w.objects:
		if not cell is Vector2i or not w.MAP.has_point(cell):
			return false
		w.paths.set_point_solid(cell)
	for id in w.placed:
		if not w.buildings.has(id) or not w.placed[id] is Vector2i:
			return false
		if id!="dome" or w.dome_end!=0:
			w.paths.fill_solid_region(w.footprint(id,w.placed[id]))
	for p in [w.battle.wolf]+w.front.enemies+w.residents:
		if p.hp>0:
			w.paths.set_point_solid(p.cell)
	if data.has("estate"):
		if not data.estate is Dictionary or not data.estate.has_all(w.estate.s.keys()):
			return false
		w.estate.s = data.estate
	else:
		# В 0.1.6 время первого вызова не записывалось.
		if w.summoned:
			w.estate.s.next = w.elapsed()+w.DAY
		for p in w.residents:
			w.estate.s.serial = maxi(w.estate.s.serial,p.uid)
		w.estate.s.deposits.clear()
		w.estate.setup(w)
	if data.has("realms"):
		if not data.realms is Dictionary or not data.realms.has_all(w.realms.s.keys()) or not data.get("guards") is Array or not data.get("inherited") is Array:
			return false
		w.realms.s = data.realms
		if w.realms.s.mode not in [0,1,2] or not w.realms.s.towns is Dictionary:
			return false
		w.lord.inherited = data.inherited
		for cell in w.realms.s.towns:
			var t = w.realms.s.towns[cell]
			if not cell is Vector2i or not w.MAP.has_point(cell) or not t is Dictionary or not t.has_all(["cell","role","state","gift","stock","core","army"]) or t.cell!=cell or not w.realms.profiles.has(t.role) or not w.talents.any(func(gift): return gift.id==t.gift):
				return false
			if t.state!="ruins":
				w.paths.fill_solid_region(w.footprint("house",cell))
		for row in data.guards:
			var guard = w.Actor.new(w.rules)
			if not apply_fields(guard,ACTOR+" wild effects",row) or not actor_ok(w,guard) or guard.faction!="rival" or guard.hp<=0 or not w.realms.s.towns.has(guard.wild.get("home")):
				return false
			w.realms.guards.append(guard)
			w.paths.set_point_solid(guard.cell)
	elif w.front.s.key!="":
		w.realms.generate(w)
	# Сохраняем руду и отметку о книге, ограничиваем лишь оставшийся камень.
	for rock in w.estate.s.deposits.values():
		rock.stone = mini(rock.stone,w.rules.deposit_stone)
	for item in w.inventory.items+w.inventory.house:
		if item.has("deposit"):
			item.deposit.stone = mini(item.deposit.stone,w.rules.deposit_stone)
	w.estate.refresh_paths(w)
	if not data.has("front"):
		w.front.generate(w,"legacy-"+str(w.turn))
		if w.estate.count("barracks"):
			w.army.open_hall(w)
	g.modal = false
	g.remaining = 0
	return true

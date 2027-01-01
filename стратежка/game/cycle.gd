extends RefCounted

# Единый счётчик календаря. Для участников он доступен без ссылки на мир.
var rules: Dictionary
var plot: Rect2i
var day_length: int
var minutes: int
var phase: String:
	get:
		if night:
			return "Ночь"
		if minute()<rules.morning_end:
			return "Утро"
		return "Вечер" if minute()>=rules.evening_start else "День"
var night: bool:
	get:
		return posmod(minutes-rules.dawn_minutes,day_length)>=rules.daylight_minutes

func setup(w):
	rules = w.rules
	plot = w.plot
	day_length = w.DAY
	minutes = rules.start_minutes

func minute() -> int:
	return minutes%day_length

func number() -> int:
	return 1+floori(float(minutes-rules.dawn_minutes)/day_length)

func next_dawn() -> int:
	return number()*day_length+rules.dawn_minutes

func stamp(at: int) -> String:
	return "%02d:%02d" % [floori(float(at%day_length)/60),at%60]

func mist(cell: Vector2i) -> bool:
	return night and not plot.has_point(cell)

func visibility(w, actor) -> int:
	var radius: int = rules.lord_sight if actor==w.lord else rules.resident_sight
	if actor!=w.lord and actor.profession.id in ["ranger","scout"]:
		radius += rules.tracker_sight
		if actor.profession.id=="scout" and w.estate.count("guild"):
			radius += rules.tracker_sight
	if night:
		radius = roundi(radius*rules.night_sight)
		if mist(actor.cell):
			radius = roundi(radius*rules.mist_sight)-(1 if w.front.ancient(w,actor.cell) else 0)
	return maxi(1,radius)

# Доли утреннего, дневного, вечернего и ночного света.
func light() -> Vector4:
	var t := posmod(minutes-rules.dawn_minutes,day_length)
	var sunset: int = rules.daylight_minutes
	if night:
		var first := smoothstep(day_length-60,day_length,t)*0.45
		return Vector4(first,0,0,1.0-first)
	var morning := 1.0-smoothstep(rules.morning_end-rules.dawn_minutes-160,rules.morning_end-rules.dawn_minutes+60,t)
	var evening := smoothstep(rules.evening_start-rules.dawn_minutes-110,rules.evening_start-rules.dawn_minutes+60,t)
	var dark := 0.55*(1.0-smoothstep(0,100,t))+smoothstep(sunset-155,sunset,t)
	return Vector4(morning,1.0-morning-evening,evening,0)*(1.0-dark)+Vector4(0,0,0,dark)

func shadow() -> Vector2:
	var s := light()
	return Vector2((s.x-s.z)*94,22+26*(s.x+s.z))*(1-s.w*0.68)

func advance(w):
	var previous := phase
	minutes = rules.start_minutes+w.elapsed()
	if previous==phase:
		return
	var note := phase+"  ·  "+stamp(minutes)
	if night:
		note = "Ночь  ·  за границей багровый туман"
		w.battle.nightfall(w)
	elif previous=="Ночь":
		note = "Рассвет  ·  туман рассеялся"
		w.battle.retreat = true
		w.front.dawn(w)
	elif phase=="Вечер":
		note = "Вечер  ·  верните людей до "+stamp(rules.dawn_minutes+rules.daylight_minutes)
	w.food.log_event(w,note,"Время")
	# Даже неподвижный наблюдатель на рассвете видит дальше.
	if night or previous=="Ночь":
		for p in [w.lord]+w.residents:
			w.scout.reveal(w,p)

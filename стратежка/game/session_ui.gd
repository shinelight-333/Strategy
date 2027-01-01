extends "res://game/panels.gd"

const Archive = preload("res://game/archive.gd")
const MID := Vector2(720,405)
const MODES := [Window.MODE_WINDOWED,Window.MODE_EXCLUSIVE_FULLSCREEN,Window.MODE_FULLSCREEN]
const SCALE_OPTIONS := [0,75,90,100,110,125,150]
var game
var archive
var party := ""
var page := "home"
var home := "home"
var world_key := ""
var difficulty := 0
var editing_key := false
var note := ""
var pending := -1
var screen_mode := 0
var percent := 0
var toast := ""
var toast_time := 0.0

func ui_factor() -> float:
	return 1.0 if percent==0 else percent/100.0

func menu_transform() -> Transform2D:
	var factor := ui_factor()
	return Transform2D(0,Vector2.ONE*factor,0,MID-Vector2(464,259)*factor)

func _draw():
	buttons.clear()
	if page=="":
		if toast_time>0:
			panel(Rect2(450,60,540,48))
			label(Vector2(720,91),toast,17,GOLD,true)
		return
	draw_rect(Rect2(0,0,1440,810),Color("031025a6"))
	draw_set_transform_matrix(menu_transform())
	if page in ["home","pause","defeat"]:
		draw_home()
	elif page in ["save","load"]:
		draw_slots()
	elif page=="screen":
		draw_screen()
	else:
		draw_question()

func draw_home():
	panel(Rect2(110,9,708,500))
	var title := "Стратежка" if home=="home" else ("Ядро разрушено" if game.world.front.s.core==0 else "Лорд погиб") if home=="defeat" else "Пауза"
	label(Vector2(464,70),title,37,RED if home=="defeat" else GOLD,true)
	label(Vector2(464,103),"П Е Р В А Я   В О Й Н А      ·      "+ProjectSettings.get_setting("application/config/version"),15,ICE,true)
	draw_line(Vector2(151,125),Vector2(777,125),FRAME,1.5)
	diamond(Vector2(464,125),Vector2(9,5),GOLD)
	var slot: int = archive.latest(party if home=="defeat" else "")
	var active := home=="pause"
	var started: bool = active and not game.modal
	var combat: bool = started and game.fight.combat(game.world)
	var resume := "Вернуться в игру" if active else "Продолжить" if home=="home" else "Загрузить последнее"
	var rebirth: bool = home=="defeat" and game.world.realms.s.mode==1
	if rebirth:
		resume = "Новый мир  ·  +%d зол." % game.world.rules.realm_bonus
	button("resume",Rect2(159,151,306,51),resume,true,active or slot>=0 or rebirth)
	button("save" if started else "new",Rect2(159,211,306,47),"Сохранить игру" if started else "Новая партия",false,not combat)
	button("load",Rect2(159,267,306,47),"Загрузить игру")
	button("screen",Rect2(159,323,306,47),"Настройки экрана")
	button("exit",Rect2(159,379,306,47),"Сохранить и выйти" if started and not combat else "Выйти из игры")
	var x := 625
	sprite(PORTRAIT,Vector2(x,304),153)
	if started or home=="defeat":
		var w = game.world
		label(Vector2(x,338),"День %d   ·   %s   ·   Ход %d" % [w.cycle.number(),w.cycle.stamp(w.cycle.minutes),w.turn+1],18,GOLD,true)
		label(Vector2(x,368),w.lord.talent.title,17,PALE,true)
		if home=="defeat":
			label(Vector2(x,407),"Партия завершена" if w.realms.s.mode!=0 else "Нет записи этой партии" if slot<0 else "Последняя запись доступна",16,ICE,true)
		else:
			button("new",Rect2(506,387,238,38),"Новая партия")
	else:
		button("seed",Rect2(490,307,268,42),("Ключ  "+world_key+"▏") if editing_key else "Ключ  ·  "+(world_key if world_key!="" else "случайный"),editing_key)
		button("difficulty",Rect2(490,354,268,42),"Режим  ·  "+game.world.realms.MODES[difficulty])
		if slot>=0:
			label(Vector2(x,421),archive.slots[slot].date,18,ICE,true)
	var hint := "F5   Быстрое сохранение      ·      F9   Загрузка      ·      F10   Меню"
	if home=="home":
		hint = ["После гибели можно загрузить сохранение","Воскрешение с потерями. Разгром даёт новый мир с бонусом","Три жизни. Потеря последнего дома завершает партию"][difficulty]
	if editing_key:
		hint = "Введите ключ мира   ·   Enter — готово   ·   Esc — отмена"
	elif combat:
		hint = "Идёт бой. Сохранение станет доступно после боя."
	label(Vector2(464,473),note if note!="" else hint,16,RED if combat else MUTED,true)

func draw_slots():
	var saving := page=="save"
	panel(Rect2(0,0,928,518))
	label(Vector2(33,50),"Сохранить игру" if saving else "Загрузить игру",27,GOLD)
	button("back",Rect2(744,19,155,40),"Назад   Esc")
	var last: int = archive.latest()
	for i in Archive.COUNT:
		var y := 75+i*39
		var m: Dictionary = archive.slots[i]
		var enabled := i<Archive.QUICK if saving else m.has("number")
		var r := Rect2(26,y,876,35)
		button("slot"+str(i),r,"",false,enabled)
		label(Vector2(43,y+23),archive.title(i),16,GOLD if i<Archive.QUICK else ICE)
		if m.has("number"):
			if i==last:
				diamond(Vector2(174,y+17),Vector2(5,6),GOLD)
			label(Vector2(193,y+23),m.summary,16,PALE if enabled else MUTED)
			label(Vector2(721,y+23),m.date,16,MUTED)
		else:
			label(Vector2(193,y+23),m.get("error","Свободно"),16,RED if m.has("error") else MUTED)
	var hint := "Выберите один из пяти ручных слотов" if saving else "Золотой ромб отмечает последнюю запись"
	label(Vector2(464,493),note if note!="" else hint,16,RED if note!="" else MUTED,true)

func draw_screen():
	panel(Rect2(28,21,872,476))
	label(Vector2(68,81),"Настройки экрана",29,GOLD)
	button("back",Rect2(705,49,153,42),"Назад   Esc")
	label(Vector2(68,146),"Режим экрана",19)
	for i in MODES.size():
		button("mode"+str(i),Rect2(68+i*267,164,257,52),["Оконный","Полный экран","Полный без рамки"][i],screen_mode==i)
	label(Vector2(68,273),"Масштаб интерфейса",19)
	for i in SCALE_OPTIONS.size():
		var v: int = SCALE_OPTIONS[i]
		button("size"+str(i),Rect2(68+i*114,293,104,51),"Авто" if v==0 else str(v)+" %",percent==v)
	label(Vector2(68,389),"Авто подстраивает интерфейс под окно. Масштаб карты меняется колёсиком.",17,MUTED)
	label(Vector2(68,423),"При увеличении ведите курсор к краю экрана, чтобы сдвинуть панели.",17,ICE)
	label(Vector2(68,465),note if note!="" else "Настройки сохраняются сразу и действуют во всех партиях.",16,RED if note!="" else MUTED)

func draw_question():
	panel(Rect2(116,113,696,292))
	var title := "Начать новую партию?"
	var warn := "Несохранённые изменения будут потеряны."
	var action := "Начать"
	if page=="overwrite":
		title = "Заменить сохранение?"
		warn = archive.title(pending)+"   ·   Прежнюю запись нельзя будет вернуть."
		action = "Заменить"
	elif page=="leave":
		title = "Выйти без сохранения?"
		warn = "В бою нельзя сохраняться. Несохранённый прогресс пропадёт." if game.fight.combat(game.world) else "Не удалось записать партию. Прогресс может быть потерян."
		action = "Выйти без записи"
	label(Vector2(464,190),title,29,GOLD,true)
	label(Vector2(464,247),warn,17,PALE,true)
	button("back",Rect2(195,300,252,57),"Отмена   Esc",true)
	button("yes",Rect2(480,300,252,57),action)

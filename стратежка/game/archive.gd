extends RefCounted

const Snapshot = preload("res://game/snapshot.gd")
const QUICK := 5
const AUTO := [6,7,8]
const EXIT := 9
const COUNT := 10
const VERSION := 5
const LIMIT := 16*1024*1024
var directory: String
var slots := []
var sequence := 0

func _init(folder := "user://saves"):
	directory = ProjectSettings.globalize_path(folder)
	refresh()

func path(i: int) -> String:
	return directory.path_join("slot_%02d.sav" % (i+1))

func title(i: int) -> String:
	if i<QUICK:
		return "Ручное  %d" % (i+1)
	if i in AUTO:
		return "Авто  %d" % (i-AUTO[0]+1)
	return "Быстрое" if i==QUICK else "При выходе"

func digest(payload: PackedByteArray) -> PackedByteArray:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(payload)
	return hash.finish()

func read_file(file: String) -> Dictionary:
	if not FileAccess.file_exists(file):
		return {}
	var bad := {"error":"Файл повреждён"}
	var f := FileAccess.open(file,FileAccess.READ)
	if not f:
		return {"error":"Нет доступа к файлу"}
	if f.get_length()<=40 or f.get_length()>LIMIT or f.get_buffer(4).get_string_from_ascii()!="STRZ":
		return bad
	if f.get_32() not in [1,2,3,4,VERSION]:
		return {"error":"Другая версия сохранения"}
	var expected := f.get_buffer(32)
	var payload := f.get_buffer(f.get_length()-40)
	if digest(payload)!=expected:
		return bad
	# Объекты и скрипты не десериализуются.
	var record = bytes_to_var(payload)
	if not record is Dictionary or not record.get("meta") is Dictionary or not record.get("data") is Dictionary:
		return bad
	var m: Dictionary = record.meta
	if not (m.get("party") is String and m.get("number") is int and m.get("seconds") is float and m.get("summary") is String and m.get("date") is String):
		return bad
	return record

func read_slot(i: int) -> Dictionary:
	var file := path(i)
	if not FileAccess.file_exists(file) and FileAccess.file_exists(file+".bak"):
		file += ".bak"
	var record := read_file(file)
	if record.has("meta") and FileAccess.file_exists(end_marker(record.meta.party)):
		return {"error":"Эта партия завершена"}
	return record

func end_marker(party: String) -> String:
	return directory.path_join("ended-"+party.sha256_text()+".flag")

func end_party(party: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(directory)!=OK:
		return false
	var marker := FileAccess.open(end_marker(party),FileAccess.WRITE)
	if not marker:
		return false
	marker.close()
	refresh()
	return true

func refresh():
	slots.clear()
	for i in COUNT:
		var record := read_slot(i)
		var m: Dictionary = record.get("meta",record)
		slots.append(m)
		sequence = maxi(sequence,m.get("number",0))

func latest(party := "") -> int:
	var result := -1
	for i in COUNT:
		var m: Dictionary = slots[i]
		if m.has("number") and (party=="" or m.party==party) and (result<0 or m.number>slots[result].number):
			result = i
	return result

func next_auto() -> int:
	var last: int = AUTO.back()
	for i in AUTO:
		if slots[i].get("number",0)>slots[last].get("number",0):
			last = i
	return AUTO[(AUTO.find(last)+1)%AUTO.size()]

func write_slot(i: int, g, party: String, seconds: float) -> bool:
	var w = g.world
	if i<0 or i>=COUNT or g.modal or w.lord.hp<=0 or w.battle.combat(w):
		return false
	if DirAccess.make_dir_recursive_absolute(directory)!=OK:
		return false
	var m := {"party":party,"number":sequence+1,"seconds":seconds,
		"summary":"День %d   %s     ·     %s     ·     Жителей %d" % [w.cycle.number(),w.cycle.stamp(w.cycle.minutes),w.lord.talent.title,w.residents.size()],
		"date":Time.get_datetime_string_from_system(false,true).left(16)}
	var payload := var_to_bytes({"meta":m,"data":Snapshot.capture(g)})
	var file := path(i)
	var tmp := file+".tmp"
	var backup := file+".bak"
	var f := FileAccess.open(tmp,FileAccess.WRITE)
	if not f:
		return false
	f.store_buffer("STRZ".to_ascii_buffer())
	f.store_32(VERSION)
	f.store_buffer(digest(payload))
	f.store_buffer(payload)
	f.close()
	if not read_file(tmp).has("meta"):
		return false
	# При прерывании между переименованиями read_slot найдёт прежний файл.
	if FileAccess.file_exists(file):
		if FileAccess.file_exists(backup) and DirAccess.remove_absolute(backup)!=OK:
			return false
		if DirAccess.rename_absolute(file,backup)!=OK:
			return false
	if DirAccess.rename_absolute(tmp,file)!=OK:
		if FileAccess.file_exists(backup):
			DirAccess.rename_absolute(backup,file)
		return false
	if FileAccess.file_exists(backup):
		DirAccess.remove_absolute(backup)
	slots[i] = m
	sequence = m.number
	return true

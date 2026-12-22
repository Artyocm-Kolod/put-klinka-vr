class_name TechniqueSchema
extends RefCounted
## Проверка файлов техник. Возвращает список ошибок понятным языком:
## пустой список — данные годные. Файл с ошибками в библиотеку не попадает.

const VERSION := 1
const WEAPONS := ["katana", "glaive"]
const CATEGORIES := {
	"kamae": "Стойки 構え",
	"cuts": "Рубящие удары 斬り",
	"kendo": "Удары кэндо 打突",
	"suburi": "Субури 素振り",
	"footwork": "Работа ног 足捌き",
	"g_guards": "Стойки",
	"g_cuts": "Рубящие удары",
	"g_thrusts": "Уколы",
	"g_butt": "Удары пяткой древка",
	"g_parries": "Защиты и отводы",
	"g_grip": "Работа с хватом",
	"g_combos": "Связки",
	"g_hooks": "Зацепы крюком",
	"g_drills": "Повторы на счёт",
}
const MODES := ["motion", "hold", "footwork", "grip"]
const RELIABILITY := {
	"high": "высокая: техника из стандарта ZNKR",
	"medium": "средняя: учебные материалы",
	"low": "упрощённая общая техника",
}
## Глефа: отдельных наставлений нет, поэтому каждая техника — реконструкция.
const GLAIVE_RELIABILITY := {
	"high": "высокая: движение подробно описано для глефы",
	"medium": "средняя: действие описано в источнике, углы и высоты рук подобраны",
	"low": "низкая: в источнике только название или общий приём, остальное — механика древка",
}
const FLOWS := ["smooth", "stop", "rest"]
const STANCES := {
	"chudan": "тюдан", "jodan_right": "миги-дзёдан", "jodan_left": "хидари-дзёдан",
	"gedan": "гэдан", "hasso": "хассо", "waki": "вакигамаэ", "waki_left": "вакигамаэ слева",
	"strike": "удар с удержанием",
	"g_middle": "средняя", "g_middle_right": "средняя, впереди правая", "g_high": "верхняя", "g_low": "нижняя",
	"g_side_left": "боковая слева", "g_side_right": "боковая справа", "g_shoulder": "клинок над плечом",
	"g_short": "короткий хват", "g_reach": "дальний хват",
}
const STRIKE_KINDS := ["cut", "thrust", "butt", "parry", "hook"]
const ERROR_CODES := ["path", "windup", "flat", "back_edge", "slow", "no_stop", "stop_high",
	"stop_low", "off_center", "stance", "zanshin", "step_missing", "step_early", "step_late",
	"axis", "grip", "rushed", "dragging", "bob", "sword_moves", "distance", "direction"]


## Разделы одного вида оружия, в порядке показа.
static func categories(weapon: String) -> Array[String]:
	var out: Array[String] = []
	for c: String in CATEGORIES:
		if c.begins_with("g_") == (weapon == "glaive"):
			out.append(c)
	return out


## Строка о надёжности для карточки и урока.
static func reliability_text(d: Dictionary) -> String:
	if d.get("weapon") == "glaive":
		return "Реконструкция на основе: %s. Достоверность %s." % [d.get("basis", "—"), GLAIVE_RELIABILITY[d["reliability"]]]
	return "Надёжность — %s" % RELIABILITY[d["reliability"]]


static func validate(d: Dictionary, sources: Dictionary = {}, concepts: Dictionary = {}) -> PackedStringArray:
	var e := PackedStringArray()
	if int(d.get("schema", 0)) != VERSION:
		e.append("schema: ожидается версия %d" % VERSION)
	var id := str(d.get("id", ""))
	if id == "" or not id.is_valid_identifier():
		e.append("id: латиница, цифры и подчёркивания")
	_one_of(e, d, "weapon", WEAPONS)
	_one_of(e, d, "category", categories(str(d.get("weapon"))))
	if d.get("weapon") == "glaive" and str(d.get("basis", "")).length() < 5:
		e.append("basis: на чём основана реконструкция")
	_one_of(e, d, "reliability", RELIABILITY.keys())
	_one_of(e, d, "mode", MODES)
	_one_of(e, d, "side", ["left", "right", "center"])
	_one_of(e, d, "start_stance", STANCES.keys())
	_one_of(e, d, "end_stance", STANCES.keys())
	var name: Variant = d.get("name")
	if not name is Dictionary:
		e.append("name: нужен объект ru/romaji/orig")
	else:
		for k in ["ru", "romaji", "orig"]:
			if str((name as Dictionary).get(k, "")).strip_edges() == "":
				e.append("name.%s: пусто" % k)
	if str(d.get("summary", "")).length() < 20:
		e.append("summary: слишком короткое описание")
	if (d.get("hints", []) as Array).size() < 2:
		e.append("hints: нужно хотя бы две подсказки")
	_refs(e, d, "source", sources, true)
	_refs(e, d, "concepts", concepts, false)
	var errors: Variant = d.get("errors", {})
	if not errors is Dictionary or (errors as Dictionary).is_empty():
		e.append("errors: нужны типичные ошибки {код: подсказка}")
	else:
		for code in errors:
			if not ERROR_CODES.has(code):
				e.append("errors: неизвестный код «%s»" % code)
	_keyframes(e, d)
	_strikes(e, d)
	return e


static func _one_of(e: PackedStringArray, d: Dictionary, key: String, allowed: Array) -> void:
	if not allowed.has(d.get(key)):
		e.append("%s: «%s» — допустимо %s" % [key, d.get(key), ", ".join(PackedStringArray(allowed))])


static func _refs(e: PackedStringArray, d: Dictionary, key: String, known: Dictionary, required: bool) -> void:
	var list: Variant = d.get(key, [])
	if not list is Array or (required and (list as Array).is_empty()):
		e.append("%s: нужен непустой список" % key)
		return
	if known.is_empty():
		return
	for id in list:
		if not known.has(id):
			e.append("%s: нет записи «%s»" % [key, id])


static func _nums(v: Variant, n: int) -> bool:
	if not v is Array or (v as Array).size() != n:
		return false
	for x in v:
		if not (x is float or x is int) or not is_finite(float(x)):
			return false
	return true


static func _keyframes(e: PackedStringArray, d: Dictionary) -> void:
	var frames: Variant = d.get("keyframes")
	if not frames is Array or (frames as Array).size() < 2:
		e.append("keyframes: нужно хотя бы два кадра")
		return
	var prev := -1.0
	for i in range((frames as Array).size()):
		var at := "keyframes[%d]" % i
		var k: Variant = frames[i]
		if not k is Dictionary:
			e.append(at + ": нужен объект")
			continue
		if not (k.get("t") is float or k.get("t") is int):
			e.append(at + ".t: нужно число")
			continue
		var t := float(k["t"])
		if i == 0 and absf(t) > 1e-6:
			e.append(at + ".t: первый кадр начинается с 0")
		if t <= prev:
			e.append(at + ".t: время должно расти")
		prev = t
		if not _nums(k.get("hand"), 3):
			e.append(at + ".hand: нужны три числа")
		elif Vector3(k["hand"][0], k["hand"][1], k["hand"][2]).length() > 0.48:
			e.append(at + ".hand: рука дальше вытянутой руки")
		if not _nums(k.get("aim"), 2):
			e.append(at + ".aim: нужны азимут и подъём")
		if k.has("edge") and not _nums(k["edge"], 3):
			e.append(at + ".edge: нужны три числа")
		if k.has("roll") and not (k["roll"] is float or k["roll"] is int):
			e.append(at + ".roll: нужно число")
		if not FLOWS.has(k.get("flow", "smooth")):
			e.append(at + ".flow: " + str(k.get("flow")))
		for f in k.get("feet", {}):
			if not ["left", "right"].has(f) or not _nums(k["feet"][f], 3):
				e.append(at + ".feet: нужны [x, z, разворот] для left/right")
		for f in k.get("body", {}):
			if not ["x", "z", "turn", "twist", "drop"].has(f):
				e.append(at + ".body: неизвестное поле " + str(f))
		if k.has("at") and not (k["at"] is float or k["at"] is int):
			e.append(at + ".at: нужно число")
		for f in k.get("grip", {}):
			var u: Variant = k["grip"][f]
			if u != null and not (u is float or u is int):
				e.append(at + ".grip: число или null")


static func _strikes(e: PackedStringArray, d: Dictionary) -> void:
	var list: Variant = d.get("strikes", [])
	if not list is Array:
		e.append("strikes: нужен список")
		return
	if d.get("mode") == "motion" and (list as Array).is_empty():
		e.append("strikes: у удара должен быть хотя бы один удар")
	for i in range((list as Array).size()):
		var s: Dictionary = list[i]
		if not (s.has("from") and s.has("to")) or float(s["to"]) <= float(s["from"]):
			e.append("strikes[%d]: from < to" % i)
		if not STRIKE_KINDS.has(s.get("kind")):
			e.append("strikes[%d].kind: %s" % [i, ", ".join(PackedStringArray(STRIKE_KINDS))])
		if str(s.get("target", "")) == "" or float(s.get("speed", 0.0)) <= 0.0:
			e.append("strikes[%d]: нужны target и speed" % i)

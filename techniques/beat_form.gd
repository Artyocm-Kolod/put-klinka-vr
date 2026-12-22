class_name BeatForm
extends RefCounted
## Форма по фразам: движение ученика (техника по ключевым кадрам) и список
## beats {t0, t1, kind, say, ...}. Общее для парных форм и иай.

var id := ""
var data := {}
var group := ""
var me: Technique                # движение ученика
var beats: Array = []
var is_mirrored := false

static var _side_words: RegEx


func duration() -> float:
	return me.duration()


func title() -> String:
	return "%s %s" % [data["name"]["ru"], data["name"]["orig"]]


## Какое оружие у ученика: katana, kodachi, glaive.
func my_weapon() -> String:
	return "katana"


func group_title() -> String:
	return ""


func reliability_text() -> String:
	return ""


func beat_at(t: float) -> int:
	for i in range(beats.size()):
		if t < float(beats[i]["t1"]) - 1e-4:
			return i
	return beats.size() - 1


## «Правая» и «левая» в подсказках меняются местами («направьте» не трогаем).
static func swap_words(s: String) -> String:
	if _side_words == null:
		_side_words = RegEx.create_from_string("(*UCP)\\b([СсВв]?)([Пп]рав|[Лл]ев)(а|о|ая|ой|ую|ый|ым|ого|ому|ом|ые|ее|ей)\\b")
	var out := ""
	var at := 0
	for m in _side_words.search_all(s):
		var root: String = {"прав": "лев", "Прав": "Лев", "лев": "прав", "Лев": "Прав"}[m.get_string(2)]
		out += s.substr(at, m.get_start() - at) + m.get_string(1) + root + m.get_string(3)
		at = m.get_end()
	return out + s.substr(at)


## Общие проверки файла: название, описание, источники, фразы.
static func check_common(e: PackedStringArray, d: Dictionary, kinds: Array, sources: Dictionary, concepts: Dictionary) -> void:
	if int(d.get("schema", 0)) != TechniqueSchema.VERSION:
		e.append("schema")
	if not str(d.get("id", "")).is_valid_identifier():
		e.append("id")
	if str(d.get("summary", "")).length() < 20:
		e.append("summary")
	if (d.get("hints", []) as Array).size() < 2:
		e.append("hints")
	TechniqueSchema._refs(e, d, "source", sources, true)
	TechniqueSchema._refs(e, d, "concepts", concepts, false)
	var prev := 0.0
	for b in d.get("beats", []):
		if not kinds.has(b.get("kind")) or str(b.get("say", "")) == "":
			e.append("beats: вид и подсказка")
		if float(b.get("t0", -1.0)) < prev - 1e-3 or float(b.get("t1", -1.0)) <= float(b.get("t0", 0.0)):
			e.append("beats: время должно расти")
		prev = float(b.get("t1", 0.0))
	if (d.get("beats", []) as Array).size() < 2:
		e.append("beats: нужны фразы")

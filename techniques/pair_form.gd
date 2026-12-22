class_name PairForm
extends RefCounted
## Парная форма: ката, вадза или упражнение вдвоём. Партнёр (утидати) и
## ученик (ситидати) движутся по общей шкале времени.
##
## Каждая роль — обычная техника по ключевым кадрам в своих осях: ноль — точка
## под плечами на старте, −Z — к другому. Между точками distance (доли роста).
##
## beats — фразы: {t0, t1, kind, say, uchi, ...}. Виды:
##   stance, press, zanshin, move — принять позу; show — просто движение;
##   evade — уйти от удара, parry — принять или отвести, lock — встреча мечей;
##   strike, thrust — удар и укол, target — куда.

const KINDS := ["stance", "press", "zanshin", "move", "show", "evade", "parry", "lock", "strike", "thrust"]
const GROUPS := {
	"tachi": "Нихон кэндо ката: тати",
	"kodachi": "Нихон кэндо ката: кодати",
	"waza": "Вадза с партнёром",
	"glaive": "Глефа: парные упражнения",
}
const TARGETS := {"men": ["men"], "kote": ["kote_r", "kote_l"], "do": ["do"], "chest": ["do", "tsuki"], "tsuki": ["tsuki"]}
const RELIABILITY := {
	"high": "порядок действий — по стандарту ZNKR в пересказе учебного пособия; углы и расстояния подобраны",
	"medium": "действия описаны в источнике, углы и расстояния подобраны",
	"low": "упрощённая общая техника",
}

var id := ""
var data := {}
var group := ""
var distance := 1.05
var uchi: Technique
var shi: Technique
var beats: Array = []
var is_mirrored := false

static var _side_words: RegEx


static func kind_of(weapon_id: String) -> String:
	return "glaive" if weapon_id.begins_with("glaive") else "katana"


static func from_dict(d: Dictionary) -> PairForm:
	var f := PairForm.new()
	f.data = d
	f.id = str(d["id"])
	f.group = str(d["group"])
	f.distance = float(d["distance"])
	f.beats = d["beats"]
	f.uchi = _role(d, "uchi")
	f.shi = _role(d, "shi")
	return f


static func _role(d: Dictionary, who: String) -> Technique:
	return Technique.from_dict({"id": "%s_%s" % [d["id"], who], "weapon": kind_of(str(d[who + "_weapon"])),
		"category": "", "keyframes": d[who]["keyframes"]})


func duration() -> float:
	return maxf(uchi.duration(), shi.duration())


func title() -> String:
	return "%s %s" % [data["name"]["ru"], data["name"]["orig"]]


func uchi_weapon() -> String:
	return str(data["uchi_weapon"])


func shi_weapon() -> String:
	return str(data["shi_weapon"])


## Где стоит партнёр относительно ученика (ученик в нуле лицом к −Z).
func uchi_place(m: BodyMetrics) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, -distance * m.height))


func beat_at(t: float) -> int:
	for i in range(beats.size()):
		if t < float(beats[i]["t1"]) - 1e-4:
			return i
	return beats.size() - 1


## Для левши отражаются обе роли: расстояния и встречи мечей сохраняются.
func mirrored() -> PairForm:
	var d := data.duplicate(true)
	for b in d["beats"]:
		b["say"] = swap_words(str(b["say"]))
		if b.has("side"):
			b["side"] = "right" if b["side"] == "left" else "left"
	for who in ["uchi", "shi"]:
		for k in d[who]["keyframes"]:
			if k.has("note"):
				k["note"] = swap_words(str(k["note"]))
	var out := PairForm.from_dict(d)
	out.uchi = out.uchi.mirrored()
	out.shi = out.shi.mirrored()
	out.is_mirrored = not is_mirrored
	return out


## «Правая» и «левая» в подсказках меняются местами («направьте» не трогаем).
static func swap_words(s: String) -> String:
	if _side_words == null:
		_side_words = RegEx.create_from_string("(*UCP)\\b([СсВв]?)([Пп]рав|[Лл]ев)(а|о|ая|ой|ую|ый|ым|ого|ом|ые|ее|ей)\\b")
	var out := ""
	var at := 0
	for m in _side_words.search_all(s):
		var root: String = {"прав": "лев", "Прав": "Лев", "лев": "прав", "Лев": "Прав"}[m.get_string(2)]
		out += s.substr(at, m.get_start() - at) + m.get_string(1) + root + m.get_string(3)
		at = m.get_end()
	return out + s.substr(at)


func reliability_text() -> String:
	var out := "Достоверность: %s." % RELIABILITY[data["reliability"]]
	if data.has("basis"):
		out = "Реконструкция на основе: %s. %s" % [data["basis"], out]
	return out


static func validate(d: Dictionary, sources := {}, concepts := {}) -> PackedStringArray:
	var e := PackedStringArray()
	if int(d.get("schema", 0)) != TechniqueSchema.VERSION:
		e.append("schema")
	if not str(d.get("id", "")).is_valid_identifier():
		e.append("id")
	if not GROUPS.has(d.get("group")):
		e.append("group: %s" % d.get("group"))
	if not RELIABILITY.has(d.get("reliability")):
		e.append("reliability")
	if d.get("group") == "glaive" and str(d.get("basis", "")).length() < 5:
		e.append("basis: на чём основана реконструкция")
	if float(d.get("distance", 0.0)) < 0.6 or float(d.get("distance", 0.0)) > 2.4:
		e.append("distance: от 0,6 до 2,4 роста")
	if str(d.get("summary", "")).length() < 20:
		e.append("summary")
	if (d.get("hints", []) as Array).size() < 2:
		e.append("hints")
	TechniqueSchema._refs(e, d, "source", sources, true)
	TechniqueSchema._refs(e, d, "concepts", concepts, false)
	for who in ["uchi", "shi"]:
		if not d.get(who) is Dictionary:
			e.append(who + ": нет движения")
			continue
		var sub := PackedStringArray()
		TechniqueSchema._keyframes(sub, d[who])
		for x in sub:
			e.append("%s.%s" % [who, x])
	var prev := 0.0
	for b in d.get("beats", []):
		if not KINDS.has(b.get("kind")) or str(b.get("say", "")) == "":
			e.append("beats: вид и подсказка")
		if float(b.get("t0", -1.0)) < prev - 1e-3 or float(b.get("t1", -1.0)) <= float(b.get("t0", 0.0)):
			e.append("beats: время должно расти")
		prev = float(b.get("t1", 0.0))
		if b.get("kind") in ["strike", "thrust"] and not TARGETS.has(b.get("target")):
			e.append("beats: у удара нужна цель")
	if (d.get("beats", []) as Array).size() < 2:
		e.append("beats: нужны фразы")
	return e

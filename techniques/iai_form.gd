class_name IaiForm
extends BeatForm
## Форма иай: меч начинает и заканчивает в ножнах, противники воображаемые.
##
## Виды фраз: stance, zanshin, show — позы и проходные движения; draw —
## обнажение (cut: сразу ли это удар); cut, thrust — удар и укол; block —
## защита клинком; tsuka — удар рукоятью в ножнах; chiburi (style: yoko, o,
## kesa); noto — вложить меч.
## saya {out, in} — когда остриё покидает устье ножен и возвращается.
## teki — воображаемые противники {name, az, d, t0, t1}: направление от
## исходной точки в градусах, дальность в долях роста, когда они «живы».

const KINDS := ["stance", "zanshin", "show", "draw", "cut", "thrust", "block", "tsuka", "chiburi", "noto"]
const GROUPS := {
	"kihon": "Основы: обнажение, тибури, ното",
	"seitei": "Сэйтэй иай: стоячие формы 5–12",
	"seated": "Сэйтэй иай 1–4, упрощённо стоя",
}
const RELIABILITY := {
	"medium": "ключевые требования — из методических заметок ZNKR, порядок действий — по записям семинаров; углы и расстояния подобраны",
	"low": "упрощённая общая техника по мотивам формы",
}


static func from_dict(d: Dictionary) -> IaiForm:
	var f := IaiForm.new()
	f.data = d
	f.id = str(d["id"])
	f.group = str(d["group"])
	f.beats = d["beats"]
	f.me = Technique.from_dict({"id": f.id, "weapon": "katana", "category": "", "keyframes": d["keyframes"]})
	return f


func group_title() -> String:
	return GROUPS[group]


func reliability_text() -> String:
	var out := "Достоверность: %s." % RELIABILITY[data["reliability"]]
	return "%s\n%s" % [data["note"], out] if data.has("note") else out


func time_out() -> float:
	return float(data["saya"]["out"])


func time_in() -> float:
	return float(data["saya"]["in"])


func sheathed_at(t: float) -> bool:
	return t < time_out() or t > time_in()


## Для левши всё зеркально, ножны — на правом бедре.
func mirrored() -> IaiForm:
	var d := data.duplicate(true)
	for b in d["beats"]:
		b["say"] = swap_words(str(b["say"]))
	for k in d["keyframes"]:
		if k.has("note"):
			k["note"] = swap_words(str(k["note"]))
	for x in d["teki"]:
		x["az"] = -float(x["az"])
		x["name"] = swap_words(str(x["name"]))
	var out := IaiForm.from_dict(d)
	out.me = out.me.mirrored()
	out.is_mirrored = not is_mirrored
	return out


static func validate(d: Dictionary, sources := {}, concepts := {}) -> PackedStringArray:
	var e := PackedStringArray()
	check_common(e, d, KINDS, sources, concepts)
	if not GROUPS.has(d.get("group")):
		e.append("group: %s" % d.get("group"))
	if not RELIABILITY.has(d.get("reliability")):
		e.append("reliability")
	TechniqueSchema._keyframes(e, d)
	var saya: Dictionary = d.get("saya", {})
	if float(saya.get("out", 0.0)) <= 0.0 or float(saya.get("in", 0.0)) <= float(saya.get("out", 0.0)):
		e.append("saya: когда меч выходит и возвращается")
	return e

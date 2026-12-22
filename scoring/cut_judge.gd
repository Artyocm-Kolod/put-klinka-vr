class_name CutJudge
extends RefCounted
## Правила реза: пройдёт ли клинок сквозь мат и насколько чисто. Без сцены.

const BOUNCE_DEG := 35.0         # плашмя — меч отскакивает
const CONTACT_SPEED := 2.5       # м/с, медленнее — просто касание
const KATANA_SPEED := 5.5        # м/с на лезвии, хватает на полный рез
const GLAIVE_SPEED := 5.0

## Направления реза глазами ученика: x — вправо, y — вверх.
const LINES := {
	"kesa_right": {"title": "Кэса справа вниз", "dir": [-0.64, -0.77]},
	"kesa_left": {"title": "Кэса слева вниз", "dir": [0.64, -0.77]},
	"gyaku_right": {"title": "Снизу справа вверх", "dir": [-0.64, 0.77]},
	"gyaku_left": {"title": "Снизу слева вверх", "dir": [0.64, 0.77]},
	"yoko_right": {"title": "Горизонтально справа", "dir": [-1.0, 0.0]},
	"yoko_left": {"title": "Горизонтально слева", "dir": [1.0, 0.0]},
}


static func need_speed(spec: WeaponSpec, hasuji: float) -> float:
	var base := GLAIVE_SPEED if spec.kind == "glaive" else KATANA_SPEED
	return base * (1.0 + pow(hasuji / 30.0, 2.0) * 0.6)


## "cut" — войдёт в мат, "bounce" — отскочит. st — BladeMath-метрики точки лезвия.
static func entry(spec: WeaponSpec, st: Dictionary) -> String:
	if not spec.sharp or float(st["speed"]) < CONTACT_SPEED:
		return "bounce"
	if float(st["edge_lead"]) <= 0.2 or float(st["hasuji_deg"]) > BOUNCE_DEG:
		return "bounce"
	return "cut"


## Какую долю толщины пройдёт клинок: 1 и больше — насквозь.
static func power(spec: WeaponSpec, st: Dictionary) -> float:
	return float(st["speed"]) / need_speed(spec, float(st["hasuji_deg"]))


## Почему мат остался цел — одной фразой.
static func fail_text(spec: WeaponSpec, st: Dictionary) -> String:
	if not spec.sharp:
		return "Это оружие не заточено: возьмите катану"
	if float(st["edge_lead"]) <= 0.2:
		return "Удар обухом: разверните лезвие"
	if float(st["hasuji_deg"]) > BOUNCE_DEG:
		return "Плашмя, %.0f°: лезвие должно идти точно по линии удара" % st["hasuji_deg"]
	return "Медленно, %.1f м/с: разгоняйте остриё и ведите до конца" % st["speed"]


## Оценка сквозного реза. motion — ход лезвия в осях ученика (x вправо, y вверх),
## twist — на сколько градусов повернулся клинок внутри мата.
static func judge(spec: WeaponSpec, speed: float, hasuji: float, twist: float, motion: Vector3, want := "") -> Dictionary:
	var q_edge := clampf(1.0 - (hasuji - 6.0) / 26.0, 0.0, 1.0)
	var need := need_speed(spec, 0.0)
	var q_speed := clampf(0.5 + 0.5 * (speed - need) / (need * 0.6), 0.0, 1.0)
	var q_line := clampf(1.0 - (twist - 4.0) / 24.0, 0.0, 1.0)
	var clean := 100.0 * (0.5 * q_edge + 0.2 * q_speed + 0.3 * q_line)
	var flat := Vector2(motion.x, motion.y)
	var res := {
		"clean": clean, "speed": speed, "hasuji": hasuji, "twist": twist,
		"slope": rad_to_deg(atan2(absf(flat.y), absf(flat.x))),
		"line": nearest_line(motion), "off": 0.0, "score": clean, "hint": "",
	}
	if want != "":
		var d: Array = LINES[want]["dir"]
		var off := rad_to_deg(absf(flat.angle_to(Vector2(d[0], d[1])))) if flat.length() > 0.01 else 90.0
		res["off"] = off
		res["score"] = clean * clampf(1.0 - (off - 12.0) / 40.0, 0.0, 1.0)
	res["hint"] = _hint(res, q_edge, q_speed, q_line, want)
	return res


static func _hint(res: Dictionary, q_edge: float, q_speed: float, q_line: float, want: String) -> String:
	if want != "" and float(res["off"]) > 45.0:
		return "Другое направление: нужно «%s»" % LINES[want]["title"]
	if want != "" and float(res["off"]) > 20.0:
		return "Линия ушла на %.0f°" % res["off"]
	var worst := minf(q_edge, minf(q_speed, q_line))
	if worst > 0.75:
		return "Чистый рез"
	if worst == q_edge:
		return "Лезвие отклонено на %.0f°: поправьте кисти до удара" % res["hasuji"]
	if worst == q_line:
		return "Клинок повернулся в мате на %.0f°: не крутите кисти на ударе" % res["twist"]
	return "Рез на пределе скорости: добавьте разгон"


## Ближайшая из шести линий.
static func nearest_line(motion: Vector3) -> String:
	var best := ""
	var best_dot := -2.0
	var m := Vector2(motion.x, motion.y).normalized()
	for k in LINES:
		var d := Vector2(LINES[k]["dir"][0], LINES[k]["dir"][1]).normalized()
		if m.dot(d) > best_dot:
			best_dot = m.dot(d)
			best = k
	return best

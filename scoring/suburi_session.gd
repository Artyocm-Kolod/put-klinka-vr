class_name SuburiSession
extends RefCounted
## Подходы субури: обратный отсчёт, работа на счёт или на время, отдых,
## метроном и итоговый разбор (слабая сторона, ровность темпа, остановка).

enum Phase { COUNTDOWN, WORK, REST, DONE }

const COUNTDOWN := 3.0

var by_time := false
var target := 20                 # взмахов или секунд в подходе
var sets := 3
var rest := 20.0
var bpm := 0                     # 0 — без метронома
var sides := "center"            # "alternate" — справа и слева по очереди
var stop_y := 0.0                # эталонная высота остановки (от плеч, м)

var phase := Phase.COUNTDOWN
var set_index := 0
var reps_in_set := 0
var clock := COUNTDOWN           # сколько осталось в текущей фазе (или прошло)
var reps: Array[Dictionary] = []
var work_time := 0.0
var _beat := 0.0
var _last_side := ""


func start() -> void:
	phase = Phase.COUNTDOWN
	set_index = 0
	reps_in_set = 0
	clock = COUNTDOWN
	reps = []
	work_time = 0.0
	_beat = 0.0
	_last_side = ""


## Возвращает события кадра: "count" (секунда отсчёта), "go", "beat",
## "accent", "set_done", "rest_over", "done".
func tick(delta: float) -> Array[String]:
	var ev: Array[String] = []
	match phase:
		Phase.COUNTDOWN, Phase.REST:
			var before := ceilf(clock)
			clock -= delta
			if ceilf(clock) < before and clock > 0.0 and clock <= 3.0:
				ev.append("count")
			if clock <= 0.0:
				phase = Phase.WORK
				clock = 0.0
				reps_in_set = 0
				_beat = 0.0
				_last_side = ""
				ev.append("go")
		Phase.WORK:
			clock += delta
			work_time += delta
			if bpm > 0:
				_beat += delta * bpm / 60.0
				if _beat >= 1.0:
					_beat -= 1.0
					ev.append("beat")
			if by_time and clock >= target:
				_end_set(ev)
	return ev


## Учесть взмах. Возвращает события подхода.
func add_rep(rep: Dictionary) -> Array[String]:
	var ev: Array[String] = []
	if phase != Phase.WORK:
		return ev
	var r := rep.duplicate()
	r["set"] = set_index
	r["at"] = work_time
	r["same_side"] = sides == "alternate" and str(r["side"]) != "center" and str(r["side"]) == _last_side
	_last_side = str(r["side"])
	reps.append(r)
	reps_in_set += 1
	if not by_time and reps_in_set >= target:
		_end_set(ev)
	return ev


func _end_set(ev: Array[String]) -> void:
	set_index += 1
	if set_index >= sets:
		phase = Phase.DONE
		ev.append("done")
	else:
		phase = Phase.REST
		clock = rest
		ev.append("set_done")


func finish_now() -> void:
	phase = Phase.DONE


func remaining() -> int:
	return maxi(0, int(ceilf(target - clock))) if by_time else maxi(0, target - reps_in_set)


# --- Итоги -------------------------------------------------------------------------

static func _avg(list: Array, key: String) -> float:
	if list.is_empty():
		return 0.0
	var s := 0.0
	for r in list:
		s += float(r[key])
	return s / list.size()


static func _spread(values: PackedFloat32Array) -> float:
	if values.size() < 2:
		return 0.0
	var mean := 0.0
	for v in values:
		mean += v
	mean /= values.size()
	var s := 0.0
	for v in values:
		s += (v - mean) * (v - mean)
	return sqrt(s / (values.size() - 1))


## Оценка одного взмаха 0..1: лезвие, скорость, остановка.
func rep_quality(r: Dictionary) -> float:
	var q := BladeMath.alignment_quality(float(r["hasuji"])) if float(r["edge"]) > 0.0 else 0.0
	var qs := clampf(inverse_lerp(2.5, 6.0, float(r["peak"])), 0.0, 1.0)
	var qh := clampf(1.0 - (absf(float(r["stop_y"]) - stop_y) - 0.10) / 0.35, 0.0, 1.0)
	return q * 0.5 + qs * 0.2 + qh * 0.3


func summary() -> Dictionary:
	var out := {"reps": reps.size(), "time": work_time, "score": 0.0, "advice": [] as Array[String]}
	if reps.is_empty():
		return out
	var clean := reps.filter(func(r: Dictionary) -> bool: return r["clean"]).size()
	out["clean"] = clean
	out["hasuji"] = _avg(reps, "hasuji")
	out["peak"] = _avg(reps, "peak")
	var q := 0.0
	for r in reps:
		q += rep_quality(r)
	out["score"] = 100.0 * q / reps.size()
	# темп: разброс промежутков внутри подходов
	var gaps := PackedFloat32Array()
	var stops := PackedFloat32Array()
	for i in range(reps.size()):
		stops.append(float(reps[i]["stop_y"]))
		if i > 0 and reps[i]["set"] == reps[i - 1]["set"]:
			gaps.append(float(reps[i]["at"]) - float(reps[i - 1]["at"]))
	var mean_gap := 0.0
	for g in gaps:
		mean_gap += g / gaps.size()
	out["tempo"] = 60.0 / mean_gap if mean_gap > 0.05 else 0.0
	out["tempo_spread"] = _spread(gaps) / maxf(mean_gap, 0.05)
	out["stop_spread_cm"] = _spread(stops) * 100.0
	var by_side := {}
	for sd in ["right", "left"]:
		var part := reps.filter(func(r: Dictionary) -> bool: return r["side"] == sd)
		if part.size() > 0:
			var sq := 0.0
			for r in part:
				sq += rep_quality(r)
			by_side[sd] = {"reps": part.size(), "hasuji": _avg(part, "hasuji"), "peak": _avg(part, "peak"), "score": 100.0 * sq / part.size()}
	out["sides"] = by_side
	out["weak_side"] = weak_side(by_side)
	out["advice"] = _advice(out)
	return out


## Слабая сторона — если разница заметна: 8 баллов при 3+ взмахах на сторону.
static func weak_side(by_side: Dictionary) -> String:
	if not (by_side.has("right") and by_side.has("left")):
		return ""
	var r: Dictionary = by_side["right"]
	var l: Dictionary = by_side["left"]
	if int(r["reps"]) < 3 or int(l["reps"]) < 3 or absf(float(r["score"]) - float(l["score"])) < 8.0:
		return ""
	return "right" if float(r["score"]) < float(l["score"]) else "left"


func _advice(s: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var side_names := {"right": "правая", "left": "левая"}
	if s["weak_side"] != "":
		var weak: Dictionary = s["sides"][s["weak_side"]]
		var other: Dictionary = s["sides"]["left" if s["weak_side"] == "right" else "right"]
		out.append("Слабая сторона — %s: лезвие %.0f° против %.0f°. Начинайте подход с неё." % [side_names[s["weak_side"]], weak["hasuji"], other["hasuji"]])
	if float(s["hasuji"]) > 20.0:
		out.append("Лезвие в среднем на %.0f° от линии реза: проверьте кисти на медленном темпе." % s["hasuji"])
	if float(s["stop_spread_cm"]) > 12.0:
		out.append("Остановка гуляет на %.0f см: заканчивайте каждый взмах в одной точке." % s["stop_spread_cm"])
	if float(s["tempo_spread"]) > 0.18:
		out.append("Темп неровный: попробуйте метроном.")
	var same := reps.filter(func(r: Dictionary) -> bool: return r["same_side"]).size()
	if same > 0:
		out.append("Стороны не чередовались: повторов подряд %d." % same)
	if out.is_empty():
		out.append("Ровный подход. Можно прибавить счёт или темп.")
	return out

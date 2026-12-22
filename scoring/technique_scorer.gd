class_name TechniqueScorer
extends RefCounted
## Оценка попытки по эталону: 0–100 и 1–3 главные ошибки с подсказками.
##
## Части оценки: траектория (DTW), положение лезвия, скорость, остановка,
## тайминг, итоговая стойка, дзансин, согласование удара с шагом. Чего у
## техники нет (например, шага), то в сумму не входит.

const WEIGHTS := {
	"path": 0.28, "hasuji": 0.22, "speed": 0.10, "stop": 0.12,
	"timing": 0.07, "stance": 0.07, "zanshin": 0.07, "step": 0.07, "grip": 0.16,
}
const PART_TITLES := {
	"path": "Траектория", "hasuji": "Лезвие (хасудзи)", "speed": "Скорость", "stop": "Остановка",
	"timing": "Тайминг", "stance": "Стойка в конце", "zanshin": "Дзансин", "step": "Шаг с ударом", "grip": "Руки на древке",
	"distance": "Длина шага", "sword": "Меч неподвижен", "bob": "Ровная голова",
}
const SAMPLES := 56
const GOOD_HASUJI := 15.0

const DEFAULT_HINTS := {
	"path": "Клинок ушёл с линии эталона.",
	"windup": "Замах меньше, чем нужно.",
	"flat": "Лезвие отстаёт от движения, удар плашмя.",
	"back_edge": "Меч шёл обухом вперёд.",
	"slow": "Мало скорости у острия.",
	"no_stop": "Нет чёткой остановки.",
	"stop_high": "Удар остановлен слишком высоко.",
	"stop_low": "Удар провалился слишком низко.",
	"off_center": "Рукоять ушла от средней линии.",
	"stance": "Итоговая стойка отличается от эталона.",
	"zanshin": "Удержите угрозу после удара.",
	"step_missing": "Не было шага вместе с ударом.",
	"step_early": "Шаг закончился раньше удара.",
	"step_late": "Шаг закончился позже удара.",
	"axis": "Укол ушёл с линии клинка.",
	"direction": "Движение ушло не туда: сверьтесь с призраком.",
	"grip": "Проверьте хват.",
	"rushed": "Слишком торопливо: дайте замаху завершиться.",
	"dragging": "Слишком медленно и с паузами.",
	"bob": "Голова прыгает вверх-вниз.",
	"sword_moves": "Меч гуляет во время шага.",
	"distance": "Длина шага отличается от показанной.",
}


## У глефы под «лезвием» судят и направление пятки, древка и крюка.
static func part_title(part: String, pole := false) -> String:
	return {"hasuji": "Лезвие и направление", "zanshin": "Удержание"}.get(part, PART_TITLES[part]) if pole else PART_TITLES[part]


static func evaluate(t: Technique, ref: ReferenceTrack, frames: Array[ReferenceTrack.Frame], m: BodyMetrics, use_step := true) -> Dictionary:
	if frames.size() < 8:
		return {"score": 0.0, "parts": {}, "errors": [], "measures": {}, "strikes": []}
	if t.practice_mode() == "footwork":
		return _evaluate_footwork(t, ref, frames, m)
	var glaive := ref.spec.free_grip
	var k := m.height / 1.75 * ref.spec.reach_k
	var parts := {}
	var errs: Array = []
	var measures := {}
	# --- траектория
	var ui := DTW.resample_indices(_mono(frames), SAMPLES)
	var ri := DTW.resample_indices(_mono(ref.frames), SAMPLES)
	var al := DTW.align(_features(frames, ui, glaive), _features(ref.frames, ri, glaive))
	var dev := float(al["mean"]) / k
	measures["path_cm"] = dev * 100.0
	parts["path"] = _q(dev, 0.07, 0.32)
	_err(errs, "path", "path", parts, "отклонение %.0f см" % (dev * 100.0))
	if glaive:
		_score_grip(ref, frames, al["pairs"], ui, ri, parts, errs, measures)
	if t.strikes().is_empty():
		var end := PoseCheck.compare(frames.back(), ref.frames.back(), m.height, ref.spec.reach_k)
		parts["stance"] = clampf(float(end["q"]) / 0.85, 0.0, 1.0)
		_err(errs, "stance", "stance", parts, str(end["hint"]))
		return _total(t, parts, errs, measures, [])
	# --- удары
	var strikes: Array = []
	var spans: Array[Vector2i] = []
	for s in t.strikes():
		spans.append(_span(s, ref, frames, al["pairs"], ui, ri))
	for i in range(spans.size()):
		# соседние действия связки не должны попадать в разбор этого
		var lo := maxi((spans[i - 1].y + spans[i].x) / 2, spans[i].x - 3) if i > 0 else 0
		var hi := (spans[i].y + spans[i + 1].x) / 2 if i < spans.size() - 1 else frames.size() - 1
		strikes.append(_strike(t.strikes()[i], ref, frames, spans[i], Vector2i(lo, maxi(hi, lo + 1)), k))
	measures["strikes"] = strikes.size()
	_score_strikes(t, strikes, parts, errs, measures)
	# --- тайминг: от начала движения до последней остановки
	var last: Dictionary = strikes.back()
	var user_time := frames[last["stop"]].t - frames[_first_move(frames)].t
	var ref_time := ref.frames[last["ref_stop"]].t - ref.frames[_first_move(ref.frames)].t
	var ratio := user_time / maxf(ref_time, 0.05)
	measures["time_ratio"] = ratio
	parts["timing"] = _q(ratio, 2.0, 4.0) if ratio >= 1.0 else _q(1.0 / maxf(ratio, 0.05), 2.0, 4.0)
	_err(errs, "dragging" if ratio > 1.0 else "rushed", "timing", parts, "%.1f с, эталон %.1f с" % [user_time, ref_time])
	# --- итоговая стойка и дзансин
	var pose := PoseCheck.compare(frames.back(), ref.frames.back(), m.height, ref.spec.reach_k)
	parts["stance"] = clampf(float(pose["q"]) / 0.85, 0.0, 1.0)
	_err(errs, "stance", "stance", parts, str(pose["hint"]))
	var moved := _drift_after(frames, last["stop"], t.data.get("end_stance") == "strike")
	measures["drift_cm"] = moved * 100.0
	parts["zanshin"] = _q(moved / k, 0.10, 0.40)
	_err(errs, "zanshin", "zanshin", parts, "")
	# --- шаг
	if use_step and strikes.size() < 3:
		# у защит и рывков шаг не главный: смотрим первый удар; в длинной
		# связке шаги идут подряд, их видно по траектории и таймингу
		for s in strikes:
			if s["kind"] != "parry" and s["kind"] != "hook":
				_score_step(ref, frames, s, parts, errs, measures, k)
				break
	return _total(t, parts, errs, measures, strikes)


static func _q(value: float, good: float, bad: float) -> float:
	return clampf(1.0 - (value - good) / (bad - good), 0.0, 1.0)


static func _mono(frames: Array[ReferenceTrack.Frame]) -> PackedVector3Array:
	var out := PackedVector3Array()
	for f in frames:
		out.append(f.mono)
	return out


static func _features(frames: Array[ReferenceTrack.Frame], idx: PackedInt32Array, whole := false) -> Array:
	var out := []
	for i in idx:
		# у древкового важны оба конца: пяткой тоже бьют
		out.append(PackedVector3Array([frames[i].mono, frames[i].rear if whole else frames[i].front]))
	return out


## Точка оружия, по которой судят действие: клинок, пятка или древко у клинка.
static func _point(f: ReferenceTrack.Frame, kind: String) -> Vector3:
	match kind:
		"butt":
			return f.butt + f.body
		"parry":
			return (f.mono + f.front) * 0.5 + f.body
	return f.mono + f.body


static func _speeds(frames: Array[ReferenceTrack.Frame], kind: String) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(frames.size())
	for i in range(frames.size()):
		if kind != "butt" and kind != "parry":
			out[i] = frames[i].speed
			continue
		var a := frames[maxi(i - 1, 0)]
		var b := frames[mini(i + 1, frames.size() - 1)]
		out[i] = _point(a, kind).distance_to(_point(b, kind)) / maxf(b.t - a.t, 1e-4)
	return out


## Хват в течение всего движения: средний промах рук по древку и ведущая рука.
static func _score_grip(ref: ReferenceTrack, frames: Array[ReferenceTrack.Frame], pairs: Array, ui: PackedInt32Array, ri: PackedInt32Array, parts: Dictionary, errs: Array, out: Dictionary) -> void:
	var n := 0
	var q := 0.0
	var worst := 1.1
	var hint := ""
	for p in pairs:
		var u := frames[ui[p.x]].grips
		var r := ref.frames[ri[p.y]].grips
		if u.is_empty() or r.is_empty():
			continue
		var g := PoseCheck.grip_gap(u, r)
		n += 1
		q += float(g["q"])
		if float(g["q"]) < worst:
			worst = float(g["q"])
			hint = str(g["hint"])
	if n == 0:
		return
	parts["grip"] = lerpf(q / n, worst, 0.25)
	out["grip_q"] = q / n
	_err(errs, "grip", "grip", parts, hint)


static func _first_move(frames: Array[ReferenceTrack.Frame]) -> int:
	for i in range(frames.size()):
		if frames[i].speed > AttemptRecorder.START_SPEED:
			return i
	return 0


## Добавить ошибку, если часть оценки просела. Вес ошибки — потерянные баллы.
static func _err(errs: Array, code: String, part: String, parts: Dictionary, detail: String, q := -1.0) -> void:
	var quality := float(parts[part]) if q < 0.0 else q
	if quality < 0.7:
		errs.append({"code": code, "part": part, "loss": (1.0 - quality) * float(WEIGHTS.get(part, 0.15)), "detail": detail})


## Кадры записи, которые отвечают этому удару эталона.
static func _span(s: Dictionary, ref: ReferenceTrack, frames: Array[ReferenceTrack.Frame], pairs: Array, ui: PackedInt32Array, ri: PackedInt32Array) -> Vector2i:
	var ra := ref.index_at(float(s["from"]))
	var rb := ref.index_at(float(s["to"]))
	var a := frames.size() - 1
	var b := 0
	for p in pairs:
		if ri[p.y] >= ra and ri[p.y] <= rb:
			a = mini(a, ui[p.x])
			b = maxi(b, ui[p.x])
	if b <= a:
		a = 0
		b = frames.size() - 1
	return Vector2i(a, b)


## Один удар: где он у пользователя, пик, хасудзи, остановка.
## span — кадры удара, limits — дальше уже соседние действия.
static func _strike(s: Dictionary, ref: ReferenceTrack, frames: Array[ReferenceTrack.Frame], span: Vector2i, limits: Vector2i, k: float) -> Dictionary:
	var ra := ref.index_at(float(s["from"]))
	var rb := ref.index_at(float(s["to"]))
	var a := span.x
	var b := span.y
	var kind := str(s.get("kind"))
	var thrust := kind == "thrust"
	var speeds := _speeds(frames, kind)
	var peak_i := a
	for i in range(a, b + 1):
		if speeds[i] > speeds[peak_i]:
			peak_i = i
	var peak := speeds[peak_i]
	var start := peak_i
	while start > limits.x and speeds[start] > peak * 0.2:
		start -= 1
	var stop := peak_i
	var still := maxf(peak * 0.2, 0.25 * ref.spec.reach_k)
	while stop < limits.y and speeds[stop] > still:
		stop += 1
	if stop == limits.y and stop < frames.size() - 1:
		# следующее действие началось без паузы: остановка там, где тише всего
		for i in range(peak_i, stop):
			if speeds[i] < speeds[stop]:
				stop = i
	var w := 0.0
	var hasuji := 0.0
	var edge := 0.0
	var off_axis := 0.0
	for i in range(start, stop + 1):
		var f := frames[i]
		if f.speed < peak * 0.35:
			continue
		var wi := f.speed * f.speed
		w += wi
		hasuji += f.hasuji * wi
		edge += f.edge * wi
		off_axis += rad_to_deg(acos(clampf(f.axis_speed / maxf(f.speed, 1e-4), -1.0, 1.0))) * wi
	w = maxf(w, 1e-6)
	var fs := frames[stop]
	var rs := ref.frames[rb]
	# куда шла точка удара: для пятки, защит и зацепов вместо угла лезвия
	var went := _point(fs, kind) - _point(frames[start], kind)
	var must := _point(rs, kind) - _point(ref.frames[ra], kind)
	var aim := rad_to_deg(went.angle_to(must)) if went.length() > 0.02 and must.length() > 0.02 else 90.0
	# верхняя точка замаха сравнивается с эталонной
	var top := _windup_gap(frames[start], ref.frames[ra], k)
	return {
		"start": start, "peak_i": peak_i, "stop": stop, "ref_stop": rb, "thrust": thrust, "kind": kind, "aim": aim,
		"peak": peak, "want": float(s.get("speed", 7.0)),
		"hasuji": hasuji / w, "edge": edge / w, "off_axis": off_axis / w,
		"stop_time": fs.t - frames[peak_i].t,
		"height_gap": (_point(fs, kind).y - _point(rs, kind).y - fs.body.y + rs.body.y) / k,
		"center_gap": (absf(fs.rear.x) - absf(rs.rear.x)) / k,
		"windup": top, "long": ref.spec.free_grip,
	}


## Насколько замах не дотянут: недоворот клинка в градусах и высота рук.
static func _windup_gap(u: ReferenceTrack.Frame, r: ReferenceTrack.Frame, k: float) -> float:
	var angle := rad_to_deg(u.axis.angle_to(r.axis))
	var low := maxf(r.front.y - u.front.y, 0.0) / k
	return maxf(angle / 50.0, low / 0.22)


static func _score_strikes(t: Technique, strikes: Array, parts: Dictionary, errs: Array, out: Dictionary) -> void:
	var n := float(strikes.size())
	var acc := {"hasuji": 0.0, "speed": 0.0, "stop": 0.0}
	var deg := 0.0
	var peak := 0.0
	var worst_edge := 1.0
	var gap := 0.0
	var side_gap := 0.0
	var stop_time := 0.0
	var windup := 0.0
	var weakest: Dictionary = strikes[0]
	var weakest_q := 2.0
	for s in strikes:
		var cut: bool = s["kind"] == "cut"
		var angle := float(s["hasuji"]) if cut else float(s["off_axis"])
		var q := _q(angle, GOOD_HASUJI, 45.0)
		if not cut and not s["thrust"]:
			# у пятки, защит и зацепов важно только направление
			q = _q(float(s["aim"]), 25.0, 75.0)
			angle = clampf(float(s["aim"]) - 10.0, 0.0, 90.0)
		if q < weakest_q:
			weakest_q = q
			weakest = s
		if cut:
			worst_edge = minf(worst_edge, float(s["edge"]))
			if float(s["edge"]) < 0.0:
				q = 0.0
		acc["hasuji"] += q / n
		acc["speed"] += clampf(inverse_lerp(float(s["want"]) * 0.35, float(s["want"]), float(s["peak"])), 0.0, 1.0) / n
		var qt := _q(float(s["stop_time"]), 0.12, 0.40)
		var qh := _q(absf(float(s["height_gap"])), 0.10, 0.45)
		acc["stop"] += minf(qt, qh) / n
		deg += angle / n
		peak += float(s["peak"]) / n
		stop_time += float(s["stop_time"]) / n
		windup += float(s["windup"]) / n
		if absf(float(s["height_gap"])) > absf(gap):
			gap = float(s["height_gap"])
		if str(s["kind"]) == "cut":
			side_gap = maxf(side_gap, float(s["center_gap"]))
	for key in acc:
		parts[key] = acc[key]
	out["hasuji_deg"] = deg
	out["peak_speed"] = peak
	out["stop_time"] = stop_time
	out["height_gap_cm"] = gap * 100.0
	var kind: String = weakest["kind"]
	var code: String = {"cut": "flat", "thrust": "axis"}.get(kind, "direction")
	if worst_edge < 0.0:
		_err(errs, "back_edge", "hasuji", parts, "")
	else:
		_err(errs, code, "hasuji", parts, "%.0f°, хорошо до %.0f°" % [deg, GOOD_HASUJI])
	_err(errs, "slow", "speed", parts, "%.1f м/с, цель %.0f м/с" % [peak, float(strikes[0]["want"])])
	if kind != "thrust":
		if absf(gap) > 0.16:
			_err(errs, "stop_high" if gap > 0.0 else "stop_low", "stop", parts, "на %.0f см" % absf(gap * 100.0), _q(absf(gap), 0.10, 0.45))
		if windup > 1.0 and kind == "cut":
			errs.append({"code": "windup", "part": "path", "loss": 0.06 * minf(windup, 2.5), "detail": ""})
		if side_gap > 0.08 and not strikes[0]["long"]:
			errs.append({"code": "off_center", "part": "path", "loss": minf(side_gap, 0.25) * 0.5, "detail": "%.0f см" % (side_gap * 100.0)})
	if stop_time > 0.2:
		_err(errs, "no_stop", "stop", parts, "", _q(stop_time, 0.12, 0.40))


## На сколько уплыл клинок за полсекунды после удара. У уколов, где меч
## возвращается в стойку, смотрим на последние полсекунды записи.
static func _drift_after(frames: Array[ReferenceTrack.Frame], stop: int, held: bool) -> float:
	var t0: float = frames[stop].t + 0.06 if held else frames[-1].t - 0.5
	var from := -1
	var out := 0.0
	for i in range(stop, frames.size()):
		if frames[i].t < t0:
			continue
		if from < 0:
			from = i
		if frames[i].t > t0 + 0.5:
			break
		out = maxf(out, frames[i].mono.distance_to(frames[from].mono))
	return out


static func _shift(frames: Array[ReferenceTrack.Frame], a: int, b: int) -> Vector3:
	var d := frames[b].body - frames[a].body
	d.y = 0.0
	return d


## Момент, когда тело прошло 85 % шага в окне вокруг удара.
static func _step_time(frames: Array[ReferenceTrack.Frame], a: int, b: int) -> float:
	var full := _shift(frames, a, b).length()
	for i in range(a, b + 1):
		if _shift(frames, a, i).length() >= full * 0.85:
			return frames[i].t
	return frames[b].t


static func _window(frames: Array[ReferenceTrack.Frame], t0: float, t1: float) -> Vector2i:
	var a := 0
	var b := frames.size() - 1
	for i in range(frames.size()):
		if frames[i].t <= t0:
			a = i
		if frames[i].t <= t1:
			b = i
	return Vector2i(a, b)


static func _score_step(ref: ReferenceTrack, frames: Array[ReferenceTrack.Frame], s: Dictionary, parts: Dictionary, errs: Array, out: Dictionary, k: float) -> void:
	var rs := ref.frames[s["ref_stop"]].t
	var rw := _window(ref.frames, rs - 0.55, rs + 0.45)
	var want := _shift(ref.frames, rw.x, rw.y)
	if want.length() < 0.1 * k:
		return
	var us := frames[s["stop"]].t
	var uw := _window(frames, us - 0.8, us + 0.6)
	var got := _shift(frames, uw.x, uw.y)
	var along := got.dot(want.normalized())
	out["step_cm"] = along * 100.0
	if along < want.length() * 0.3:
		parts["step"] = 0.0
		_err(errs, "step_missing", "step", parts, "сдвиг %.0f см, эталон %.0f см" % [maxf(along, 0.0) * 100.0, want.length() * 100.0])
		return
	var lag := (_step_time(frames, uw.x, uw.y) - us) - (_step_time(ref.frames, rw.x, rw.y) - rs)
	out["step_lag"] = lag
	parts["step"] = _q(absf(lag), 0.15, 0.45)
	_err(errs, "step_late" if lag > 0.0 else "step_early", "step", parts, "на %.2f с" % absf(lag))


# --- Работа ног ------------------------------------------------------------------

static func _evaluate_footwork(t: Technique, ref: ReferenceTrack, frames: Array[ReferenceTrack.Frame], m: BodyMetrics) -> Dictionary:
	var k := m.height / 1.75
	var parts := {}
	var errs: Array = []
	var out := {}
	var ub := _flat_body(frames)
	var rb := _flat_body(ref.frames)
	var ui := DTW.resample_indices(ub, SAMPLES)
	var ri := DTW.resample_indices(rb, SAMPLES)
	var fa := []
	var fb := []
	for i in ui:
		fa.append(PackedVector3Array([ub[i]]))
	for i in ri:
		fb.append(PackedVector3Array([rb[i]]))
	var dev := float(DTW.align(fa, fb)["mean"]) / k
	out["path_cm"] = dev * 100.0
	parts["path"] = _q(dev, 0.05, 0.25)
	var far_u := _farthest(ub)
	var far_r := _farthest(rb)
	var ratio := far_u / maxf(far_r, 0.05)
	out["distance_ratio"] = ratio
	parts["distance"] = _q(absf(ratio - 1.0), 0.25, 0.8)
	if ratio < 0.35:
		_err(errs, "step_missing", "distance", parts, "")
	else:
		_err(errs, "distance", "distance", parts, "%.0f см, эталон %.0f см" % [far_u * 100.0, far_r * 100.0])
		_err(errs, "path", "path", parts, "отклонение %.0f см" % (dev * 100.0))
	var lo := INF
	var hi := -INF
	var sway := 0.0
	for f in frames:
		lo = minf(lo, f.body.y)
		hi = maxf(hi, f.body.y)
		sway = maxf(sway, f.mono.distance_to(frames[0].mono))
	# в шагах с поворотом меч и у эталона уходит вместе с корпусом
	var ref_sway := 0.0
	for f in ref.frames:
		ref_sway = maxf(ref_sway, f.mono.distance_to(ref.frames[0].mono))
	sway = maxf(sway - ref_sway, 0.0)
	out["bob_cm"] = (hi - lo) * 100.0
	out["sword_cm"] = sway * 100.0
	parts["bob"] = _q((hi - lo) / k, 0.04, 0.12)
	parts["sword"] = _q(sway / k, 0.12, 0.40)
	_err(errs, "bob", "bob", parts, "%.0f см" % ((hi - lo) * 100.0))
	_err(errs, "sword_moves", "sword", parts, "%.0f см" % (sway * 100.0))
	return _total(t, parts, errs, out, [], {"path": 0.3, "distance": 0.25, "bob": 0.2, "sword": 0.25})


static func _flat_body(frames: Array[ReferenceTrack.Frame]) -> PackedVector3Array:
	var out := PackedVector3Array()
	var p0 := frames[0].body
	for f in frames:
		out.append(Vector3(f.body.x - p0.x, 0.0, f.body.z - p0.z))
	return out


static func _farthest(pts: PackedVector3Array) -> float:
	var out := 0.0
	for p in pts:
		out = maxf(out, p.length())
	return out


# --- Итог ------------------------------------------------------------------------

static func _total(t: Technique, parts: Dictionary, errs: Array, measures: Dictionary, strikes: Array, weights := WEIGHTS) -> Dictionary:
	var s := 0.0
	var w := 0.0
	for key in parts:
		s += float(parts[key]) * float(weights[key])
		w += float(weights[key])
	var score := 100.0 * s / maxf(w, 1e-6)
	# удар плашмя или мимо линии не может быть «хорошим», даже если остальное чисто
	if parts.has("hasuji"):
		score *= lerpf(0.7, 1.0, float(parts["hasuji"]))
	score *= lerpf(0.6, 1.0, float(parts["path"]))
	errs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["loss"]) > float(b["loss"]))
	var own: Dictionary = t.data.get("errors", {})
	var top: Array = []
	var used := {}
	for e in errs:
		if used.has(e["code"]) or top.size() >= 3:
			continue
		used[e["code"]] = true
		e["text"] = str(own.get(e["code"], DEFAULT_HINTS.get(e["code"], "")))
		top.append(e)
	return {
		"score": score, "parts": parts, "errors": top,
		"measures": measures, "strikes": strikes,
	}


static func grade(score: float) -> String:
	if score >= 90.0:
		return "отлично"
	if score >= 75.0:
		return "хорошо"
	if score >= 55.0:
		return "есть над чем работать"
	return "пробуйте медленнее"

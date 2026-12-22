class_name TechniqueScorer
extends RefCounted
## Оценка попытки по эталону: 0–100 и 1–3 главные ошибки с подсказками.
##
## Части оценки: траектория (DTW), положение лезвия, скорость, остановка,
## тайминг, итоговая стойка, дзансин, согласование удара с шагом. Чего у
## техники нет (например, шага), то в сумму не входит.

const WEIGHTS := {
	"path": 0.28, "hasuji": 0.22, "speed": 0.10, "stop": 0.12,
	"timing": 0.07, "stance": 0.07, "zanshin": 0.07, "step": 0.07,
}
const PART_TITLES := {
	"path": "Траектория", "hasuji": "Лезвие (хасудзи)", "speed": "Скорость", "stop": "Остановка",
	"timing": "Тайминг", "stance": "Стойка в конце", "zanshin": "Дзансин", "step": "Шаг с ударом",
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
	"grip": "Проверьте хват.",
	"rushed": "Слишком торопливо: дайте замаху завершиться.",
	"dragging": "Слишком медленно и с паузами.",
	"bob": "Голова прыгает вверх-вниз.",
	"sword_moves": "Меч гуляет во время шага.",
	"distance": "Длина шага отличается от показанной.",
}


static func evaluate(t: Technique, ref: ReferenceTrack, frames: Array[ReferenceTrack.Frame], m: BodyMetrics, use_step := true) -> Dictionary:
	if frames.size() < 8:
		return {"score": 0.0, "parts": {}, "errors": [], "measures": {}, "strikes": []}
	if t.practice_mode() == "footwork":
		return _evaluate_footwork(t, ref, frames, m)
	var k := m.height / 1.75
	var parts := {}
	var errs: Array = []
	var measures := {}
	# --- траектория
	var ui := DTW.resample_indices(_mono(frames), SAMPLES)
	var ri := DTW.resample_indices(_mono(ref.frames), SAMPLES)
	var al := DTW.align(_features(frames, ui), _features(ref.frames, ri))
	var dev := float(al["mean"]) / k
	measures["path_cm"] = dev * 100.0
	parts["path"] = _q(dev, 0.07, 0.32)
	_err(errs, "path", "path", parts, "отклонение %.0f см" % (dev * 100.0))
	# --- удары
	var strikes: Array = []
	for s in t.strikes():
		strikes.append(_strike(s, ref, frames, al["pairs"], ui, ri, k))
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
	var pose := PoseCheck.compare(frames.back(), ref.frames.back(), m.height)
	parts["stance"] = clampf(float(pose["q"]) / 0.85, 0.0, 1.0)
	_err(errs, "stance", "stance", parts, str(pose["hint"]))
	var moved := _drift_after(frames, last["stop"], t.data.get("end_stance") == "strike")
	measures["drift_cm"] = moved * 100.0
	parts["zanshin"] = _q(moved / k, 0.10, 0.40)
	_err(errs, "zanshin", "zanshin", parts, "")
	# --- шаг
	if use_step:
		_score_step(ref, frames, strikes[0], parts, errs, measures, k)
	return _total(t, parts, errs, measures, strikes)


static func _q(value: float, good: float, bad: float) -> float:
	return clampf(1.0 - (value - good) / (bad - good), 0.0, 1.0)


static func _mono(frames: Array[ReferenceTrack.Frame]) -> PackedVector3Array:
	var out := PackedVector3Array()
	for f in frames:
		out.append(f.mono)
	return out


static func _features(frames: Array[ReferenceTrack.Frame], idx: PackedInt32Array) -> Array:
	var out := []
	for i in idx:
		out.append(PackedVector3Array([frames[i].mono, frames[i].front]))
	return out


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


## Один удар: где он у пользователя, пик, хасудзи, остановка.
static func _strike(s: Dictionary, ref: ReferenceTrack, frames: Array[ReferenceTrack.Frame], pairs: Array, ui: PackedInt32Array, ri: PackedInt32Array, k: float) -> Dictionary:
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
	var thrust := str(s.get("kind")) == "thrust"
	var peak_i := a
	for i in range(a, b + 1):
		if frames[i].speed > frames[peak_i].speed:
			peak_i = i
	var peak := frames[peak_i].speed
	var start := peak_i
	while start > 0 and frames[start].speed > peak * 0.2:
		start -= 1
	var stop := peak_i
	while stop < frames.size() - 1 and frames[stop].speed > maxf(peak * 0.2, 0.25):
		stop += 1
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
	# верхняя точка замаха сравнивается с эталонной
	var top := _windup_gap(frames[start], ref.frames[ra], k)
	return {
		"start": start, "peak_i": peak_i, "stop": stop, "ref_stop": rb, "thrust": thrust,
		"peak": peak, "want": float(s.get("speed", 7.0)),
		"hasuji": hasuji / w, "edge": edge / w, "off_axis": off_axis / w,
		"stop_time": fs.t - frames[peak_i].t,
		"height_gap": (fs.mono.y - rs.mono.y) / k,
		"center_gap": (absf(fs.rear.x) - absf(rs.rear.x)) / k,
		"windup": top,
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
	for s in strikes:
		var angle := float(s["off_axis"]) if s["thrust"] else float(s["hasuji"])
		var q := _q(angle, GOOD_HASUJI, 45.0)
		if not s["thrust"]:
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
		side_gap = maxf(side_gap, float(s["center_gap"]))
	for key in acc:
		parts[key] = acc[key]
	out["hasuji_deg"] = deg
	out["peak_speed"] = peak
	out["stop_time"] = stop_time
	out["height_gap_cm"] = gap * 100.0
	var thrust: bool = strikes[0]["thrust"]
	if worst_edge < 0.0:
		_err(errs, "back_edge", "hasuji", parts, "")
	else:
		_err(errs, "axis" if thrust else "flat", "hasuji", parts, "%.0f°, хорошо до %.0f°" % [deg, GOOD_HASUJI])
	_err(errs, "slow", "speed", parts, "%.1f м/с, цель %.0f м/с" % [peak, float(strikes[0]["want"])])
	if not thrust:
		if absf(gap) > 0.16:
			_err(errs, "stop_high" if gap > 0.0 else "stop_low", "stop", parts, "на %.0f см" % absf(gap * 100.0), _q(absf(gap), 0.10, 0.45))
		if windup > 1.0:
			errs.append({"code": "windup", "part": "path", "loss": 0.06 * minf(windup, 2.5), "detail": ""})
		if side_gap > 0.08:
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

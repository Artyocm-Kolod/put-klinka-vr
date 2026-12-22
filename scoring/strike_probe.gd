class_name StrikeProbe
extends RefCounted
## Следит за одним ударом по цели партнёра: как близко подошла рабочая часть,
## с какой скоростью и как шло лезвие. Удар завершён, когда оружие остановилось
## у цели или начало уходить.

var kind := "strike"             # strike — рубящий, thrust — укол
var part := ""                   # butt — бьём пяткой древка
var ids: Array = []              # зоны-цели
var reach := 0.24                # м, дальше удар «не дошёл»
var nearest := INF
var peak := 0.0
var done := false
var done_at := 0.0

var _hasuji := 0.0
var _lead := 0.0
var _w := 0.0
var _axial := 0.0
var _peak_edge := 0.0            # скорость с учётом хода лезвия


func setup(beat: Dictionary) -> void:
	kind = str(beat["kind"])
	part = str(beat.get("part", ""))
	ids = PairForm.TARGETS[beat["target"]]
	reach = float(beat.get("reach", 0.24 if kind == "strike" else 0.22))


## prev, cur — позы оружия ученика, zones — тело партнёра, clock — время формы.
func feed(spec: WeaponSpec, prev: Transform3D, cur: Transform3D, zones: Array[Dictionary], dt: float, clock: float) -> void:
	if done or dt <= 0.0:
		return
	var a: Vector3
	var b: Vector3
	var local: Vector3
	if kind == "strike":
		a = spec.edge_point(spec.edge_u0)
		b = spec.edge_point(spec.edge_u1)
		local = spec.edge_point((spec.edge_u0 + spec.edge_u1) * 0.5)
	else:
		local = WeaponSpec.point_at(spec.butt_u) if part == "butt" else spec.tip_point()
		a = local
		b = local
	var v := (cur * local - prev * local) / dt
	var speed := v.length()
	if kind == "strike":
		var h := BladeMath.hasuji_angle_deg(v, cur.basis.x)
		var lead := BladeMath.edge_lead(v, -cur.basis.y, -cur.basis.z)
		# замах идёт обухом вперёд — в оценку берём только ход лезвием
		if lead > 0.2 and speed > 1.0:
			_hasuji += h * speed * dt
			_lead += lead * speed * dt
			_w += speed * dt
			peak = maxf(peak, speed)
	else:
		peak = maxf(peak, speed)
	var goals := BodyZones.pick(zones, ids)
	var d := float(BodyZones.nearest(goals, cur * a, cur * b)["d"])
	nearest = minf(nearest, d)
	if nearest <= reach and peak > 0.8 and (speed < maxf(0.3 * peak, 0.35) or d > nearest + 0.05):
		done = true
		done_at = clock


func hasuji() -> float:
	return _hasuji / _w if _w > 0.0 else 90.0


## Оценка 0..1: {q, code, note}. need — нужная скорость, м/с.
func judge(need: float) -> Dictionary:
	if nearest > reach:
		return {"q": 0.0, "code": "distance", "note": "Удар не дошёл до цели %d см" % int(round(maxf(nearest, 0.0) * 100.0)) if nearest < 3.0 else "Удара не было"}
	var target := clampf(1.0 - (nearest - 0.15) / maxf(reach - 0.10, 0.05) * 0.6, 0.0, 1.0)
	var fast := clampf(inverse_lerp(need * 0.35, need * 0.8, peak), 0.0, 1.0)
	if kind != "strike":
		var qt := 0.65 * target + 0.35 * fast
		return {"q": qt, "code": "slow" if fast < 0.6 else "", "note": "Укол вялый: толкайте от бедра" if fast < 0.6 else ""}
	var edge := BladeMath.alignment_quality(hasuji(), 15.0, 45.0)
	var q := 0.4 * target + 0.35 * edge + 0.25 * fast
	if edge < 0.6:
		return {"q": q, "code": "flat", "note": "Лезвие развёрнуто на %.0f°" % hasuji()}
	if fast < 0.6:
		return {"q": q, "code": "slow", "note": "Медленно: %.1f м/с" % peak}
	if target < 0.75:
		return {"q": q, "code": "distance", "note": "Чуть не достали: шагните ближе"}
	return {"q": q, "code": "", "note": ""}

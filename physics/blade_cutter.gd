class_name BladeCutter
extends RefCounted
## Проход клинка через выпуклое тело. За кадр быстрый клинок пролетает
## больше толщины мата, поэтому путь между кадрами делится на мелкие шаги.
## Без сцены: на вход — позы оружия и тела, на выход — событие.

const STEP := 0.02               # м, шаг проверки по пути лезвия

var spec: WeaponSpec
var inside := false
var ignore := false              # клинок оказался внутри без удара (мат только что появился)

var _entry_pose := Transform3D()
var _entry_mid := Vector3.ZERO
var _entry_state: Dictionary = {}
var _hasuji := 0.0
var _n := 0
var _last_mid := Vector3.ZERO
var _last_pose := Transform3D()
var _peak := 0.0


func _init(s: WeaponSpec) -> void:
	spec = s


func reset() -> void:
	inside = false
	ignore = false


## Один кадр. prev/cur — позы оружия, body — поза тела.
## Возвращает {} или событие:
##   {type:"cut", plane (в осях тела), speed, hasuji, twist, motion (в мире), point}
##   {type:"stuck", pose, state, depth, point}
##   {type:"blocked", state, point} — клинок не должен войти, его держит физика.
func feed(solid: ConvexSolid, body: Transform3D, prev: Transform3D, cur: Transform3D, dt: float) -> Dictionary:
	var mid_u := (spec.edge_u0 + spec.edge_u1) * 0.5
	var travel := maxf((prev * spec.edge_point(mid_u)).distance_to(cur * spec.edge_point(mid_u)),
		(prev * spec.tip_point()).distance_to(cur * spec.tip_point()))
	var steps := clampi(int(ceilf(travel / STEP)), 1, 40)
	var inv := body.affine_inverse()
	for i in range(1, steps + 1):
		var pose := prev.interpolate_with(cur, float(i) / steps)
		var a := pose * spec.edge_point(spec.blade_u0 + 0.03)
		var b := pose * spec.tip_point()
		var span := solid.clip_segment(inv * a, inv * b)
		var hit := span.x < span.y
		if ignore:
			ignore = hit
			continue
		if not hit:
			if inside:
				inside = false
				return _finish(inv)
			continue
		var mid := a.lerp(b, (span.x + span.y) * 0.5)
		if not inside:
			var st := _state_at(mid, prev, cur, dt)
			if CutJudge.entry(spec, st) != "cut":
				return {"type": "blocked", "state": st, "point": mid}
			inside = true
			_entry_pose = pose
			_entry_mid = mid
			_entry_state = st
			_hasuji = float(st["hasuji_deg"])
			_n = 1
			_peak = float(st["speed"])
		else:
			var st := _state_at(mid, prev, cur, dt)
			_hasuji += float(st["hasuji_deg"])
			_n += 1
			_peak = maxf(_peak, float(st["speed"]))
			var depth := mid.distance_to(_entry_mid) / maxf(solid.radius * 2.0, 0.02)
			var p := CutJudge.power(spec, _entry_state)
			if (p < 1.0 and depth > p * 0.8) or float(st["speed"]) < 1.0:
				inside = false
				ignore = true
				return {"type": "stuck", "pose": pose, "state": _entry_state, "depth": minf(depth, 1.0), "point": mid}
		_last_mid = mid
		_last_pose = pose
	return {}


func _finish(inv: Transform3D) -> Dictionary:
	var axis := -(_entry_pose.basis.z + _last_pose.basis.z).normalized()
	var motion := _last_mid - _entry_mid
	if motion.length() < 0.004:
		return {}                  # задел краем — резать нечего
	var n := axis.cross(motion).normalized()
	var center := (_entry_mid + _last_mid) * 0.5
	var ln := (inv.basis * n).normalized()
	return {
		"type": "cut", "plane": Plane(ln, inv * center), "speed": _peak, "hasuji": _hasuji / _n,
		"twist": rad_to_deg(_entry_pose.basis.x.angle_to(_last_pose.basis.x)),
		"motion": motion.normalized(), "point": center,
	}


## Метрики лезвия в точке касания, а не в середине клинка: у глефы и у
## катаны скорость сильно зависит от того, какой частью попали.
func _state_at(point: Vector3, prev: Transform3D, cur: Transform3D, dt: float) -> Dictionary:
	var local := cur.affine_inverse() * point
	var v := (point - prev * local) / maxf(dt, 1e-4)
	var u := clampf(-local.z, spec.blade_u0, spec.tip_u)
	var axis := -cur.basis.z.normalized()
	# скольжение вдоль клинка на положение лезвия не влияет
	var across := v - axis * v.dot(axis)
	return {
		"speed": across.length(),
		"hasuji_deg": BladeMath.hasuji_angle_deg(across, cur.basis.x),
		"edge_lead": BladeMath.edge_lead(v, cur.basis * spec.edge_dir(u), axis),
	}

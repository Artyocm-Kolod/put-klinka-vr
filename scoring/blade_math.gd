class_name BladeMath
extends RefCounted
## Геометрия клинка для оценки удара: хасудзи (положение лезвия), какая часть
## клинка ведёт, скорость рабочей части. Без сцены — покрыто тестами.


## Угол (в градусах) между скоростью рабочей части и плоскостью клинка.
## flat_normal — нормаль к плоскости клинка (локальная X оружия в мировых осях).
## 0° — лезвие идёт точно по траектории (чистый хасудзи), 90° — удар плашмя.
static func hasuji_angle_deg(velocity: Vector3, flat_normal: Vector3) -> float:
	var speed := velocity.length()
	if speed < 1e-4:
		return 0.0
	var n := flat_normal.normalized()
	var s := clampf(absf(velocity.dot(n)) / speed, 0.0, 1.0)
	return rad_to_deg(asin(s))


## Насколько скорость направлена в сторону лезвия (1 — лезвием вперёд,
## -1 — обухом вперёд, 0 — вдоль оси или плашмя).
static func edge_lead(velocity: Vector3, edge_dir: Vector3, axis_dir: Vector3) -> float:
	var v := velocity - axis_dir.normalized() * velocity.dot(axis_dir.normalized())
	var l := v.length()
	if l < 1e-4:
		return 0.0
	return clampf(v.dot(edge_dir.normalized()) / l, -1.0, 1.0)


## Качество положения лезвия 0..1: 1 при угле <= good_deg, 0 при угле >= bad_deg.
static func alignment_quality(angle_deg: float, good_deg := 15.0, bad_deg := 45.0) -> float:
	return clampf(1.0 - (angle_deg - good_deg) / (bad_deg - good_deg), 0.0, 1.0)


## Мгновенные метрики рабочей части клинка оружия в мировых осях.
## basis — ориентация оружия, lin_vel/ang_vel — скорости тела, com_w — центр масс.
static func monouchi_state(spec: WeaponSpec, xform: Transform3D, lin_vel: Vector3, ang_vel: Vector3) -> Dictionary:
	var u := (spec.edge_u0 + spec.edge_u1) * 0.5
	var p_local := spec.edge_point(u)
	var p := xform * p_local
	var com_w := xform * spec.com_local()
	var v := lin_vel + ang_vel.cross(p - com_w)
	var flat_n := xform.basis.x.normalized()
	var edge_w := (xform.basis * spec.edge_dir(u)).normalized()
	var axis_w := (-xform.basis.z).normalized()
	var angle := hasuji_angle_deg(v, flat_n)
	return {
		"point": p,
		"velocity": v,
		"speed": v.length(),
		"hasuji_deg": angle,
		"edge_lead": edge_lead(v, edge_w, axis_w),
		"quality": alignment_quality(angle) * clampf(edge_lead(v, edge_w, axis_w) * 2.0, 0.0, 1.0),
	}

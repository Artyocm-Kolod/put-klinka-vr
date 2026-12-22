class_name HitDetector
extends RefCounted
## Ищет касания тела оружием между двумя кадрами: движение дробится на мелкие
## шаги, поэтому быстрый удар не проскакивает насквозь. Без сцены.

const STEP := 0.035              # м, шаг проверки по острию
const MAX_STEPS := 14

var spec: WeaponSpec
var _recent: Array[Dictionary] = []   # ход рабочей части за последние MEMORY секунд

const MEMORY := 0.14             # с: удар с остановкой у цели судят по его скорости, а не по остановке


func _init(s: WeaponSpec) -> void:
	spec = s


func reset() -> void:
	_recent.clear()


## Отрезки оружия, которые могут ударить: [часть, от u, до u].
func _parts() -> Array:
	var out := [["edge", spec.edge_u0, spec.edge_u1], ["tip", spec.edge_u1, spec.tip_u], ["base", spec.blade_u0, spec.edge_u0]]
	if spec.kind == "glaive":
		out.append(["shaft", spec.butt_u + 0.12, spec.blade_u0])
		out.append(["butt", spec.butt_u, spec.butt_u + 0.12])
	return out


## prev, cur — позы оружия, zones — тело сейчас. Все касания за кадр, по одному
## на пару «часть — зона»; какое засчитать, решает судья. К каждому приложен самый быстрый миг удара.
func touches(prev: Transform3D, cur: Transform3D, zones: Array[Dictionary], dt: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if dt <= 0.0:
		return out
	_remember(prev, cur, dt)
	var travel := (cur * spec.tip_point()).distance_to(prev * spec.tip_point())
	var n := clampi(int(ceil(travel / STEP)), 1, MAX_STEPS)
	var seen := {}
	for i in range(1, n + 1):
		var x := prev.interpolate_with(cur, float(i) / n)
		for p in _parts():
			var a := x * spec.blade_center(p[1]) if p[1] >= 0.0 else x * WeaponSpec.point_at(p[1])
			var b := x * spec.blade_center(p[2]) if p[2] >= 0.0 else x * WeaponSpec.point_at(p[2])
			for z in zones:
				var key := "%s/%s" % [p[0], z["id"]]
				if seen.has(key):
					continue
				var c := Geometry3D.get_closest_points_between_segments(a, b, z["a"], z["b"])
				if c[0].distance_to(c[1]) > float(z["r"]):
					continue
				seen[key] = true
				var best := {"zone": z["id"], "title": z["title"], "part": p[0], "point": c[0]}
				_measure(best, x, prev, cur, dt)
				out.append(best)
	return out


func _remember(prev: Transform3D, cur: Transform3D, dt: float) -> void:
	for r in _recent:
		r["age"] = float(r["age"]) + dt
	while not _recent.is_empty() and float(_recent[0]["age"]) > MEMORY:
		_recent.remove_at(0)
	_recent.append({"age": 0.0, "prev": prev, "cur": cur, "dt": dt})


## Скорость и ход лезвия в точке касания — по самому быстрому из последних кадров.
func _measure(hit: Dictionary, x: Transform3D, prev: Transform3D, cur: Transform3D, dt: float) -> void:
	var local := x.affine_inverse() * (hit["point"] as Vector3)
	var v := (cur * local - prev * local) / dt
	var from := cur
	for r in _recent:
		var u: Vector3 = ((r["cur"] as Transform3D) * local - (r["prev"] as Transform3D) * local) / float(r["dt"])
		if u.length() > v.length():
			v = u
			from = r["cur"]
	hit["u"] = -local.z
	hit["velocity"] = v
	hit["speed"] = v.length()
	hit["hasuji"] = BladeMath.hasuji_angle_deg(v, from.basis.x)
	hit["edge_lead"] = BladeMath.edge_lead(v, -from.basis.y, -from.basis.z)
	hit["axial"] = v.dot(-from.basis.z.normalized())

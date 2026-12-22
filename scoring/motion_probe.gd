class_name MotionProbe
extends RefCounted
## Следит за одним движением в форме иай: удар, укол, удар рукоятью, тибури.
## Движение закончено, когда оно набрало скорость и остановилось.

var kind := "cut"
var peak := 0.0
var seen := false                # было настоящее движение
var stopped := false

var _hasuji := 0.0
var _w := 0.0


func _init(k: String) -> void:
	kind = k


## need — ожидаемая скорость, м/с.
func feed(spec: WeaponSpec, prev: Transform3D, cur: Transform3D, dt: float, need: float) -> void:
	var u := (spec.edge_u0 + spec.edge_u1) * 0.5
	var p := spec.edge_point(u)
	match kind:
		"thrust":
			p = spec.tip_point()
		"tsuka":
			p = WeaponSpec.point_at(spec.butt_u)
	var v := (cur * p - prev * p) / dt
	var speed := v.length()
	var useful := speed
	match kind:
		"thrust":
			useful = v.dot(-cur.basis.z)
		"tsuka":
			useful = v.dot(cur.basis.z)
		"cut":
			if BladeMath.edge_lead(v, -cur.basis.y, -cur.basis.z) < 0.2:
				useful = 0.0
			elif speed > 1.0:
				var h := BladeMath.hasuji_angle_deg(v, cur.basis.x)
				_hasuji += h * speed * dt
				_w += speed * dt
	peak = maxf(peak, useful)
	seen = seen or peak > need * 0.3
	stopped = seen and speed < maxf(peak * 0.3, 0.35)


func hasuji() -> float:
	return _hasuji / _w if _w > 0.0 else 90.0

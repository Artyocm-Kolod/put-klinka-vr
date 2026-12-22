class_name BodyZones
extends RefCounted
## Зоны поражения человека: капсулы по голове и рукам. Одинаково считаются
## для противника (по его позе) и для ученика (по шлему и контроллерам).
## Зона: {id, title, a, b, r} — отрезок и радиус, метры, мировые оси.

const TITLES := {
	"men": "голова (мэн)", "tsuki": "горло (цуки)", "kote_r": "правое запястье (котэ)",
	"kote_l": "левое запястье (котэ)", "arm": "рука", "do": "корпус (до)", "leg": "нога",
}


static func _zone(id: String, a: Vector3, b: Vector3, r: float) -> Dictionary:
	return {"id": id, "title": TITLES[id], "a": a, "b": b, "r": r}


## head — глаза, hands — [левая, правая] кисть (точки хвата), forward — куда
## обращена грудь (ноль — по голове).
static func build(head: Transform3D, hands: Array, m: BodyMetrics, forward := Vector3.ZERO, floor_y := 0.0) -> Array[Dictionary]:
	var s := m.scale()
	var frame := m.body_frame(head, forward)
	var c := frame.origin
	var out: Array[Dictionary] = []
	var skull := head.origin + head.basis * (Vector3(0, 0.02, 0.06) * s)
	out.append(_zone("men", skull + Vector3.UP * 0.03 * s, skull - Vector3.UP * 0.03 * s, 0.105 * s))
	var neck := m.neck_from_head(head)
	out.append(_zone("tsuki", c + Vector3.UP * 0.045 * s, neck, 0.05 * s))
	for side in [HandState.LEFT, HandState.RIGHT]:
		var wrist: Vector3 = hands[side]
		var sh := m.shoulder(frame, side)
		wrist = IK.clamp_reach(sh, wrist, m.upper_arm_length() + m.forearm_length())
		var el := m.elbow(frame, side, wrist)
		out.append(_zone("kote_l" if side == HandState.LEFT else "kote_r", wrist, wrist.lerp(el, 0.55), 0.05 * s))
		out.append(_zone("arm", wrist.lerp(el, 0.75), el, 0.045 * s))
		out.append(_zone("arm", el, sh, 0.05 * s))
	var hip_y := maxf(c.y - (m.shoulder_height() - m.hip_height()), floor_y + 0.2)
	out.append(_zone("do", Vector3(c.x, hip_y + 0.10 * s, c.z), c - Vector3.UP * 0.06 * s, 0.15 * s))
	for k: float in [-1.0, 1.0]:
		var hip: Vector3 = Vector3(c.x, hip_y, c.z) + frame.basis.x * 0.09 * s * k
		out.append(_zone("leg", hip, Vector3(hip.x, floor_y + 0.1, hip.z), 0.08 * s))
	return out


## Расстояние от отрезка p–q до поверхности зоны (меньше нуля — внутри).
static func distance(zone: Dictionary, p: Vector3, q: Vector3) -> float:
	var c := Geometry3D.get_closest_points_between_segments(p, q, zone["a"], zone["b"])
	return c[0].distance_to(c[1]) - float(zone["r"])


static func pick(zones: Array[Dictionary], ids: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for z in zones:
		if ids.has(z["id"]):
			out.append(z)
	return out


## Ближайшее расстояние от отрезка до любой из зон.
static func nearest(zones: Array[Dictionary], p: Vector3, q: Vector3) -> Dictionary:
	var best := {"d": INF, "zone": {}}
	for z in zones:
		var d := distance(z, p, q)
		if d < float(best["d"]):
			best = {"d": d, "zone": z}
	return best

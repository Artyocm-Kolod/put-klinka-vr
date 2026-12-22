class_name GlaiveSolver
extends GripSolver
## Хват глефы в любой точке.
##
## * Каждая рука берёт древко там, где касается: по всей длине, у пятки,
##   у самого клинка. Заранее заданных точек хвата нет.
## * Древко проходит через кулак: ось оружия совмещается с «трубкой» пальцев
##   (ось -Z позы хвата), клинок может смотреть в сторону большого пальца или
##   мизинца — это запоминается при взятии (знак s), как и поворот лезвия
##   относительно кисти (roll).
## * Одна рука: держит в любой точке. Древко всегда в кулаке; вес чувствуется
##   только как лёгкое запаздывание поворота, тем заметнее, чем дальше хват от
##   центра масс (heft). Перелёта и раскачки у такого запаздывания нет.
## * Две руки: ось древка проходит через обе руки, расстояние любое.
## * Скольжение: grip + курок ослабляют хват — древко скользит через ладонь,
##   место хвата u обновляется по фактическому положению. Отпустил курок —
##   хват снова жёсткий.
## * Перехват: отпустить одну руку и взять в другом месте, пока держит вторая.

const HEFT_TAU_MAX := 0.045      # с, хват у самой пятки
const HEFT_LEVER := 1.2          # м, рычаг для наибольшего запаздывания

var left_handed := false
var _prev_edge := Vector3.ZERO
var _heft_basis := Basis()
var _has_heft := false
## Признак свободного скольжения вдоль оси (передаётся оружию)
var axial_free := false


func _init() -> void:
	hand_force = 230.0
	wrist_torque = 9.0


func reset() -> void:
	super.reset()
	_has_heft = false
	_prev_edge = Vector3.ZERO


## Инерция одноручного хвата: ориентация догоняет кисть с задержкой tau.
func heft(spec: WeaponSpec, raw: Transform3D, pivot: Vector3, u: float, dt: float) -> Transform3D:
	var tau := HEFT_TAU_MAX * clampf(absf(u - spec.com_u) / HEFT_LEVER, 0.0, 1.0)
	if not _has_heft or tau < 1e-3:
		_heft_basis = raw.basis
		_has_heft = true
		return raw
	var q0 := _heft_basis.orthonormalized().get_rotation_quaternion()
	var q1 := raw.basis.orthonormalized().get_rotation_quaternion()
	_heft_basis = Basis(q0.slerp(q1, 1.0 - exp(-dt / tau)))
	return Transform3D(_heft_basis, pivot - _heft_basis * (raw.affine_inverse() * pivot))


static func is_loose(hand: HandState) -> bool:
	return hand.grip_down and hand.trigger_down


## Вычисляет данные хвата из текущей позы руки относительно оружия.
static func relative_attach(spec: WeaponSpec, weapon_xform: Transform3D, hand_xform: Transform3D) -> Dictionary:
	var local := weapon_xform.affine_inverse() * hand_xform
	var u := clampf(-local.origin.z, spec.butt_u + 0.02, spec.tip_u - 0.02)
	# ось кисти (-Z) в осях оружия; ось оружия к острию — (0, 0, -1)
	var tube := -local.basis.z
	var s := 1.0 if tube.z <= 0.0 else -1.0
	# направление лезвия в осях кисти
	var w_in_hand := local.basis.inverse()
	var e_h := w_in_hand * Vector3(0.0, -1.0, 0.0)
	var roll := atan2(e_h.x, -e_h.y)
	return {"u": u, "s": s, "roll": roll}


func make_attach(spec: WeaponSpec, weapon_xform: Transform3D, hand: HandState, _occupied: Array) -> Dictionary:
	return relative_attach(spec, weapon_xform, hand.xform)


## Ось и лезвие оружия, которые задаёт одна рука.
static func hand_axis_edge(hx: Transform3D, attach: Dictionary) -> Array:
	var s := float(attach.get("s", 1.0))
	var roll := float(attach.get("roll", 0.0))
	var b := hx.basis.orthonormalized()
	var axis := (-b.z) * s
	var edge := b * Vector3(sin(roll), -cos(roll), 0.0)
	return [axis.normalized(), edge]


static func basis_from(axis: Vector3, edge: Vector3, fallback_edge: Vector3) -> Basis:
	var e := edge.slide(axis)
	if e.length() < 0.15:
		e = fallback_edge.slide(axis)
	if e.length() < 1e-4:
		e = Vector3.UP.slide(axis)
		if e.length() < 1e-4:
			e = Vector3.RIGHT.slide(axis)
	e = e.normalized()
	var z := -axis.normalized()
	var y := -e
	var x := y.cross(z).normalized()
	y = z.cross(x).normalized()
	return Basis(x, y, z)


## Поза оружия по одной руке.
static func one_hand_pose(hx: Transform3D, attach: Dictionary, fallback_edge := Vector3.ZERO) -> Transform3D:
	var ae := hand_axis_edge(hx, attach)
	var basis := basis_from(ae[0], ae[1], fallback_edge)
	var origin := hx.origin - (-basis.z) * float(attach["u"])
	return Transform3D(basis, origin)


## Поза оружия по двум рукам. loose_a/loose_b — ослаблен ли хват.
## current — текущая поза оружия (для свободного скольжения обеих рук).
static func two_hand_pose(ha: Transform3D, att_a: Dictionary, loose_a: bool,
		hb: Transform3D, att_b: Dictionary, loose_b: bool, current: Transform3D,
		fallback_edge := Vector3.ZERO) -> Transform3D:
	var ua := float(att_a["u"])
	var ub := float(att_b["u"])
	var front_x := ha if ua >= ub else hb
	var back_x := hb if ua >= ub else ha
	var axis := front_x.origin - back_x.origin
	if axis.length() < 0.04 or absf(ua - ub) < 0.03:
		# руки рядом — ось берём с жёсткой руки
		var lead_x := hb if (loose_a and not loose_b) else ha
		var lead_att := att_b if (loose_a and not loose_b) else att_a
		return one_hand_pose(lead_x, lead_att, fallback_edge)
	axis = axis.normalized()
	var ea: Vector3 = hand_axis_edge(ha, att_a)[1]
	var eb: Vector3 = hand_axis_edge(hb, att_b)[1]
	var edge := Vector3.ZERO
	if not loose_a:
		edge += ea.slide(axis)
	if not loose_b:
		edge += eb.slide(axis)
	if edge.length() < 0.1:
		edge = (-current.basis.y).slide(axis)
	var basis := basis_from(axis, edge, fallback_edge)
	var ax := -basis.z
	var origin := Vector3.ZERO
	if not loose_a and not loose_b:
		origin = ((ha.origin - ax * ua) + (hb.origin - ax * ub)) * 0.5
	elif not loose_a:
		origin = ha.origin - ax * ua
	elif not loose_b:
		origin = hb.origin - ax * ub
	else:
		# обе руки ослаблены: вдоль оси — где оружие сейчас, поперёк — по рукам
		var mid := (ha.origin + hb.origin) * 0.5
		var cur_u := -(current.affine_inverse() * mid).z
		origin = mid - ax * cur_u
	return Transform3D(basis, origin)


func solve(spec: WeaponSpec, current: Transform3D, holders: Dictionary, hands: Dictionary, dt: float) -> Dictionary:
	var sides := holders.keys()
	if sides.is_empty():
		return {}
	# ослабленные руки скользят: место хвата следует за фактическим положением
	for s in sides:
		var h: HandState = hands[s]
		if is_loose(h):
			var rel := relative_attach(spec, current, h.xform)
			holders[s]["u"] = rel["u"]
			holders[s]["roll"] = rel["roll"]
			holders[s]["s"] = rel["s"]
	var raw: Transform3D
	var pivot: Vector3
	var key := ""
	var count := sides.size()
	var separation := 0.0
	var loose_count := 0
	for s in sides:
		if is_loose(hands[s]):
			loose_count += 1
	if count >= 2:
		var a: int = sides[0]
		var b: int = sides[1]
		var ha: Transform3D = hands[a].xform
		var hb: Transform3D = hands[b].xform
		var la := is_loose(hands[a])
		var lb := is_loose(hands[b])
		raw = two_hand_pose(ha, holders[a], la, hb, holders[b], lb, current, _prev_edge)
		pivot = (ha.origin + hb.origin) * 0.5
		if la != lb:
			pivot = hb.origin if la else ha.origin
		separation = absf(float(holders[a]["u"]) - float(holders[b]["u"]))
		axial_free = loose_count == 2
		_has_heft = false
		key = "2:%s%s" % [la, lb]
	else:
		var s: int = sides[0]
		var hx: Transform3D = hands[s].xform
		pivot = hx.origin
		raw = heft(spec, one_hand_pose(hx, holders[s], _prev_edge), pivot, float(holders[s]["u"]), dt)
		axial_free = loose_count == 1
		key = "1:%d" % s
	var target := settle(raw, pivot, key, dt)
	_prev_edge = -target.basis.y
	var vel := finite_velocities(target, dt)
	var g := gains_for(count, separation)
	if loose_count > 0:
		g.max_torque *= lerpf(1.0, 0.35, float(loose_count) / count)
	return {
		"xform": target,
		"lin_vel": vel[0],
		"ang_vel": vel[1],
		"gains": g,
		"axial_free": axial_free,
		"teleported": teleported,
	}

class_name KatanaSolver
extends GripSolver
## Хват катаны: «одна рука» или «две руки» (настройка), правша/левша.
## Руки занимают фиксированные места на рукояти: у цубы и у касиры.

var two_hand_mode := true
var left_handed := false
var pitch := 0.0                 # поправка наклона хвата, рад

var _smoothed := Basis()
var _has_smoothed := false
var _prev_edge := Vector3.ZERO
var _blend := 0.0                # плавный переход между одной и двумя руками


func _init() -> void:
	hand_force = 260.0
	wrist_torque = 16.0


func make_attach(spec: WeaponSpec, weapon_xform: Transform3D, hand: HandState, occupied: Array) -> Dictionary:
	var local := weapon_xform.affine_inverse() * hand.xform.origin
	var touch_u := -local.z
	var u := spec.grip_u_for(touch_u, occupied)
	# первая рука всегда встаёт к цубе, если место свободно
	if occupied.is_empty() and spec.grip_slots.size() > 0:
		u = spec.grip_slots[0]
	return {"u": u}


func solve(spec: WeaponSpec, current: Transform3D, holders: Dictionary, hands: Dictionary, dt: float) -> Dictionary:
	var sides := holders.keys()
	if sides.is_empty():
		return {}
	var front_side := KatanaGrip.front_side(left_handed)
	var target: Transform3D
	var hand_point: Vector3
	var count := sides.size()
	var separation := 0.0
	if count >= 2 and two_hand_mode:
		# передняя рука — та, что ближе к цубе (больший u)
		var a: int = sides[0]
		var b: int = sides[1]
		var fa := float(holders[a]["u"])
		var fb := float(holders[b]["u"])
		var f_side := a if fa >= fb else b
		var b_side := b if f_side == a else a
		if is_equal_approx(fa, fb):
			f_side = front_side
			b_side = HandState.LEFT if front_side == HandState.RIGHT else HandState.RIGHT
		var fh: HandState = hands[f_side]
		var bh: HandState = hands[b_side]
		var fx := predicted(fh)
		var bx := predicted(bh)
		var raw := KatanaGrip.two_hand(fx, bx, float(holders[f_side]["u"]), pitch, _prev_edge)
		_prev_edge = -raw.basis.y
		_blend = minf(_blend + dt / 0.15, 1.0)
		var single := KatanaGrip.one_hand(fx, float(holders[f_side]["u"]), pitch)
		var basis := Basis(single.basis.get_rotation_quaternion().slerp(raw.basis.get_rotation_quaternion(), _blend))
		var origin := fx.origin - (-basis.z) * float(holders[f_side]["u"])
		target = Transform3D(basis, origin)
		hand_point = (fx.origin + bx.origin) * 0.5
		separation = fx.origin.distance_to(bx.origin)
		var speed := (fh.ang_vel.length() + bh.ang_vel.length()) * 0.5
		if not _has_smoothed:
			_smoothed = target.basis
			_has_smoothed = true
		_smoothed = KatanaGrip.smooth_basis(_smoothed, target.basis, dt, speed)
		target = Transform3D(_smoothed, fx.origin - (-_smoothed.z) * float(holders[f_side]["u"]))
	else:
		# одна рука: ведёт передняя из держащих (или единственная)
		var s: int = sides[0]
		if count >= 2:
			s = front_side if holders.has(front_side) else sides[0]
		var h: HandState = hands[s]
		var hx := predicted(h)
		target = KatanaGrip.one_hand(hx, float(holders[s]["u"]), pitch)
		hand_point = hx.origin
		_blend = maxf(_blend - dt / 0.15, 0.0)
		_smoothed = target.basis
		_has_smoothed = true
		_prev_edge = -target.basis.y
		count = 1
	var vel := finite_velocities(target, dt)
	return {
		"xform": target,
		"lin_vel": vel[0],
		"ang_vel": vel[1],
		"hand_point": hand_point,
		"gains": gains_for(count, separation),
	}

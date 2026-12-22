class_name KatanaSolver
extends GripSolver
## Хват катаны: «одна рука» или «две руки» (настройка), правша/левша.
## Руки занимают фиксированные места на рукояти: у цубы и у касиры.
## Одной рукой меч жёстко закреплён в кисти — ни веса, ни запаздывания.

var two_hand_mode := true
var left_handed := false
var pitch := 0.0                 # поправка наклона хвата, рад

var _smoothed := Basis()
var _last_raw := Basis()
var _has_smoothed := false
var _prev_edge := Vector3.ZERO


func _init() -> void:
	hand_force = 260.0
	wrist_torque = 16.0


func reset() -> void:
	super.reset()
	_has_smoothed = false
	_prev_edge = Vector3.ZERO


func make_attach(spec: WeaponSpec, weapon_xform: Transform3D, hand: HandState, occupied: Array) -> Dictionary:
	var local := weapon_xform.affine_inverse() * hand.xform.origin
	var touch_u := -local.z
	if spec.grip_slots.size() < 2 or not two_hand_mode:
		# одна рука ведёт меч — её место всегда у цубы
		return {"u": spec.grip_slots[0] if occupied.is_empty() and spec.grip_slots.size() > 0 else spec.grip_u_for(touch_u, occupied)}
	var tsuba := spec.grip_slots[0]
	var kashira := spec.grip_slots[1]
	if occupied.is_empty():
		# ведущая рука — у цубы; вторая остаётся там, где взялась
		var front := hand.side == KatanaGrip.front_side(left_handed)
		return {"u": tsuba if front else spec.grip_u_for(touch_u, [])}
	# Вторая рука: кто ближе к острию, тот у цубы. Иначе меч перевернулся бы
	# остриём к игроку, когда первой взялась нижняя рука.
	if touch_u >= float(occupied[0]):
		return {"u": tsuba, "other_u": kashira}
	return {"u": kashira, "other_u": tsuba}


func solve(spec: WeaponSpec, _current: Transform3D, holders: Dictionary, hands: Dictionary, dt: float) -> Dictionary:
	var sides := holders.keys()
	if sides.is_empty():
		return {}
	var front_side := KatanaGrip.front_side(left_handed)
	var raw: Transform3D
	var pivot: Vector3
	var key := ""
	var count := sides.size()
	var separation := 0.0
	if count >= 2 and two_hand_mode:
		# передняя рука — та, что ближе к цубе (больший u)
		var a: int = sides[0]
		var b: int = sides[1]
		var fa := float(holders[a]["u"])
		var fb := float(holders[b]["u"])
		var f_side := a if fa >= fb else b
		if is_equal_approx(fa, fb):
			f_side = front_side
		var b_side := HandState.LEFT if f_side == HandState.RIGHT else HandState.RIGHT
		var fx: Transform3D = hands[f_side].xform
		var bx: Transform3D = hands[b_side].xform
		var u := float(holders[f_side]["u"])
		raw = KatanaGrip.two_hand(fx, bx, u, pitch, _prev_edge)
		# две точки рядом усиливают дрожь трекинга на острие — в покое гасим её
		if _has_smoothed:
			var speed := HandFollow.rotation_error(_last_raw, raw.basis).length() / maxf(dt, 1e-4)
			_smoothed = KatanaGrip.smooth_basis(_smoothed, raw.basis, dt, speed)
		else:
			_smoothed = raw.basis
			_has_smoothed = true
		_last_raw = raw.basis
		raw = Transform3D(_smoothed, fx.origin + _smoothed.z * u)
		pivot = fx.origin
		separation = fx.origin.distance_to(bx.origin)
		key = "2:%d" % f_side
	else:
		# одна рука: ведёт передняя из держащих (или единственная)
		var s: int = sides[0]
		if count >= 2:
			s = front_side if holders.has(front_side) else sides[0]
		var hx: Transform3D = hands[s].xform
		raw = KatanaGrip.one_hand(hx, float(holders[s]["u"]), pitch)
		pivot = hx.origin
		_has_smoothed = false
		count = 1
		key = "1:%d" % s
	var target := settle(raw, pivot, key, dt)
	_prev_edge = -target.basis.y
	var vel := finite_velocities(target, dt)
	return {
		"xform": target,
		"lin_vel": vel[0],
		"ang_vel": vel[1],
		"gains": gains_for(count, separation),
		"teleported": teleported,
	}

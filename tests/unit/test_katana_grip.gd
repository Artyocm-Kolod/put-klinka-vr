extends GutTest
## Хват катаны: одна рука, две руки, левша, сглаживание.

const DT := 1.0 / 90.0


func _hand(side: int, xf: Transform3D) -> HandState:
	var h := HandState.new(side)
	h.xform = xf
	h.aim = xf
	h.tracked = true
	return h


func test_one_hand_basis_equals_controller() -> void:
	var hand := Transform3D(Basis.from_euler(Vector3(0.4, -0.7, 0.2)), Vector3(0.2, 1.1, -0.4))
	var w := KatanaGrip.one_hand(hand, -0.055, 0.0)
	assert_true(w.basis.is_equal_approx(hand.basis.orthonormalized()))
	# точка хвата на оси оружия совпадает с рукой
	assert_true((w * WeaponSpec.point_at(-0.055)).is_equal_approx(hand.origin))


func test_pitch_offset_tilts_blade() -> void:
	var hand := Transform3D(Basis(), Vector3(0, 1, 0))
	var w := KatanaGrip.one_hand(hand, -0.05, deg_to_rad(20.0))
	var axis := -w.basis.z
	assert_almost_eq(rad_to_deg(axis.angle_to(Vector3.FORWARD)), 20.0, 0.01)


func test_two_hand_axis_through_both_hands() -> void:
	var front := TestBot.grip_pose(Vector3(0.05, 1.15, -0.45), Vector3(0.1, 0.5, -1), Vector3(0, -1, 0))
	var back := TestBot.grip_pose(Vector3(0.0, 1.05, -0.30), Vector3(0.1, 0.5, -1), Vector3(0, -1, 0))
	var w := KatanaGrip.two_hand(front, back, -0.055, 0.0)
	var axis := -w.basis.z
	var expected := (front.origin - back.origin).normalized()
	assert_lt(rad_to_deg(axis.angle_to(expected)), 0.01)
	assert_true((w * WeaponSpec.point_at(-0.055)).is_equal_approx(front.origin), "передняя рука у цубы")
	# лезвие смотрит в сторону костяшек передней руки
	var edge := -w.basis.y
	assert_gt(edge.dot(-front.basis.y), 0.95)


func test_two_hand_wrist_roll_follows_front_hand() -> void:
	var axis := Vector3(0, 0.3, -1).normalized()
	var back := TestBot.grip_pose(Vector3(0, 1.0, -0.3), axis, Vector3(0, -1, 0))
	# правая кисть повёрнута: лезвие вправо
	var front := TestBot.grip_pose(Vector3(0, 1.0, -0.3) + axis * 0.16, axis, Vector3(1, 0, 0))
	var w := KatanaGrip.two_hand(front, back, -0.055, 0.0)
	assert_gt((-w.basis.y).dot(Vector3.RIGHT), 0.95)


func test_front_side_mirrors_for_left_handed() -> void:
	assert_eq(KatanaGrip.front_side(false), HandState.RIGHT)
	assert_eq(KatanaGrip.front_side(true), HandState.LEFT)


func test_solver_two_hands_and_left_handed() -> void:
	var spec := WeaponSpec.make("katana")
	var axis := Vector3(0, 0.6, -1).normalized()
	var back_x := TestBot.grip_pose(Vector3(0, 1.0, -0.3), axis, Vector3(0, -1, 0))
	var front_x := TestBot.grip_pose(back_x.origin + axis * 0.16, axis, Vector3(0, -1, 0))
	for left_handed in [false, true]:
		var solver := KatanaSolver.new()
		solver.left_handed = left_handed
		var front_side := KatanaGrip.front_side(left_handed)
		var back_side := HandState.LEFT if front_side == HandState.RIGHT else HandState.RIGHT
		var hands := {front_side: _hand(front_side, front_x), back_side: _hand(back_side, back_x)}
		var holders := {front_side: {"u": spec.grip_slots[0]}, back_side: {"u": spec.grip_slots[1]}}
		var res := {}
		for i in range(40):
			res = solver.solve(spec, Transform3D(), holders, hands, DT)
		var xf: Transform3D = res["xform"]
		assert_lt(rad_to_deg((-xf.basis.z).angle_to(axis)), 0.5, "ось через обе руки (левша=%s)" % left_handed)
		assert_lt((xf * WeaponSpec.point_at(spec.grip_slots[0])).distance_to(front_x.origin), 0.002)
		var g: HandFollow.Gains = res["gains"]
		assert_gt(g.max_torque, solver.wrist_torque * 2.0, "двумя руками держать сильнее")


func test_solver_one_hand_mode_ignores_second_hand() -> void:
	var spec := WeaponSpec.make("katana")
	var solver := KatanaSolver.new()
	solver.two_hand_mode = false
	var right_x := Transform3D(Basis.from_euler(Vector3(0.5, 0.1, 0)), Vector3(0.2, 1.0, -0.4))
	var left_x := Transform3D(Basis(), Vector3(-0.3, 0.9, -0.1))
	var hands := {HandState.RIGHT: _hand(HandState.RIGHT, right_x), HandState.LEFT: _hand(HandState.LEFT, left_x)}
	var holders := {HandState.RIGHT: {"u": -0.055}, HandState.LEFT: {"u": -0.215}}
	var res := solver.solve(spec, Transform3D(), holders, hands, DT)
	var xf: Transform3D = res["xform"]
	assert_true(xf.basis.is_equal_approx(right_x.basis.orthonormalized()), "ориентация — по основной руке")


func test_smoothing_converges_and_is_fast_when_swinging() -> void:
	var a := Basis()
	var b := Basis(Vector3.RIGHT, 1.0)
	var slow := KatanaGrip.smooth_basis(a, b, DT, 0.0)
	var fast := KatanaGrip.smooth_basis(a, b, DT, 8.0)
	var e_slow := HandFollow.rotation_error(slow, b).length()
	var e_fast := HandFollow.rotation_error(fast, b).length()
	assert_lt(e_fast, e_slow, "при быстром движении сглаживание почти не запаздывает")
	assert_lt(e_fast, 0.1)

extends GutTest
## Хват глефы: в любой точке, одной и двумя руками, скольжение, перехват,
## смена ведущей руки.

const DT := 1.0 / 90.0


func _hand(side: int, xf: Transform3D, loose := false) -> HandState:
	var h := HandState.new(side)
	h.xform = xf
	h.aim = xf
	h.tracked = true
	h.grip = 1.0
	h.trigger = 1.0 if loose else 0.0
	h.update_edges()
	return h


## Поза руки на древке в точке u: кулак вокруг оси (трубка к острию или к пятке).
func _hand_on(w: Transform3D, u: float, toward_tip := true, roll := 0.0) -> Transform3D:
	var axis := -w.basis.z
	var tube := axis if toward_tip else -axis
	var edge := (-w.basis.y).rotated(axis, roll)
	return TestBot.grip_pose(w * WeaponSpec.point_at(u), tube, edge)


func test_attach_anywhere_along_shaft() -> void:
	var spec := WeaponSpec.make("glaive")
	var w := Transform3D(Basis.from_euler(Vector3(0.3, 1.2, -0.4)), Vector3(0.5, 1.1, -0.8))
	for u in [-1.6, -1.2, -0.7, -0.3, -0.05, 0.1]:
		var att := GlaiveSolver.relative_attach(spec, w, _hand_on(w, u))
		assert_almost_eq(float(att["u"]), u, 1e-4, "хват в точке u=%.2f" % u)
		assert_eq(float(att["s"]), 1.0)


func test_attach_reversed_fist() -> void:
	var spec := WeaponSpec.make("glaive")
	var w := Transform3D(Basis(), Vector3(0, 1, 0))
	var att := GlaiveSolver.relative_attach(spec, w, _hand_on(w, -1.0, false))
	assert_eq(float(att["s"]), -1.0, "кулак развёрнут к пятке")
	# и поза восстанавливается из такой руки
	var back := GlaiveSolver.one_hand_pose(_hand_on(w, -1.0, false), att)
	assert_lt(HandFollow.rotation_error(back.basis, w.basis).length(), 1e-3)


func test_one_hand_pose_reproduces_weapon() -> void:
	var spec := WeaponSpec.make("glaive")
	var w := Transform3D(Basis.from_euler(Vector3(-0.6, 0.4, 0.9)), Vector3(0.2, 1.3, -0.5))
	var hand := _hand_on(w, -0.9, true, 0.7)
	var att := GlaiveSolver.relative_attach(spec, w, hand)
	var pose := GlaiveSolver.one_hand_pose(hand, att)
	assert_lt(pose.origin.distance_to(w.origin), 1e-3)
	assert_lt(HandFollow.rotation_error(pose.basis, w.basis).length(), 1e-3)
	# рука двигается — оружие следует жёстко
	var moved := Transform3D(Basis(Vector3.UP, 0.5), Vector3(0.1, 0.2, 0)) * hand
	var pose2 := GlaiveSolver.one_hand_pose(moved, att)
	assert_lt((pose2 * WeaponSpec.point_at(-0.9)).distance_to(moved.origin), 1e-3)


func test_two_hand_axis_through_hands_any_distance() -> void:
	var spec := WeaponSpec.make("glaive")
	var w := Transform3D(Basis.from_euler(Vector3(0.2, -0.3, 0)), Vector3(0, 1.2, -0.5))
	for pair in [[-1.5, -0.4], [-0.6, -0.45], [-1.65, 0.0], [-1.0, -0.2]]:
		var ha := _hand_on(w, pair[0])
		var hb := _hand_on(w, pair[1])
		var aa := GlaiveSolver.relative_attach(spec, w, ha)
		var ab := GlaiveSolver.relative_attach(spec, w, hb)
		# руки двигаются вместе: поворот и сдвиг
		var move := Transform3D(Basis(Vector3(1, 1, 0).normalized(), 0.6), Vector3(0.3, -0.1, 0.2))
		var pose := GlaiveSolver.two_hand_pose(move * ha, aa, false, move * hb, ab, false, w)
		for h in [move * ha, move * hb]:
			var local: Vector3 = pose.affine_inverse() * h.origin
			assert_lt(Vector2(local.x, local.y).length(), 1e-3, "рука на оси древка (%s)" % str(pair))
		assert_lt(HandFollow.rotation_error(pose.basis, (move * w).basis).length(), 1e-3)


func test_lead_hand_switch() -> void:
	var spec := WeaponSpec.make("glaive")
	var w := Transform3D(Basis(Vector3.RIGHT, 0.4), Vector3(0, 1.2, -0.5))
	# сначала правая впереди (ближе к клинку), потом левая
	for front_u in [[-0.4, -1.2], [-1.2, -0.4]]:
		var ha := _hand_on(w, front_u[0])
		var hb := _hand_on(w, front_u[1])
		var pose := GlaiveSolver.two_hand_pose(ha, GlaiveSolver.relative_attach(spec, w, ha), false,
			hb, GlaiveSolver.relative_attach(spec, w, hb), false, w)
		assert_gt((-pose.basis.z).dot(-w.basis.z), 0.999, "клинок остаётся впереди при любой ведущей руке")


func test_slide_updates_grip_point() -> void:
	var spec := WeaponSpec.make("glaive")
	var solver := GlaiveSolver.new()
	var w := Transform3D(Basis(Vector3.RIGHT, 0.3), Vector3(0, 1.2, -0.5))
	var rigid := _hand_on(w, -0.3)
	var loose_x := _hand_on(w, -1.0)
	var hands := {HandState.RIGHT: _hand(HandState.RIGHT, rigid), HandState.LEFT: _hand(HandState.LEFT, loose_x, true)}
	var holders := {HandState.RIGHT: GlaiveSolver.relative_attach(spec, w, rigid),
		HandState.LEFT: GlaiveSolver.relative_attach(spec, w, loose_x)}
	# левая (ослабленная) рука скользит по древку к пятке на 30 см
	var axis := -w.basis.z
	hands[HandState.LEFT].xform = Transform3D(loose_x.basis, loose_x.origin - axis * 0.3)
	var res := solver.solve(spec, w, holders, hands, DT)
	assert_almost_eq(float(holders[HandState.LEFT]["u"]), -1.3, 1e-3, "место хвата следует за ладонью")
	assert_almost_eq(float(holders[HandState.RIGHT]["u"]), -0.3, 1e-6, "жёсткая рука держит своё место")
	assert_false(bool(res["axial_free"]), "одна рука жёсткая — оружие вдоль оси не свободно")
	# обе ослаблены — древко свободно скользит
	hands[HandState.RIGHT] = _hand(HandState.RIGHT, rigid, true)
	res = solver.solve(spec, w, holders, hands, DT)
	assert_true(bool(res["axial_free"]))
	var g: HandFollow.Gains = res["gains"]
	assert_lt(g.max_torque, solver.gains_for(2, 1.0).max_torque, "ослабленный хват держит слабее")


func test_regrip_while_other_hand_holds() -> void:
	var spec := WeaponSpec.make("glaive")
	var solver := GlaiveSolver.new()
	var w := Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3(0, 1.2, -0.5))
	var r := _hand_on(w, -0.5)
	var l := _hand_on(w, -1.4)
	var hands := {HandState.RIGHT: _hand(HandState.RIGHT, r), HandState.LEFT: _hand(HandState.LEFT, l)}
	var holders := {HandState.RIGHT: GlaiveSolver.relative_attach(spec, w, r), HandState.LEFT: GlaiveSolver.relative_attach(spec, w, l)}
	# отпускаем левую — держит правая
	holders.erase(HandState.LEFT)
	var res := solver.solve(spec, w, holders, hands, DT)
	assert_false(res.is_empty(), "оружие не падает: держит вторая рука")
	# берём левой в новом месте (у самого клинка)
	var l2 := _hand_on(w, -0.15)
	hands[HandState.LEFT] = _hand(HandState.LEFT, l2)
	holders[HandState.LEFT] = solver.make_attach(spec, w, hands[HandState.LEFT], [])
	assert_almost_eq(float(holders[HandState.LEFT]["u"]), -0.15, 1e-4)
	res = solver.solve(spec, w, holders, hands, DT)
	var pose: Transform3D = res["xform"]
	assert_lt(HandFollow.rotation_error(pose.basis, w.basis).length(), 1e-3)


func test_two_hands_hold_stronger_and_wider_is_stronger() -> void:
	var solver := GlaiveSolver.new()
	var one := solver.gains_for(1, 0.0)
	var narrow := solver.gains_for(2, 0.2)
	var wide := solver.gains_for(2, 0.8)
	assert_gt(narrow.max_torque, one.max_torque)
	assert_gt(wide.max_torque, narrow.max_torque, "шире хват — больше рычаг")

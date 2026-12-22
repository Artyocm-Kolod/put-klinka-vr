extends GutTest
## Регрессия по видео из шлема (v0.1.2): меч раскручивался вокруг своего
## центра масс, кисть улетала вместе с ним, а ладони были зеркальными.
## В свободном воздухе оружие и кисти обязаны быть там, где контроллеры.

const DT := 1.0 / 90.0

var left: HandState
var right: HandState
var grab: GrabController


func before_each() -> void:
	left = HandState.new(HandState.LEFT)
	right = HandState.new(HandState.RIGHT)
	grab = GrabController.new()
	add_child_autofree(grab)
	grab.setup(left, right)
	grab.enabled = false            # кадры подаёт тест


func _weapon(id: String, xf: Transform3D) -> Weapon:
	var w := Weapon.new()
	add_child_autofree(w)
	w.setup(WeaponSpec.make(id), true)
	w.global_transform = xf
	grab.register_weapon(w)
	return w


## Кадр как в игре: физика по прошлой цели, затем новые позы рук и отрисовка.
func _frame(poses: Dictionary) -> void:
	await wait_physics_frames(1)
	for side in poses:
		TestBot.set_hand(grab.hands[side], poses[side], DT)
	grab._update_targets(DT)


## Резкий мах кистью: 1.9 рад за 0.12 с, мгновенная остановка, обратно.
static func _flick_angle(i: int) -> float:
	var t := fmod(i * DT, 0.44)
	if t < 0.12:
		return 1.9 * smoothstep(0.0, 0.12, t)
	if t < 0.22:
		return 1.9
	if t < 0.34:
		return 1.9 * (1.0 - smoothstep(0.22, 0.34, t))
	return 0.0


static func _one_hand(a: float) -> Transform3D:
	var d := Vector3(0.0, cos(a), -sin(a))
	return TestBot.grip_pose(Vector3(0.2, 1.3, -0.4) + d * 0.1 * a, d, Vector3(0.0, -sin(a), -cos(a)))


func _flick(id: String, grip_u: float) -> Dictionary:
	var hx := _one_hand(0.0)
	TestBot.set_hand(right, hx, 0.0)
	var w := _weapon(id, Transform3D(hx.basis, hx.origin + hx.basis.z * grip_u))
	grab.grab(HandState.RIGHT, w)
	for i in range(20):
		await _frame({HandState.RIGHT: hx})
	var out := {"hand": 0.0, "axis": 0.0, "body": 0.0, "shaft": 0.0, "spin": 0.0}
	for i in range(160):
		await _frame({HandState.RIGHT: _one_hand(_flick_angle(i))})
		var c := right.xform
		out.hand = maxf(out.hand, grab.hand_visual_xform(HandState.RIGHT).origin.distance_to(c.origin))
		out.axis = maxf(out.axis, rad_to_deg((-w.pose().basis.z).angle_to(-c.basis.z)))
		out.shaft = maxf(out.shaft, (w.pose() * WeaponSpec.point_at(grip_u)).distance_to(c.origin))
		out.body = maxf(out.body, w.global_transform.origin.distance_to(w.pose().origin))
		out.spin = maxf(out.spin, w.angular_velocity.length())
	return out


func test_one_hand_flicks_stay_on_controller() -> void:
	for id in ["bokken", "katana", "iaito"]:
		var r := await _flick(id, -0.055)
		assert_lt(float(r.hand), 1e-4, "%s: кисть на контроллере" % id)
		assert_lt(float(r.axis), 0.1, "%s: клинок смотрит туда же, куда контроллер" % id)
		assert_lt(float(r.shaft), 1e-3, "%s: рукоять в кулаке" % id)
		assert_lt(float(r.body), 0.06, "%s: физическое тело не отстаёт от видимого меча" % id)


func test_two_hands_flicks_stay_on_controllers() -> void:
	var pivot := Vector3(0, 1.45, -0.05)
	var hs := TestBot.shomen_hands(pivot, 0.0)
	TestBot.set_hand(left, hs[0], 0.0)
	TestBot.set_hand(right, hs[1], 0.0)
	var w := _weapon("katana", KatanaGrip.two_hand(right.xform, left.xform, -0.055, 0.0))
	grab.grab(HandState.RIGHT, w)
	grab.grab(HandState.LEFT, w)
	for i in range(20):
		await _frame({HandState.LEFT: hs[0], HandState.RIGHT: hs[1]})
	var worst_axis := 0.0
	for i in range(160):
		hs = TestBot.shomen_hands(pivot, _flick_angle(i))
		await _frame({HandState.LEFT: hs[0], HandState.RIGHT: hs[1]})
		var axis := (right.xform.origin - left.xform.origin).normalized()
		worst_axis = maxf(worst_axis, rad_to_deg((-w.pose().basis.z).angle_to(axis)))
		for side in [HandState.LEFT, HandState.RIGHT]:
			assert_true(grab.hand_visual_xform(side).is_equal_approx(grab.hands[side].xform), "кисть на контроллере")
	assert_lt(worst_axis, 1.5, "рукоять идёт через обе руки")


func test_glaive_one_hand_feels_heavy_but_stays_in_fist() -> void:
	var spec := WeaponSpec.make("glaive")
	var butt := await _flick("glaive", spec.butt_u + 0.1)
	var mid := await _flick("glaive", spec.com_u)
	for r in [butt, mid]:
		assert_lt(float(r.hand), 1e-4, "кисть на контроллере")
		assert_lt(float(r.shaft), 1e-3, "древко в кулаке")
	assert_lt(float(mid.axis), 1.0, "у центра масс запаздывания нет")
	assert_gt(float(butt.axis), 5.0, "у пятки чувствуется вес")
	assert_lt(float(butt.axis), 60.0, "но древко не раскручивается")


func test_glaive_lag_has_no_overshoot() -> void:
	# кисть повернули и держат: древко доходит до цели, не перелетая
	var spec := WeaponSpec.make("glaive")
	var solver := GlaiveSolver.new()
	var a := _one_hand(0.0)
	var b := Transform3D(Basis(Vector3.RIGHT, -0.4) * a.basis, a.origin)
	TestBot.set_hand(right, a, 0.0)
	var holders := {HandState.RIGHT: {"u": spec.butt_u + 0.1, "s": 1.0, "roll": 0.0}}
	var hands := {HandState.RIGHT: right}
	solver.solve(spec, Transform3D(), holders, hands, DT)
	TestBot.set_hand(right, b, DT)
	var prev := 0.4
	for i in range(60):
		var res := solver.solve(spec, Transform3D(), holders, hands, DT)
		var err := (-(res["xform"] as Transform3D).basis.z).angle_to(-b.basis.z)
		assert_lt(err, prev + 1e-4)
		prev = err
	assert_lt(prev, 0.005)


func test_grab_and_release_second_hand_without_jerk() -> void:
	var pivot := Vector3(0, 1.45, -0.05)
	var hs := TestBot.shomen_hands(pivot, 0.6)
	# правая кисть наклонена: одной рукой и двумя руками меч стоит по-разному
	var tilted := Transform3D(Basis(Vector3.RIGHT, 0.35) * (hs[1] as Transform3D).basis, (hs[1] as Transform3D).origin)
	TestBot.set_hand(left, hs[0], 0.0)
	TestBot.set_hand(right, tilted, 0.0)
	var w := _weapon("katana", KatanaGrip.one_hand(tilted, -0.055, 0.0))
	grab.grab(HandState.RIGHT, w)
	for i in range(20):
		await _frame({HandState.LEFT: hs[0], HandState.RIGHT: tilted})
	var prev := w.pose().basis
	var worst := 0.0
	for step in range(2):
		if step == 0:
			grab.grab(HandState.LEFT, w)
		else:
			grab.release(HandState.LEFT)
		for i in range(25):
			await _frame({HandState.LEFT: hs[0], HandState.RIGHT: tilted})
			worst = maxf(worst, HandFollow.rotation_error(prev, w.pose().basis).length())
			prev = w.pose().basis
	assert_lt(worst, 0.09, "за кадр меч не прыгает")
	assert_lt((-prev.z).angle_to(-tilted.basis.z), 0.01, "после отпускания снова точно по одной руке")


func test_snap_turn_carries_weapon() -> void:
	var hx := _one_hand(0.3)
	TestBot.set_hand(right, hx, 0.0)
	var w := _weapon("katana", KatanaGrip.one_hand(hx, -0.055, 0.0))
	grab.grab(HandState.RIGHT, w)
	for i in range(20):
		await _frame({HandState.RIGHT: hx})
	var turned := Transform3D(Basis(Vector3.UP, PI * 0.25)) * hx
	await _frame({HandState.RIGHT: turned})
	assert_true(w.pose().is_equal_approx(KatanaGrip.one_hand(turned, -0.055, 0.0)), "меч повернулся вместе с игроком")
	assert_lt(w.com_velocity().length(), 0.01, "поворот рывком — не удар")


func test_released_weapon_keeps_place_and_speed() -> void:
	var hx := _one_hand(0.0)
	TestBot.set_hand(right, hx, 0.0)
	var w := _weapon("katana", KatanaGrip.one_hand(hx, -0.055, 0.0))
	grab.grab(HandState.RIGHT, w)
	for i in range(30):
		hx.origin += Vector3(0.02, 0, 0)
		await _frame({HandState.RIGHT: hx})
	var before := w.pose()
	grab.release(HandState.RIGHT)
	assert_true(w.global_transform.is_equal_approx(before), "полетел оттуда, где его видели")
	assert_true(w.pose().is_equal_approx(before))
	assert_almost_eq(w.linear_velocity.x, 1.8, 0.1, "со скоростью руки")


# --- Модель кисти --------------------------------------------------------------

func test_palms_face_each_other() -> void:
	# кулаки перед собой большими пальцами вверх, костяшки вперёд (-Z мира)
	for side in [HandState.LEFT, HandState.RIGHT]:
		var hv := HandVisual.new()
		add_child_autofree(hv)
		hv.setup(side)
		hv.global_transform = TestBot.grip_pose(Vector3.ZERO, Vector3.UP, Vector3.FORWARD)
		var inward := Vector3.RIGHT if side == HandState.LEFT else Vector3.LEFT
		var knuckle := hv.global_transform * HandVisual.at(side, HandVisual._finger_point(0, 0.0))
		var fingertip := hv.global_transform * HandVisual.at(side, HandVisual._finger_point(3, 0.0))
		var thumb := hv.global_transform * HandVisual.at(side, HandVisual.THUMB_PATH[3])
		assert_gt(fingertip.dot(inward), 0.01, "пальцы загнуты внутрь, к другой руке")
		assert_lt(knuckle.dot(inward), -0.01, "тыльная сторона снаружи")
		assert_gt(thumb.y, 0.02, "большой палец сверху")
		assert_gt(hv.wrist_world().z, 0.04, "запястье — к себе")


func test_hands_are_mirror_images() -> void:
	var boxes := []
	for side in [HandState.LEFT, HandState.RIGHT]:
		var hv := HandVisual.new()
		add_child_autofree(hv)
		hv.setup(side)
		boxes.append((hv.get_child(0) as MeshInstance3D).get_aabb())
	var l: AABB = boxes[0]
	var r: AABB = boxes[1]
	assert_almost_eq(l.position.x, -r.end.x, 1e-3)
	assert_almost_eq(l.end.x, -r.position.x, 1e-3)
	assert_gt(absf(r.end.x + r.position.x), 0.004, "кисть несимметрична — руки различимы")


func test_forearm_points_to_elbow() -> void:
	var m := BodyMetrics.new()
	var body := m.body_frame(Transform3D(Basis(), Vector3(0, m.eye_height(), 0)))
	for side in [HandState.LEFT, HandState.RIGHT]:
		var hv := HandVisual.new()
		add_child_autofree(hv)
		hv.setup(side)
		var x := 0.2 if side == HandState.RIGHT else -0.2
		hv.global_transform = TestBot.grip_pose(Vector3(x, 1.1, -0.45), Vector3.UP, Vector3.FORWARD)
		var elbow := m.elbow(body, side, hv.wrist_world())
		hv.aim_forearm(elbow)
		var dir := hv.sleeve.global_transform.basis.y.normalized()
		assert_lt(dir.angle_to((elbow - hv.wrist_world()).normalized()), 0.02)

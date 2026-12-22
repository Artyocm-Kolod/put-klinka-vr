extends GutTest
## Хасудзи (положение лезвия) и PD-регулятор.


func test_hasuji_angle() -> void:
	var n := Vector3.RIGHT   # нормаль к плоскости клинка
	assert_almost_eq(BladeMath.hasuji_angle_deg(Vector3(0, -5, -1), n), 0.0, 1e-3, "скорость в плоскости клинка")
	assert_almost_eq(BladeMath.hasuji_angle_deg(Vector3(3, 0, 0), n), 90.0, 1e-3, "плашмя")
	assert_almost_eq(BladeMath.hasuji_angle_deg(Vector3(1, -1, 0), n), 45.0, 1e-3)
	assert_eq(BladeMath.hasuji_angle_deg(Vector3.ZERO, n), 0.0)


func test_alignment_quality_thresholds() -> void:
	assert_eq(BladeMath.alignment_quality(10.0), 1.0)
	assert_eq(BladeMath.alignment_quality(15.0), 1.0)
	assert_eq(BladeMath.alignment_quality(50.0), 0.0)
	assert_almost_eq(BladeMath.alignment_quality(30.0), 0.5, 1e-6)


func test_edge_lead_sign() -> void:
	var axis := Vector3.FORWARD
	var edge := Vector3.DOWN
	assert_almost_eq(BladeMath.edge_lead(Vector3(0, -4, 0), edge, axis), 1.0, 1e-6)
	assert_almost_eq(BladeMath.edge_lead(Vector3(0, 4, 0), edge, axis), -1.0, 1e-6, "обухом вперёд")


func test_monouchi_state_for_rotating_katana() -> void:
	var spec := WeaponSpec.make("katana")
	# клинок горизонтально вперёд, вращение вокруг оси X вниз (лезвие ведёт)
	var xf := Transform3D(Basis(), Vector3(0, 1.2, -0.3))
	var st := BladeMath.monouchi_state(spec, xf, Vector3.ZERO, Vector3(-8.0, 0, 0))
	assert_gt(float(st["speed"]), 3.0)
	assert_lt(float(st["hasuji_deg"]), 2.0)
	assert_gt(float(st["edge_lead"]), 0.9)
	# то же движение плашмя: вращение вокруг вертикали
	var st2 := BladeMath.monouchi_state(spec, xf, Vector3.ZERO, Vector3(0, 8.0, 0))
	assert_gt(float(st2["hasuji_deg"]), 80.0)


func test_swing_tracker_segments_and_weights() -> void:
	var t := SwingTracker.new()
	var dt := 1.0 / 90.0
	var res := {}
	# медленный замах с плохим углом не считается взмахом
	for i in range(30):
		res = t.feed({"speed": 2.0, "hasuji_deg": 80.0, "edge_lead": 1.0}, dt)
		assert_true(res.is_empty())
	for i in range(30):
		res = t.feed({"speed": 9.0, "hasuji_deg": 6.0, "edge_lead": 1.0}, dt)
	for i in range(30):
		res = t.feed({"speed": 0.5, "hasuji_deg": 70.0, "edge_lead": 1.0}, dt)
		if not res.is_empty():
			break
	assert_false(res.is_empty(), "взмах закончился")
	assert_almost_eq(float(res["mean_hasuji"]), 6.0, 0.01)
	assert_eq(res["verdict"], "чисто")
	assert_eq(SwingTracker.verdict(40.0), "плашмя")
	assert_eq(SwingTracker.verdict(5.0, -0.5), "обухом вперёд")


func test_rotation_error_axis_angle() -> void:
	var a := Basis()
	var b := Basis(Vector3.UP, 0.8)
	var e := HandFollow.rotation_error(a, b)
	assert_true(e.is_equal_approx(Vector3.UP * 0.8))
	# кратчайший путь
	var c := Basis(Vector3.UP, deg_to_rad(350.0))
	assert_almost_eq(HandFollow.rotation_error(a, c).length(), deg_to_rad(10.0), 1e-4)


func test_drive_reaches_target_in_one_step() -> void:
	var dt := 1.0 / 90.0
	# в свободном воздухе — ровно в цель за шаг, какой бы ни была ошибка
	var v := HandFollow.drive(Vector3(0.3, -0.1, 0.0), Vector3(5, 0, 0), dt, dt)
	assert_true((v * dt).is_equal_approx(Vector3(0.3, -0.1, 0.0)))


func test_drive_limited_never_overshoots() -> void:
	var dt := 1.0 / 90.0
	var x := 0.0
	var v := Vector3.ZERO
	var worst := 0.0
	for i in range(180):
		v = HandFollow.drive_limited(v, Vector3(2.0 - x, 0, 0), Vector3.ZERO, 0.04, dt, 230.0)
		x += v.x * dt
		worst = maxf(worst, x)
	assert_almost_eq(x, 2.0, 1e-3)
	assert_lt(worst, 2.02, "сила ограничена, но цель не проскакиваем")

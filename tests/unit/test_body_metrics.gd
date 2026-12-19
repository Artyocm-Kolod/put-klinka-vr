extends GutTest
## Калибровка и пропорции тела.


func test_height_from_eye_samples_uses_median() -> void:
	var samples := PackedFloat32Array([1.64, 1.65, 1.63, 0.2, 1.64])  # один выброс
	var h := CalibrationLogic.height_from_eye_samples(samples)
	assert_almost_eq(h, 1.64 / CalibrationLogic.EYE_RATIO, 0.01)


func test_height_is_clamped() -> void:
	assert_eq(CalibrationLogic.height_from_eye_samples(PackedFloat32Array([0.5])), CalibrationLogic.MIN_HEIGHT)
	assert_eq(CalibrationLogic.height_from_eye_samples(PackedFloat32Array([3.0])), CalibrationLogic.MAX_HEIGHT)


func test_arm_length_from_span() -> void:
	# размах 1.6 м при росте 1.75: (1.6 - 0.35) / 2 = 0.625 -> в пределах 0.3..0.45 роста
	var arm := CalibrationLogic.arm_length_from_span(1.6, 1.75)
	assert_almost_eq(arm, 0.625, 1e-4)
	assert_almost_eq(CalibrationLogic.arm_length_from_span(0.2, 1.75), 1.75 * 0.30, 1e-4)


func test_tpose_check() -> void:
	var head := Vector3(0, 1.64, 0)
	var sh_y := 1.64 - 1.75 * (0.936 - 0.818)
	assert_eq(CalibrationLogic.check_tpose(Vector3(-0.8, sh_y, 0), Vector3(0.8, sh_y, 0), head, 1.75), "")
	assert_ne(CalibrationLogic.check_tpose(Vector3(-0.8, sh_y - 0.5, 0), Vector3(0.8, sh_y - 0.5, 0), head, 1.75), "")
	assert_ne(CalibrationLogic.check_tpose(Vector3(-0.8, sh_y, 0), Vector3(0.8, sh_y + 0.3, 0), head, 1.75), "")


func test_normalize_roundtrip_and_scale() -> void:
	var m := BodyMetrics.new()
	m.height = 1.9
	var head := Transform3D(Basis(Vector3.UP, 0.7), Vector3(0.3, m.eye_height(), -1.0))
	var frame := m.body_frame(head)
	var p := Vector3(0.1, 1.2, -1.6)
	var n := m.normalize_point(frame, p)
	assert_true(m.denormalize_point(frame, n).is_equal_approx(p))
	# тот же нормализованный вектор у человека пониже даёт точку ближе к плечам
	var small := BodyMetrics.new()
	small.height = 1.5
	var f2 := small.body_frame(Transform3D(Basis(), Vector3(0, small.eye_height(), 0)))
	var p2 := small.denormalize_point(f2, n)
	assert_lt(p2.distance_to(f2.origin), p.distance_to(frame.origin))


func test_body_frame_faces_head_forward() -> void:
	var m := BodyMetrics.new()
	var head := Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), Vector3(0, m.eye_height(), 0))
	var frame := m.body_frame(head)
	# голова повёрнута влево на 90°: вперёд = -X
	assert_true((-frame.basis.z).is_equal_approx(Vector3(-1, 0, 0)))
	assert_almost_eq(frame.origin.y, m.shoulder_height(), 0.05)


func test_metrics_dict_roundtrip() -> void:
	var m := CalibrationLogic.build_metrics(PackedFloat32Array([1.7, 1.7, 1.71]), 1.75, true)
	var m2 := BodyMetrics.from_dict(m.to_dict())
	assert_almost_eq(m2.height, m.height, 1e-5)
	assert_almost_eq(m2.arm_length, m.arm_length, 1e-5)
	assert_true(m2.left_handed)

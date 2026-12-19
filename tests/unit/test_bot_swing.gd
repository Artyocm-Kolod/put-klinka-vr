extends GutTest
## Сквозной тест: бот подаёт позы контроллеров для удара сёмэн-гири,
## поток идёт через настоящий GrabController → решатель хвата → физику
## оружия → оценку хасудзи. Правильный удар — «чисто», плашмя — «плашмя».

const DT := 1.0 / 90.0


func _swing(flat: bool) -> Dictionary:
	var left := HandState.new(HandState.LEFT)
	var right := HandState.new(HandState.RIGHT)
	var grab := GrabController.new()
	add_child_autofree(grab)
	grab.setup(left, right)
	grab.enabled = false            # кадры подаёт тест
	var pivot := Vector3(0, 1.45, -0.05)
	var hands := TestBot.shomen_hands(pivot, -0.5, flat)
	TestBot.set_hand(left, hands[0], 0.0)
	TestBot.set_hand(right, hands[1], 0.0)
	var w := Weapon.new()
	add_child_autofree(w)
	w.setup(WeaponSpec.make("katana"), true)
	w.global_transform = KatanaGrip.two_hand(right.xform, left.xform, -0.055, 0.0)
	grab.register_weapon(w)
	grab.grab(HandState.RIGHT, w)
	grab.grab(HandState.LEFT, w)
	# стойка: держим 0.3 с
	for i in range(27):
		grab._update_targets(DT)
		await wait_physics_frames(1)
	var tracker := SwingTracker.new()
	var res := {}
	var frames := 32                 # ~0.36 с на удар
	var t0 := -0.5
	var t1 := 1.75
	for i in range(frames + 40):
		var k := clampf(float(i) / frames, 0.0, 1.0)
		var e := k * k * (3.0 - 2.0 * k)   # разгон и остановка
		var hs := TestBot.shomen_hands(pivot, lerpf(t0, t1, e), flat)
		TestBot.set_hand(left, hs[0], DT)
		TestBot.set_hand(right, hs[1], DT)
		grab._update_targets(DT)
		await wait_physics_frames(1)
		var st := BladeMath.monouchi_state(w.spec, w.global_transform, w.linear_velocity, w.angular_velocity)
		var r := tracker.feed(st, DT)
		if not r.is_empty():
			res = r
			break
	return res


func test_correct_shomen_is_clean() -> void:
	var res := await _swing(false)
	assert_false(res.is_empty(), "взмах распознан")
	if res.is_empty():
		return
	assert_gt(float(res["peak_speed"]), 6.0, "скорость моноути")
	assert_lt(float(res["mean_hasuji"]), 15.0, "хасудзи < 15°")
	assert_eq(res["verdict"], "чисто")


func test_flat_swing_is_detected() -> void:
	var res := await _swing(true)
	assert_false(res.is_empty(), "взмах распознан")
	if res.is_empty():
		return
	assert_gt(float(res["mean_hasuji"]), 45.0, "удар плашмя")
	assert_eq(res["verdict"], "плашмя")

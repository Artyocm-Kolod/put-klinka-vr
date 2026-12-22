extends GutTest
## Физика оружия в руках: следование, скольжение древка, падение,
## упор в препятствие и возврат в руки.

const DT := 1.0 / 90.0


func _weapon(id: String, xf: Transform3D) -> Weapon:
	var w := Weapon.new()
	add_child_autofree(w)
	w.setup(WeaponSpec.make(id), true)
	w.global_transform = xf
	return w


func test_katana_follows_target() -> void:
	var w := _weapon("katana", Transform3D(Basis(), Vector3(0, 1.0, 0)))
	w.attach_hand(HandState.RIGHT, -0.055, Transform3D())
	var tgt := Transform3D(Basis(Vector3.RIGHT, 0.6), Vector3(0.1, 1.15, -0.43))
	w.set_target(tgt, Vector3.ZERO, Vector3.ZERO, KatanaSolver.new().gains_for(2, 0.16))
	await wait_physics_frames(60)
	assert_lt(w.global_position.distance_to(tgt.origin), 0.01)
	assert_lt(HandFollow.rotation_error(w.global_transform.basis, tgt.basis).length(), 0.02)


func test_glaive_offset_grab_does_not_spin() -> void:
	# регрессия: при отставании оружия от рук момент считался от точки рук,
	# появлялся ложный момент вдоль древка и глефа раскручивалась до 150 рад/с
	var w := _weapon("glaive", Transform3D(Basis(), Vector3(-1.0, 1.8, -1.0)))
	w.attach_hand(HandState.RIGHT, -0.66, Transform3D())
	w.attach_hand(HandState.LEFT, -0.75, Transform3D())
	var tgt := Transform3D(Basis(Vector3.RIGHT, 0.6), Vector3(0.0, 1.5, -0.9))
	w.set_target(tgt, Vector3.ZERO, Vector3.ZERO, GlaiveSolver.new().gains_for(2, 0.09))
	var max_w := 0.0
	for i in range(150):
		await wait_physics_frames(1)
		max_w = maxf(max_w, w.angular_velocity.length())
	assert_lt(max_w, 25.0, "нет раскрутки вокруг древка")
	assert_lt(w.global_position.distance_to(tgt.origin), 0.02)


func test_loose_grip_slides_shaft() -> void:
	# вертикальная глефа в одной ослабленной руке съезжает вниз сквозь ладонь
	var up := Basis(Vector3.RIGHT, PI * 0.5)   # -Z (к острию) смотрит вверх
	var start := Transform3D(up, Vector3(0, 1.5, 0))
	var drops := {}
	for loose in [false, true]:
		var w := _weapon("glaive", start)
		w.attach_hand(HandState.RIGHT, -0.8, Transform3D())
		w.set_target(start, Vector3.ZERO, Vector3.ZERO, GlaiveSolver.new().gains_for(1, 0.0), loose)
		await wait_physics_frames(45)
		drops[loose] = start.origin.y - w.global_position.y
		w.queue_free()
	assert_lt(float(drops[false]), 0.03, "жёсткий хват держит")
	assert_gt(float(drops[true]), 0.15, "ослабленный хват: древко скользит")


func test_released_weapon_falls() -> void:
	var w := _weapon("katana", Transform3D(Basis(), Vector3(0, 1.5, 0)))
	w.attach_hand(HandState.RIGHT, -0.055, Transform3D())
	w.detach_hand(HandState.RIGHT)
	await wait_physics_frames(20)
	assert_lt(w.global_position.y, 1.4, "отпущенное оружие падает")
	assert_eq(w.collision_layer, Layers.FREE_WEAPON)


func test_weapon_stops_at_obstacle() -> void:
	# препятствие между клинком и целью: оружие не проходит сквозь
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 1.0, 0.1)
	cs.shape = box
	body.add_child(cs)
	add_child_autofree(body)
	body.global_position = Vector3(0, 1.2, -0.6)
	var start := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 1.0, 0))  # клинок вверх
	var w := _weapon("katana", start)
	w.attach_hand(HandState.RIGHT, -0.055, Transform3D())
	# цель: клинок вперёд, сквозь стенку
	var tgt := Transform3D(Basis(), Vector3(0, 1.0, 0))
	w.set_target(tgt, Vector3.ZERO, Vector3.ZERO, KatanaSolver.new().gains_for(1, 0.0))
	await wait_physics_frames(60)
	var tip := w.global_transform * w.spec.tip_point()
	assert_gt(tip.z, -0.6, "остриё не прошло сквозь препятствие")
	assert_gt(w.block_amount, 0.3, "упор фиксируется (контур контроллера и вибрация)")


func test_blocked_weapon_returns_to_hands_without_swinging() -> void:
	# упёрлись, препятствие убрали — меч плавно возвращается и не раскачивается
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 1.0, 0.1)
	cs.shape = box
	body.add_child(cs)
	add_child_autofree(body)
	body.global_position = Vector3(0, 1.2, -0.6)
	var w := _weapon("katana", Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 1.0, 0)))
	w.attach_hand(HandState.RIGHT, -0.055, Transform3D())
	var tgt := Transform3D(Basis(), Vector3(0, 1.0, 0))
	var controller := Transform3D(Basis(), Vector3(0, 1.0, 0.055))
	var g := KatanaSolver.new().gains_for(1, 0.0)
	for i in range(60):
		w.set_target(tgt, Vector3.ZERO, Vector3.ZERO, g)
		await wait_physics_frames(1)
	assert_true(w.is_blocked(), "меч упёрся")
	assert_gt(w.pose().origin.distance_to(tgt.origin) + HandFollow.rotation_error(w.pose().basis, tgt.basis).length(), 0.1, "рисуется там, где упёрся")
	assert_gt(w.hand_pose(controller).origin.distance_to(controller.origin) + HandFollow.rotation_error(w.hand_pose(controller).basis, controller.basis).length(), 0.1, "кисть остановилась вместе с мечом")
	body.queue_free()
	var prev := INF
	for i in range(45):
		w.set_target(tgt, Vector3.ZERO, Vector3.ZERO, g)
		await wait_physics_frames(1)
		var err := HandFollow.rotation_error(w.global_transform.basis, tgt.basis).length()
		assert_lt(err, maxf(prev, 0.02) + 0.02, "отклонение только убывает")
		prev = err
	w.set_target(tgt, Vector3.ZERO, Vector3.ZERO, g)
	assert_true(w.pose().is_equal_approx(tgt), "снова ровно в руках")
	assert_true(w.hand_pose(controller).is_equal_approx(controller))


func test_rack_does_not_catch_held_weapon() -> void:
	var w := _weapon("katana", Transform3D())
	w.rest_at(Transform3D(Basis(), Vector3(0, 1, 0)))
	assert_eq(w.collision_layer, 0, "оружие на стойке не мешает брать соседнее")
	w.attach_hand(HandState.RIGHT, -0.055, Transform3D())
	assert_eq(w.collision_mask & Layers.RACK, 0, "меч в руке не цепляется за стойку")
	w.detach_hand(HandState.RIGHT)
	assert_ne(w.collision_mask & Layers.RACK, 0, "брошенный меч ложится на стойку")

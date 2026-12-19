extends GutTest
## Физика оружия в руках: следование PD, вес и рычаг, скольжение древка,
## падение после броска, упор в препятствие.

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
	w.set_target(tgt, Vector3.ZERO, Vector3.ZERO, tgt.origin, KatanaSolver.new().gains_for(2, 0.16))
	await wait_physics_frames(60)
	assert_lt(w.global_position.distance_to(tgt.origin), 0.01)
	assert_lt(PDFollow.rotation_error(w.global_transform.basis, tgt.basis).length(), 0.02)


func test_glaive_offset_grab_does_not_spin() -> void:
	# регрессия: при отставании оружия от рук момент считался от точки рук,
	# появлялся ложный момент вдоль древка и глефа раскручивалась до 150 рад/с
	var w := _weapon("glaive", Transform3D(Basis(), Vector3(-1.0, 1.8, -1.0)))
	w.attach_hand(HandState.RIGHT, -0.66, Transform3D())
	w.attach_hand(HandState.LEFT, -0.75, Transform3D())
	var tgt := Transform3D(Basis(Vector3.RIGHT, 0.6), Vector3(0.0, 1.5, -0.9))
	w.set_target(tgt, Vector3.ZERO, Vector3.ZERO, Vector3(0, 1.1, -0.35), GlaiveSolver.new().gains_for(2, 0.09))
	var max_w := 0.0
	for i in range(150):
		await wait_physics_frames(1)
		max_w = maxf(max_w, w.angular_velocity.length())
	assert_lt(max_w, 25.0, "нет раскрутки вокруг древка")
	assert_lt(w.global_position.distance_to(tgt.origin), 0.02)


func test_glaive_lever_one_hand() -> void:
	# одна рука у пятки: тяжёлая глефа провисает (рычаг), у центра масс — держится
	var spec := WeaponSpec.make("glaive")
	var horiz := Basis()   # клинок вперёд по -Z
	var results := {}
	for u in [spec.butt_u + 0.05, spec.com_u - 0.05]:
		var w := _weapon("glaive", Transform3D(horiz, Vector3(0, 1.2, 0)))
		w.attach_hand(HandState.RIGHT, u, Transform3D())
		var tgt := Transform3D(horiz, Vector3(0, 1.2, 0))
		var hand_point := tgt * WeaponSpec.point_at(u)
		w.set_target(tgt, Vector3.ZERO, Vector3.ZERO, hand_point, GlaiveSolver.new().gains_for(1, 0.0))
		await wait_physics_frames(60)
		var tip_drop := (tgt * spec.tip_point()).y - (w.global_transform * spec.tip_point()).y
		results[u] = [tip_drop, w.torque_saturation]
		w.queue_free()
	var at_butt: Array = results[spec.butt_u + 0.05]
	var at_com: Array = results[spec.com_u - 0.05]
	assert_gt(float(at_butt[0]), 0.15, "у пятки остриё провисает")
	assert_gt(float(at_butt[1]), 0.3, "кисть на пределе")
	assert_lt(float(at_com[0]), 0.05, "у центра масс держится ровно")


func test_loose_grip_slides_shaft() -> void:
	# вертикальная глефа в одной ослабленной руке съезжает вниз сквозь ладонь
	var up := Basis(Vector3.RIGHT, PI * 0.5)   # -Z (к острию) смотрит вверх
	var start := Transform3D(up, Vector3(0, 1.5, 0))
	var drops := {}
	for loose in [false, true]:
		var w := _weapon("glaive", start)
		w.attach_hand(HandState.RIGHT, -0.8, Transform3D())
		var hand_point := start * WeaponSpec.point_at(-0.8)
		w.set_target(start, Vector3.ZERO, Vector3.ZERO, hand_point, GlaiveSolver.new().gains_for(1, 0.0), loose)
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
	w.set_target(tgt, Vector3.ZERO, Vector3.ZERO, tgt.origin, KatanaSolver.new().gains_for(1, 0.0))
	await wait_physics_frames(60)
	var tip := w.global_transform * w.spec.tip_point()
	assert_gt(tip.z, -0.6, "остриё не прошло сквозь препятствие")
	assert_gt(w.block_amount, 0.3, "упор фиксируется (контур контроллера и вибрация)")

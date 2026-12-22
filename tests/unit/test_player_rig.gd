extends GutTest
## Скорость рук в риге считается по изменению позы, а не берётся у системы.

const DT := 1.0 / 90.0


func test_velocity_from_pose_change_in_world_axes() -> void:
	var rig := PlayerRig.new()
	add_child_autofree(rig)
	rig.set_process(false)
	rig.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(3, 0, 1))
	var h: HandState = rig.get_hand(HandState.RIGHT)
	h.tracked = true
	var spin := Vector3(0, 0, 4.0)
	var local := Transform3D(Basis(), Vector3(0.2, 1.2, -0.3))
	for i in range(30):
		local = Transform3D(Basis(spin.normalized(), spin.length() * DT) * local.basis, local.origin + Vector3(1.5, 0, 0) * DT)
		rig._update_velocity(h, local, DT)
	var b := rig.global_transform.basis
	assert_lt(h.lin_vel.distance_to(b * Vector3(1.5, 0, 0)), 0.01)
	assert_lt(h.ang_vel.distance_to(b * spin), 0.02)
	# поворот игрока рывком не даёт скорости: кисть в осях рига не двигалась
	rig.global_transform = Transform3D(Basis(), Vector3.ZERO)
	for i in range(12):
		rig._update_velocity(h, local, DT)
	assert_lt(h.lin_vel.length(), 0.01)
	assert_lt(h.ang_vel.length(), 0.01)


func test_lost_tracking_resets_velocity() -> void:
	var rig := PlayerRig.new()
	add_child_autofree(rig)
	rig.set_process(false)
	var h: HandState = rig.get_hand(HandState.LEFT)
	h.tracked = true
	rig._update_velocity(h, Transform3D(Basis(), Vector3.ZERO), DT)
	rig._update_velocity(h, Transform3D(Basis(), Vector3(0.02, 0, 0)), DT)
	assert_gt(h.lin_vel.length(), 0.5)
	h.tracked = false
	rig._update_velocity(h, Transform3D(), DT)
	assert_eq(h.lin_vel, Vector3.ZERO)
	# контроллер нашёлся в другом месте — это не рывок руки
	h.tracked = true
	rig._update_velocity(h, Transform3D(Basis(), Vector3(1, 1, 1)), DT)
	assert_eq(h.lin_vel, Vector3.ZERO)

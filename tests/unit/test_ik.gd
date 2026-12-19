extends GutTest
## Двухзвенная ИК для манекена-инструктора и аватара в зеркале.


func test_reachable_target_keeps_bone_lengths() -> void:
	var root := Vector3(0.2, 1.4, 0)
	var target := Vector3(0.1, 1.1, -0.4)
	var elbow := IK.two_bone(root, target, 0.3, 0.28, root + Vector3(0.5, -0.5, 0.2))
	assert_almost_eq(root.distance_to(elbow), 0.3, 1e-4)
	assert_almost_eq(elbow.distance_to(target), 0.28, 1e-3)
	# локоть отклонён в сторону полюса
	assert_gt(elbow.x, 0.15)


func test_out_of_reach_points_to_target() -> void:
	var root := Vector3.ZERO
	var target := Vector3(0, 0, -2)
	var elbow := IK.two_bone(root, target, 0.3, 0.3, Vector3(0, -1, 0))
	assert_almost_eq(elbow.z, -0.3, 0.01)
	var hand := IK.clamp_reach(root, target, 0.6)
	assert_almost_eq(hand.length(), 0.6, 1e-5)

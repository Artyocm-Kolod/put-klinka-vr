extends GutTest
## Размеры и масса оружия по ТЗ, места хвата.


func test_katana_dimensions() -> void:
	var s := WeaponSpec.make("katana")
	assert_almost_eq(s.length(), 1.0, 0.04, "общая длина ~100 см")
	assert_almost_eq(s.tip_u - s.guard_u, 0.70, 0.02, "нагаса (клинок от цубы до острия) ~70 см")
	var handle := s.handle_u1 - s.handle_u0
	assert_between(handle, 0.25, 0.28, "рукоять 25–28 см")
	assert_true(s.has_guard)
	assert_between(s.mass, 0.9, 1.4)
	# ЦМ катаны — на клинке недалеко от цубы
	assert_between(s.com_u, 0.03, 0.25)


func test_glaive_dimensions() -> void:
	for id in ["glaive", "glaive_hook"]:
		var s := WeaponSpec.make(id)
		assert_between(s.length(), 2.0, 2.4, id + ": общая длина 2–2,4 м")
		assert_between(s.blade_u1 - s.blade_u0, 0.45, 0.60, id + ": клинок 45–60 см")
		assert_true(s.free_grip, id + ": хват в любой точке")
		assert_gt(s.mass, 1.8)
	assert_true(WeaponSpec.make("glaive_hook").has_hook)
	assert_false(WeaponSpec.make("glaive").has_hook)


func test_inertia_is_positive_and_long_axis_small() -> void:
	for id in ["katana", "bokken", "iaito", "kodachi", "glaive"]:
		var s := WeaponSpec.make(id)
		assert_gt(s.inertia.x, 0.0)
		assert_gt(s.inertia.y, 0.0)
		assert_gt(s.inertia.z, 0.0)
		assert_lt(s.inertia.z, s.inertia.x, id + ": вокруг продольной оси инерция меньше")


func test_katana_slots_and_free_glaive() -> void:
	var k := WeaponSpec.make("katana")
	assert_eq(k.grip_u_for(-0.06, []), k.grip_slots[0])
	assert_eq(k.grip_u_for(-0.06, [k.grip_slots[0]]), k.grip_slots[1], "место у цубы занято — к касире")
	var g := WeaponSpec.make("glaive")
	assert_almost_eq(g.grip_u_for(-0.83, []), -0.83, 1e-6)
	assert_almost_eq(g.grip_u_for(5.0, []), g.tip_u - 0.02, 1e-6)


func test_can_grab_only_near_weapon() -> void:
	var g := WeaponSpec.make("glaive")
	assert_true(g.can_grab_at(Vector3(0.05, 0.0, 1.0)), "у древка")
	assert_false(g.can_grab_at(Vector3(0.4, 0.0, 1.0)), "далеко от древка")


func test_edge_points_down_from_axis() -> void:
	var k := WeaponSpec.make("katana")
	var u := (k.edge_u0 + k.edge_u1) * 0.5
	assert_lt(k.edge_point(u).y, k.blade_center(u).y, "лезвие на стороне -Y")

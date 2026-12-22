extends GutTest
## Взять оружие издалека: прицел, полёт в ладонь, отказ, запреты.

const DT := 1.0 / 90.0

var left: HandState
var right: HandState
var grab: GrabController
var remote: RemoteGrab


func before_each() -> void:
	left = HandState.new(HandState.LEFT)
	right = HandState.new(HandState.RIGHT)
	for h: HandState in [left, right]:
		h.tracked = true
		h.xform = Transform3D(Basis(), Vector3(0.2 if h == right else -0.2, 1.1, -0.2))
		h.aim = Transform3D(Basis(Vector3.UP, PI), h.xform.origin)   # смотрят назад, мимо
	grab = GrabController.new()
	add_child_autofree(grab)
	grab.setup(left, right)
	remote = RemoteGrab.new()
	add_child_autofree(remote)
	remote.setup(grab)
	grab.set_process(false)
	remote.set_process(false)       # кадры подаёт тест


func _weapon(id: String, at: Vector3) -> Weapon:
	var w := Weapon.new()
	add_child_autofree(w)
	w.setup(WeaponSpec.make(id), true)
	grab.register_weapon(w)
	# стоит вертикально, как на стойке
	w.rest_at(Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)), at))
	return w


func _aim(h: HandState, at: Vector3) -> void:
	h.aim = Transform3D(Basis.looking_at(at - h.xform.origin, Vector3.UP), h.xform.origin)


func _frame(n := 1) -> void:
	for i in range(n):
		left.update_edges()
		right.update_edges()
		grab._process(DT)
		remote._process(DT)


func test_glaive_flies_from_across_the_hall() -> void:
	var w := _weapon("glaive", Vector3(-1.5, 1.7, -4.0))
	_aim(right, Vector3(-1.45, 1.2, -4.0))
	_frame()
	assert_eq(remote.targets.get(HandState.RIGHT), w, "оружие под прицелом")
	assert_not_null(w.mesh_instance.material_overlay, "подсвечено")
	right.grip = 1.0
	_frame(int(RemoteGrab.FLIGHT / DT) + 3)
	assert_eq(grab.weapon_in(HandState.RIGHT), w, "в руке")
	var local := w.pose().affine_inverse() * right.xform.origin
	assert_almost_eq(-local.z, w.spec.front_u, 0.01, "держит за середину древка")
	assert_lt(Vector2(local.x, local.y).length(), 0.01, "древко в кулаке")
	assert_gt((-w.pose().basis.z).dot(-right.xform.basis.z), 0.99, "клинок вперёд")
	_frame()
	assert_null(w.mesh_instance.material_overlay, "подсветка снята")


func test_sword_lands_hilt_first_in_either_hand() -> void:
	for h: HandState in [left, right]:
		var w := _weapon("katana", Vector3(1.0, 1.0, -3.0))
		_aim(h, Vector3(1.0, 1.0, -3.0))
		h.grip = 1.0
		_frame(30)
		assert_eq(grab.weapon_in(h.side), w)
		assert_almost_eq(-(w.pose().affine_inverse() * h.xform.origin).z, w.spec.grip_slots[0], 0.01, "у цубы")
		h.grip = 0.0
		_frame(2)
		grab.unregister_weapon(w)


func test_letting_go_midway_sends_it_back() -> void:
	var w := _weapon("katana", Vector3(1.0, 1.0, -3.0))
	var home := w.global_transform
	_aim(right, home.origin)
	right.grip = 1.0
	_frame(8)
	assert_gt(w.global_position.distance_to(home.origin), 0.2, "летит")
	right.grip = 0.0
	_frame(2)
	assert_lt(w.global_position.distance_to(home.origin), 0.001, "вернулся на место")
	assert_true(w.freeze)
	assert_false(grab.is_holding(HandState.RIGHT))


func test_nothing_is_pulled_when_it_should_not_be() -> void:
	var w := _weapon("katana", Vector3(0.0, 1.0, -3.0))
	_aim(right, Vector3(2.0, 1.0, -3.0))
	assert_null(remote.find_target(HandState.RIGHT), "мимо")
	_aim(right, w.global_position)
	assert_eq(remote.find_target(HandState.RIGHT), w)
	remote.busy = func(_s: int) -> bool: return true
	assert_null(remote.find_target(HandState.RIGHT), "рука показывает на меню")
	remote.busy = Callable()
	remote.allows = func(_w: Weapon) -> bool: return false
	assert_null(remote.find_target(HandState.RIGHT), "режим запрещает")
	remote.allows = Callable()
	remote.enabled = false
	assert_null(remote.find_target(HandState.RIGHT), "выключено")
	remote.enabled = true
	right.grip = 1.0
	_frame(2)
	remote.flights.clear()
	assert_null(remote.find_target(HandState.RIGHT), "кулак уже сжат — только новое нажатие")


## Одна рука держит глефу, вторая ищет древко: чужой меч прилететь не должен.
func test_second_hand_does_not_summon_another_weapon() -> void:
	var pole := _weapon("glaive", Vector3(0, 1.7, -3.0))
	_aim(right, Vector3(0, 1.2, -3.0))
	right.grip = 1.0
	_frame(30)
	assert_eq(grab.weapon_in(HandState.RIGHT), pole)
	var sword := _weapon("katana", Vector3(-1.0, 1.0, -3.0))
	_aim(left, sword.global_position)
	left.grip = 1.0
	_frame(30)
	assert_false(sword.is_held())


func test_touching_still_grabs_at_once() -> void:
	var w := _weapon("katana", right.xform.origin + Vector3(0, 0.055, 0))
	right.grip = 1.0
	_frame()
	assert_eq(grab.weapon_in(HandState.RIGHT), w)
	assert_true(remote.flights.is_empty())

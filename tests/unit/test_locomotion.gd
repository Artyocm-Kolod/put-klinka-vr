extends GutTest
## Ходьба стиком: направление, стены, поворот, меню.

const DT := 1.0 / 90.0

var rig: DesktopRig
var walk: Locomotion
var hall: Hall


func before_each() -> void:
	hall = Hall.new()
	autofree(hall)
	rig = DesktopRig.new()
	add_child_autofree(rig)
	rig.scripted = true
	rig.set_process(false)
	rig._pitch = 0.0
	walk = Locomotion.new()
	add_child_autofree(walk)
	walk.setup(rig, hall)
	walk.set_process(false)
	rig.place_player(Vector3.ZERO, Vector3.FORWARD)
	rig._process(DT)


func _go(side: int, stick: Vector2, seconds: float) -> void:
	rig.get_hand(side).stick = stick
	for i in range(int(seconds / DT)):
		walk._process(DT)
		rig._process(DT)
	rig.get_hand(side).stick = Vector2.ZERO
	for i in range(40):
		walk._process(DT)


func test_walks_where_the_head_looks() -> void:
	_go(HandState.LEFT, Vector2(0, 1), 1.0)
	var p := rig.head_xform().origin
	assert_almost_eq(p.z, -1.6, 0.15, "вперёд со скоростью 1,6 м/с")
	assert_almost_eq(p.x, 0.0, 0.01)
	assert_almost_eq(p.y, rig.eye_height, 0.001, "по полу")
	rig.place_player(Vector3.ZERO, Vector3.RIGHT)
	rig._process(DT)
	_go(HandState.LEFT, Vector2(0, 1), 1.0)
	assert_gt(rig.head_xform().origin.x, 1.4, "повернулся — идёт вправо")
	rig.place_player(Vector3.ZERO, Vector3.FORWARD)
	rig._process(DT)
	_go(HandState.LEFT, Vector2(1, 0), 1.0)
	assert_gt(rig.head_xform().origin.x, 1.4, "боком вправо")


func test_stops_at_the_wall_and_leaves_it() -> void:
	_go(HandState.LEFT, Vector2(0, 1), 6.0)
	assert_almost_eq(rig.head_xform().origin.z, hall.z_min + Locomotion.WALL, 0.01)
	_go(HandState.LEFT, Vector2(0, -1), 1.0)
	assert_gt(rig.head_xform().origin.z, hall.z_min + 1.5)


func test_right_stick_turns_once_per_push() -> void:
	_go(HandState.RIGHT, Vector2(1, 0), 0.5)
	rig._process(DT)
	var f := BodyMetrics.head_forward(rig.head_xform())
	assert_almost_eq(rad_to_deg(Vector3.FORWARD.signed_angle_to(f, Vector3.UP)), -45.0, 0.5)
	assert_lt(Vector2(rig.head_xform().origin.x, rig.head_xform().origin.z).length(), 0.01, "остался на месте")


func test_small_push_and_menu_do_not_move() -> void:
	_go(HandState.LEFT, Vector2(0.1, 0.12), 1.0)
	assert_lt(rig.head_xform().origin.length() - rig.eye_height, 0.001, "дрожь стика")
	walk.blocked = func(side: int) -> bool: return side == HandState.LEFT
	_go(HandState.LEFT, Vector2(0, 1), 1.0)
	assert_almost_eq(rig.head_xform().origin.z, 0.0, 0.001, "стик листает меню")
	walk.blocked = Callable()
	walk.speed = 0.0
	_go(HandState.LEFT, Vector2(0, 1), 1.0)
	assert_almost_eq(rig.head_xform().origin.z, 0.0, 0.001, "выключено")


func test_sticks_can_be_swapped() -> void:
	walk.swapped = true
	_go(HandState.RIGHT, Vector2(0, 1), 1.0)
	assert_lt(rig.head_xform().origin.z, -1.3)

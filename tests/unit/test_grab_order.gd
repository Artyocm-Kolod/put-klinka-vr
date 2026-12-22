extends GutTest
## Каким бы порядком и местом рук ни взяли меч, он не переворачивается.

const DT := 1.0 / 90.0

var left: HandState
var right: HandState
var grab: GrabController


func before_each() -> void:
	left = HandState.new(HandState.LEFT)
	right = HandState.new(HandState.RIGHT)
	grab = GrabController.new()
	add_child_autofree(grab)
	grab.setup(left, right)
	grab.enabled = false            # кадры подаёт тест


func _weapon(id: String, xf: Transform3D) -> Weapon:
	var w := Weapon.new()
	add_child_autofree(w)
	w.setup(WeaponSpec.make(id), true)
	w.global_transform = xf
	grab.register_weapon(w)
	return w


## Кадр как в игре: физика по прошлой цели, затем новые позы рук и отрисовка.
func _frame(poses: Dictionary) -> void:
	await wait_physics_frames(1)
	for side in poses:
		TestBot.set_hand(grab.hands[side], poses[side], DT)
	grab._update_targets(DT)


## Меч висит перед игроком, руки берут его в любом порядке — остриё всегда
## смотрит от рукояти вперёд, правая рука у цубы.
func test_grab_order_never_flips_the_sword() -> void:
	var xf := Transform3D(Basis(Vector3.RIGHT, 0.4), Vector3(0.0, 1.1, -0.4))
	for order in [[HandState.RIGHT, HandState.LEFT], [HandState.LEFT, HandState.RIGHT]]:
		for gap in [0, 20]:                 # сразу или с паузой
			for left_u in [-0.215, -0.10]:   # левая у касиры или у середины рукояти
				var w := _weapon("katana", xf)
				var poses := {
					HandState.RIGHT: Transform3D(xf.basis, xf * WeaponSpec.point_at(left_u + 0.12)),
					HandState.LEFT: Transform3D(xf.basis, xf * WeaponSpec.point_at(left_u)),
				}
				for s in poses:
					TestBot.set_hand(grab.hands[s], poses[s], 0.0)
				grab.grab(order[0], w)
				for i in range(gap):
					await _frame(poses)
				grab.grab(order[1], w)
				for i in range(20):
					await _frame(poses)
				var name := "порядок %s пауза %d левая %.2f" % [order, gap, left_u]
				assert_lt((-w.pose().basis.z).angle_to(-xf.basis.z), 0.02, name)
				assert_almost_eq(float(w.holders[HandState.RIGHT]["u"]), -0.055, 1e-4, name)
				assert_almost_eq(float(w.holders[HandState.LEFT]["u"]), -0.215, 1e-4, name)
				grab.release(HandState.LEFT)
				grab.release(HandState.RIGHT)
				grab.unregister_weapon(w)
				w.queue_free()

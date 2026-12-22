extends GutTest
## Иай в настоящем приложении: бот берёт рукоять и ножны, обнажает, рубит,
## стряхивает и вкладывает меч.

var app: Node3D
var bot: AppDriver
var _old_path := ""
var _old_data := {}
var _clock := 0.0


func before_all() -> void:
	Engine.max_fps = 90
	_old_path = Store.save_path
	_old_data = Store.data
	Store.save_path = "user://test_iai_save.json"
	Store.data = SaveSchema.default_data()
	Store.profile()["calibrated"] = true
	Store.set_setting("iai_speed", 1.0)
	app = load("res://main/main.tscn").instantiate()
	add_child(app)
	bot = AppDriver.new()
	add_child(bot)
	bot.setup(app)
	await wait_physics_frames(3)


func after_all() -> void:
	bot.free()
	app.free()
	Store.data = _old_data
	Store.save_path = _old_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_iai_save.json"))
	Engine.max_fps = 0


func _mode() -> IaiMode:
	return app.mode as IaiMode


func _play(id: String) -> void:
	app.start_iai(id)
	await wait_physics_frames(3)
	assert_eq(_mode().state, FormMode.Stage.DEMO, "сначала показ")
	assert_eq(_mode().saya.state, Saya.St.IN, "меч на поясе")
	bot.use_iai(_mode().iai)
	_clock = 0.0
	_mode().set_state(FormMode.Stage.FLOW)
	bot.follow = func() -> float:
		var s := _mode().session
		_clock = minf(_clock + get_process_delta_time() * s.speed, float(s.beat()["t1"]))
		return _clock
	assert_true(await bot.wait_for(func() -> bool: return _mode().session.finished, _mode().form.duration() + 15.0), id + " дошла до конца")
	bot.follow = Callable()
	gut.p("%s: %.0f %s" % [id, _mode().session.score(), _mode().session.errors()])


func test_full_chain() -> void:
	await _play("i_kiri")
	assert_gt(_mode().session.score(), 80.0)
	assert_eq(_mode().saya.state, Saya.St.IN, "меч снова в ножнах")
	assert_eq(int(Store.technique_stats("iai/i_kiri")["attempts"]), 1, "итог записан")
	assert_eq(str(Store.data["history"].back()["kind"]), "iai")
	# тесная комната: A возвращает в начало без шагов назад
	bot.student = null
	app.rig.global_position += Vector3(0.9, 0, 0.7)
	app.rig.get_hand(HandState.RIGHT).ax = true
	await wait_physics_frames(3)
	app.rig.get_hand(HandState.RIGHT).ax = false
	var p := _mode().stage.affine_inverse() * _mode().head().origin
	assert_lt(Vector2(p.x, p.z).length(), 0.05, "снова на исходной точке")
	assert_false(_mode().session.finished, "форма началась заново")


func test_form_with_turns_for_left_hander() -> void:
	app.set_left_handed(true)
	await _play("seitei_08")
	assert_gt(_mode().session.score(), 94.0)
	assert_eq(_mode().session.errors(), [] as Array[Dictionary], "на тибури рука взяла ножны, а не рукоять")
	assert_gt(_mode().saya.rest.origin.x, _mode().metrics.body_frame(_mode().head()).origin.x, "ножны справа")
	bot.student = null
	app.set_left_handed(false)


## Рука тянет меч вбок: пока клинок в ножнах, он не выходит, кисть остаётся на рукояти.
func test_sword_is_held_by_the_saya() -> void:
	app.start_iai("i_noto")
	bot.student = null
	await wait_physics_frames(3)
	var w: Weapon = _mode()._sword
	var hilt := w.pose() * WeaponSpec.point_at(-0.055)
	app.rig.set_hand_xform(HandState.RIGHT, Transform3D(w.pose().basis, hilt))
	app.rig.get_hand(HandState.RIGHT).grip = 0.0
	await wait_physics_frames(3)
	app.rig.get_hand(HandState.RIGHT).grip = 1.0
	await wait_physics_frames(3)
	assert_true(w.is_held(), "рукоять взята")
	app.rig.set_hand_xform(HandState.RIGHT, Transform3D(w.pose().basis, hilt + Vector3(0.12, 0.10, 0.0)))
	await wait_physics_frames(6)
	assert_eq(_mode().saya.state, Saya.St.IN)
	assert_lt((app.grab.hand_visual_xform(HandState.RIGHT) as Transform3D).origin.distance_to(w.pose() * WeaponSpec.point_at(-0.055)), 0.03, "кисть на рукояти")
	app.rig.get_hand(HandState.RIGHT).grip = 0.0
	await wait_physics_frames(4)
	assert_false(w.is_held())
	assert_true(w.freeze, "отпущенный меч остаётся в ножнах")


## Притянуть глефу со стойки из начальной точки и пройтись с ней по залу.
func test_reach_the_glaive_and_walk() -> void:
	app.start_mode("free")
	bot.student = null
	app.rig.get_hand(HandState.RIGHT).grip = 0.0
	await wait_physics_frames(3)
	var pole: Weapon = app.weapons[3]
	var from := Vector3(0.2, 1.1, app.rig.global_position.z - 0.2)
	var mid := pole.pose() * WeaponSpec.point_at(-0.6)
	assert_gt(from.distance_to(mid), 0.9, "рукой не достать")
	app.rig.set_hand_xform(HandState.RIGHT, Transform3D(Basis.looking_at(mid - from, Vector3.UP), from))
	await wait_physics_frames(2)
	app.rig.get_hand(HandState.RIGHT).grip = 1.0
	assert_true(await bot.wait_for(func() -> bool: return pole.is_held(), 2.0), "глефа в руке")
	var z: float = app.rig.global_position.z
	app.rig.get_hand(HandState.LEFT).stick = Vector2(0, -1)
	await get_tree().create_timer(1.0).timeout
	app.rig.get_hand(HandState.LEFT).stick = Vector2.ZERO
	assert_gt(app.rig.global_position.z, z + 1.0, "отошёл от стойки")
	app.rig.get_hand(HandState.RIGHT).grip = 0.0
	await wait_physics_frames(3)


func test_leaving_takes_the_saya_off() -> void:
	app.start_iai("seitei_07")
	await wait_physics_frames(3)
	var w: Weapon = _mode()._sword
	var node := _mode()._saya_node
	assert_eq(_mode()._teki.size(), 3)
	app.start_mode("free")
	await wait_physics_frames(3)
	assert_false(is_instance_valid(node))
	assert_false(app.grab.guides.has(w))
	assert_false(app.grab.veto.is_valid())

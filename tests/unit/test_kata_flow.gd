extends GutTest
## Ката с партнёром в настоящем приложении: бот ведёт контроллеры, партнёр —
## физическое оружие.

var app: Node3D
var bot: AppDriver
var _old_path := ""
var _old_data := {}


func before_all() -> void:
	Engine.max_fps = 90
	_old_path = Store.save_path
	_old_data = Store.data
	Store.save_path = "user://test_kata_save.json"
	Store.data = SaveSchema.default_data()
	Store.profile()["calibrated"] = true
	Store.set_setting("kata_speed", 1.0)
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
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_kata_save.json"))
	Engine.max_fps = 0


func _mode() -> KataMode:
	return app.mode as KataMode


## Партнёр ждёт в стойке, ученик идёт по часам формы.
func _play(form_id: String, state: KataMode.Stage) -> void:
	app.start_kata(form_id)
	await wait_physics_frames(3)
	assert_eq(_mode().state, KataMode.Stage.DEMO, "сначала показ")
	await bot.grab_sword()
	assert_not_null(_mode().held_weapon(), "оружие взято: " + form_id)
	var form := _mode().form
	bot.use_technique(form.shi)
	_mode().set_state(state)
	bot.follow = func() -> float: return _mode().session.t
	assert_true(await bot.wait_for(func() -> bool: return _mode().session.finished, form.duration() + 12.0), form_id + " дошла до конца")
	bot.follow = Callable()
	gut.p("%s: %.0f %s" % [form_id, _mode().session.score(), _mode().session.errors()])


func test_katana_form_in_tempo() -> void:
	await _play("kata_1", KataMode.Stage.FLOW)
	assert_gt(_mode().session.score(), 80.0)
	var st := Store.technique_stats("pair/kata_1")
	assert_eq(int(st["attempts"]), 1, "итог записан")
	assert_eq(str(Store.data["history"].back()["kind"]), "pair")


func test_parry_meets_real_steel() -> void:
	await _play("waza_uchiotoshi", KataMode.Stage.FLOW)
	assert_gt(_mode().session.score(), 70.0)
	var parry := _mode().session.results.filter(func(r: Dictionary) -> bool: return r["kind"] == "parry")
	assert_gt(float(parry[0]["q"]), 0.6, str(parry))


func test_kodachi_form_uses_short_sword() -> void:
	await _play("kodachi_1", KataMode.Stage.STEPS)
	assert_eq(_mode().held_weapon().spec.id, "kodachi")
	assert_gt(_mode().session.score(), 65.0)


func test_glaive_form() -> void:
	await _play("g_pair_beat", KataMode.Stage.FLOW)
	assert_eq(_mode().partner.spec.id, _mode().form.uchi_weapon())
	assert_gt(_mode().session.score(), 65.0)


func test_leaving_removes_the_partner() -> void:
	app.start_kata("kata_2")
	await wait_physics_frames(3)
	var p := _mode().partner
	var w := p.weapon
	app.start_mode("free")
	await wait_physics_frames(3)
	assert_false(is_instance_valid(p))
	assert_false(is_instance_valid(w))
	app.open_pairs("tachi")
	await wait_physics_frames(2)
	assert_true(app.menu_open)
	app.close_menu()

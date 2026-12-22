extends GutTest
## Сквозная проверка субури в настоящем приложении: счёт, стороны, итог,
## возврат в свободную практику. Движения подаёт бот через контроллеры.

var app: Node3D
var bot: AppDriver
var _old_path := ""
var _old_data := {}


func before_all() -> void:
	Engine.max_fps = 90
	_old_path = Store.save_path
	_old_data = Store.data
	Store.save_path = "user://test_suburi_save.json"
	Store.data = SaveSchema.default_data()
	Store.profile()["calibrated"] = true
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
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_suburi_save.json"))
	Engine.max_fps = 0


func test_suburi_session() -> void:
	Store.set_setting("suburi_id", "naname_buri")
	Store.set_setting("suburi_count", 4)
	Store.set_setting("suburi_sets", 1)
	app.start_mode("suburi")
	await wait_physics_frames(2)
	var m := app.mode as SuburiMode
	assert_not_null(m)
	if m.held_weapon() == null:
		await bot.grab_sword()
	bot.use("naname_buri")
	assert_true(await bot.wait_for(func() -> bool: return m.session.phase == SuburiSession.Phase.WORK, 6.0), "пошёл подход")
	for i in range(2):
		await bot.perform()
	assert_eq(m.session.phase, SuburiSession.Phase.DONE)
	var s := m.session.summary()
	gut.p("субури: %s" % [s])
	assert_eq(s["reps"], 4)
	assert_eq(s["sides"]["right"]["reps"], 2)
	assert_eq(s["sides"]["left"]["reps"], 2)
	assert_gt(float(s["score"]), 85.0)
	await wait_process_frames(2)
	assert_eq(int(Store.technique_stats("naname_buri")["side"]["left"][0]), 2)
	assert_eq(Store.data["history"].back()["kind"], "suburi")


func test_back_to_free_practice() -> void:
	bot.student = null               # иначе бот продолжит вести голову
	app.start_mode("free")
	await wait_physics_frames(2)
	assert_almost_eq(app.rig.head_xform().origin.z, app.hall.player_spot.z, 0.01)
	for w in app.weapons:
		assert_true(w.freeze, "оружие на стойках")

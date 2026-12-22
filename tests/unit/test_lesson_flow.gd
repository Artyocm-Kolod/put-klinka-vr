extends GutTest
## Сквозная проверка настоящего приложения без шлема: меню, урок, стойка,
## запись статистики. Движения подаёт бот через контроллеры.

var app: Node3D
var bot: AppDriver
var _old_path := ""
var _old_data := {}


func before_all() -> void:
	Engine.max_fps = 90
	_old_path = Store.save_path
	_old_data = Store.data
	Store.save_path = "user://test_lesson_save.json"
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
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_lesson_save.json"))
	Engine.max_fps = 0


func _lesson() -> LessonMode:
	return app.mode as LessonMode


func test_menu_screens_build() -> void:
	app.open_menu()
	for s in [app.menu.main_screen, app.menu.categories_screen, app.menu.concepts_screen, app.menu.suburi_screen]:
		app.menu.show_screen(s)
		await wait_process_frames(1)
	for cat in TechniqueSchema.CATEGORIES:
		app.menu.show_screen(app.menu.technique_list.bind(cat))
		await wait_process_frames(1)
	for id in TechniqueLibrary.shared().order:
		app.menu.show_screen(app.menu.technique_card.bind(id))
	await wait_process_frames(1)
	assert_not_null(app.menu.content)
	app.close_menu()


func test_lesson_scores_a_real_swing() -> void:
	app.start_lesson("men")
	await wait_physics_frames(3)
	assert_true(app.mode is LessonMode)
	assert_eq(_lesson().state, LessonMode.Stage.DEMO)
	await bot.grab_sword()
	assert_not_null(_lesson().held_weapon(), "меч в руках")
	bot.use("men")
	await bot.press("by")
	assert_eq(_lesson().state, LessonMode.Stage.TRY)
	await bot.perform()
	assert_gt(_lesson().instructor.player.time, 1.5, "призрак прошёл технику вместе с учеником")
	assert_true(await bot.wait_for(func() -> bool: return not _lesson().last_result.is_empty()), "оценка пришла")
	gut.p("мэн: %.1f %s" % [_lesson().last_result["score"], _lesson().last_result["parts"]])
	assert_gt(float(_lesson().last_result["score"]), 90.0)
	assert_eq(int(Store.technique_stats("men")["attempts"]), 1)
	# вторая попытка без нажатий: просто вернулся в стойку и ударил плашмя
	_lesson().last_result = {}
	await wait_seconds(LessonMode.REARM + 0.3)
	bot.use("men", {"roll_deg": 0.0, "stop_offset": -0.4})
	await bot.perform()
	assert_true(await bot.wait_for(func() -> bool: return not _lesson().last_result.is_empty()), "вторая оценка")
	assert_has(TestStudent.codes(_lesson().last_result), "stop_low")
	assert_eq(int(Store.technique_stats("men")["attempts"]), 2)


func test_kamae_lesson() -> void:
	app.start_lesson("jodan_left")
	await wait_process_frames(2)
	if _lesson().held_weapon() == null:
		await bot.grab_sword()
	bot.use("jodan_left")
	bot.t = bot.student.technique.duration()
	await bot.press("by")
	assert_true(await bot.wait_for(func() -> bool: return not _lesson().last_result.is_empty(), 6.0), "стойка засчитана")
	assert_gt(float(_lesson().last_result["score"]), 85.0)


func test_lost_sword_comes_back() -> void:
	app.start_lesson("chudan")
	await wait_process_frames(2)
	bot.student = null
	for s in [HandState.LEFT, HandState.RIGHT]:
		app.rig.get_hand(s).grip = 0.0
	await wait_seconds(StageMode.LOST_TIME + 0.6)
	var w := _lesson().find_sword()
	assert_true(w.freeze, "меч снова висит перед учеником")
	assert_lt(w.global_position.distance_to(_lesson().stage.origin + Vector3.UP * 1.15), 0.7)
	app.return_weapons()
	assert_lt(w.global_position.distance_to(_lesson().stage.origin + Vector3.UP * 1.15), 0.7, "«на стойку» в уроке не уносит меч")


func test_neighbours_views_and_settings() -> void:
	app.start_lesson("chudan")
	for i in range(TechniqueLibrary.shared().of_weapon("katana").size()):
		_lesson()._neighbour(1)
		await wait_process_frames(1)
	assert_eq(_lesson().technique_id, "chudan", "полный круг по списку")
	for v in Instructor.VIEWS:
		_lesson().instructor.set_view(v[0])
		await wait_process_frames(1)
	app.set_left_handed(true)
	assert_true(_lesson().technique.is_mirrored)
	app.set_left_handed(false)
	app.set_hall("euro")
	await wait_physics_frames(2)
	assert_true(app.mode is LessonMode, "урок пережил смену зала")
	app.set_hall("dojo")
	await wait_physics_frames(2)

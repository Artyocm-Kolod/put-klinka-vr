extends GutTest
## Глефа в настоящем приложении: урок, скольжение, смена рук, повторы на
## счёт. Руки двигает бот через контроллеры, хват считает игра.

var app: Node3D
var bot: AppDriver
var _old_path := ""
var _old_data := {}


func before_all() -> void:
	Engine.max_fps = 90
	_old_path = Store.save_path
	_old_data = Store.data
	Store.save_path = "user://test_glaive_save.json"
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
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_glaive_save.json"))
	Engine.max_fps = 0


func after_each() -> void:
	bot.student = null
	for s in [HandState.LEFT, HandState.RIGHT]:
		app.rig.get_hand(s).grip = 0.0
		app.rig.get_hand(s).trigger = 0.0


func _try(id: String) -> Dictionary:
	app.start_lesson(id)
	await wait_physics_frames(4)
	var lesson := app.mode as LessonMode
	assert_eq(lesson.weapon_kind, "glaive")
	await bot.grab_sword()
	assert_not_null(lesson.held_weapon(), id + ": глефа в руках")
	bot.use(id)
	await bot.press("by")
	await bot.perform()
	assert_true(await bot.wait_for(func() -> bool: return not lesson.last_result.is_empty()), id + ": оценка пришла")
	gut.p("%s: %s" % [id, lesson.last_result.get("parts")])
	return lesson.last_result


func test_cut_lesson() -> void:
	var r := await _try("g_cut_over")
	assert_gt(float(r["score"]), 88.0)
	assert_gt(float(r["parts"]["grip"]), 0.9)


func test_sliding_lesson() -> void:
	var r := await _try("g_cut_reach")
	assert_gt(float(r["parts"]["grip"]), 0.8, "рука съехала по древку")
	assert_gt(float(r["score"]), 80.0)


func test_change_lead_lesson() -> void:
	var r := await _try("g_change_lead")
	assert_gt(float(r["parts"]["grip"]), 0.7, "руки поменялись местами")


func test_long_grip_lesson() -> void:
	var r := await _try("g_slide_long")
	assert_gt(float(r["parts"]["grip"]), 0.8, "руки ушли к пятке по очереди")


func test_hook_lesson_gives_the_hooked_glaive() -> void:
	app.start_lesson("g_hook_weapon")
	await wait_physics_frames(4)
	assert_eq((app.mode as LessonMode).spec.id, "glaive_hook")
	assert_eq((app.mode as LessonMode).find_sword().spec.id, "glaive_hook")
	app.start_lesson("men")
	await wait_physics_frames(4)
	assert_eq((app.mode as LessonMode).weapon_kind, "katana", "урок катаны возвращает меч")


func test_drill_counts_reps() -> void:
	Store.set_setting("suburi_id", "g_drill_sides")
	Store.set_setting("suburi_count", 2)
	Store.set_setting("suburi_sets", 1)
	app.start_mode("suburi")
	await wait_physics_frames(3)
	var m := app.mode as SuburiMode
	await bot.grab_sword()
	bot.use("g_drill_sides")
	assert_true(await bot.wait_for(func() -> bool: return m.session.phase == SuburiSession.Phase.WORK, 6.0))
	await bot.perform()
	var s := m.session.summary()
	gut.p("повторы: %s" % [s])
	assert_eq(s["reps"], 2)
	assert_eq(s["clean"], 2)
	assert_true(s["sides"].has("right") and s["sides"].has("left"))

extends Node
## Снимки урока и субури глазами ученика (бот вместо шлема).
## godot --path . --xr-mode off res://tools/dev/lesson_shots.tscn -- <папка>

var out_dir := "user://lesson"
var app: Node3D
var bot: AppDriver
var side_cam: Camera3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	Engine.max_fps = 90
	Store.save_path = "user://lesson_shots.json"
	Store.data = SaveSchema.default_data()
	Store.profile()["calibrated"] = true
	app = load("res://main/main.tscn").instantiate()
	add_child(app)
	bot = AppDriver.new()
	add_child(bot)
	bot.setup(app)
	app.rig.camera.fov = 95.0
	side_cam = Camera3D.new()
	side_cam.fov = 75.0
	add_child(side_cam)
	await _wait(0.2)
	await _menus()
	await _lesson()
	await _suburi()
	get_tree().quit()


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))


func _menus() -> void:
	var m: MenuHub = app.menu
	app.open_menu()
	await _wait(0.15)
	for s in [["m1_main", m.main_screen], ["m2_cats", m.categories_screen], ["m3_list", m.technique_list.bind("cuts")],
			["m4_card", m.technique_card.bind("kesa_giri_right")], ["m5_suburi", m.suburi_screen], ["m6_concepts", m.concepts_screen]]:
		m.show_screen(s[1])
		await _wait(0.12)
		m.viewport.get_texture().get_image().save_png(out_dir.path_join(s[0] + ".png"))
	app.close_menu()


func _lesson() -> void:
	app.start_lesson("kesa_giri_right")
	await _wait(0.1)
	var l := app.mode as LessonMode
	await _shot("l0_offer")
	await bot.grab_sword()
	bot.use("kesa_giri_right")
	for v in ["back", "mirror", "side"]:
		l.instructor.set_view(v)
		l.instructor.player.playing = false
		l.instructor.player.time = 1.55
		await _wait(0.05)
		await _shot("l1_" + v)
	l.instructor.set_view("back")
	await bot.press("by")
	await _shot("l2_try")
	bot.student.roll_deg = 0.0
	bot.student.stop_offset = -0.35
	bot.perform()
	await _wait(2.3)
	await _shot("l3_swing")
	await bot.wait_for(func() -> bool: return not l.last_result.is_empty())
	await _wait(0.15)
	await _shot("l4_result")
	side_cam.look_at_from_position(l.stage * Vector3(-2.2, 1.7, 0.9), l.stage * Vector3(0.3, 1.1, -0.9))
	side_cam.make_current()
	await _wait(0.05)
	await _shot("l5_side")
	l.panel.viewport.get_texture().get_image().save_png(out_dir.path_join("l6_panel.png"))
	app.rig.camera.make_current()
	app.start_lesson("waki_gamae")
	bot.use("waki_gamae")
	await bot.press("by")
	bot.t = 0.0
	await _wait(0.1)
	await _shot("l7_kamae")


func _suburi() -> void:
	Store.set_setting("suburi_id", "sayu_men")
	Store.set_setting("suburi_count", 4)
	Store.set_setting("suburi_sets", 1)
	app.start_mode("suburi")
	bot.use("sayu_men")
	var m := app.mode as SuburiMode
	await bot.wait_for(func() -> bool: return m.session.phase == SuburiSession.Phase.WORK)
	await bot.perform()
	await _shot("s1_work")
	await bot.perform()
	await _wait(0.1)
	await _shot("s2_done")
	m.panel.viewport.get_texture().get_image().save_png(out_dir.path_join("s3_panel.png"))

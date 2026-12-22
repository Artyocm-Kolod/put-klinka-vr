extends Node
## Снимки режимов глазами ученика (бот вместо шлема).
## godot --path . --xr-mode off res://tools/dev/lesson_shots.tscn -- <папка> [menus,lesson,suburi,cutting,glaive,kata,spar,iai,reach]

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
	var parts := args[1].split(",") if args.size() > 1 else PackedStringArray(["menus", "lesson", "suburi", "cutting"])
	for p in parts:
		await call("_" + p)
	get_tree().quit()


func _cutting() -> void:
	Store.set_setting("cut_drill", "lines")
	app.start_mode("cutting")
	await _wait(0.1)
	var m := app.mode as CuttingMode
	await bot.grab_sword()
	bot.use("kesa_giri_right")
	bot.student.place = m.stage * Transform3D(Basis(), Vector3(0, 0, 0.32))
	await _wait(0.1)
	await _shot("c0_ready")
	bot.perform()
	await bot.wait_for(func() -> bool: return m.pieces.size() > 1)
	await _wait(0.12)
	await _shot("c1_cut")
	side_cam.look_at_from_position(m.stage * Vector3(-1.5, 1.5, 0.1), m.stage * Vector3(0.0, 1.1, -1.1))
	side_cam.make_current()
	await _wait(0.12)
	await _shot("c2_side")
	app.rig.camera.make_current()
	bot.student = null
	for s in [HandState.LEFT, HandState.RIGHT]:
		app.rig.get_hand(s).grip = 0.0
	Store.set_setting("cut_weapon", "glaive")
	Store.set_setting("cut_drill", "reach")
	app.start_mode("cutting")
	(app.mode as CuttingMode).drill.index = 1
	(app.mode as CuttingMode).new_mat()
	await _wait(0.2)
	app.rig._pitch = -0.35
	await _wait(0.05)
	await _shot("c3_glaive_low")
	app.rig._pitch = 0.0
	app.menu.show_screen(app.menu.cutting_screen)
	app.open_menu()
	app.menu.show_screen(app.menu.cutting_screen)
	await _wait(0.15)
	app.menu.viewport.get_texture().get_image().save_png(out_dir.path_join("c4_menu.png"))
	app.close_menu()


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


func _glaive() -> void:
	app.start_lesson("g_cut_diag_right")
	await _wait(0.1)
	var l := app.mode as LessonMode
	await _shot("g0_offer")
	await bot.grab_sword()
	bot.use("g_cut_diag_right")
	l.instructor.player.playing = false
	l.instructor.player.time = 1.5
	await _wait(0.05)
	await _shot("g1_demo")
	await bot.press("by")
	await _wait(0.1)
	await _shot("g2_try")
	bot.student.stop_offset = -0.3
	bot.perform()
	await _wait(2.4)
	await _shot("g3_swing")
	await bot.wait_for(func() -> bool: return not l.last_result.is_empty())
	await _wait(0.15)
	await _shot("g4_result")
	side_cam.look_at_from_position(l.stage * Vector3(-2.4, 1.7, 1.2), l.stage * Vector3(0.3, 1.1, -0.9))
	side_cam.make_current()
	await _wait(0.05)
	await _shot("g5_side")
	l.panel.viewport.get_texture().get_image().save_png(out_dir.path_join("g6_panel.png"))
	app.rig.camera.make_current()
	bot.student = null
	Store.set_setting("lesson_weapon", "glaive")
	app.open_menu()
	for s in [["g7_menu", app.menu.categories_screen], ["g8_list", app.menu.technique_list.bind("g_combos")], ["g9_card", app.menu.technique_card.bind("g_hook_cut")]]:
		app.menu.show_screen(s[1])
		await _wait(0.15)
		app.menu.viewport.get_texture().get_image().save_png(out_dir.path_join(s[0] + ".png"))
	app.close_menu()


func _kata() -> void:
	app.start_kata("kata_1")
	await _wait(0.1)
	var m := app.mode as KataMode
	m.player.playing = false
	m.player.time = 2.05
	await _wait(0.15)
	await _shot("k0_demo")
	await bot.grab_sword()
	bot.use_technique(m.form.shi)
	m.set_state(KataMode.Stage.STEPS)
	bot.follow = func() -> float: return m.session.t
	await _wait(0.2)
	await _shot("k1_steps")
	side_cam.look_at_from_position(m.stage * Vector3(-2.6, 1.6, -0.6), m.stage * Vector3(0.0, 1.0, -0.9))
	side_cam.make_current()
	await bot.wait_for(func() -> bool: return m.session.index >= 2, 10.0)
	await _shot("k2_side_evade")
	app.rig.camera.make_current()
	await bot.wait_for(func() -> bool: return m.session.finished, 14.0)
	await _wait(0.1)
	await _shot("k3_result")
	m.panel.viewport.get_texture().get_image().save_png(out_dir.path_join("k4_panel.png"))
	bot.follow = Callable()
	app.open_menu()
	for s in [["k5_menu", app.menu.pairs_screen], ["k6_list", app.menu.pair_list.bind("tachi")]]:
		app.menu.show_screen(s[1])
		await _wait(0.15)
		app.menu.viewport.get_texture().get_image().save_png(out_dir.path_join(s[0] + ".png"))
	app.close_menu()


func _spar() -> void:
	Store.set_setting("spar_level", 3)
	for foe in ["katana", "glaive"]:
		Store.set_setting("spar_foe", foe)
		app.start_mode("sparring")
		await _wait(0.1)
		var m := app.mode as SparringMode
		if m.held_weapon() == null:
			await bot.grab_sword()
		bot.use("chudan")
		await bot.wait_for(func() -> bool: return m.phase == SparringMode.Phase.FIGHT, 6.0)
		await _shot("p0_guard_" + foe)
		await bot.wait_for(func() -> bool: return m.fighter.state == SparFighter.St.WINDUP and m.fighter.clock > m.fighter._hold * 0.8, 12.0)
		await _shot("p1_windup_" + foe)
		side_cam.look_at_from_position(m.stage * Vector3(-2.6, 1.6, -0.6), m.stage * Vector3(0.0, 1.0, -0.9))
		side_cam.make_current()
		await bot.wait_for(func() -> bool: return m.fighter.state == SparFighter.St.RECOVER, 6.0)
		await _shot("p2_side_" + foe)
		app.rig.camera.make_current()
	var last := app.mode as SparringMode
	await bot.press("by")
	await _wait(0.1)
	last.panel.viewport.get_texture().get_image().save_png(out_dir.path_join("p3_panel.png"))
	app.open_menu()
	app.menu.show_screen(app.menu.sparring_screen)
	await _wait(0.15)
	app.menu.viewport.get_texture().get_image().save_png(out_dir.path_join("p4_menu.png"))
	app.close_menu()


## Иай: показ, обнажение, ното — глазами ученика и со стороны.
func _iai() -> void:
	Store.set_setting("iai_speed", 1.0)
	app.start_iai("seitei_05")
	var m := app.mode as IaiMode
	for x in [["demo0", 1.0], ["demo1", 2.62], ["demo2", 8.0]]:
		m.player.time = float(x[1])
		m.player.playing = false
		await _wait(0.15)
		await _shot("i_" + str(x[0]))
	bot.use_iai(m.iai)
	m.set_state(FormMode.Stage.FLOW)
	var clock := [0.0]
	bot.follow = func() -> float:
		clock[0] = minf(clock[0] + get_process_delta_time(), float(m.session.beat()["t1"]))
		return clock[0]
	for x in [["ready", 0.6], ["pull", 2.25], ["cut", 2.68], ["noto", 7.3], ["push", 8.3]]:
		await bot.wait_for(func() -> bool: return float(clock[0]) >= float(x[1]), 12.0)
		await _shot("i_" + str(x[0]))
		var at := m.metrics.body_frame(m.head())
		side_cam.look_at_from_position(at * Vector3(-1.1, 0.25, -1.25), at * Vector3(0.0, -0.25, 0.0))
		side_cam.make_current()
		await _shot("i_" + str(x[0]) + "_side")
		app.rig.camera.make_current()
	bot.follow = Callable()
	bot.student = null


## Оружие издалека: подсветка, полёт, меню оружия и новые экраны.
func _reach() -> void:
	for s in [HandState.LEFT, HandState.RIGHT]:
		app.rig.get_hand(s).grip = 0.0
	app.start_mode("free")
	await _wait(0.2)
	var pole: Weapon = app.weapons[3]
	var eye: Vector3 = app.rig.head_xform().origin
	var from := eye + Vector3(0.18, -0.35, -0.35)
	var mid := pole.pose() * WeaponSpec.point_at(-0.6)
	app.rig.set_hand_xform(HandState.LEFT, Transform3D(Basis(), eye + Vector3(-0.2, -0.6, -0.2)))
	app.rig.set_hand_xform(HandState.RIGHT, Transform3D(Basis.looking_at(mid - from, Vector3.UP), from))
	await _wait(0.2)
	await _shot("r_aim")
	app.rig.get_hand(HandState.RIGHT).grip = 1.0
	await _wait(0.6)
	app.rig.set_hand_xform(HandState.RIGHT, Transform3D(Basis(Vector3.RIGHT, 0.5), from))
	await _wait(0.1)
	await _shot("r_held")
	app.rig.get_hand(HandState.LEFT).stick = Vector2(0, -1)
	await _wait(0.5)
	await _shot("r_walk")
	app.rig.get_hand(HandState.LEFT).stick = Vector2.ZERO
	app.rig.get_hand(HandState.RIGHT).grip = 0.0
	app.open_menu()
	for s in [["weapon", app.menu.weapon_screen], ["settings", app.menu.settings_screen], ["iai", app.menu.iai_screen], ["iai_list", app.menu.iai_list.bind("seitei")]]:
		app.menu.show_screen(s[1])
		await _wait(0.3)
		app.menu.viewport.get_texture().get_image().save_png(out_dir.path_join("r_menu_" + str(s[0]) + ".png"))
	app.close_menu()

extends GutTest
## Рубка в настоящем приложении: бот рубит мат контроллерами.

var app: Node3D
var bot: AppDriver
var _old_path := ""
var _old_data := {}


func before_all() -> void:
	Engine.max_fps = 90
	_old_path = Store.save_path
	_old_data = Store.data
	Store.save_path = "user://test_cut_save.json"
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
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_cut_save.json"))
	Engine.max_fps = 0


func _mode() -> CuttingMode:
	return app.mode as CuttingMode


## Встать так, чтобы мат оказался на линии удара бота.
func _stand_for(id: String, back := 0.32, props := {}) -> void:
	bot.use(id, props)
	bot.student.place = _mode().stage * Transform3D(Basis(), Vector3(0, 0, back))


func test_clean_kesa_cuts_the_mat() -> void:
	Store.set_setting("cut_drill", "lines")
	app.start_mode("cutting")
	await wait_physics_frames(3)
	await bot.grab_sword()
	assert_not_null(_mode().held_weapon())
	_stand_for("kesa_giri_right")
	await bot.perform()
	assert_eq(_mode().last_event, "cut")
	assert_eq(_mode().drill.cuts.size(), 1)
	assert_eq(_mode().pieces.size(), 2, "мат разделился надвое")
	if _mode().drill.cuts.size() > 0:
		var c: Dictionary = _mode().drill.cuts[0]
		gut.p("рез: %s" % [c])
		assert_eq(c["line"], "kesa_right")
		assert_gt(float(c["score"]), 70.0)
	var top := _mode().pieces[-1]
	await wait_seconds(0.8)
	if is_instance_valid(top):
		assert_lt((top.global_transform * top.solid.centroid()).y, 1.2, "верхняя часть упала")
	await wait_seconds(0.4)
	assert_true(_mode().pieces[-1].standing or _mode().pieces.any(func(p: MatPiece) -> bool: return p.standing), "поставлен новый мат")


func test_flat_strike_bounces_and_slow_sticks() -> void:
	app.start_mode("cutting")
	await wait_physics_frames(3)
	if _mode().held_weapon() == null:
		await bot.grab_sword()
	_stand_for("kesa_giri_right", 0.32, {"roll_deg": 70.0})
	await bot.perform()
	assert_eq(_mode().last_event, "blocked")
	assert_eq(_mode().pieces.size(), 1, "мат цел")
	assert_gt(_mode().drill.misses, 0)
	# медленный удар: клинок застревает, потом выдёргивается
	bot.student = null
	await bot.press("by")
	app.start_mode("cutting")
	await wait_physics_frames(3)
	if _mode().held_weapon() == null:
		await bot.grab_sword()
	_stand_for("kesa_giri_right", 0.32, {"speed": 0.33})
	var w := _mode().held_weapon()
	bot.perform()
	assert_true(await bot.wait_for(func() -> bool: return w.pinned, 12.0), "застрял")
	assert_eq(_mode().pieces.size(), 1, "мат цел")
	assert_true(await bot.wait_for(func() -> bool: return not w.pinned, 3.0), "выдернут")
	await wait_seconds(0.6)
	assert_lt(w.pose().origin.distance_to(w.target_xform.origin), 0.02, "меч снова в руках")


func test_glaive_program_and_exit() -> void:
	Store.set_setting("cut_weapon", "glaive")
	Store.set_setting("cut_drill", "reach")
	bot.student = null
	for s in [HandState.LEFT, HandState.RIGHT]:
		app.rig.get_hand(s).grip = 0.0
	await wait_process_frames(3)
	app.start_mode("cutting")
	await wait_physics_frames(3)
	assert_eq(_mode().drill.kind, "reach")
	var g := _mode().find_sword()
	assert_eq(g.spec.kind, "glaive")
	assert_lt(g.global_position.distance_to(_mode().stage.origin), 2.0, "глефа перед учеником")
	assert_gt(_mode().distance_to_mat("far"), _mode().distance_to_mat("high") + 0.3)
	app.start_mode("free")
	await wait_physics_frames(2)
	assert_eq(app.get_children().filter(func(n: Node) -> bool: return n is MatPiece and not n.is_queued_for_deletion()).size(), 0, "маты убраны")

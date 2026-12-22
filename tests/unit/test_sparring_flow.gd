extends GutTest
## Спарринг в настоящем приложении.

var app: Node3D
var bot: AppDriver
var _old_path := ""
var _old_data := {}


func before_all() -> void:
	Engine.max_fps = 90
	_old_path = Store.save_path
	_old_data = Store.data
	Store.save_path = "user://test_spar_save.json"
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
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_spar_save.json"))
	Engine.max_fps = 0


func _mode() -> SparringMode:
	return app.mode as SparringMode


func _begin(settings: Dictionary, stance: String) -> void:
	for k in settings:
		Store.set_setting(k, settings[k])
	app.start_mode("sparring")
	await wait_physics_frames(3)
	await bot.grab_sword()
	bot.use(stance)
	assert_true(await bot.wait_for(func() -> bool: return _mode().phase == SparringMode.Phase.FIGHT, 6.0), "бой начался")


## Стоит столбом — противник сам подходит и достаёт.
func test_opponent_attacks_and_scores() -> void:
	await _begin({"spar_weapon": "katana", "spar_foe": "katana", "spar_level": 4, "spar_kind": "fight", "spar_goal": 3}, "chudan")
	# меч в стороне, чтобы не отбить случайно
	bot.student.sway = 0.0
	bot.use("waki_gamae" if TechniqueLibrary.shared().get_technique("waki_gamae") else "chudan")
	assert_true(await bot.wait_for(func() -> bool: return _mode().referee.score[1] >= 1, 20.0), "очко противника: %s" % _mode().summary())
	assert_false(_mode().lost.is_empty(), "записано, чем достали")
	await bot.press("by")
	assert_eq(_mode().phase, SparringMode.Phase.OVER)
	assert_eq(int(Store.technique_stats("spar/katana_katana")["attempts"]), 1)


## Ученик бьёт сам: удар засчитан и очко дано после дзансина.
func test_student_scores_in_app() -> void:
	await _begin({"spar_weapon": "katana", "spar_foe": "glaive", "spar_level": 1, "spar_kind": "attack", "spar_goal": 3}, "men")
	_mode().fighter.can_defend = false
	_mode().fighter.limit = 0.0
	_mode().fighter.home = _mode().fighter.pos
	var a := SparAttack.make("men", app.metrics)
	var away := _mode().fighter.pos - _mode().forward() * (a.reach + 0.03)
	bot.student.place = Transform3D(_mode().stage.basis, away)
	await bot.perform()
	assert_true(await bot.wait_for(func() -> bool: return _mode().referee.score[0] == 1, 2.0), "%s %s" % [_mode().last_event, _mode()._label.text])


func test_any_weapon_pair_starts() -> void:
	await _begin({"spar_weapon": "glaive", "spar_foe": "glaive", "spar_level": 2, "spar_kind": "defend", "slow_motion": 0.6}, "g_middle")
	assert_eq(_mode().partner.spec.kind, "glaive")
	assert_almost_eq(_mode().fighter.tempo, 0.6, 0.001)
	var w := _mode().partner.weapon
	app.open_sparring()
	await wait_physics_frames(20)
	assert_true(app.menu_open)
	assert_gt(w.pose().origin.y, 0.6, "в меню противник не роняет оружие")
	app.close_menu()
	app.start_mode("free")
	await wait_physics_frames(3)
	assert_false(is_instance_valid(w))
	Store.set_setting("slow_motion", 1.0)

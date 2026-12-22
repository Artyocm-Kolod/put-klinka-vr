extends GutTest
## Парные формы: данные, ход сеанса, оценка фраз. Без сцены.


func _form(id: String, left := false) -> PairForm:
	return PairLibrary.shared().get_form(id, left)


func test_data_is_complete() -> void:
	var lib := PairLibrary.shared()
	assert_eq(lib.problems, {}, "все файлы годные")
	assert_eq(lib.by_group("tachi").size(), 7, "семь ката тати")
	assert_eq(lib.by_group("kodachi").size(), 3, "три ката кодати")
	assert_gte(lib.by_group("waza").size(), 8)
	assert_gte(lib.by_group("glaive").size(), 3)
	for f in lib.by_group("kodachi"):
		assert_eq(f.shi_weapon(), "kodachi", f.id)
	for id in lib.order:
		var f := _form(id)
		assert_almost_eq(float(f.beats[-1]["t1"]), f.duration(), 0.02, id + ": фразы до конца движения")
		assert_almost_eq(f.uchi.duration(), f.shi.duration(), 0.02, id + ": роли одной длины")


## Идеальный ученик проходит любую форму чисто, правша и левша.
func test_perfect_student_passes_every_form() -> void:
	for id in PairLibrary.shared().order:
		for left: bool in [false, true]:
			var bot := PairBot.new(_form(id, left))
			assert_true(bot.run(), id + " дошла до конца")
			if bot.session.score() < 90.0:
				gut.p(bot.summary())
			assert_gt(bot.session.score(), 90.0, bot.summary())


## Кто стоит на месте, того партнёр достаёт в каждой ката с уходом или отводом.
func test_standing_still_gets_hit() -> void:
	for id in ["kata_1", "kata_2", "kata_5", "kodachi_1", "waza_nuki", "waza_kaeshi", "g_pair_beat"]:
		var bot := PairBot.new(_form(id))
		bot.frozen = true
		# стойка не совпадёт — фразы пропускаем кнопкой, как сделал бы человек
		var dt := 1.0 / 72.0
		for i in range(72 * 40):
			if bot.session.finished:
				break
			bot.session.tick(dt, bot.see(bot.session.t))
			if bot.session.waiting and bot.session._hold > 1.4:
				bot.session.skip()
		var codes := bot.session.results.map(func(r: Dictionary) -> String: return r["code"])
		assert_true(codes.has("hit"), "%s: %s" % [id, codes])
		assert_lt(bot.session.score(), 66.0, id)


func test_flat_and_late_strikes_are_named() -> void:
	var bot := PairBot.new(_form("kata_1"))
	bot.roll_deg = 40.0
	bot.run()
	var strike: Dictionary = bot.session.results.filter(func(r: Dictionary) -> bool: return r["kind"] == "strike")[0]
	assert_eq(strike["code"], "flat", str(strike))
	bot = PairBot.new(_form("waza_nidan"))
	bot.lag = 0.8
	bot.run()
	var codes := bot.session.results.map(func(r: Dictionary) -> String: return r["code"])
	assert_has(codes, "late", bot.summary())


func test_wrong_place_is_explained() -> void:
	var bot := PairBot.new(_form("kata_1"))
	bot.shift = Vector3(0, 0, 0.6)
	var dt := 1.0 / 72.0
	for i in range(72 * 3):
		bot.session.tick(dt, bot.see(bot.session.t))
	assert_eq(bot.session.index, 0, "партнёр ждёт, пока я не подойду")
	assert_string_contains(bot.session.hint, "Подойдите")


## По шагам часы ждут каждое действие сколько угодно.
func test_steps_mode_waits_for_the_strike() -> void:
	var bot := PairBot.new(_form("kata_1"), PairSession.Mode.STEPS, 0.5)
	var dt := 1.0 / 72.0
	var s := bot.session
	while s.index < 2:
		s.tick(dt, bot.see(s.t))
	for i in range(72 * 6):
		s.tick(dt, bot.see(float(s.beat()["t0"])))
	assert_eq(s.index, 2, "удар ещё не сделан")
	assert_true(s.waiting)
	assert_true(bot.run())


func test_side_words_swap_for_left_handed() -> void:
	assert_eq(PairForm.swap_words("Правая нога вперёд, остриё влево. Направьте меч вправо."),
		"Левая нога вперёд, остриё вправо. Направьте меч влево.")
	var f := _form("kata_5", true)
	assert_eq(str(f.beats[1]["side"]), "right")


func test_works_for_any_height() -> void:
	for h: float in [1.5, 1.95]:
		for id in ["kata_1", "kata_4", "kata_7", "kodachi_2", "waza_kaeshi", "g_pair_heel"]:
			var bot := PairBot.new(_form(id))
			bot.m.height = h
			bot.session.setup(bot.form, bot.m, PairSession.Mode.FLOW, 1.0)
			bot.run()
			assert_gt(bot.session.score(), 82.0, "рост %.2f %s" % [h, bot.summary()])

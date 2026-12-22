extends GutTest
## Иай без сцены: данные форм, модель ножен, оценка. Меч ведёт бот.

const DT := 1.0 / 72.0

var m := BodyMetrics.new()


func _form(id: String, left := false) -> IaiForm:
	return IaiLibrary.shared().get_form(id, left)


func test_data_is_complete() -> void:
	var lib := IaiLibrary.shared()
	assert_eq(lib.problems, {}, "все файлы годные")
	assert_eq(lib.by_group("seitei").size(), 8, "сэйтэй 5–12")
	assert_eq(lib.by_group("seated").size(), 4, "сэйтэй 1–4")
	assert_eq(lib.by_group("kihon").size(), 4)
	for id in lib.order:
		var f := _form(id)
		assert_almost_eq(float(f.beats[-1]["t1"]), f.duration(), 0.8, id + ": фразы до конца движения")
		assert_eq(f.beats[-1]["kind"], "noto", id + " кончается ното")
		assert_eq(f.beats.filter(func(b: Dictionary) -> bool: return b["kind"] in ["draw", "block"]).size(), 1, id + ": одно обнажение")
		if f.group == "seated":
			assert_string_contains(f.reliability_text(), "упрощённый вариант стоя", id)


## Идеальный ученик проходит любую форму: меч вышел один раз и один раз вложен.
func test_perfect_student_passes_every_form() -> void:
	for id in IaiLibrary.shared().order:
		for left: bool in [false, true]:
			var bot := IaiBot.new(_form(id, left))
			assert_true(bot.run(), id + " дошла до конца")
			assert_gt(bot.session.score(), 88.0, bot.summary())
			assert_eq([bot.drawn.size(), bot.closed.size()], [1, 1], bot.summary())
			assert_lt(bot.worst_jump, 0.12, id + ": меч не прыгает на входе и выходе")


func test_same_result_at_low_frame_rate_and_slow_tempo() -> void:
	for id in ["i_kiri", "seitei_08"]:
		var bot := IaiBot.new(_form(id), FormSession.Mode.STEPS, 0.5)
		bot.fps = 60.0
		assert_true(bot.run(150.0), id)
		assert_gt(bot.session.score(), 85.0, bot.summary())


func test_tall_and_short_students() -> void:
	for h: float in [1.55, 1.95]:
		var bot := IaiBot.new(_form("seitei_05"))
		bot.m.height = h
		bot.session.setup(bot.form, bot.m, FormSession.Mode.FLOW, 1.0)
		bot.saya.setup(bot.m)
		assert_true(bot.run(), "рост %.2f" % h)
		assert_eq([bot.drawn.size(), bot.closed.size()], [1, 1], bot.summary())
		assert_gt(bot.session.score(), 80.0, bot.summary())


func test_flat_cut_is_named() -> void:
	var bot := IaiBot.new(_form("i_kiri"))
	bot.roll_deg = 40.0
	bot.run()
	var cut: Dictionary = bot.session.results.filter(func(r: Dictionary) -> bool: return r["kind"] == "cut")[0]
	assert_eq(cut["code"], "flat", str(cut))


func test_standing_still_scores_nothing() -> void:
	var bot := IaiBot.new(_form("i_nukitsuke"))
	bot.frozen = true
	bot.run()
	assert_true(bot.session.finished, "форма не зависает")
	assert_lt(bot.session.score(), 40.0, bot.summary())
	assert_eq(bot.drawn.size(), 0)


func test_looking_at_the_saya_is_noticed() -> void:
	var bot := IaiBot.new(_form("i_noto"))
	bot.look_down = 55.0
	bot.run()
	var noto: Dictionary = bot.session.results[-1]
	assert_eq(noto["code"], "metsuke", str(noto))


# --- Ножны ---------------------------------------------------------------------------

func _body() -> Transform3D:
	return Transform3D(Basis(), Vector3(0, m.shoulder_height(), 0))


func _saya() -> Saya:
	var s := Saya.new()
	s.setup(m)
	s.update(_body(), null, DT)
	s.idle(DT)
	return s


## Тянет рукоять по прямой от устья: o от a до b за seconds.
func _pull(s: Saya, a: float, b: float, seconds: float, tilt := 0.0) -> Transform3D:
	var out := Transform3D()
	var n := int(seconds / DT)
	var axis := s.rest
	for i in range(n + 1):
		var x := Saya.pulled(axis, lerpf(a, b, float(i) / n))
		x.basis = Basis(Vector3.UP, deg_to_rad(tilt)) * x.basis
		s.update(_body(), null, DT)
		out = s.solve(x, DT)
	return out


## Пока клинок внутри, рука не может увести меч в сторону.
func test_blade_stays_inside() -> void:
	var s := _saya()
	var x := s.rest
	x.origin += s.rest.basis.x * 0.25
	for i in range(30):
		s.update(_body(), null, DT)
		var w := s.solve(x, DT)
		assert_almost_eq(w.basis.z.angle_to(s.frame.basis.z), 0.0, 0.12, "клинок вдоль ножен")
	assert_eq(s.state, Saya.St.IN)


func test_draw_and_return() -> void:
	var s := _saya()
	watch_signals(s)
	_pull(s, 0.0, 0.40, 0.4)
	assert_eq(s.state, Saya.St.IN, "на 40 см ещё в ножнах")
	_pull(s, 0.40, 1.10, 0.4)
	assert_eq(s.state, Saya.St.OUT)
	assert_signal_emit_count(s, "drawn", 1)
	_pull(s, 1.10, 0.0, 1.6)
	assert_eq(s.state, Saya.St.IN)
	assert_lt(s.out, Saya.CLOSED)
	assert_signal_emit_count(s, "closed", 1)
	assert_signal_emit_count(s, "drawn", 1)


## Остриём поперёк ножен не попасть, быстрый взмах мимо устья — не ното.
func test_wrong_angle_and_fast_pass_do_not_enter() -> void:
	var s := _saya()
	_pull(s, 0.0, 1.10, 0.6)
	var across := s.rest
	across.basis = Basis(Vector3.UP, deg_to_rad(120.0)) * across.basis
	for i in range(60):
		var tip := s.rest.origin + s.rest.basis.z * lerpf(0.4, 0.0, i / 59.0)
		across.origin = tip - across.basis * WeaponSpec.make("katana").blade_center(Saya.LENGTH)
		s.update(_body(), null, DT)
		s.solve(across, DT)
	assert_eq(s.state, Saya.St.OUT)
	assert_ne(s.miss, "", "есть подсказка")
	s = _saya()
	_pull(s, 0.0, 1.10, 0.6)
	_pull(s, 1.10, 0.62, 0.10)
	assert_eq(s.state, Saya.St.OUT, "слишком быстро")


## Поворот головы не таскает ножны, поворот корпуса — таскает.
func test_saya_follows_body_not_glances() -> void:
	var s := _saya()
	var x0 := s.rest.origin
	var look := Transform3D(Basis(Vector3.UP, 0.3), _body().origin)
	s.update(look, s.rest.origin, DT)
	for i in range(20):
		s.update(look, x0, DT)
	assert_lt(s.rest.origin.distance_to(x0), 0.06, "взгляд в сторону")
	var turned := Transform3D(Basis(Vector3.UP, PI * 0.5), _body().origin)
	for i in range(200):
		s.update(turned, null, DT)
	assert_gt(s.rest.origin.distance_to(x0), 0.2, "повернулся сам")


func test_left_hand_carries_the_mouth() -> void:
	var s := _saya()
	var grip := s.rest.origin + Saya.HOLD_AT * m.height
	assert_true(s.can_hold(grip))
	for i in range(40):
		s.update(_body(), grip, DT)
		s.idle(DT)
	var before := s.frame.origin
	for i in range(40):
		s.update(_body(), grip + Vector3(-0.05, 0.02, 0.12), DT)
		s.idle(DT)
	assert_lt((s.frame.origin - before).distance_to(Vector3(-0.05, 0.02, 0.12)), 0.01, "саябики")

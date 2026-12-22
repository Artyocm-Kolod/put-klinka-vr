extends GutTest
## Глефа: данные, места рук на древке, оценка пятки, защит, зацепов и хвата.

var lib := TechniqueLibrary.shared()
var m := BodyMetrics.new()


func _res(id: String, props := {}, lefty := false) -> Dictionary:
	var s := TestStudent.of(id, lefty)
	for k in props:
		s.set(k, props[k])
	return s.result()


func test_required_set() -> void:
	var need := {"g_guards": 5, "g_cuts": 5, "g_thrusts": 2, "g_butt": 2, "g_parries": 4, "g_grip": 3, "g_combos": 4, "g_hooks": 2, "g_drills": 2}
	for cat in need:
		assert_gte(lib.by_category(cat, "glaive").size(), int(need[cat]), cat)
	assert_eq(lib.by_category("g_cuts").size(), 0, "в списке катаны глефы нет")


func test_every_technique_is_marked_as_reconstruction() -> void:
	for id in lib.of_weapon("glaive"):
		var text := TechniqueSchema.reliability_text(lib.techniques[id].data)
		assert_string_contains(text, "Реконструкция на основе")
		assert_ne(lib.techniques[id].data["reliability"], "high", id + ": отдельного наставления по глефе нет")


func test_hands_stay_on_the_shaft_while_sliding() -> void:
	var t := lib.get_technique("g_cut_reach")
	var spec := WeaponSpec.make("glaive")
	for i in range(30):
		var p := t.sample(t.duration() * i / 29.0, m)
		for side in p.grips:
			var u: float = p.grips[side]
			assert_between(u, spec.butt_u, 0.0)
			assert_almost_eq((p.hands[side] as Transform3D).origin.distance_to(p.weapon * WeaponSpec.point_at(u)), 0.0, 0.02)


func test_lead_hand_changes() -> void:
	var t := lib.get_technique("g_change_lead")
	var a := t.sample(0.0, m).grips
	var b := t.sample(t.duration(), m).grips
	assert_gt(float(a[HandState.LEFT]), float(a[HandState.RIGHT]))
	assert_lt(float(b[HandState.LEFT]), float(b[HandState.RIGHT]))
	var held := 2
	for i in range(100):
		held = mini(held, t.sample(t.duration() * i / 99.0, m).grips.size())
	assert_eq(held, 1, "древко всё время держит хотя бы одна рука")


func test_mirrored_side_uses_the_other_lead_hand() -> void:
	var g := lib.get_technique("g_cut_round_right").sample(0.0, m).grips
	assert_gt(float(g[HandState.RIGHT]), float(g[HandState.LEFT]))


func test_clean_performance_scores_high() -> void:
	for id in lib.of_weapon("glaive"):
		if lib.techniques[id].practice_mode() == "hold":
			continue
		for lefty in [false, true]:
			var r := _res(id, {}, lefty)
			assert_gt(float(r["score"]), 88.0, "%s %s: %s %s" % [id, lefty, r["parts"], TestStudent.codes(r)])


func test_shaky_but_correct_is_still_good() -> void:
	for id in ["g_cut_over", "g_thrust_double", "g_butt_up", "g_combo_beat_thrust"]:
		var r := _res(id, {"tremor": 0.02, "speed": 0.8})
		assert_gt(float(r["score"]), 75.0, "%s: %s" % [id, r["parts"]])


func test_flat_cut_is_caught() -> void:
	var r := _res("g_cut_over", {"roll_deg": 60.0})
	assert_has(TestStudent.codes(r), "flat")
	assert_lt(float(r["score"]), 75.0)


func test_wrong_hands_are_caught() -> void:
	# руки съехали уже во время движения: исходную стойку с такими не примут
	var s := TestStudent.of("g_cut_over")
	var rec := s.perform()
	for f in rec.frames:
		f.grips = {HandState.LEFT: -0.95, HandState.RIGHT: -1.13}
	var far := TechniqueScorer.evaluate(s.technique, rec.ref, rec.frames, s.metrics)
	assert_has(TestStudent.codes(far), "grip")
	assert_lt(float(far["parts"]["grip"]), 0.4)
	var wrong := AttemptRecorder.new()
	wrong.setup(s.technique, s.metrics, s.spec)
	s.swap_grips = true
	s.perform(wrong)
	assert_eq(wrong.state, AttemptRecorder.State.WAIT, "с перепутанными руками попытка не начнётся")
	assert_string_contains(wrong.match_info["hint"], "Смените ведущую руку")
	var ok := _res("g_cut_over", {"grip_shift": {HandState.LEFT: 0.08, HandState.RIGHT: -0.06}})
	assert_gt(float(ok["parts"]["grip"]), 0.95, "мелкий промах прощается")


func test_grip_hints_are_clear() -> void:
	var l := HandState.LEFT
	var r := HandState.RIGHT
	var ref := {l: -0.5, r: -1.13}
	assert_string_contains(PoseCheck.grip_gap({l: -1.1, r: -0.5}, ref)["hint"], "ближе к клинку левая")
	assert_eq(PoseCheck.grip_gap({l: -0.2, r: -1.13}, ref)["hint"], "Левая рука дальше от клинка на 30 см")
	assert_eq(PoseCheck.grip_gap({l: -0.5, r: -1.5}, ref)["hint"], "Правая рука ближе к клинку на 37 см")
	assert_string_contains(PoseCheck.grip_gap({l: -0.5}, ref)["hint"], "правой")
	assert_eq(PoseCheck.grip_gap({}, ref)["q"], 1.0)


func test_slow_butt_strike_is_caught() -> void:
	assert_has(TestStudent.codes(_res("g_butt_up", {"speed": 0.3})), "slow")


func test_skipping_the_slide_is_caught() -> void:
	# руки остались на месте, хотя древко должно было выдвинуться
	var s := TestStudent.of("g_slide_long")
	var rec := s.perform()
	for f in rec.frames:
		f.grips = {HandState.LEFT: -0.5, HandState.RIGHT: -1.13}
	var r := TechniqueScorer.evaluate(s.technique, rec.ref, rec.frames, s.metrics)
	assert_has(TestStudent.codes(r), "grip")


func test_guard_lessons_pass() -> void:
	for t in lib.by_category("g_guards", "glaive"):
		var rec := AttemptRecorder.new()
		var s := TestStudent.of(t.id)
		rec.setup(s.technique, s.metrics, s.spec)
		var hold := HoldEvaluator.new()
		hold.setup(rec.ref, s.metrics)
		var passed := false
		for i in range(400):
			var x := s.at(t.duration())
			var f := rec.observe(1.0 / 90.0, x[0], x[1], s.forward(), 0.0, s.grips_at(t.duration()))
			passed = passed or hold.feed(f, 1.0 / 90.0)
		assert_true(passed, t.id)

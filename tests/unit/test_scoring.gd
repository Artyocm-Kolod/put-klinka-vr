extends GutTest
## Оценка: бот-ученик проводит удары правильно и с ошибками через тот же
## рекордер, что и в игре.

func _res(id: String, props := {}, lefty := false) -> Dictionary:
	var s := TestStudent.of(id, lefty)
	for k in props:
		s.set(k, props[k])
	var r := s.result()
	assert_gte(r["score"], 0.0, "%s %s: попытка записана" % [id, props])
	return r


func test_dtw_ignores_tempo() -> void:
	var a := []
	var b := []
	for i in range(40):
		var x := float(i) / 39.0
		a.append(PackedVector3Array([Vector3(x, sin(x * 3.0), 0)]))
		var y := x * x                      # тот же путь, другой темп
		b.append(PackedVector3Array([Vector3(y, sin(y * 3.0), 0)]))
	assert_lt(DTW.align(a, b, 20)["mean"], 0.03)
	var c := []
	for p in a:
		c.append(PackedVector3Array([p[0] + Vector3(0, 0, 0.3)]))
	assert_almost_eq(float(DTW.align(a, c, 20)["mean"]), 0.3, 1e-3)


func test_dtw_pairs_cover_both_curves() -> void:
	var a := []
	for i in range(10):
		a.append(PackedVector3Array([Vector3(i, 0, 0)]))
	var pairs: Array = DTW.align(a, a.slice(0, 7), 4)["pairs"]
	assert_eq(pairs[0], Vector2i(0, 0))
	assert_eq(pairs.back(), Vector2i(9, 6))


func test_resample_skips_pauses() -> void:
	var pts := PackedVector3Array()
	for i in range(50):
		pts.append(Vector3.ZERO)
	for i in range(11):
		pts.append(Vector3(i * 0.1, 0, 0))
	var idx := DTW.resample_indices(pts, 11)
	assert_gt(idx[1], 49, "пауза в начале не съедает отсчёты")


func test_perfect_attempts_score_high() -> void:
	for id in TechniqueLibrary.shared().order:
		if TechniqueLibrary.shared().get_technique(id).practice_mode() == "hold":
			continue
		for lefty in [false, true]:
			var r := _res(id, {}, lefty)
			assert_gt(r["score"], 95.0, "%s левша=%s" % [id, lefty])
			assert_eq(r["errors"].size(), 0, id)


func test_human_imperfection_is_still_good() -> void:
	for id in ["men", "kesa_giri_right", "yoko_giri_left"]:
		var r := _res(id, {"tremor": 0.012, "hand_scale": 0.9, "speed": 0.75, "roll_deg": 12.0})
		assert_gt(r["score"], 85.0, id)


func test_each_mistake_is_named() -> void:
	var cases := [
		[{"roll_deg": 60.0}, "flat"],
		[{"roll_deg": 180.0}, "back_edge"],
		[{"speed": 0.25}, "slow"],
		[{"no_step": true}, "step_missing"],
		[{"step_delay": 0.4}, "step_late"],
		[{"drop_after": true}, "zanshin"],
		[{"stop_offset": -0.35}, "stop_low"],
		[{"stop_offset": 0.35}, "stop_high"],
		[{"skip_windup": true}, "windup"],
	]
	for id in ["men", "kesa_giri_right", "kesa_giri_left"]:
		for c in cases:
			var r := _res(id, c[0])
			assert_has(TestStudent.codes(r), c[1], "%s %s → %s" % [id, c[0], TestStudent.codes(r)])
			assert_ne(str(r["errors"][0]["text"]), "", "у ошибки есть подсказка")
			assert_lte(r["errors"].size(), 3)


func test_flat_strike_is_never_good() -> void:
	for roll in [60.0, 180.0]:
		assert_lt(_res("men", {"roll_deg": roll})["score"], 60.0)


func test_wrong_side_scores_low() -> void:
	# просили кэса справа, сделал слева
	var s := TestStudent.of("kesa_giri_left")
	var rec := AttemptRecorder.new()
	var want := TechniqueLibrary.shared().get_technique("kesa_giri_right")
	rec.setup(want, s.metrics, s.spec)
	s.perform(rec)
	assert_eq(rec.state, AttemptRecorder.State.DONE)
	assert_lt(TechniqueScorer.evaluate(want, rec.ref, rec.frames, s.metrics)["score"], 65.0)


func test_step_can_be_switched_off() -> void:
	var s := TestStudent.of("men")
	s.no_step = true
	var r := s.result(false)
	assert_false(r["parts"].has("step"))
	assert_gt(r["score"], 95.0)


func test_footwork_mistakes() -> void:
	assert_has(TestStudent.codes(_res("okuri_ashi", {"bob": 0.08})), "bob")
	assert_has(TestStudent.codes(_res("okuri_ashi", {"sway": 0.35})), "sword_moves")


func test_recorder_needs_the_stance() -> void:
	var s := TestStudent.of("men")
	var rec := AttemptRecorder.new()
	rec.setup(s.technique, s.metrics, s.spec)
	var x := s.at(1.35)      # меч над головой, а нужен тюдан
	for i in range(120):
		rec.feed(1.0 / 72.0, x[0], x[1], s.forward())
	assert_eq(rec.state, AttemptRecorder.State.WAIT)
	assert_ne(str(rec.match_info["hint"]), "", "есть подсказка, как встать")
	x = s.at(0.0)
	for i in range(60):
		rec.feed(1.0 / 72.0, x[0], x[1], s.forward())
	assert_eq(rec.state, AttemptRecorder.State.READY)
	rec.feed(1.0 / 72.0, null, x[1], s.forward())
	assert_eq(rec.state, AttemptRecorder.State.WAIT, "меч выпустили")


func test_recorder_ignores_small_adjustment() -> void:
	var s := TestStudent.of("men")
	var rec := AttemptRecorder.new()
	rec.setup(s.technique, s.metrics, s.spec)
	for i in range(240):
		var t := i / 72.0
		var x := s.at(0.0)
		if t > 1.0 and t < 1.2:
			x[0].origin.y += sin((t - 1.0) / 0.2 * PI) * 0.09
		rec.feed(1.0 / 72.0, x[0], x[1], s.forward())
	assert_ne(rec.state, AttemptRecorder.State.DONE, "поправил стойку — это не попытка")


func test_kamae_hold() -> void:
	for id in ["chudan", "jodan_left", "gedan", "hasso", "waki_gamae"]:
		var s := TestStudent.of(id)
		var rec := AttemptRecorder.new()
		rec.setup(s.technique, s.metrics, s.spec)
		var hold := HoldEvaluator.new()
		hold.setup(rec.ref, s.metrics)
		var passed := false
		var x := s.at(s.technique.duration())
		for i in range(260):
			passed = hold.feed(rec.observe(1.0 / 72.0, x[0], x[1], s.forward()), 1.0 / 72.0) or passed
		assert_true(passed, id)
		assert_gt(hold.score(), 95.0, id)


func test_kamae_hint_direction() -> void:
	var s := TestStudent.of("chudan")
	var rec := AttemptRecorder.new()
	rec.setup(s.technique, s.metrics, s.spec)
	var x := s.at(3.0)
	x[0].origin.y -= 0.2
	var f := rec.observe(0.014, x[0], x[1], s.forward())
	assert_string_contains(PoseCheck.compare(f, rec.ref.frames[-1])["hint"], "Руки выше")
	x = s.at(3.0)
	var pivot: Vector3 = x[0].origin
	x[0] = Transform3D(Basis(s.place.basis.x, deg_to_rad(-35.0)) * x[0].basis, pivot)
	f = rec.observe(0.014, x[0], x[1], s.forward())
	assert_string_contains(PoseCheck.compare(f, rec.ref.frames[-1])["hint"], "Поднимите остриё")


## Живая подсказка идёт за учеником: чистый удар нигде не краснеет.
func test_live_tracking_follows_a_clean_strike() -> void:
	for id in TechniqueLibrary.shared().order:
		var t := TechniqueLibrary.shared().get_technique(id)
		if t.practice_mode() != "motion":
			continue
		var bad := _live(TestStudent.of(id))
		assert_lt(float(bad["lag"]), 0.25, "%s: отставание от ученика, м пути" % id)
		assert_eq(int(bad["red"]), 0, "%s: чистый удар не краснеет" % id)


func test_live_verdict_sees_a_flat_blade() -> void:
	var s := TestStudent.of("men")
	s.roll_deg = 60.0
	assert_gt(int(_live(s)["flat"]), 5, "плашмя видно сразу")


func _live(s: TestStudent) -> Dictionary:
	var t := s.technique
	var r := AttemptRecorder.new()
	r.setup(t, s.metrics, s.spec)
	var out := {"lag": 0.0, "red": 0, "flat": 0}
	var tm := -0.8
	while tm < t.duration() + 0.6:
		var at := clampf(tm, 0.0, t.duration())
		var x := s.at(at)
		r.feed(1.0 / 90.0, x[0], x[1], s.forward())
		if r.state == AttemptRecorder.State.MOVING:
			var v := r.live_verdict()
			out["red"] += int(v == AttemptRecorder.Verdict.OFF_PATH or v == AttemptRecorder.Verdict.FLAT)
			out["flat"] += int(v == AttemptRecorder.Verdict.FLAT)
			# по пути, а не по времени: на паузах меч стоит на одном месте
			out["lag"] = maxf(out["lag"], absf(r.ref_path_at(r.ref_index) - r.ref_path_at(r.ref.index_at(at))))
		tm += 1.0 / 90.0
	return out

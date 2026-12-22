extends GutTest
## Субури: счёт взмахов, стороны, подходы, разбор слабой стороны.

func _run(id: String, loops := 3, props := {}) -> SuburiCounter:
	var s := TestStudent.of(id)
	for k in props:
		s.set(k, props[k])
	var c := SuburiCounter.new()
	c.setup(s.technique, s.metrics, s.spec)
	var dt := 1.0 / 72.0
	for n in range(loops):
		var t := 0.0
		while t < s.technique.duration():
			t += dt * s.speed
			var x := s.at(minf(t, s.technique.duration()))
			c.feed(dt, x[0], x[1], s.forward())
	return c


func test_counts_every_rep() -> void:
	for id in ["joge_buri", "naname_buri", "shomen_suburi", "sayu_men", "haya_suburi"]:
		var per: int = TechniqueLibrary.shared().get_technique(id).strikes().size()
		var c := _run(id)
		assert_eq(c.reps.size(), per * 3, id)
		for r in c.reps:
			assert_true(r["clean"], id + ": чистое лезвие")


func test_sides_are_recognised() -> void:
	for id in ["naname_buri", "sayu_men"]:
		var c := _run(id)
		for i in range(c.reps.size()):
			assert_eq(c.reps[i]["side"], "right" if i % 2 == 0 else "left", "%s взмах %d (%.0f°)" % [id, i, c.reps[i]["lean"]])
	for r in _run("shomen_suburi").reps:
		assert_eq(r["side"], "center")


func test_raising_and_lowering_is_not_a_rep() -> void:
	assert_eq(_run("shomen_suburi", 1, {"speed": 0.12}).reps.size(), 0, "медленно опустил меч")
	assert_eq(_run("okuri_ashi", 2).reps.size(), 0, "ходьба")


func test_flat_rep_is_counted_but_not_clean() -> void:
	var c := _run("shomen_suburi", 2, {"roll_deg": 50.0})
	assert_eq(c.reps.size(), 4)
	for r in c.reps:
		assert_false(r["clean"])


func _rep(side: String, hasuji := 5.0, stop := 0.0) -> Dictionary:
	return {"t": 0.0, "side": side, "lean": 0.0, "hasuji": hasuji, "edge": 1.0, "peak": 8.0, "stop_y": stop, "stop_time": 0.05, "clean": hasuji < 20.0}


func test_session_by_count() -> void:
	var s := SuburiSession.new()
	s.target = 4
	s.sets = 2
	s.rest = 5.0
	s.start()
	assert_eq(s.add_rep(_rep("center")).size(), 0, "до сигнала не считаем")
	assert_eq(s.reps.size(), 0)
	var events: Array[String] = []
	for i in range(320):
		events.append_array(s.tick(0.01))
	assert_has(events, "go")
	for i in range(4):
		s.tick(1.0)
		events.append_array(s.add_rep(_rep("center")))
	assert_eq(s.phase, SuburiSession.Phase.REST)
	assert_has(events, "set_done")
	for i in range(60):
		events.append_array(s.tick(0.1))
	assert_eq(s.phase, SuburiSession.Phase.WORK)
	for i in range(4):
		s.tick(1.0)
		events.append_array(s.add_rep(_rep("center")))
	assert_eq(s.phase, SuburiSession.Phase.DONE)
	var sum := s.summary()
	assert_eq(sum["reps"], 8)
	assert_almost_eq(float(sum["tempo"]), 60.0, 1.0)


func test_session_by_time_and_metronome() -> void:
	var s := SuburiSession.new()
	s.by_time = true
	s.target = 10
	s.sets = 1
	s.bpm = 60
	s.start()
	var beats := 0
	var guard := 0
	while s.phase != SuburiSession.Phase.DONE and guard < 5000:
		guard += 1
		beats += s.tick(0.01).count("beat")
	assert_between(beats, 9, 10)
	assert_almost_eq(s.work_time, 10.0, 0.05)


func test_weak_side_report() -> void:
	var s := SuburiSession.new()
	s.target = 100
	s.sides = "alternate"
	s.start()
	s.tick(4.0)
	for i in range(10):
		s.tick(1.0)
		s.add_rep(_rep("right" if i % 2 == 0 else "left", 6.0 if i % 2 == 0 else 34.0))
	var sum := s.summary()
	assert_eq(sum["weak_side"], "left")
	assert_string_contains(sum["advice"][0], "левая")
	assert_eq(sum["sides"]["right"]["reps"], 5)


func test_repeated_side_is_reported() -> void:
	var s := SuburiSession.new()
	s.target = 100
	s.sides = "alternate"
	s.start()
	s.tick(4.0)
	for i in range(4):
		s.tick(1.0)
		s.add_rep(_rep("right"))
	assert_true(", ".join(s.summary()["advice"]).contains("не чередовались"))

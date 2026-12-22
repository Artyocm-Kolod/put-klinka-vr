extends GutTest
## Спарринг без сцены: правила удара, автомат противника, судья.


func _hit(zone: String, part: String, over := {}) -> Dictionary:
	var h := {"zone": zone, "title": BodyZones.TITLES[zone], "part": part, "speed": 7.0, "axial": 0.5,
		"hasuji": 5.0, "edge_lead": 0.95, "point": Vector3.ZERO, "u": 0.6}
	h.merge(over, true)
	return h


func test_katana_rules() -> void:
	var k := WeaponSpec.make("katana")
	assert_true(HitJudge.judge(_hit("men", "edge"), k)["valid"], "голова рабочей частью")
	assert_true(HitJudge.judge(_hit("kote_r", "edge"), k)["valid"])
	assert_true(HitJudge.judge(_hit("do", "edge"), k)["valid"])
	assert_true(HitJudge.judge(_hit("tsuki", "tip", {"axial": 3.0, "speed": 3.1}), k)["valid"], "укол в горло")
	assert_false(HitJudge.judge(_hit("leg", "edge"), k)["valid"], "нога — не цель")
	assert_false(HitJudge.judge(_hit("arm", "edge"), k)["valid"])
	assert_string_contains(HitJudge.judge(_hit("men", "edge", {"hasuji": 50.0}), k)["text"], "развёрнуто")
	assert_string_contains(HitJudge.judge(_hit("men", "edge", {"speed": 1.5}), k)["text"], "Слабо")
	assert_string_contains(HitJudge.judge(_hit("men", "base"), k)["text"], "близко")
	assert_string_contains(HitJudge.judge(_hit("men", "tip"), k)["text"], "кончиком")
	assert_string_contains(HitJudge.judge(_hit("men", "edge", {"edge_lead": -0.8}), k)["text"], "Обухом")
	assert_true(HitJudge.judge(_hit("men", "edge", {"speed": 1.5}), k, 0.4)["valid"], "в замедлении порог ниже")


func test_glaive_rules() -> void:
	var g := WeaponSpec.make("glaive")
	assert_true(HitJudge.judge(_hit("leg", "edge"), g)["valid"], "длинным оружием бьют и по ногам")
	assert_true(HitJudge.judge(_hit("do", "butt", {"axial": -2.5, "speed": 2.6}), g)["valid"], "тычок пяткой")
	assert_false(HitJudge.judge(_hit("do", "butt", {"axial": 0.0}), g)["valid"])
	assert_string_contains(HitJudge.judge(_hit("men", "shaft"), g)["text"], "толчок")


func test_contact_kinds() -> void:
	assert_eq(HitJudge.contact_kind(Vector3(0.2, 0, 0), Vector3(0, -6, 0)), "block")
	assert_eq(HitJudge.contact_kind(Vector3(1.5, 0, 0), Vector3(0, -6, 0)), "deflect")
	assert_eq(HitJudge.contact_kind(Vector3(4.0, 1, 0), Vector3(0, -6, 0)), "beat")


## Любая пара оружий и любой уровень: противник ходит, бьёт и не дёргается.
func test_katana_fighter_attacks() -> void:
	_check_attacks("katana")


func test_glaive_fighter_attacks() -> void:
	_check_attacks("glaive")


func _check_attacks(foe: String) -> void:
	for mine: String in ["katana", "glaive"]:
		for level: int in [1, 3, 5]:
			var s := SparSim.new(mine, foe, level, 11)
			for i in range(72 * 40):
				s.step(false)
			var name := "%s-%s %d" % [mine, foe, level]
			assert_gt(int(s.referee.tally["tries"]), 3, name + ": атакует")
			var got := s.count("point_foe")
			assert_gt(got, int(s.referee.tally["tries"]) * 0.5, "%s: по стоящему попадает: %d из %d" % [name, got, s.referee.tally["tries"]])
			assert_gt(s.min_dist, 0.45, name + ": не проходит насквозь")
			assert_lt(s.max_step, 0.45, name + ": без рывков")


func test_windup_is_visible_and_shorter_on_high_levels() -> void:
	var prep := {}
	for level: int in [1, 5]:
		var s := SparSim.new("katana", "katana", level, 5)
		var longest := 0.0
		for i in range(72 * 40):
			s.step(false)
			if s.fighter.state == SparFighter.St.WINDUP:
				longest = maxf(longest, s.fighter.clock)
		prep[level] = longest
	assert_gt(prep[1], 0.9)
	assert_lt(prep[5], 0.4)
	assert_gt(prep[5], 0.15, "и мастер бьёт не из ниоткуда")


## Отступил на замахе — удар прошёл мимо, судья засчитал уход.
func test_stepping_back_evades() -> void:
	var s := SparSim.new("katana", "katana", 2, 3)
	var base := s.student_pos
	for i in range(72 * 40):
		if s.fighter.state in [SparFighter.St.STRIKE, SparFighter.St.RECOVER]:
			s.student_pos.z = minf(s.student_pos.z + 2.6 * s.dt, base.z + 1.0)
		else:
			s.student_pos.z = move_toward(s.student_pos.z, base.z, 1.0 * s.dt)
		s.step(false)
	assert_gt(s.count("evade"), 2, str(s.referee.tally))
	assert_lt(s.count("point_foe"), int(s.referee.tally["tries"]) * 0.35)


func test_parry_staggers_the_fighter() -> void:
	var s := SparSim.new("katana", "katana", 2, 4)
	while s.fighter.state != SparFighter.St.STRIKE and s.time < 30.0:
		s.step(false)
	assert_eq(s.fighter.state, SparFighter.St.STRIKE)
	s.fighter.on_parried("beat", -0.1)
	assert_eq(s.fighter.state, SparFighter.St.STAGGER)
	var open := s.fighter._hold
	for i in range(int(open * 72 * 0.7)):
		s.step(false)
	assert_eq(s.fighter.state, SparFighter.St.STAGGER, "окно для ответа")
	var tip := s.fighter.pose.weapon.basis * Vector3.FORWARD
	assert_gt(absf(tip.x), 0.5, "остриё уведено в сторону")
	for i in range(72 * 2):
		s.step(false)
	assert_ne(s.fighter.state, SparFighter.St.STAGGER)


## Новичок закрывается редко, мастер — почти всегда.
func test_defence_grows_with_level() -> void:
	var guarded := {}
	for level: int in [1, 5]:
		var n := 0
		for k in range(30):
			var f := SparFighter.new()
			f.setup(BodyMetrics.new(), "katana", SparLevel.of(level), 100 + k)
			f.can_attack = false
			f.spawn(Vector3(0, 0, -1.2), Vector3(0, 0, 1))
			for i in range(20):
				f.tick(1.0 / 72.0, {"dist": 1.5, "dir": Vector3(0, 0, 1), "threat": false})
			for i in range(60):
				f.tick(1.0 / 72.0, {"dist": 1.5, "dir": Vector3(0, 0, 1), "threat": true, "line": "high"})
				if f.state == SparFighter.St.PARRY:
					n += 1
					break
		guarded[level] = n
	assert_lt(guarded[1], 10, str(guarded))
	assert_gt(guarded[5], 18, str(guarded))


## Защитная поза действительно закрывает линию удара.
func test_guards_cross_the_attack_line() -> void:
	for foe: String in ["katana", "glaive"]:
		var f := SparFighter.new()
		f.setup(BodyMetrics.new(), foe, SparLevel.of(5), 1)
		var sh := f.m.shoulder_height()
		for line: String in ["high", "left", "right", "low"]:
			var p := f._parry_pose(line)
			var a := p.weapon * (f.spec.blade_center(0.05) if foe == "katana" else WeaponSpec.point_at(-1.0))
			var b := p.weapon * f.spec.tip_point()
			var goal: Vector3 = {"high": Vector3(0, sh + 0.32, -0.32), "left": Vector3(-0.32, sh - 0.25, -0.28),
				"right": Vector3(0.32, sh - 0.25, -0.28), "low": Vector3(0, sh * 0.45, -0.45)}[line]
			var d := goal.distance_to(Geometry3D.get_closest_point_to_segment(goal, a, b))
			assert_lt(d, 0.33, "%s %s: %.2f м до линии" % [foe, line, d])


## Удар ученика с дистанции по открытому противнику даёт очко с дзансином.
func test_student_scores_with_zanshin() -> void:
	for tid: String in ["men", "g_cut_over"]:
		var s := SparSim.new("glaive" if tid.begins_with("g_") else "katana", "katana", 1, 2)
		s.fighter.can_attack = false
		s.fighter.can_defend = false
		s.fighter.limit = 0.0
		s.fighter.home = s.fighter.pos
		var a := SparAttack.make(tid, s.m)
		s.student_pos = Vector3(0, 0, s.fighter.pos.z + a.reach + 0.05)
		s.strike(tid)
		for i in range(72):
			s.step()
		assert_eq(s.count("hit_me"), 1, "%s: %s" % [tid, s.events])
		assert_eq(s.count("point_me"), 1, "%s: %s" % [tid, s.events])


## Ударил и отвёл меч — очко не засчитано.
func test_no_zanshin_no_point() -> void:
	var s := SparSim.new("katana", "katana", 1, 2)
	s.fighter.can_attack = false
	s.fighter.can_defend = false
	s.fighter.limit = 0.0
	s.fighter.home = s.fighter.pos
	s.student_pos = Vector3(0, 0, s.fighter.pos.z + SparAttack.make("men", s.m).reach + 0.05)
	s.strike("men", true)
	assert_eq(s.count("hit_me"), 1)
	var away := s.guard()
	away.weapon.basis = Basis(Vector3.UP, PI * 0.7) * away.weapon.basis
	s.pose = away
	for i in range(72):
		s.step()
	assert_eq(s.count("point_me"), 0)
	assert_string_contains(str(s.events), "дзансин")


func test_hook_pulls_the_weapon_aside() -> void:
	var s := SparSim.new("glaive_hook", "katana", 1, 2)
	s.fighter.can_attack = false
	var foe := s.fighter.place() * s.fighter.pose.weapon
	var on := foe * WeaponSpec.point_at(0.35)
	var local := s.me.blade_center(s.me.hook_u) + Vector3(0.0, 0.085, 0.035)
	var b := Basis.looking_at(Vector3(0, 0, -1), Vector3.UP)
	var x := Transform3D(b, on - b * local)
	var base := {"head": s.head(), "my_zones": [] as Array[Dictionary], "foe_prev": foe, "foe_now": foe,
		"foe_zones": BodyZones.build(Transform3D(Basis(), Vector3(0, 1.6, -1.5)), [on, on], s.m), "foe_chest": Vector3(0, 1.3, -1.4), "striking": false}
	var got := []
	for i in range(10):
		var next := x.translated(Vector3(0, 0, 1.6 * s.dt))
		base["my_prev"] = x
		base["my_now"] = next
		got.append_array(s.referee.tick(s.dt, base))
		x = next
	assert_eq(got.filter(func(e: Dictionary) -> bool: return e["type"] == "hook").size(), 1, str(got))
	s.fighter.on_hooked(0.1)
	assert_eq(s.fighter.state, SparFighter.St.STAGGER)

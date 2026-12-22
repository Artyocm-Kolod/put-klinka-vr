extends GutTest
## Данные техник: схема, выполнимость, чистое лезвие, зеркало для левшей.

var lib := TechniqueLibrary.shared()
var m := BodyMetrics.new()
var spec := WeaponSpec.make("katana")
var pole := WeaponSpec.make("glaive")


func _spec(t: Technique) -> WeaponSpec:
	return pole if t.weapon == "glaive" else spec


func _each(cb: Callable) -> void:
	for id in lib.order:
		for lefty in [false, true]:
			cb.call(lib.get_technique(id, lefty), "%s%s" % [id, " (левша)" if lefty else ""])


func test_all_files_are_valid() -> void:
	assert_eq(lib.problems, {}, "все файлы техник проходят проверку")
	var files := 0
	for dir in ["katana", "glaive"]:
		files += DirAccess.get_files_at("res://techniques/data/" + dir).size()
	assert_eq(lib.techniques.size(), files)


func test_required_set_is_present() -> void:
	for id in ["chudan", "jodan_left", "jodan_right", "gedan", "hasso", "waki_gamae",
			"shomen_giri", "kesa_giri_right", "kesa_giri_left", "gyaku_kesa_right", "gyaku_kesa_left",
			"kiri_age", "yoko_giri_right", "yoko_giri_left", "morote_tsuki", "katate_tsuki",
			"men", "kote", "do", "joge_buri", "naname_buri", "shomen_suburi", "sayu_men", "haya_suburi",
			"suri_ashi", "okuri_ashi", "ayumi_ashi", "hiraki_ashi", "tsugi_ashi", "fumikomi_ashi"]:
		assert_true(lib.techniques.has(id), id)


func test_text_is_original_and_sourced() -> void:
	for id in lib.order:
		var t: Technique = lib.techniques[id]
		assert_ne(lib.source_text(t), "", id)
		if (t.data["source"] as Array).has("general") and t.category == "cuts":
			assert_eq(t.data["reliability"], "low", "%s: общая техника помечена как упрощённая" % id)


func test_edge_leads_in_every_cut() -> void:
	_each(func(t: Technique, name: String) -> void:
		var track := ReferenceTrack.build(t, m, _spec(t))
		for s in t.strikes():
			var info := track.strike_info(s)
			if s["kind"] != "cut":
				continue
			assert_lt(info["hasuji"], 12.0, name + ": хасудзи эталона")
			assert_gt(info["edge"], 0.9, name + ": лезвием вперёд")
			assert_gt(info["peak"], float(s["speed"]), name + ": эталон быстрее цели"))


func test_hands_can_reach() -> void:
	# короткие и длинные люди: рука не дальше вытянутой (плечо подаётся ~3 см)
	for h in [1.5, 1.75, 2.0]:
		var bm := BodyMetrics.new()
		bm.height = h
		_each(func(t: Technique, name: String) -> void:
			for k in t.keys:
				var p := t.sample(k.t, bm)
				for side in [HandState.LEFT, HandState.RIGHT]:
					if not p.on_weapon[side]:
						continue
					var d := bm.shoulder(p.root, side).distance_to((p.hands[side] as Transform3D).origin)
					assert_lt(d, bm.get_arm_length() + 0.05, "%s рост %.2f кадр %.2f рука %d" % [name, h, k.t, side]))


func test_tip_stays_above_floor() -> void:
	_each(func(t: Technique, name: String) -> void:
		assert_gt(ReferenceTrack.build(t, m, _spec(t)).min_tip(m), 0.03, name))


func test_motion_is_continuous() -> void:
	_each(func(t: Technique, name: String) -> void:
		var track := ReferenceTrack.build(t, m, _spec(t))
		var worst := 0.0
		for f in track.frames:
			worst = maxf(worst, f.speed)
		assert_lt(worst, 20.0, name + ": нет скачков"))


func test_hands_sit_on_the_handle() -> void:
	var t := lib.get_technique("men")
	var p := t.sample(1.4, m)
	var right: Transform3D = p.hands[HandState.RIGHT]
	assert_almost_eq((p.weapon.affine_inverse() * right.origin).z, 0.055, 1e-3)
	var lt := lib.get_technique("men", true).sample(1.4, m)
	assert_almost_eq((lt.weapon.affine_inverse() * (lt.hands[HandState.LEFT] as Transform3D).origin).z, 0.055, 1e-3, "у левши у цубы левая")


func test_left_handed_is_exact_mirror() -> void:
	for id in ["kesa_giri_right", "do", "waki_gamae", "hiraki_ashi"]:
		var a := lib.get_technique(id)
		var b := lib.get_technique(id, true)
		for i in range(12):
			var t := a.duration() * i / 11.0
			var pa := a.sample(t, m)
			var pb := b.sample(t, m)
			var tip := pa.weapon * spec.tip_point()
			var mirrored := pb.weapon * spec.tip_point()
			assert_almost_eq(Vector3(-tip.x, tip.y, tip.z), mirrored, Vector3.ONE * 2e-3, "%s t=%.2f" % [id, t])


func test_left_variant_keeps_grip() -> void:
	var t := lib.get_technique("kesa_giri_left")
	assert_eq(t.side, "left")
	assert_almost_eq(float(t.sample(1.4, m).grips[HandState.RIGHT]), -0.055, 1e-4, "правая остаётся у цубы")


func test_katate_tsuki_releases_right_hand() -> void:
	var t := lib.get_technique("katate_tsuki")
	assert_true(t.sample(0.2, m).on_weapon[HandState.RIGHT])
	assert_false(t.sample(0.9, m).on_weapon[HandState.RIGHT])
	assert_true(t.sample(t.duration(), m).on_weapon[HandState.RIGHT])


func test_schema_reports_problems() -> void:
	var good: Dictionary = lib.techniques["men"].data
	assert_eq(TechniqueSchema.validate(good, lib.sources, lib.concepts).size(), 0)
	var cases := {
		"reliability": func(d: Dictionary) -> void: d["reliability"] = "точно",
		"name.orig": func(d: Dictionary) -> void: d["name"]["orig"] = "",
		"время": func(d: Dictionary) -> void: d["keyframes"][2]["t"] = 0.1,
		"hand": func(d: Dictionary) -> void: d["keyframes"][1]["hand"] = [0, 1.0, 0],
		"неизвестный код": func(d: Dictionary) -> void: d["errors"]["oops"] = "x",
		"source": func(d: Dictionary) -> void: d["source"] = ["nope"],
		"strikes": func(d: Dictionary) -> void: d["strikes"] = [],
	}
	for key in cases:
		var bad := good.duplicate(true)
		cases[key].call(bad)
		var errs := TechniqueSchema.validate(bad, lib.sources, lib.concepts)
		assert_true(", ".join(errs).contains(key), "%s → %s" % [key, errs])


func test_player_steps_and_loops() -> void:
	var p := TechniquePlayer.new()
	p.setup(lib.get_technique("men"))
	p.speed = 1.0
	p.tick(0.2)
	assert_almost_eq(p.time, 0.2, 1e-4)
	p.step_forward()
	for i in range(400):
		p.tick(0.01)
	assert_false(p.playing, "встал на ключевом кадре")
	assert_eq(p.step_info().x, 2)
	var at := p.time
	p.step_back()
	assert_lt(p.time, at)
	p.restart()
	var wrapped := false
	for i in range(600):
		var before := p.time
		p.tick(0.01)
		wrapped = wrapped or p.time < before
	assert_true(wrapped, "показ повторяется")
	p.speed = 0.25
	p.restart()
	p.tick(1.0)
	assert_almost_eq(p.time, 0.25, 1e-4)

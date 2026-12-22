extends GutTest
## Разрез тела плоскостью и правила реза: чистый удар режет, плашмя
## отскакивает, медленный застревает.

const DT := 1.0 / 90.0

var katana := WeaponSpec.make("katana")


func _mat() -> ConvexSolid:
	return ConvexSolid.cylinder(0.05, 0.7, 1.6)


func test_slice_keeps_volume_and_closes_halves() -> void:
	var s := _mat()
	var full := PI * 0.05 * 0.05 * 0.9
	assert_almost_eq(s.volume(), full, full * 0.02)
	for angle in [0.0, 20.0, 45.0, 70.0]:
		var n := Vector3.UP.rotated(Vector3.BACK, deg_to_rad(angle))
		var parts := s.slice(Plane(n, Vector3(0.01, 1.2, 0.0)))
		assert_not_null(parts[0])
		assert_not_null(parts[1])
		assert_almost_eq((parts[0] as ConvexSolid).volume() + (parts[1] as ConvexSolid).volume(), s.volume(), full * 0.001, "угол %.0f" % angle)
		assert_gt((parts[0] as ConvexSolid).centroid().y, (parts[1] as ConvexSolid).centroid().y)
		for h: ConvexSolid in parts:
			_assert_closed(h)


## Замкнутая поверхность: сумма площадей граней с нормалями равна нулю.
func _assert_closed(s: ConvexSolid) -> void:
	var sum := Vector3.ZERO
	for f in s.faces:
		sum += f.normal * ConvexSolid._area(f.points)
	assert_lt(sum.length(), 1e-4, "поверхность замкнута")


func test_many_random_slices_stay_valid() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for run in range(20):
		var pieces: Array[ConvexSolid] = [_mat()]
		var total := pieces[0].volume()
		for i in range(8):
			var p: ConvexSolid = pieces.pop_at(rng.randi() % pieces.size())
			var n := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
			for half in p.slice(Plane(n, p.centroid())):
				if half:
					pieces.append(half)
		var sum := 0.0
		for p in pieces:
			sum += p.volume()
			_assert_closed(p)
		assert_almost_eq(sum, total, total * 0.002)


func test_plane_outside_leaves_whole() -> void:
	var s := _mat()
	var parts := s.slice(Plane(Vector3.UP, Vector3(0, 2.0, 0)))
	assert_null(parts[0])
	assert_eq(parts[1], s)


func test_mesh_faces_look_outside() -> void:
	var half: ConvexSolid = _mat().slice(Plane(Vector3(0.5, 1, 0).normalized(), Vector3(0, 1.2, 0)))[0]
	var mesh := half.build_mesh(null, null)
	assert_eq(mesh.get_surface_count(), 2)
	var c := half.centroid()
	for si in range(2):
		var v: PackedVector3Array = mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
		for i in range(0, v.size(), 3):
			var n := (v[i + 1] - v[i]).cross(v[i + 2] - v[i])
			if n.length() > 1e-9:
				# по часовой стрелке снаружи: векторное произведение смотрит внутрь
				assert_lt(n.dot((v[i] + v[i + 1] + v[i + 2]) / 3.0 - c), 1e-9)


## Мах клинком через мат: dir — ход лезвия, roll — разворот плашмя.
func _swing(dir: Vector3, speed: float, roll_deg := 0.0, brake := 1.0) -> Dictionary:
	var axis := Vector3(0, 0.0, -1.0)
	var edge := dir.normalized().rotated(axis, deg_to_rad(roll_deg))
	var basis := Basis(axis.cross(-edge).normalized() * 1.0, -edge, -axis)
	assert_almost_eq(basis.determinant(), 1.0, 0.01)
	var cutter := BladeCutter.new(katana)
	var solid := _mat()
	var center := Vector3(0, 1.15, 0.55)
	var x := -0.6
	var prev := Transform3D(basis, center + dir.normalized() * x)
	for i in range(400):
		var v := speed * (brake if x > -0.05 else 1.0)
		x += v * DT
		var cur := Transform3D(basis, center + dir.normalized() * x)
		var ev := cutter.feed(solid, Transform3D(), prev, cur, DT)
		if not ev.is_empty():
			ev["solid"] = solid
			return ev
		prev = cur
		if x > 0.8:
			break
	return {}


func test_clean_cut_goes_through_at_the_right_angle() -> void:
	for line in CutJudge.LINES:
		var d: Array = CutJudge.LINES[line]["dir"]
		var dir := Vector3(d[0], d[1], 0.0)
		for speed in [7.0, 14.0, 25.0]:
			var ev := _swing(dir, speed)
			assert_eq(ev.get("type"), "cut", "%s %.0f м/с" % [line, speed])
			if ev.get("type") != "cut":
				continue
			var plane: Plane = ev["plane"]
			assert_lt(absf(plane.normal.dot(dir.normalized())), 0.05, "плоскость идёт вдоль удара")
			var res := CutJudge.judge(katana, ev["speed"], ev["hasuji"], ev["twist"], ev["motion"], line)
			assert_eq(res["line"], line)
			assert_gt(float(res["score"]), 70.0)
			assert_lt(float(res["off"]), 5.0)


func test_flat_and_back_edge_bounce() -> void:
	assert_eq(_swing(Vector3(-0.64, -0.77, 0), 12.0, 60.0).get("type"), "blocked", "плашмя")
	assert_eq(_swing(Vector3(-0.64, -0.77, 0), 12.0, 180.0).get("type"), "blocked", "обухом")


func test_slow_strike_sticks() -> void:
	var ev := _swing(Vector3(-0.64, -0.77, 0), 4.0)
	assert_eq(ev.get("type"), "stuck")
	assert_between(float(ev["depth"]), 0.2, 0.9)
	assert_eq(_swing(Vector3(-1, 0, 0), 12.0, 0.0, 0.05).get("type"), "stuck", "затормозил в мате")


func test_blunt_weapon_never_cuts() -> void:
	var st := {"speed": 12.0, "hasuji_deg": 3.0, "edge_lead": 1.0}
	for id in ["bokken", "iaito"]:
		assert_eq(CutJudge.entry(WeaponSpec.make(id), st), "bounce", id)
	assert_eq(CutJudge.entry(katana, st), "cut")


func test_poor_edge_scores_less_and_says_why() -> void:
	var dir := Vector3(-0.64, -0.77, 0)
	var good := CutJudge.judge(katana, 10.0, 4.0, 2.0, dir, "kesa_right")
	var tilted := CutJudge.judge(katana, 10.0, 25.0, 2.0, dir, "kesa_right")
	var other := CutJudge.judge(katana, 10.0, 4.0, 2.0, Vector3(1, 0, 0), "kesa_right")
	assert_gt(float(good["score"]), 90.0)
	assert_lt(float(tilted["score"]), 70.0)
	assert_string_contains(tilted["hint"], "Лезвие")
	assert_lt(float(other["score"]), 20.0)
	assert_string_contains(other["hint"], "направление")


func test_drill_programs() -> void:
	var d := CutDrill.new()
	d.setup("combo", 6)
	assert_eq(d.tasks.size(), 6)
	var r := {"score": 80.0, "clean": 80.0, "hasuji": 5.0, "speed": 9.0, "line": "kesa_right"}
	assert_false(d.add_cut(r), "второй рез — по тому же мату")
	assert_false(d.add_cut(r))
	assert_true(d.add_cut(r), "серия кончилась — новый мат")
	for i in range(3):
		d.add_cut({"score": 50.0, "clean": 50.0, "hasuji": 5.0, "speed": 9.0, "line": "kesa_left"})
	assert_true(d.done())
	assert_eq(d.summary()["weak_side"], "left")
	d.setup("reach", 6)
	assert_eq(d.tasks[1]["place"], "low")
	assert_eq(d.tasks[2]["place"], "far")

class_name WeaponMesh
extends RefCounted
## Процедурные модели оружия по WeaponSpec. Все размеры — в метрах,
## ось оружия — локальная -Z, лезвие — к -Y (см. WeaponSpec).

static var _cache: Dictionary = {}


static func build(spec: WeaponSpec) -> ArrayMesh:
	if _cache.has(spec.id):
		return _cache[spec.id]
	var mesh := ArrayMesh.new()
	match spec.kind:
		"glaive":
			_build_glaive(spec, mesh)
		_:
			_build_katana(spec, mesh)
	_cache[spec.id] = mesh
	return mesh


# --- Клинок с изгибом и сечением синоги-дзукури ------------------------------

## Сечение клинка: лезвие, синоги (ребро), скосы обуха, обух.
## e — смещение лезвия от средней линии (отрицательное, вдоль -Y),
## m — смещение обуха (+Y), t — толщина у синоги.
static func _blade_ring(c: Vector3, ax: Vector3, ay: Vector3, e: float, m: float, t: float,
		shinogi: float, wooden: bool) -> PackedVector3Array:
	var ring := PackedVector3Array()
	if wooden:
		# боккэн — скруглённое линзовидное сечение
		for i in range(10):
			var a := TAU * float(i) / 10.0
			var y := lerpf(e, m, 0.5 + 0.5 * sin(a - PI * 0.5))
			var x := cos(a - PI * 0.5) * t * 0.5
			ring.append(c + ax * x + ay * y)
		return ring
	var w := m - e
	ring.append(c + ay * e + ax * 0.0002)                       # лезвие
	ring.append(c + ay * (e + w * shinogi) + ax * (t * 0.5))      # синоги +X
	ring.append(c + ay * (e + w * 0.95) + ax * (t * 0.36))        # скос обуха +X
	ring.append(c + ay * m)                                       # обух (ребро ивори-мунэ)
	ring.append(c + ay * (e + w * 0.95) - ax * (t * 0.36))
	ring.append(c + ay * (e + w * shinogi) - ax * (t * 0.5))
	ring.append(c + ay * e - ax * 0.0002)
	return ring


static func _blade_profile_v(wooden: bool, shinogi: float) -> PackedFloat32Array:
	if wooden:
		var v := PackedFloat32Array()
		for i in range(10):
			v.append(0.5 + 0.5 * sin(TAU * float(i) / 10.0 - PI * 0.5))
		return v
	return PackedFloat32Array([0.0, shinogi, 0.95, 1.0, 0.95, shinogi, 0.0])


static func _build_blade(spec: WeaponSpec, st: SurfaceTool, wooden: bool) -> void:
	var seg := 30
	var kissaki := 0.035 if spec.kind != "glaive" else 0.12
	var rings: Array = []
	var centers := PackedVector3Array()
	var along := PackedFloat32Array()
	var shinogi := 0.72 if spec.kind != "glaive" else 0.55
	var u0 := spec.blade_u0
	var u1 := spec.tip_u
	for i in range(seg + 1):
		var f := float(i) / seg
		# сгущаем сечения к острию для гладкого кончика
		var u := lerpf(u0, u1, 1.0 - pow(1.0 - f, 1.4))
		var c := spec.blade_center(u)
		var tangent := (spec.blade_center(minf(u + 0.002, u1)) - spec.blade_center(maxf(u - 0.002, u0))).normalized()
		var ay := Vector3.UP.slide(tangent).normalized()
		var ax := ay.cross(tangent).normalized() * -1.0
		var w := spec.blade_width(u)
		var t := lerpf(spec.blade_thick0, spec.blade_thick1, spec.blade_t(u))
		var e := -w * 0.55
		var m := w * 0.45
		if spec.kind == "glaive":
			# глефа: выпуклое лезвие, расширение к середине, острие на линии обуха
			var bt := spec.blade_t(u)
			e = -w * (0.75 + 0.35 * sin(bt * PI * 0.85))
			m = w * 0.25
		var into_tip := u - (u1 - kissaki)
		if into_tip > 0.0:
			var k := clampf(into_tip / kissaki, 0.0, 1.0)
			# фукура: лезвие плавно поднимается к линии обуха
			e = lerpf(e, m * 0.3, 1.0 - sqrt(maxf(1.0 - k * k, 0.0)))
			m = lerpf(m, m * 0.3, k * k)
			t *= (1.0 - 0.85 * k)
		if i == seg:
			e = m * 0.3
			t = 0.0002
		rings.append(_blade_ring(c, ax, ay, e, m, t, shinogi, wooden))
		centers.append(c + ay * ((e + m) * 0.5))
		along.append(spec.blade_t(u))
	MeshKit.loft(st, rings, centers, along, wooden, true, false, _blade_profile_v(wooden, shinogi))


# --- Катана, иайто, боккэн, кодати ------------------------------------------

static func _build_katana(spec: WeaponSpec, mesh: ArrayMesh) -> void:
	var wooden := spec.material == "wood"
	# клинок
	var st := MeshKit.begin()
	_build_blade(spec, st, wooden)
	var blade_mat := "blade_wood" if wooden else ("blade_iaito" if spec.id == "iaito" else "blade")
	if spec.id == "kodachi":
		blade_mat = "blade_wood_dark"
	MeshKit.commit_to(st, mesh, WeaponMaterials.get_mat(blade_mat))

	# рукоять
	st = MeshKit.begin()
	var handle_len := -spec.butt_u
	var rings: Array = []
	var centers := PackedVector3Array()
	var along := PackedFloat32Array()
	var n := 12
	for i in range(n + 1):
		var f := float(i) / n
		var u := lerpf(-0.012, spec.butt_u + 0.012, f)
		# рукоять слегка сужается к середине и расширяется к касире
		var waist := 1.0 - 0.06 * sin(f * PI)
		var c := Vector3(0, 0, -u)
		rings.append(MeshKit.ellipse_ring(c, Vector3.RIGHT, Vector3.UP, 0.0128 * waist, 0.0158 * waist, 16))
		centers.append(c)
		along.append(f)
	MeshKit.loft(st, rings, centers, along, true, false, false)
	var handle_mat := "tsuka"
	if wooden:
		handle_mat = "blade_wood_dark" if spec.id == "kodachi" else "blade_wood"
	MeshKit.commit_to(st, mesh, WeaponMaterials.get_mat(handle_mat))

	if not wooden:
		# фути и касира
		st = MeshKit.begin()
		MeshKit.cylinder_u(st, -0.003, -0.016, 0.0142, 0.0136, 16, true, 1.22)
		MeshKit.cylinder_u(st, spec.butt_u + 0.016, spec.butt_u, 0.0134, 0.0118, 16, true, 1.22)
		MeshKit.commit_to(st, mesh, WeaponMaterials.get_mat("iron"))
		# менуки
		st = MeshKit.begin()
		MeshKit.box(st, Transform3D(Basis(), Vector3(0.0128, 0.0, 0.085)), Vector3(0.004, 0.012, 0.04))
		MeshKit.box(st, Transform3D(Basis(), Vector3(-0.0128, 0.0, 0.11)), Vector3(0.004, 0.012, 0.04))
		MeshKit.commit_to(st, mesh, WeaponMaterials.get_mat("gold"))
		# хабаки и сэппа
		st = MeshKit.begin()
		MeshKit.cylinder_u(st, 0.006, 0.032, 0.0062, 0.0052, 8, true, 2.7)
		MeshKit.commit_to(st, mesh, WeaponMaterials.get_mat("brass"))
		st = MeshKit.begin()
		MeshKit.cylinder_u(st, 0.0035, 0.006, 0.019, 0.019, 20, true, 1.15)
		MeshKit.cylinder_u(st, -0.006, -0.0035, 0.019, 0.019, 20, true, 1.15)
		MeshKit.commit_to(st, mesh, WeaponMaterials.get_mat("copper"))

	if spec.has_guard:
		st = MeshKit.begin()
		var r := 0.038 if spec.id != "kodachi" else 0.031
		var guard_r := r * (0.88 if wooden else 1.0)
		MeshKit.cylinder_u(st, -0.0035, 0.0035, guard_r, guard_r, 28, true, 0.94)
		MeshKit.commit_to(st, mesh, WeaponMaterials.get_mat("black_lacquer" if wooden else "iron"))


# --- Глефа -------------------------------------------------------------------

static func _build_glaive(spec: WeaponSpec, mesh: ArrayMesh) -> void:
	var st := MeshKit.begin()
	_build_blade(spec, st, false)
	MeshKit.commit_to(st, mesh, WeaponMaterials.get_mat("glaive_blade"))

	# втулка, лангеты, подток и крюк
	st = MeshKit.begin()
	MeshKit.cylinder_u(st, -0.16, 0.0, 0.019, 0.017, 8, true)
	MeshKit.cylinder_u(st, 0.0, 0.025, 0.017, 0.012, 8, true)
	for side in [-1.0, 1.0]:
		MeshKit.box(st, Transform3D(Basis(), Vector3(0.0165 * side, 0.0, 0.32)), Vector3(0.003, 0.012, 0.34))
	MeshKit.cylinder_u(st, -1.585, -1.6, 0.0175, 0.0175, 8, true)
	MeshKit.cylinder_u(st, -1.70, -1.6, 0.004, 0.016, 8, true)
	if spec.has_hook:
		# шип на обухе, наклонён к древку
		var hook_c := spec.blade_center(spec.hook_u) + Vector3(0.0, spec.blade_width(spec.hook_u) * 0.25, 0.0)
		var tip := hook_c + Vector3(0.0, 0.085, 0.035)
		var base_a := hook_c + Vector3(0.0, 0.0, -0.035)
		var base_b := hook_c + Vector3(0.0, 0.0, 0.035)
		var th := Vector3(0.004, 0.0, 0.0)
		var centroid := (base_a + base_b + tip) / 3.0
		MeshKit.tri(st, base_a + th, base_b + th, tip, Vector3.RIGHT)
		MeshKit.tri(st, base_a - th, base_b - th, tip, Vector3.LEFT)
		MeshKit.tri(st, base_a + th, base_a - th, tip, ((base_a + tip) * 0.5 - centroid).normalized())
		MeshKit.tri(st, base_b + th, base_b - th, tip, ((base_b + tip) * 0.5 - centroid).normalized())
	MeshKit.commit_to(st, mesh, WeaponMaterials.get_mat("iron"))

	# древко: восьмигранник из ясеня
	st = MeshKit.begin()
	var rings: Array = []
	var centers := PackedVector3Array()
	var along := PackedFloat32Array()
	for i in range(2):
		var u := -0.16 if i == 0 else -1.585
		var c := Vector3(0, 0, -u)
		rings.append(MeshKit.ellipse_ring(c, Vector3.RIGHT, Vector3.UP, 0.0165, 0.0165, 8))
		centers.append(c)
		along.append(float(i) * 6.0)
	MeshKit.loft(st, rings, centers, along, false, false, false)
	MeshKit.commit_to(st, mesh, WeaponMaterials.get_mat("ash_wood"))

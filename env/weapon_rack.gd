class_name WeaponRack
extends StaticBody3D
## Стойка для оружия. Катана-какэ: мечи лежат горизонтально, лезвием вверх,
## рукоятью влево. Стойка для древкового оружия: глефа стоит вертикально.

enum Kind { SWORDS, POLE }

var kind := Kind.SWORDS
var slots: Array[Transform3D] = []   # позы оружия на стойке (локальные)


func setup(k: Kind) -> void:
	kind = k
	collision_layer = Layers.RACK
	collision_mask = 0
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.17, 0.1, 0.06)
	wood.roughness = 0.4
	wood.metallic = 0.0
	var st := MeshKit.begin()
	if kind == Kind.SWORDS:
		_build_swords(st)
	else:
		_build_pole(st)
	var mesh := ArrayMesh.new()
	MeshKit.commit_to(st, mesh, wood)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Поза меча на стойке: ось к острию вдоль +X, лезвие вверх.
static func sword_basis() -> Basis:
	return Basis(Vector3(0, 0, -1), Vector3(0, -1, 0), Vector3(-1, 0, 0))


func _build_swords(st: SurfaceTool) -> void:
	var heights := [0.74, 0.92, 1.1]
	for x in [-0.25, 0.32]:
		MeshKit.box(st, Transform3D(Basis(), Vector3(x, 0.03, 0.0)), Vector3(0.09, 0.06, 0.42))
		MeshKit.box(st, Transform3D(Basis(), Vector3(x, 0.62, 0.0)), Vector3(0.06, 1.24, 0.08))
		_add_shape(Vector3(x, 0.62, 0.0), Vector3(0.06, 1.24, 0.08))
		for h in heights:
			# держатели-рожки
			MeshKit.box(st, Transform3D(Basis(), Vector3(x, h - 0.03, 0.06)), Vector3(0.05, 0.03, 0.1))
	for h in heights:
		# цуба окажется около x = -0.1, рукоять левее, клинок правее
		slots.append(Transform3D(sword_basis(), Vector3(-0.08, h, 0.09)))


func _build_pole(st: SurfaceTool) -> void:
	MeshKit.box(st, Transform3D(Basis(), Vector3(0, 0.04, 0)), Vector3(0.5, 0.08, 0.3))
	for x in [-0.2, 0.2]:
		MeshKit.box(st, Transform3D(Basis(), Vector3(x, 0.7, -0.1)), Vector3(0.05, 1.4, 0.05))
	MeshKit.box(st, Transform3D(Basis(), Vector3(0, 1.32, -0.1)), Vector3(0.5, 0.05, 0.06))
	_add_shape(Vector3(0, 0.04, 0), Vector3(0.5, 0.08, 0.3))
	# глефы стоят вертикально, острием вверх; пятка на подставке
	var up := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))
	for x in [-0.1, 0.1]:
		slots.append(Transform3D(up, Vector3(x, 1.72 + 0.09, 0.0)))


func _add_shape(center: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = center
	add_child(cs)


func slot_global(i: int) -> Transform3D:
	return global_transform * slots[clampi(i, 0, slots.size() - 1)]

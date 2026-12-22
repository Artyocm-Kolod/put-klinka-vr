class_name SayaMesh
extends RefCounted
## Ножны: лакированная трубка по изгибу клинка, роговое устье и наконечник.
## Начало координат — как у вложенного в них меча.

const TAIL := 0.045              # м, ножны длиннее клинка


static func build(spec: WeaponSpec) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	_tube(mesh, spec, 0.012, spec.tip_u + TAIL, 0.0205, 0.0120, "black_lacquer", 22)
	_tube(mesh, spec, 0.006, 0.020, 0.0222, 0.0136, "blade_wood_dark", 2)
	_tube(mesh, spec, spec.tip_u + TAIL - 0.02, spec.tip_u + TAIL + 0.002, 0.0195, 0.0122, "blade_wood_dark", 2)
	# куригата — ушко для шнура
	var st := MeshKit.begin()
	MeshKit.box(st, Transform3D(Basis(), spec.blade_center(0.16) + Vector3(-0.0145, 0.0, 0.0)), Vector3(0.007, 0.013, 0.032))
	MeshKit.commit_to(st, mesh, WeaponMaterials.get_mat("blade_wood_dark"))
	return mesh


static func _tube(mesh: ArrayMesh, spec: WeaponSpec, u0: float, u1: float, ry: float, rx: float, mat: String, n: int) -> void:
	var st := MeshKit.begin()
	var rings := []
	var centers := []
	var along := []
	for i in range(n + 1):
		var f := float(i) / n
		var u := lerpf(u0, u1, f)
		var c := spec.blade_center(minf(u, spec.tip_u)) + Vector3(0, 0, -maxf(u - spec.tip_u, 0.0))
		rings.append(MeshKit.ellipse_ring(c, Vector3.RIGHT, Vector3.UP, rx, ry * (1.0 - 0.10 * f), 16))
		centers.append(c)
		along.append(f)
	MeshKit.loft(st, rings, centers, along, true, true, false)
	MeshKit.commit_to(st, mesh, WeaponMaterials.get_mat(mat))

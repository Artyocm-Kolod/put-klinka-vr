class_name MeshKit
extends RefCounted
## Помощники процедурной геометрии. Godot считает лицевыми треугольники,
## обходящиеся по часовой стрелке, поэтому tri() сам выправляет порядок
## вершин по заданной внешней нормали.


static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3,
		uva := Vector2.ZERO, uvb := Vector2.ZERO, uvc := Vector2.ZERO,
		na := Vector3.ZERO, nb := Vector3.ZERO, nc := Vector3.ZERO) -> void:
	var face := (b - a).cross(c - a)
	if face.dot(n) > 0.0:
		# против часовой при взгляде снаружи — меняем местами b и c
		var tb := b
		b = c
		c = tb
		var tuv := uvb
		uvb = uvc
		uvc = tuv
		var tn := nb
		nb = nc
		nc = tn
	st.set_normal(na if na != Vector3.ZERO else n)
	st.set_uv(uva)
	st.add_vertex(a)
	st.set_normal(nb if nb != Vector3.ZERO else n)
	st.set_uv(uvb)
	st.add_vertex(b)
	st.set_normal(nc if nc != Vector3.ZERO else n)
	st.set_uv(uvc)
	st.add_vertex(c)


static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3,
		uva := Vector2.ZERO, uvb := Vector2.ZERO, uvc := Vector2.ZERO, uvd := Vector2.ZERO) -> void:
	tri(st, a, b, c, n, uva, uvb, uvc)
	tri(st, a, c, d, n, uva, uvc, uvd)


## Соединяет кольца с равным числом вершин. rings[i] — вершины i-го кольца,
## centers[i] — центр кольца (для определения внешней стороны), along[i] — UV.x.
## smooth=true — нормали радиальные (круглые сечения), иначе — по граням.
static func loft(st: SurfaceTool, rings: Array, centers: PackedVector3Array, along: PackedFloat32Array,
		smooth: bool, cap_start := false, cap_end := false, profile_v := PackedFloat32Array()) -> void:
	var n_rings := rings.size()
	if n_rings < 2:
		return
	var count: int = (rings[0] as PackedVector3Array).size()
	for i in range(n_rings - 1):
		var r0: PackedVector3Array = rings[i]
		var r1: PackedVector3Array = rings[i + 1]
		var c0 := centers[i]
		var c1 := centers[i + 1]
		for k in range(count):
			var k2 := (k + 1) % count
			var a := r0[k]
			var b := r0[k2]
			var c := r1[k2]
			var d := r1[k]
			var v0 := float(k) / count if profile_v.is_empty() else profile_v[k]
			var v1 := float(k + 1) / count if profile_v.is_empty() else (profile_v[k2] if k2 != 0 else 1.0)
			var uva := Vector2(along[i], v0)
			var uvb := Vector2(along[i], v1)
			var uvc := Vector2(along[i + 1], v1)
			var uvd := Vector2(along[i + 1], v0)
			var mid := (a + b + c + d) * 0.25
			var cmid := (c0 + c1) * 0.5
			var face_n := (b - a).cross(d - a)
			if face_n.length_squared() < 1e-14:
				face_n = (c - b).cross(d - b)
			if face_n.length_squared() < 1e-14:
				face_n = mid - cmid
			face_n = face_n.normalized()
			if face_n.dot(mid - cmid) < 0.0:
				face_n = -face_n
			if smooth:
				var na := _radial(a, c0, face_n)
				var nb := _radial(b, c0, face_n)
				var nc := _radial(c, c1, face_n)
				var nd := _radial(d, c1, face_n)
				tri(st, a, b, c, face_n, uva, uvb, uvc, na, nb, nc)
				tri(st, a, c, d, face_n, uva, uvc, uvd, na, nc, nd)
			else:
				quad(st, a, b, c, d, face_n, uva, uvb, uvc, uvd)
	if cap_start:
		_cap(st, rings[0], centers[0], centers[0] - centers[1])
	if cap_end:
		_cap(st, rings[n_rings - 1], centers[n_rings - 1], centers[n_rings - 1] - centers[n_rings - 2])


static func _radial(p: Vector3, center: Vector3, fallback: Vector3) -> Vector3:
	var r := p - center
	if r.length_squared() < 1e-12:
		return fallback
	return r.normalized()


static func _cap(st: SurfaceTool, ring: PackedVector3Array, center: Vector3, outward: Vector3) -> void:
	var n := outward.normalized()
	for k in range(ring.size()):
		var k2 := (k + 1) % ring.size()
		tri(st, center, ring[k], ring[k2], n, Vector2(0.5, 0.5), Vector2(0.5, 0.5), Vector2(0.5, 0.5))


## Кольцо-эллипс вокруг центра в плоскости (ax, ay).
static func ellipse_ring(center: Vector3, ax: Vector3, ay: Vector3, rx: float, ry: float, seg: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(seg):
		var a := TAU * float(i) / seg
		out.append(center + ax * (cos(a) * rx) + ay * (sin(a) * ry))
	return out


## Прямоугольный параллелепипед: xform — центр и оси, size — полные размеры.
static func box(st: SurfaceTool, xform: Transform3D, size: Vector3) -> void:
	var h := size * 0.5
	var b := xform.basis
	var o := xform.origin
	var dirs := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
	for d in dirs:
		var n: Vector3 = d
		var t1 := Vector3(n.y, n.z, n.x)
		var t2 := n.cross(t1)
		var c := o + b * (n * h)
		var e1 := b * (t1 * h)
		var e2 := b * (t2 * h)
		var wn := (b * n).normalized()
		quad(st, c - e1 - e2, c + e1 - e2, c + e1 + e2, c - e1 + e2, wn,
			Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))


## Цилиндр вдоль локальной оси -Z формы: от u0 до u1 (u = -z), радиусы r0/r1.
static func cylinder_u(st: SurfaceTool, u0: float, u1: float, r0: float, r1: float, seg: int,
		caps := true, ry_scale := 1.0) -> void:
	var c0 := Vector3(0, 0, -u0)
	var c1 := Vector3(0, 0, -u1)
	var ring0 := ellipse_ring(c0, Vector3.RIGHT, Vector3.UP, r0, r0 * ry_scale, seg)
	var ring1 := ellipse_ring(c1, Vector3.RIGHT, Vector3.UP, r1, r1 * ry_scale, seg)
	loft(st, [ring0, ring1], PackedVector3Array([c0, c1]), PackedFloat32Array([0.0, 1.0]), true, caps, caps)


static func begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func commit_to(st: SurfaceTool, mesh: ArrayMesh, mat: Material) -> void:
	st.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)

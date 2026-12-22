class_name ConvexSolid
extends RefCounted
## Выпуклое тело как набор граней и его разрез плоскостью. Без сцены.
## Обе половины — снова выпуклые тела с закрытым срезом, поэтому их можно
## резать дальше сколько угодно раз. Точки хранятся в исходных осях мата:
## шейдер рисует по ним солому и слои, а срез всегда совпадает.

const EPS := 1e-5

class Face:
	var points: PackedVector3Array
	var normal: Vector3
	var is_cut := false

	func _init(p: PackedVector3Array, n: Vector3, cut := false) -> void:
		points = p
		normal = n
		is_cut = cut


var faces: Array[Face] = []
var radius := 0.0                # для гладких нормалей боковины; 0 — гранёное тело


## Вертикальный цилиндр: ось Y, низ в y0, верх в y1.
static func cylinder(r: float, y0: float, y1: float, sides := 20) -> ConvexSolid:
	var s := ConvexSolid.new()
	s.radius = r
	var top := PackedVector3Array()
	var bottom := PackedVector3Array()
	for i in range(sides):
		var a := TAU * i / sides
		top.append(Vector3(cos(a) * r, y1, sin(a) * r))
		bottom.append(Vector3(cos(a) * r, y0, sin(a) * r))
	for i in range(sides):
		var k := (i + 1) % sides
		var mid := TAU * (i + 0.5) / sides
		s.faces.append(Face.new(PackedVector3Array([bottom[i], bottom[k], top[k], top[i]]), Vector3(cos(mid), 0.0, sin(mid))))
	s.faces.append(Face.new(top, Vector3.UP, true))
	s.faces.append(Face.new(bottom, Vector3.DOWN, true))
	return s


## Разрезать плоскостью. Возвращает [часть со стороны нормали, другая часть];
## если плоскость не проходит через тело — вместо пустой части null.
func slice(plane: Plane) -> Array:
	var over := ConvexSolid.new()
	var under := ConvexSolid.new()
	over.radius = radius
	under.radius = radius
	var rim := PackedVector3Array()
	for f in faces:
		var a := PackedVector3Array()
		var b := PackedVector3Array()
		var n := f.points.size()
		for i in range(n):
			var p := f.points[i]
			var q := f.points[(i + 1) % n]
			var dp := plane.distance_to(p)
			var dq := plane.distance_to(q)
			if dp >= -EPS:
				a.append(p)
			if dp <= EPS:
				b.append(p)
			if absf(dp) <= EPS:
				_add_unique(rim, p)
			if (dp > EPS and dq < -EPS) or (dp < -EPS and dq > EPS):
				var x := p.lerp(q, dp / (dp - dq))
				a.append(x)
				b.append(x)
				_add_unique(rim, x)
		if _area(a) > 1e-9:
			over.faces.append(Face.new(a, f.normal, f.is_cut))
		if _area(b) > 1e-9:
			under.faces.append(Face.new(b, f.normal, f.is_cut))
	if rim.size() < 3:
		return [self, null] if centroid_distance(plane) > 0.0 else [null, self]
	var cap := _sorted_around(rim, plane.normal)
	over.faces.append(Face.new(cap, -plane.normal, true))
	under.faces.append(Face.new(cap, plane.normal, true))
	return [over if over.volume() > 1e-9 else null, under if under.volume() > 1e-9 else null]


func centroid_distance(plane: Plane) -> float:
	return plane.distance_to(centroid())


## Объём по теореме о дивергенции: пирамиды от центра к каждой грани.
func volume() -> float:
	var c := _mean_point()
	var v := 0.0
	for f in faces:
		v += _area(f.points) * maxf((f.points[0] - c).dot(f.normal), 0.0) / 3.0
	return v


func centroid() -> Vector3:
	var c := _mean_point()
	var total := 0.0
	var sum := Vector3.ZERO
	for f in faces:
		var a := f.points[0]
		for i in range(1, f.points.size() - 1):
			var b := f.points[i]
			var d := f.points[i + 1]
			var v := absf((a - c).dot((b - c).cross(d - c))) / 6.0
			sum += (a + b + d + c) * 0.25 * v
			total += v
	return sum / total if total > 1e-12 else c


func points() -> PackedVector3Array:
	var out := PackedVector3Array()
	for f in faces:
		for p in f.points:
			_add_unique(out, p)
	return out


func aabb() -> AABB:
	var box := AABB(faces[0].points[0], Vector3.ZERO)
	for f in faces:
		for p in f.points:
			box = box.expand(p)
	return box


## Какая часть отрезка a→b внутри тела: Vector2(от, до) в долях 0..1
## или Vector2(1, 0), если отрезок проходит мимо.
func clip_segment(a: Vector3, b: Vector3) -> Vector2:
	var t0 := 0.0
	var t1 := 1.0
	for f in faces:
		var da := (a - f.points[0]).dot(f.normal)
		var db := (b - f.points[0]).dot(f.normal)
		if da > 0.0 and db > 0.0:
			return Vector2(1.0, 0.0)
		if da > 0.0:
			t0 = maxf(t0, da / (da - db))
		elif db > 0.0:
			t1 = minf(t1, da / (da - db))
		if t0 > t1:
			return Vector2(1.0, 0.0)
	return Vector2(t0, t1)


## Меш: поверхность 0 — боковина, 1 — торцы и срезы.
func build_mesh(skin: Material, cut: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for want_cut in [false, true]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var any := false
		for f in faces:
			if f.is_cut != want_cut:
				continue
			any = true
			for i in range(1, f.points.size() - 1):
				var tri := [f.points[0], f.points[i], f.points[i + 1]]
				# лицевые треугольники в Godot — по часовой стрелке
				if ((tri[1] - tri[0]) as Vector3).cross(tri[2] - tri[0]).dot(f.normal) > 0.0:
					tri = [tri[0], tri[2], tri[1]]
				for p: Vector3 in tri:
					var smooth: bool = radius > 0.0 and not want_cut
					st.set_normal(Vector3(p.x, 0.0, p.z).normalized() if smooth else f.normal)
					st.add_vertex(p)
		if any:
			st.commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, cut if want_cut else skin)
	return mesh


func _mean_point() -> Vector3:
	var s := Vector3.ZERO
	var n := 0
	for f in faces:
		for p in f.points:
			s += p
			n += 1
	return s / maxi(n, 1)


static func _area(p: PackedVector3Array) -> float:
	var s := Vector3.ZERO
	for i in range(1, p.size() - 1):
		s += (p[i] - p[0]).cross(p[i + 1] - p[0])
	return s.length() * 0.5


static func _add_unique(list: PackedVector3Array, p: Vector3) -> void:
	for q in list:
		if q.distance_squared_to(p) < 1e-9:
			return
	list.append(p)


static func _sorted_around(list: PackedVector3Array, normal: Vector3) -> PackedVector3Array:
	var c := Vector3.ZERO
	for p in list:
		c += p
	c /= list.size()
	var x := (list[0] - c).normalized()
	var y := normal.cross(x)
	var arr := Array(list)
	arr.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return atan2((a - c).dot(y), (a - c).dot(x)) < atan2((b - c).dot(y), (b - c).dot(x)))
	return PackedVector3Array(arr)

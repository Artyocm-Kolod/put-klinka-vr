class_name EnvBuilder
extends RefCounted
## Собирает статическую геометрию зала в один ArrayMesh (по поверхности на
## материал) — мало вызовов отрисовки, что важно для Quest 3.

var _tools: Dictionary = {}      # ключ материала -> SurfaceTool
var _mats: Dictionary = {}       # ключ материала -> Material
var _order: Array[String] = []


func add_material(key: String, mat: Material) -> void:
	_mats[key] = mat


func _st(key: String) -> SurfaceTool:
	if not _tools.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = st
		_order.append(key)
	return _tools[key]


## Параллелепипед с центром center и полными размерами size.
func box(key: String, center: Vector3, size: Vector3, rot := Basis()) -> void:
	MeshKit.box(_st(key), Transform3D(rot, center), size)


## Прямоугольник (одна сторона). normal — куда смотрит лицевая сторона.
func quad(key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	MeshKit.quad(_st(key), a, b, c, d, normal.normalized(), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))


## Вертикальная стена в плоскости, заданной отрезком (p0 -> p1) по полу,
## от y0 до y1, лицом в сторону normal.
func wall(key: String, p0: Vector3, p1: Vector3, y0: float, y1: float, normal: Vector3) -> void:
	quad(key, Vector3(p0.x, y0, p0.z), Vector3(p1.x, y0, p1.z), Vector3(p1.x, y1, p1.z), Vector3(p0.x, y1, p0.z), normal)


func build() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for key in _order:
		var st: SurfaceTool = _tools[key]
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _mats.get(key))
	return mesh


func is_empty() -> bool:
	return _order.is_empty()

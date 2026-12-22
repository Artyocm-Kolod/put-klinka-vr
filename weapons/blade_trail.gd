class_name BladeTrail
extends MeshInstance3D
## Лента-след клинка между двумя точками (рабочая часть и остриё).
## Два применения: живой след удара пользователя (add) и готовая лента
## эталона, которая подсвечивается по ходу показа (build_reference).

const MAX_POINTS := 240

var _a := PackedVector3Array()
var _b := PackedVector3Array()
var _c := PackedColorArray()
var _mesh := ArrayMesh.new()
var _mat: ShaderMaterial
var _dirty := false

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
uniform float now = 1000.0;
uniform float window = 0.35;
uniform float rest_alpha = 1.0;
void fragment() {
	float age = now - UV.x;
	float glow = age >= 0.0 && age < window ? 1.0 - age / window : 0.0;
	ALBEDO = COLOR.rgb;
	// у самых глаз лента тает, чтобы не закрывать обзор
	float near = smoothstep(0.45, 1.0, length(VERTEX));
	ALPHA = COLOR.a * mix(rest_alpha, 1.0, glow) * mix(0.35, 1.0, UV.y) * near;
}
"""

static var _shader: Shader


func _init() -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	mesh = _mesh
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func clear() -> void:
	_a.clear()
	_b.clear()
	_c.clear()
	_mesh.clear_surfaces()
	_dirty = false


func point_count() -> int:
	return _a.size()


func add(inner: Vector3, tip: Vector3, color: Color) -> void:
	if _a.size() > 0 and _b[_b.size() - 1].distance_to(tip) < 0.012:
		return
	if _a.size() >= MAX_POINTS:
		_a.remove_at(0)
		_b.remove_at(0)
		_c.remove_at(0)
	_a.append(inner)
	_b.append(tip)
	_c.append(color)
	_dirty = true


func _process(_delta: float) -> void:
	if _dirty:
		_rebuild(PackedFloat32Array())
		_dirty = false


func _rebuild(times: PackedFloat32Array) -> void:
	_mesh.clear_surfaces()
	var n := _a.size()
	if n < 2:
		return
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	for i in range(n):
		var t := times[i] if times.size() == n else 0.0
		v.append(_a[i])
		v.append(_b[i])
		uv.append(Vector2(t, 0.0))
		uv.append(Vector2(t, 1.0))
		col.append(_c[i])
		col.append(_c[i])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_COLOR] = col
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arr)


## Лента всех ударов техники в осях исходной стойки.
func build_reference(t: Technique, m: BodyMetrics, spec: WeaponSpec, color: Color, rest_alpha := 0.35) -> void:
	clear()
	var times := PackedFloat32Array()
	var inner := spec.edge_point(spec.edge_u0)
	var tip := spec.tip_point()
	for s in t.strikes():
		# у пятки след идёт от другого конца древка
		var butt := str(s.get("kind")) == "butt"
		var p0 := WeaponSpec.point_at(spec.butt_u + 0.35) if butt else inner
		var p1 := WeaponSpec.point_at(spec.butt_u) if butt else tip
		var a := float(s["from"])
		var b := float(s["to"])
		var n := clampi(int((b - a) * 120.0), 12, 60)
		for i in range(n + 1):
			var at := lerpf(a, b, float(i) / n)
			var x := t.sample(at, m).weapon
			_a.append(x * p0)
			_b.append(x * p1)
			# между ударами лента разрывается прозрачной точкой
			_c.append(Color(color, 0.0 if (i == 0 or i == n) and t.strikes().size() > 1 else color.a))
			times.append(at)
	_mat.set_shader_parameter("rest_alpha", rest_alpha)
	_rebuild(times)


func set_now(t: float) -> void:
	_mat.set_shader_parameter("now", t)

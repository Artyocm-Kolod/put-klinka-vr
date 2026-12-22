class_name HandVisual
extends Node3D
## Кисть игрока, сжатая вокруг рукояти, и рукав.
##
## Оси позы хвата OpenXR: -Z — вдоль рукояти к большому пальцу, -Y — вперёд,
## куда смотрят костяшки, +Y — к запястью. Ось X идёт поперёк ладони и у рук
## РАЗНАЯ: у правой тыльная сторона кисти на +X, у левой — на -X (сожмите
## кулаки большими пальцами вверх: +X у обеих показывает вправо).

const SKIN := Color(0.80, 0.60, 0.47)
const SLEEVE := Color(0.13, 0.17, 0.34)
const TRIM := Color(0.78, 0.76, 0.70)

## Точки правой кисти: x — к тыльной стороне. Для левой x меняет знак.
const FINGER_Z := [-0.025, -0.005, 0.015, 0.033]
const FINGER_R := [0.0095, 0.0098, 0.0093, 0.0080]
const FINGER_PATH := [Vector2(0.031, -0.018), Vector2(0.006, -0.035), Vector2(-0.023, -0.020), Vector2(-0.027, 0.003)]
const THUMB_PATH := [Vector3(0.024, 0.050, -0.006), Vector3(0.003, 0.038, -0.031), Vector3(-0.021, 0.024, -0.038), Vector3(-0.036, 0.004, -0.034)]
const THUMB_R := [0.0140, 0.0118, 0.0102]
const WRIST := Vector3(0.027, 0.066, 0.012)
const FOREARM_DIR := Vector3(0.0, 0.92, 0.39)
const WRIST_BEND := 1.2          # рад

var side := HandState.RIGHT
var sleeve: Node3D


## Знак оси X, на котором тыльная сторона кисти.
static func dorsal_sign(s: int) -> float:
	return 1.0 if s == HandState.RIGHT else -1.0


## Точка кисти в осях позы хвата для нужной руки.
static func at(s: int, p: Vector3) -> Vector3:
	return Vector3(p.x * dorsal_sign(s), p.y, p.z)


func setup(s: int) -> void:
	side = s
	var skin := MeshKit.begin()
	for i in range(4):
		var z: float = FINGER_Z[i]
		var r: float = FINGER_R[i]
		# пясть: от запястья к костяшке
		_bone(skin, Vector3(0.029, 0.052, 0.008 + z * 0.55), _finger_point(0, z), r * 1.25, r * 1.12)
		for k in range(3):
			_bone(skin, _finger_point(k, z), _finger_point(k + 1, z), r * (1.06 - 0.06 * k), r * (1.0 - 0.06 * k))
	for k in range(3):
		_bone(skin, THUMB_PATH[k], THUMB_PATH[k + 1], THUMB_R[k], THUMB_R[k] * 0.9)
	# подушечка ладони и запястье
	_bone(skin, Vector3(0.026, 0.048, 0.030), Vector3(0.026, 0.010, 0.032), 0.0125, 0.0115)
	_bone(skin, Vector3(0.028, 0.048, 0.006), WRIST, 0.024, 0.0235)
	_bone(skin, WRIST, WRIST + FOREARM_DIR.normalized() * 0.012, 0.0235, 0.0235)
	_commit(self, skin, SKIN, 0.65)
	# рукав крепится в запястье и поворачивается к локтю
	sleeve = Node3D.new()
	sleeve.name = "Sleeve"
	sleeve.position = at(side, WRIST)
	add_child(sleeve)
	var cloth := MeshKit.begin()
	_tube(cloth, Vector3.UP * 0.022, Vector3.UP * 0.15, 0.032, 0.045)
	_commit(sleeve, cloth, SLEEVE, 0.9)
	var trim := MeshKit.begin()
	_tube(trim, Vector3.UP * 0.017, Vector3.UP * 0.026, 0.0325, 0.0335)
	_commit(sleeve, trim, TRIM, 0.9)
	_turn_sleeve(FOREARM_DIR.normalized())


func wrist_world() -> Vector3:
	return global_transform * at(side, WRIST)


## Направить предплечье к локтю (мировая точка). Запястье живое: дальше
## WRIST_BEND от естественного положения рукав не отклоняется.
func aim_forearm(elbow: Vector3) -> void:
	var dir := global_transform.basis.inverse() * (elbow - wrist_world())
	if dir.length() < 1e-4:
		return
	dir = dir.normalized()
	var rest := FOREARM_DIR.normalized()
	var angle := rest.angle_to(dir)
	if angle > WRIST_BEND:
		dir = rest.slerp(dir, WRIST_BEND / angle)
	_turn_sleeve(dir.normalized())


func _turn_sleeve(dir: Vector3) -> void:
	sleeve.basis = Basis(Quaternion(Vector3.UP, dir))


static func _finger_point(k: int, z: float) -> Vector3:
	var p: Vector2 = FINGER_PATH[k]
	return Vector3(p.x, p.y, z)


static func _axis_basis(d: Vector3) -> Basis:
	var y := d.normalized()
	var x := y.cross(Vector3.BACK)
	if x.length() < 0.05:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	return Basis(x, y, x.cross(y))


## Фаланга: усечённый конус со сферами на концах.
func _bone(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float) -> void:
	_tube(st, a, b, ra, rb)
	for e in [[a, ra], [b, rb]]:
		var sm := SphereMesh.new()
		sm.radius = e[1]
		sm.height = e[1] * 2.0
		sm.radial_segments = 10
		sm.rings = 5
		st.append_from(sm, 0, Transform3D(Basis(), at(side, e[0])))


func _tube(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float) -> void:
	var pa := at(side, a)
	var pb := at(side, b)
	var cm := CylinderMesh.new()
	cm.bottom_radius = ra
	cm.top_radius = rb
	cm.height = pa.distance_to(pb)
	cm.radial_segments = 12
	cm.rings = 0
	st.append_from(cm, 0, Transform3D(_axis_basis(pb - pa), (pa + pb) * 0.5))


func _commit(parent: Node3D, st: SurfaceTool, color: Color, roughness: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic_specular = 0.25
	var mesh := ArrayMesh.new()
	MeshKit.commit_to(st, mesh, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

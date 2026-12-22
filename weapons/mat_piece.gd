class_name MatPiece
extends RigidBody3D
## Кусок мата: целый рулон на стойке или отрезанная часть.

const DENSITY := 95.0            # кг/м³ вымоченной соломы — для правдоподобного падения
const MIN_VOLUME := 1.2e-4       # меньше — режется уже нечего

var solid: ConvexSolid
var standing := false            # держится на стойке
var age := 0.0
var _mesh: MeshInstance3D
var _shape: CollisionShape3D

static var _skin: ShaderMaterial
static var _cut: ShaderMaterial


func setup(s: ConvexSolid, on_stand: bool) -> void:
	if _skin == null:
		_skin = ShaderMaterial.new()
		_skin.shader = load("res://env/mat.gdshader")
		_cut = _skin.duplicate()
		_cut.set_shader_parameter("cut_face", true)
	_mesh = MeshInstance3D.new()
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	_shape = CollisionShape3D.new()
	add_child(_shape)
	collision_layer = Layers.TARGET
	collision_mask = Layers.ENV | Layers.TARGET
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	pm.bounce = 0.02
	physics_material_override = pm
	set_meta("sound", "mat")
	standing = on_stand
	freeze = on_stand
	set_solid(s)


func set_solid(s: ConvexSolid) -> void:
	solid = s
	_mesh.mesh = s.build_mesh(_skin, _cut)
	var cs := ConvexPolygonShape3D.new()
	cs.points = s.points()
	_shape.shape = cs
	mass = clampf(s.volume() * DENSITY * 4.0, 0.05, 6.0)
	center_of_mass = s.centroid()


func can_cut() -> bool:
	return solid.volume() > MIN_VOLUME


## Высота верхней точки над основанием, м.
func top() -> float:
	return solid.aabb().end.y


func _physics_process(delta: float) -> void:
	if not standing:
		age += delta

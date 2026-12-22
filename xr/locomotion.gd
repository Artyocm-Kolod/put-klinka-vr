class_name Locomotion
extends Node3D
## Ходьба по залу стиком и поворот рывком. Левый стик — идти туда, куда
## смотрите; правый — поворот на 45° (в настройках можно поменять местами).
## Стены зала стик не проходит. Настоящие шаги ногами не ограничены.

const DEAD := 0.2
const RUNUP := 0.12              # с, разгон и остановка
const WALL := 0.35               # м от стены
const TURN := 45.0

var rig: Node3D
var hall: Hall
var speed := 1.6                 # м/с, 0 — выключено
var turn := true
var swapped := false
var shade := true                # темнее по краям на ходу: меньше укачивает
var blocked := Callable()        # (side) -> bool: этот стик занят меню

var velocity := Vector3.ZERO
var _latched := false
var _ring: MeshInstance3D
var _dark := 0.0


func setup(r: Node3D, h: Hall) -> void:
	rig = r
	hall = h
	process_priority = -110          # до рига: позы рук читаются уже на новом месте
	_ring = MeshInstance3D.new()
	_ring.mesh = _shade_mesh()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 100
	_ring.material_override = mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.top_level = true
	_ring.visible = false
	add_child(_ring)


func walk_side() -> int:
	return HandState.RIGHT if swapped else HandState.LEFT


func _stick(side: int) -> Vector2:
	if blocked.is_valid() and blocked.call(side):
		return Vector2.ZERO
	return (rig.call("get_hand", side) as HandState).stick


func _process(delta: float) -> void:
	if rig == null or delta <= 0.0:
		return
	_walk(_stick(walk_side()), delta)
	_snap(_stick(1 - walk_side()).x)
	_update_shade(delta)


## Стик -> скорость: вперёд — куда смотрит голова, без наклона.
static func wish(stick: Vector2, head: Transform3D, top: float) -> Vector3:
	var n := stick.length()
	if n < DEAD:
		return Vector3.ZERO
	var fwd := BodyMetrics.head_forward(head)
	var right := fwd.cross(Vector3.UP)
	var push := clampf((n - DEAD) / (1.0 - DEAD), 0.0, 1.0)
	return (fwd * stick.y + right * stick.x).normalized() * push * top


func _walk(stick: Vector2, delta: float) -> void:
	var head: Transform3D = rig.call("head_xform")
	velocity = velocity.lerp(wish(stick, head, speed), 1.0 - exp(-delta / (RUNUP * 0.5)))
	if velocity.length() < 0.02:
		velocity = Vector3.ZERO
		return
	rig.global_position += allowed(head.origin, velocity * delta)


## Шаг, укороченный у стены. Снаружи пускает только обратно в зал.
func allowed(at: Vector3, step: Vector3) -> Vector3:
	var out := step
	out.x = _limit(at.x, step.x, hall.x_min + WALL, hall.x_max - WALL)
	out.z = _limit(at.z, step.z, hall.z_min + WALL, hall.z_max - WALL)
	out.y = 0.0
	return out


static func _limit(at: float, step: float, low: float, high: float) -> float:
	if step > 0.0:
		return clampf(high - at, 0.0, step)
	return -clampf(at - low, 0.0, -step)


func _snap(x: float) -> void:
	if turn and absf(x) > 0.75 and not _latched:
		_latched = true
		rig.call("rotate_around_head", -signf(x) * deg_to_rad(TURN))
	elif absf(x) < 0.3:
		_latched = false


func _update_shade(delta: float) -> void:
	var want := clampf(velocity.length() / 1.2, 0.0, 1.0) if shade else 0.0
	_dark = move_toward(_dark, want, delta / 0.2)
	_ring.visible = _dark > 0.01
	if _ring.visible:
		_ring.global_transform = rig.call("head_xform")
		(_ring.material_override as StandardMaterial3D).albedo_color = Color(1, 1, 1, _dark)


## Кольцо перед глазами: в середине прозрачно, к краям темнеет.
static func _shade_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := [[0.30, 0.0], [0.46, 0.75], [1.6, 0.95]]
	var n := 28
	for r in range(rings.size() - 1):
		for i in range(n):
			var q := []
			for c in [[r, i], [r, i + 1], [r + 1, i + 1], [r + 1, i]]:
				var a: float = TAU * float(c[1]) / n
				var k: Array = rings[c[0]]
				q.append([Vector3(cos(a) * float(k[0]), sin(a) * float(k[0]), -0.4), Color(0.01, 0.01, 0.015, float(k[1]))])
			for j: int in [0, 1, 2, 0, 2, 3]:
				st.set_color(q[j][1])
				st.add_vertex(q[j][0])
	return st.commit()

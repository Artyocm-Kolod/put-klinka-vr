class_name BodyMetrics
extends RefCounted
## Антропометрия пользователя. Эталоны техник хранятся в долях роста
## относительно центра плеч и масштабируются через этот класс.
##
## Пропорции — средние антропометрические доли роста (H):
## глаза 0.936H, плечевые суставы 0.818H, тазобедренные 0.53H,
## плечо 0.186H, предплечье 0.146H, расстояние между плечевыми суставами ~0.2H.

const REF_HEIGHT := 1.75

var height := 1.75
var arm_length := 0.0      # плечевой сустав → центр хвата (0 — оценить по росту)
var shoulder_width := 0.0  # между плечевыми суставами (0 — оценить по росту)
var left_handed := false


static func from_dict(d: Dictionary) -> BodyMetrics:
	var m := BodyMetrics.new()
	m.height = clampf(float(d.get("height", 1.75)), 1.2, 2.2)
	m.arm_length = float(d.get("arm_length", 0.0))
	m.shoulder_width = float(d.get("shoulder_width", 0.0))
	m.left_handed = bool(d.get("left_handed", false))
	return m


func to_dict() -> Dictionary:
	return {
		"height": height,
		"arm_length": arm_length,
		"shoulder_width": shoulder_width,
		"left_handed": left_handed,
	}


func scale() -> float:
	return height / REF_HEIGHT


func get_arm_length() -> float:
	return arm_length if arm_length > 0.3 else height * 0.37


func get_shoulder_width() -> float:
	return shoulder_width if shoulder_width > 0.2 else height * 0.2


func upper_arm_length() -> float:
	return get_arm_length() * 0.52


func forearm_length() -> float:
	return get_arm_length() * 0.48


func eye_height() -> float:
	return height * 0.936


func shoulder_height() -> float:
	return height * 0.818


func hip_height() -> float:
	return height * 0.53


func thigh_length() -> float:
	return height * 0.245


func shin_length() -> float:
	return height * 0.246


## Точка шеи — устойчива к кивкам головы: ~7 см ниже и ~9 см позади глаз.
func neck_from_head(head: Transform3D) -> Vector3:
	return head.origin + head.basis * (Vector3(0.0, -0.07, 0.09) * scale())


## Горизонтальное направление «вперёд» по голове (вектор длины 1, y = 0).
static func head_forward(head: Transform3D) -> Vector3:
	var fwd := -head.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.01:
		# смотрит строго вверх/вниз — берём направление макушки
		fwd = head.basis.y * (1.0 if head.basis.z.y > 0.0 else -1.0)
		fwd.y = 0.0
	if fwd.length_squared() < 1e-6:
		return Vector3.FORWARD
	return fwd.normalized()


## Система координат тела: начало — центр между плечевыми суставами,
## -Z — вперёд (горизонтально), +Y — вверх.
func body_frame(head: Transform3D, forward: Vector3 = Vector3.ZERO) -> Transform3D:
	var fwd := forward
	fwd.y = 0.0
	if fwd.length_squared() < 1e-6:
		fwd = head_forward(head)
	fwd = fwd.normalized()
	var neck := neck_from_head(head)
	var drop := eye_height() - shoulder_height() - 0.07 * scale()
	var origin := neck - Vector3.UP * drop
	return Transform3D(Basis.looking_at(fwd, Vector3.UP), origin)


## Обратное к body_frame(): где голова, если известен центр плеч и куда она смотрит.
func head_from_shoulders(shoulder_center: Vector3, look: Basis) -> Transform3D:
	var drop := eye_height() - shoulder_height() - 0.07 * scale()
	var neck := shoulder_center + Vector3.UP * drop
	return Transform3D(look, neck - look * (Vector3(0.0, -0.07, 0.09) * scale()))


## Плечевой сустав: side — HandState.LEFT / RIGHT, frame — из body_frame().
func shoulder(frame: Transform3D, side: int) -> Vector3:
	var k := 0.5 if side == HandState.RIGHT else -0.5
	return frame.origin + frame.basis.x * get_shoulder_width() * k


## Оценка локтя по плечу и запястью: локоть смотрит вниз и чуть наружу.
func elbow(frame: Transform3D, side: int, wrist: Vector3) -> Vector3:
	var sh := shoulder(frame, side)
	var out := frame.basis.x * (0.3 if side == HandState.RIGHT else -0.3)
	var l1 := upper_arm_length()
	var l2 := forearm_length()
	var w := IK.clamp_reach(sh, wrist, l1 + l2)
	return IK.two_bone(sh, w, l1, l2, sh + out + Vector3.DOWN * 0.4 + frame.basis.z * 0.1)


## Перевод точки из нормированных координат техники (доли роста, система тела)
## в мировые координаты.
func denormalize_point(frame: Transform3D, p_norm: Vector3) -> Vector3:
	return frame * (p_norm * height)


func normalize_point(frame: Transform3D, p_world: Vector3) -> Vector3:
	return (frame.affine_inverse() * p_world) / height


func mirrored() -> BodyMetrics:
	var m := BodyMetrics.from_dict(to_dict())
	m.left_handed = not left_handed
	return m

class_name PDFollow
extends RefCounted
## Устойчивый PD-регулятор (stable PD, Tan et al. 2011) для следования
## физического тела за целевой позой рук. Оружие не телепортируется: на него
## действуют сила и момент, ограниченные «силой хвата». Поэтому оружие
## останавливается о препятствие, а тяжёлая глефа, взятая далеко от центра
## масс, провисает и разворачивается медленнее.

## Ускорение центра масс, нужное, чтобы догнать цель.
## omega — собственная частота (рад/с), zeta — коэффициент демпфирования.
static func linear_accel(pos: Vector3, vel: Vector3, target_pos: Vector3, target_vel: Vector3,
		dt: float, omega: float, zeta: float) -> Vector3:
	var kp := omega * omega
	var kd := 2.0 * zeta * omega
	return (kp * (target_pos - pos - vel * dt) + kd * (target_vel - vel)) / (1.0 + kd * dt)


## Вектор поворота (ось * угол) от текущего базиса к целевому по кратчайшему пути.
static func rotation_error(current: Basis, target: Basis) -> Vector3:
	var q_cur := current.orthonormalized().get_rotation_quaternion()
	var q_tgt := target.orthonormalized().get_rotation_quaternion()
	var q := q_tgt * q_cur.inverse()
	if q.w < 0.0:
		q = -q
	var w := clampf(q.w, -1.0, 1.0)
	var angle := 2.0 * acos(w)
	var s := sqrt(maxf(1.0 - w * w, 0.0))
	if s < 1e-6:
		return Vector3.ZERO
	return Vector3(q.x, q.y, q.z) / s * angle


## Угловое ускорение, нужное, чтобы догнать целевую ориентацию.
static func angular_accel(current: Basis, ang_vel: Vector3, target: Basis, target_ang_vel: Vector3,
		dt: float, omega: float, zeta: float) -> Vector3:
	var kp := omega * omega
	var kd := 2.0 * zeta * omega
	# ошибка с учётом поворота за шаг (предсказание как в stable PD)
	var predicted := Basis(ang_vel.normalized(), ang_vel.length() * dt) * current if ang_vel.length() > 1e-6 else current
	var err := rotation_error(predicted, target)
	return (kp * err + kd * (target_ang_vel - ang_vel)) / (1.0 + kd * dt)


## Тензор инерции в мировых осях: R * diag(I) * R^T.
static func world_inertia(basis: Basis, inertia_local: Vector3) -> Basis:
	var r := basis.orthonormalized()
	var d := Basis(Vector3(inertia_local.x, 0, 0), Vector3(0, inertia_local.y, 0), Vector3(0, 0, inertia_local.z))
	return r * d * r.transposed()


## Ограничение вектора по длине.
static func clamp_length(v: Vector3, max_len: float) -> Vector3:
	var l := v.length()
	if l > max_len and l > 0.0:
		return v * (max_len / l)
	return v


## Параметры следования для конкретного оружия и хвата.
class Gains:
	var omega_lin := 55.0       # рад/с
	var zeta_lin := 1.0
	var omega_ang := 50.0
	var zeta_ang := 1.0
	var max_force := 400.0      # Н
	var max_torque := 60.0      # Н·м

	func _init(ol := 55.0, oa := 50.0, f := 400.0, t := 60.0) -> void:
		omega_lin = ol
		omega_ang = oa
		max_force = f
		max_torque = t


## Расчёт силы и момента для тела. Возвращает [сила, момент относительно ЦМ,
## насыщение момента 0..1] в мировых осях.
##
## Ограничения задаются в точке хвата (hand_point): рука может приложить силу
## не больше max_force и момент кисти не больше max_torque. Момент, который
## нужен в ЦМ, раскладывается так: τ_цм = τ_кисти + r × F, где r — плечо от ЦМ
## до руки. Поэтому чем дальше хват от центра масс, тем больше момента уходит
## на удержание веса и тем медленнее оружие разворачивается, а при слабом
## хвате оно провисает. gravity компенсируется силой руки.
static func compute(mass: float, inertia_local: Vector3, com: Vector3, basis: Basis,
		lin_vel: Vector3, ang_vel: Vector3, target_com: Vector3, target_basis: Basis,
		target_lin_vel: Vector3, target_ang_vel: Vector3, gravity: Vector3, dt: float,
		gains: Gains, hand_point: Vector3) -> Array:
	var a := linear_accel(com, lin_vel, target_com, target_lin_vel, dt, gains.omega_lin, gains.zeta_lin)
	var force := clamp_length(mass * (a - gravity), gains.max_force)
	var alpha := angular_accel(basis, ang_vel, target_basis, target_ang_vel, dt, gains.omega_ang, gains.zeta_ang)
	var inertia_w := world_inertia(basis, inertia_local)
	var torque_com := inertia_w * alpha
	var r := hand_point - com
	var torque_hand := torque_com - r.cross(force)
	var need := torque_hand.length()
	var saturation := 0.0
	if need > gains.max_torque and need > 0.0:
		saturation = 1.0 - gains.max_torque / need
		torque_hand *= gains.max_torque / need
	torque_com = torque_hand + r.cross(force)
	return [force, torque_com, saturation]

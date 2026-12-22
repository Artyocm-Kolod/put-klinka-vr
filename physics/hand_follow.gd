class_name HandFollow
extends RefCounted
## Следование физического тела за позой рук.
##
## В свободном воздухе оружие обязано быть ровно там, где руки: за один шаг
## физики тело получает такую скорость, чтобы оказаться в цели (tau = dt).
## Никаких пружин и лимитов силы: любой лимит на быстром махе превращается
## в отставание и раскрутку вокруг центра масс.
## Сила рук ограничивается только при контакте — тогда оружие упирается.


## Вектор поворота (ось * угол) от текущего базиса к целевому по кратчайшему пути.
static func rotation_error(current: Basis, target: Basis) -> Vector3:
	var q_cur := current.orthonormalized().get_rotation_quaternion()
	var q_tgt := target.orthonormalized().get_rotation_quaternion()
	var q := q_tgt * q_cur.inverse()
	if q.w < 0.0:
		q = -q
	# через синус: у acos(w) при малых углах теряется точность
	var s := Vector3(q.x, q.y, q.z).length()
	if s < 1e-7:
		return Vector3.ZERO
	return Vector3(q.x, q.y, q.z) / s * (2.0 * atan2(s, q.w))


## Поза, повёрнутая и сдвинутая на время t вперёд. Скорость задана в начале координат.
static func advance(xform: Transform3D, lin_vel: Vector3, ang_vel: Vector3, t: float) -> Transform3D:
	var b := xform.basis
	var angle := ang_vel.length() * t
	if angle > 1e-6:
		b = Basis(ang_vel.normalized(), angle) * b
	return Transform3D(b, xform.origin + lin_vel * t)


## Скорость, при которой ошибка error (цель на конец шага минус тело) тает
## с постоянной времени tau. При tau = dt тело попадает в цель за один шаг.
static func drive(error: Vector3, target_vel: Vector3, tau: float, dt: float) -> Vector3:
	var t := maxf(tau, dt)
	return error / t + target_vel * (1.0 - dt / t)


## То же при контакте: сила рук конечна (ускорение не больше max_accel).
## Скорость догоняния не выше той, с которой ещё можно вовремя затормозить,
## поэтому оружие не проскакивает цель и не раскачивается.
static func drive_limited(current_vel: Vector3, error: Vector3, target_vel: Vector3, tau: float,
		dt: float, max_accel: float) -> Vector3:
	var catch_up := clamp_length(error / maxf(tau, dt), sqrt(1.6 * max_accel * error.length()))
	return current_vel + clamp_length(target_vel + catch_up - current_vel, max_accel * dt)


## Ограничение вектора по длине.
static func clamp_length(v: Vector3, max_len: float) -> Vector3:
	var l := v.length()
	if l > max_len and l > 0.0:
		return v * (max_len / l)
	return v


## Сила рук при упоре: сколько руки могут давить и поворачивать.
class Gains:
	var max_force := 400.0      # Н
	var max_torque := 60.0      # Н·м

	func _init(f := 400.0, t := 60.0) -> void:
		max_force = f
		max_torque = t

class_name GripSolver
extends RefCounted
## Базовый решатель хвата: превращает позы рук в целевую позу оружия.
## Наследники: KatanaSolver (фиксированные места на рукояти) и
## GlaiveSolver (хват в любой точке древка, скольжение, перехват).

## Сила кисти одной руки и момент кисти — определяют, насколько оружие
## слушается руки при хвате далеко от центра масс.
var hand_force := 220.0          # Н
var wrist_torque := 14.0         # Н·м
var lag_compensation := 1.0 / 90.0

# Предыдущая цель — для оценки скоростей конечными разностями.
var _prev_xform := Transform3D()
var _has_prev := false


## Данные хвата при взятии оружия рукой. Возвращает словарь с ключами
## u (место на оси) и любыми данными, нужными решателю.
func make_attach(_weapon_spec: WeaponSpec, _weapon_xform: Transform3D, _hand: HandState, _occupied: Array) -> Dictionary:
	return {}


## Целевая поза оружия. holders: side -> attach (словарь из make_attach),
## hands: side -> HandState. Возвращает {xform, lin_vel, ang_vel, hand_point, gains}.
func solve(_spec: WeaponSpec, _current: Transform3D, _holders: Dictionary, _hands: Dictionary, _dt: float) -> Dictionary:
	return {}


func reset() -> void:
	_has_prev = false


## Поза руки с упреждением на задержку между опросом трекинга и физикой.
func predicted(hand: HandState) -> Transform3D:
	var t := hand.xform
	if lag_compensation <= 0.0:
		return t
	var origin := t.origin + hand.lin_vel * lag_compensation
	var w := hand.ang_vel
	var basis := t.basis
	if w.length() > 1e-4:
		basis = Basis(w.normalized(), w.length() * lag_compensation) * basis
	return Transform3D(basis, origin)


## Скорости цели конечными разностями с ограничением выбросов.
func finite_velocities(xform: Transform3D, dt: float) -> Array:
	var lin := Vector3.ZERO
	var ang := Vector3.ZERO
	if _has_prev and dt > 1e-5:
		lin = (xform.origin - _prev_xform.origin) / dt
		ang = PDFollow.rotation_error(_prev_xform.basis, xform.basis) / dt
		lin = PDFollow.clamp_length(lin, 40.0)
		ang = PDFollow.clamp_length(ang, 60.0)
	_prev_xform = xform
	_has_prev = true
	return [lin, ang]


## Параметры следования: одна рука или две на расстоянии separation.
func gains_for(hands_count: int, separation: float) -> PDFollow.Gains:
	var g := PDFollow.Gains.new()
	if hands_count >= 2:
		g.max_force = hand_force * 2.0
		g.max_torque = wrist_torque * 2.0 + hand_force * separation * 0.5
	else:
		g.max_force = hand_force
		g.max_torque = wrist_torque
	return g

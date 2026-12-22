class_name GripSolver
extends RefCounted
## Базовый решатель хвата: превращает позы рук в целевую позу оружия.
## Наследники: KatanaSolver (фиксированные места на рукояти) и
## GlaiveSolver (хват в любой точке древка, скольжение, перехват).

const SETTLE_TIME := 0.12        # плавный переход при смене хвата, с
## Быстрее этого руки не двигаются — значит, игрока перенесли (поворот рывком).
const TELEPORT_SPEED := 30.0     # м/с
const TELEPORT_SPIN := 60.0      # рад/с

## Сила одной руки и момент кисти — только для упора при контакте.
var hand_force := 220.0          # Н
var wrist_torque := 14.0         # Н·м
var teleported := false

var _prev_xform := Transform3D()
var _has_prev := false
var _grip_key := ""
var _settle := 0.0
var _settle_rot := Quaternion()
var _settle_pos := Vector3.ZERO


## Данные хвата при взятии оружия рукой. Возвращает словарь с ключами
## u (место на оси) и любыми данными, нужными решателю.
func make_attach(_weapon_spec: WeaponSpec, _weapon_xform: Transform3D, _hand: HandState, _occupied: Array) -> Dictionary:
	return {}


## Целевая поза оружия. holders: side -> attach (словарь из make_attach),
## hands: side -> HandState.
## Возвращает {xform, lin_vel, ang_vel, gains, teleported, axial_free}.
func solve(_spec: WeaponSpec, _current: Transform3D, _holders: Dictionary, _hands: Dictionary, _dt: float) -> Dictionary:
	return {}


func reset() -> void:
	_has_prev = false
	_grip_key = ""
	_settle = 0.0


## Смена хвата (взял второй рукой, отпустил, сменил ведущую) не должна дёргать
## оружие: разница между старой и новой позой тает за SETTLE_TIME.
## pivot — точка руки: поворот идёт вокруг неё, чтобы рукоять не уезжала.
func settle(raw: Transform3D, pivot: Vector3, grip_key: String, dt: float) -> Transform3D:
	var local := raw.affine_inverse() * pivot
	if grip_key != _grip_key:
		if _has_prev:
			_settle_rot = (_prev_xform.basis * raw.basis.inverse()).orthonormalized().get_rotation_quaternion()
			_settle_pos = _prev_xform.origin - (pivot - _prev_xform.basis * local)
			_settle = 1.0
		_grip_key = grip_key
	if _settle <= 0.0:
		return raw
	_settle = maxf(_settle - dt / SETTLE_TIME, 0.0)
	var k := smoothstep(0.0, 1.0, _settle)
	var basis := Basis(Quaternion().slerp(_settle_rot, k)) * raw.basis
	return Transform3D(basis, pivot - basis * local + _settle_pos * k)


## Скорости цели конечными разностями. Скачок быстрее человеческого — перенос
## игрока, а не удар: скорость ноль и признак teleported.
func finite_velocities(xform: Transform3D, dt: float) -> Array:
	var lin := Vector3.ZERO
	var ang := Vector3.ZERO
	teleported = false
	if _has_prev and dt > 1e-5:
		lin = (xform.origin - _prev_xform.origin) / dt
		ang = HandFollow.rotation_error(_prev_xform.basis, xform.basis) / dt
		if lin.length() > TELEPORT_SPEED or ang.length() > TELEPORT_SPIN:
			teleported = true
			lin = Vector3.ZERO
			ang = Vector3.ZERO
	_prev_xform = xform
	_has_prev = true
	return [lin, ang]


## Сила при упоре: одна рука или две на расстоянии separation.
func gains_for(hands_count: int, separation: float) -> HandFollow.Gains:
	var g := HandFollow.Gains.new()
	if hands_count >= 2:
		g.max_force = hand_force * 2.0
		g.max_torque = wrist_torque * 2.0 + hand_force * separation * 0.5
	else:
		g.max_force = hand_force
		g.max_torque = wrist_torque
	return g

class_name KatanaGrip
extends RefCounted
## Решатель хвата катаны.
##
## Поза хвата OpenXR (grip pose): -Z идёт через «трубку» согнутых пальцев от
## мизинца к большому пальцу — это и есть ось рукояти; -Y смотрит в сторону
## костяшек — туда же смотрит лезвие. Поэтому в режиме «одна рука» базис
## оружия совпадает с базисом контроллера (плюс настраиваемый наклон).
##
## Режим «две руки»: ось рукояти идёт через обе руки (передняя у цубы,
## задняя у касиры), поворот вокруг оси берётся с передней руки
## (у правши — правой), ориентация сглаживается.

## Поза оружия при хвате одной рукой. hand_u — где на оси находится рука
## (отрицательное: рукоять за цубой). pitch — поправка наклона, рад.
static func one_hand(hand: Transform3D, hand_u: float, pitch: float) -> Transform3D:
	var b := (hand.basis * Basis(Vector3.RIGHT, pitch)).orthonormalized()
	var axis := -b.z
	var origin := hand.origin - axis * hand_u
	return Transform3D(b, origin)


## Поза оружия при хвате двумя руками.
## front/back — позы передней и задней руки, front_u — место передней руки.
## Возвращает null-подобную позу (one_hand) при вырожденной оси.
static func two_hand(front: Transform3D, back: Transform3D, front_u: float, pitch: float,
		prev_edge := Vector3.ZERO) -> Transform3D:
	var axis := front.origin - back.origin
	if axis.length() < 0.05:
		return one_hand(front, front_u, pitch)
	axis = axis.normalized()
	var fb := (front.basis * Basis(Vector3.RIGHT, pitch)).orthonormalized()
	var edge := (-fb.y).slide(axis)
	if edge.length() < 0.25:
		# передняя кисть сильно вывернута — берём лезвие с задней руки
		var bb := (back.basis * Basis(Vector3.RIGHT, pitch)).orthonormalized()
		edge = (-bb.y).slide(axis)
	if edge.length() < 0.1 and prev_edge != Vector3.ZERO:
		edge = prev_edge.slide(axis)
	if edge.length() < 1e-4:
		return one_hand(front, front_u, pitch)
	edge = edge.normalized()
	var z := -axis
	var y := -edge
	var x := y.cross(z).normalized()
	y = z.cross(x).normalized()
	var basis := Basis(x, y, z)
	var origin := front.origin - axis * front_u
	return Transform3D(basis, origin)


## Какая рука передняя (ближе к цубе) при хвате двумя руками.
## Правша держит правой у цубы, левша — левой (зеркальная настройка).
static func front_side(left_handed: bool) -> int:
	return HandState.LEFT if left_handed else HandState.RIGHT


## Сглаживание ориентации: чем быстрее движение, тем меньше сглаживание
## (фильтр в духе One Euro). В покое убирает дрожь, на любом заметном
## движении выключается полностью — меч не отстаёт от рук.
static func smooth_basis(prev: Basis, target: Basis, dt: float, angular_speed: float) -> Basis:
	var tau := lerpf(0.025, 0.0, clampf(angular_speed / 1.5, 0.0, 1.0))
	if tau < 1e-4:
		return target
	var q0 := prev.orthonormalized().get_rotation_quaternion()
	var q1 := target.orthonormalized().get_rotation_quaternion()
	return Basis(q0.slerp(q1, 1.0 - exp(-dt / tau)))

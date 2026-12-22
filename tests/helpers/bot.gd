class_name TestBot
extends RefCounted
## «Бот» для тестов: подаёт позы контроллеров (как будто руки человека)
## и проводит их через настоящий код хвата, физику и оценку.

## Поза хвата OpenXR по оси рукояти (к клинку) и направлению лезвия.
## -Z позы = ось к клинку, -Y = лезвие.
static func grip_pose(origin: Vector3, axis: Vector3, edge: Vector3) -> Transform3D:
	var z := -axis.normalized()
	var y := -(edge.slide(axis.normalized())).normalized()
	var x := y.cross(z).normalized()
	y = z.cross(x).normalized()
	return Transform3D(Basis(x, y, z), origin)


## Обновляет HandState: поза и скорости конечными разностями.
static func set_hand(h: HandState, xf: Transform3D, dt: float) -> void:
	if dt > 0.0 and h.tracked:
		h.lin_vel = (xf.origin - h.xform.origin) / dt
		h.ang_vel = HandFollow.rotation_error(h.xform.basis, xf.basis) / dt
	h.xform = xf
	h.aim = xf
	h.tracked = true


## Позы рук для вертикального удара сверху (сёмэн-гири) в плоскости x = 0.
## theta — угол клинка: 0 — вертикально вверх, π/2 — вперёд горизонтально.
## flat=true поворачивает лезвие на 90° — удар плашмя.
## Возвращает [левая (касира), правая (цуба)].
static func shomen_hands(pivot: Vector3, theta: float, flat := false) -> Array:
	var d := Vector3(0.0, cos(theta), -sin(theta))           # ось клинка
	var motion := Vector3(0.0, -sin(theta), -cos(theta))      # куда идёт клинок
	var edge := motion if not flat else Vector3.RIGHT
	var right := grip_pose(pivot + d * 0.50, d, edge)
	var left := grip_pose(pivot + d * 0.34, d, edge)
	return [left, right]

class_name IK
extends RefCounted
## Аналитическая двухзвенная инверсная кинематика (плечо–локоть–кисть,
## бедро–колено–стопа). Без сцены — тестируется.


## Положение среднего сустава. root — корень (плечо), target — цель (кисть),
## l1/l2 — длины звеньев, pole — точка, к которой «смотрит» сустав (локоть).
## Если цель дальше досягаемости, рука вытягивается в её сторону.
static func two_bone(root: Vector3, target: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var to_target := target - root
	var dist := to_target.length()
	if dist < 1e-5:
		return root + Vector3.DOWN * l1
	var dir := to_target / dist
	var reach := l1 + l2
	var d := clampf(dist, absf(l1 - l2) + 1e-4, reach - 1e-4)
	# теорема косинусов: проекция сустава на ось root→target
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var bend := (pole - root).slide(dir)
	if bend.length() < 1e-5:
		bend = Vector3.DOWN.slide(dir)
		if bend.length() < 1e-5:
			bend = Vector3.FORWARD.slide(dir)
	bend = bend.normalized()
	return root + dir * a + bend * h


## Конечная точка с ограничением досягаемости.
static func clamp_reach(root: Vector3, target: Vector3, reach: float) -> Vector3:
	var v := target - root
	if v.length() > reach:
		return root + v.normalized() * reach
	return target

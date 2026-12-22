class_name DTW
extends RefCounted
## Динамическое выравнивание двух кривых: сравнивает форму движения, даже
## если человек делает его быстрее или медленнее эталона.


## a, b — списки точек (каждая — PackedVector3Array из одинакового числа
## точек-признаков). band — на сколько отсчётов можно «съехать».
## Возвращает {mean, pairs}: среднее расстояние вдоль пути и пары индексов.
static func align(a: Array, b: Array, band := 12) -> Dictionary:
	var n := a.size()
	var m := b.size()
	if n == 0 or m == 0:
		return {"mean": INF, "pairs": []}
	band = maxi(band, absi(n - m) + 1)
	var cost := PackedFloat32Array()
	cost.resize(n * m)
	cost.fill(INF)
	for i in range(n):
		for j in range(maxi(0, i - band), mini(m, i + band + 1)):
			var d := distance(a[i], b[j])
			var best := INF
			if i == 0 and j == 0:
				best = 0.0
			if i > 0:
				best = minf(best, cost[(i - 1) * m + j])
			if j > 0:
				best = minf(best, cost[i * m + j - 1])
			if i > 0 and j > 0:
				best = minf(best, cost[(i - 1) * m + j - 1])
			cost[i * m + j] = d + best
	# обратный ход
	var pairs: Array[Vector2i] = []
	var i := n - 1
	var j := m - 1
	var total := 0.0
	while true:
		pairs.append(Vector2i(i, j))
		total += distance(a[i], b[j])
		if i == 0 and j == 0:
			break
		var up := cost[(i - 1) * m + j] if i > 0 else INF
		var left := cost[i * m + j - 1] if j > 0 else INF
		var diag := cost[(i - 1) * m + j - 1] if i > 0 and j > 0 else INF
		if diag <= up and diag <= left:
			i -= 1
			j -= 1
		elif up <= left:
			i -= 1
		else:
			j -= 1
	pairs.reverse()
	return {"mean": total / pairs.size(), "pairs": pairs}


static func distance(p: PackedVector3Array, q: PackedVector3Array) -> float:
	var s := 0.0
	for k in range(p.size()):
		s += p[k].distance_to(q[k])
	return s / maxi(p.size(), 1)


## Индексы кадров, равномерные по пройденному пути: паузы и разная скорость
## не влияют. points — опорная кривая.
static func resample_indices(points: PackedVector3Array, count: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var n := points.size()
	if n == 0:
		return out
	var acc := PackedFloat32Array([0.0])
	for i in range(1, n):
		var step := points[i].distance_to(points[i - 1])
		acc.append(acc[i - 1] + (step if step > 0.0015 else 0.0))
	var total := acc[n - 1]
	var k := 0
	for c in range(count):
		var want := total * float(c) / maxi(count - 1, 1)
		while k < n - 1 and acc[k] < want:
			k += 1
		out.append(k)
	return out


static func path_length(points: PackedVector3Array) -> float:
	var s := 0.0
	for i in range(1, points.size()):
		s += points[i].distance_to(points[i - 1])
	return s

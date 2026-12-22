class_name ReferenceTrack
extends RefCounted
## Эталон техники, разложенный по кадрам 90 Гц: тот же вид данных, что и у
## записи пользователя, поэтому сравнение честное.

const DT := 1.0 / 90.0

## Кадр движения. Точки — от центра плеч, метры, оси исходной стойки.
class Frame:
	var t := 0.0
	var mono := Vector3.ZERO       # середина рабочей части клинка
	var front := Vector3.ZERO      # рукоять у цубы
	var rear := Vector3.ZERO       # рукоять у касиры
	var tip := Vector3.ZERO
	var butt := Vector3.ZERO       # пятка древка
	var grips := {}                # сторона -> место руки на древке; у катаны пусто
	var axis := Vector3.FORWARD    # куда смотрит остриё
	var flat := Vector3.RIGHT      # нормаль плоскости клинка
	var body := Vector3.ZERO       # центр плеч, от точки старта
	var speed := 0.0               # скорость рабочей части, м/с
	var hasuji := 0.0
	var edge := 0.0                # +1 лезвием вперёд, −1 обухом
	var axis_speed := 0.0          # скорость вдоль клинка (укол)

var frames: Array[Frame] = []
var spec: WeaponSpec
var dt := DT


static func build(t: Technique, m: BodyMetrics, s: WeaponSpec) -> ReferenceTrack:
	var out := ReferenceTrack.new()
	out.spec = s
	var n := int(ceil(t.duration() / DT)) + 1
	var origin := Vector3(0.0, m.shoulder_height(), 0.0)
	for i in range(n):
		var p := t.sample(i * DT, m)
		var f := make_frame(i * DT, p.weapon, p.root.origin, s, origin)
		if s.free_grip:
			f.grips = p.grips
		out.frames.append(f)
	derive_speeds(out.frames, s)
	return out


## xform — поза оружия, shoulders — центр плеч; оба в осях исходной стойки.
static func make_frame(t: float, xform: Transform3D, shoulders: Vector3, s: WeaponSpec, origin: Vector3) -> Frame:
	var f := Frame.new()
	f.t = t
	f.mono = xform * s.edge_point((s.edge_u0 + s.edge_u1) * 0.5) - shoulders
	f.front = xform * WeaponSpec.point_at(s.front_u) - shoulders
	f.rear = xform * WeaponSpec.point_at(s.rear_u) - shoulders
	f.tip = xform * s.tip_point() - shoulders
	f.butt = xform * WeaponSpec.point_at(s.butt_u) - shoulders
	f.axis = -xform.basis.z.normalized()
	f.flat = xform.basis.x.normalized()
	f.body = shoulders - origin
	return f


## Скорости конечными разностями: в мире, то есть вместе с шагом тела.
static func derive_speeds(list: Array[Frame], s: WeaponSpec) -> void:
	for i in range(list.size()):
		var a := list[maxi(i - 1, 0)]
		var b := list[mini(i + 1, list.size() - 1)]
		var f := list[i]
		var span := b.t - a.t
		if span < 1e-5:
			continue
		var v := ((b.mono + b.body) - (a.mono + a.body)) / span
		f.speed = v.length()
		f.hasuji = BladeMath.hasuji_angle_deg(v, f.flat)
		var edge_dir := f.axis.cross(f.flat)
		f.edge = BladeMath.edge_lead(v, edge_dir, f.axis)
		f.axis_speed = v.dot(f.axis)


func index_at(t: float) -> int:
	return clampi(int(round(t / dt)), 0, frames.size() - 1)


func strike_info(s: Dictionary) -> Dictionary:
	var a := index_at(float(s["from"]))
	var b := index_at(float(s["to"]))
	var peak := 0.0
	for i in range(a, b + 1):
		peak = maxf(peak, frames[i].speed)
	var w := 0.0
	var h := 0.0
	var e := 0.0
	var worst := 0.0
	for i in range(a, b + 1):
		var f := frames[i]
		w += f.speed
		h += f.hasuji * f.speed
		e += f.edge * f.speed
		if f.speed > peak * 0.4:
			worst = maxf(worst, f.hasuji)
	return {"peak": peak, "hasuji": h / maxf(w, 1e-6), "hasuji_max": worst, "edge": e / maxf(w, 1e-6)}


func max_reach(m: BodyMetrics) -> float:
	var out := 0.0
	for f in frames:
		var half := m.get_shoulder_width() * 0.5
		out = maxf(out, maxf(f.front.distance_to(Vector3(half, 0, 0)), f.rear.distance_to(Vector3(-half, 0, 0))) / m.height)
	return out


## Самая низкая точка острия или пятки над полом.
func min_tip(m: BodyMetrics) -> float:
	var out := INF
	for f in frames:
		out = minf(out, minf(f.tip.y, f.butt.y) + f.body.y + m.shoulder_height())
	return out

class_name SuburiCounter
extends RefCounted
## Считает взмахи субури по движению рабочей части клинка и разбирает
## каждый: сторона, хасудзи, скорость, высота и чёткость остановки.
##
## Взмах — это опускание меча: он был поднят, разогнался вниз и остановился.
## Сторона — откуда шёл клинок: "right" — справа сверху влево вниз.

const MIN_PEAK := 3.5            # м/с, слабее — не удар, а опускание меча
const MIN_DROP := 0.28           # м, насколько должна опуститься рабочая часть
const SIDE_ANGLE := 9.0          # градусы от вертикали
const CLEAN_HASUJI := 20.0

var reps: Array[Dictionary] = []
var _recorder := AttemptRecorder.new()
var _active := false
var _top := Vector3.ZERO
var _top_y := -INF
var _peak := 0.0
var _peak_t := 0.0
var _w := 0.0
var _hasuji := 0.0
var _edge := 0.0
var _dx := 0.0
var _dy := 0.0
var _prev: ReferenceTrack.Frame
var _k := 1.0


func setup(t: Technique, m: BodyMetrics, s: WeaponSpec) -> void:
	_recorder.setup(t, m, s)
	_k = m.height / 1.75
	reset()


func reset() -> void:
	reps = []
	_cancel()
	_prev = null


func _cancel() -> void:
	_active = false
	_top_y = -INF
	_peak = 0.0
	_w = 0.0
	_hasuji = 0.0
	_edge = 0.0
	_dx = 0.0
	_dy = 0.0


## Возвращает разбор взмаха в кадре, когда он закончился, иначе {}.
func feed(delta: float, weapon: Transform3D, head: Transform3D, forward: Vector3, floor_y := 0.0) -> Dictionary:
	var f := _recorder.observe(delta, weapon, head, forward, floor_y)
	var p := _prev
	_prev = f
	if p == null or f.t - p.t < 1e-5:
		return {}
	var v := (f.mono - p.mono) / (f.t - p.t)
	if not _active:
		if f.mono.y > _top_y or v.y > 0.3:
			_top_y = f.mono.y
			_top = f.mono
		if v.y < -0.8 and v.length() > 1.5:
			_active = true
			_peak = 0.0
			_w = 0.0
			_hasuji = 0.0
			_edge = 0.0
			_dx = 0.0
			_dy = 0.0
		return {}
	var speed := v.length()
	var wi := speed * speed * (f.t - p.t)
	_w += wi
	_hasuji += BladeMath.hasuji_angle_deg(v, f.flat) * wi
	_edge += BladeMath.edge_lead(v, f.axis.cross(f.flat), f.axis) * wi
	if v.y < 0.0:
		_dx += v.x * (f.t - p.t)
		_dy += v.y * (f.t - p.t)
	if speed > _peak:
		_peak = speed
		_peak_t = f.t
	if speed > maxf(_peak * 0.25, 0.4) and v.y < 0.6:
		return {}
	# остановился (или пошёл вверх) — взмах закончен
	var drop := _top.y - f.mono.y
	var res := {}
	if _peak >= MIN_PEAK and drop >= MIN_DROP * _k:
		var lean := rad_to_deg(atan2(-_dx, maxf(-_dy, 0.01)))
		var hasuji := _hasuji / maxf(_w, 1e-6)
		var edge := _edge / maxf(_w, 1e-6)
		res = {
			"t": f.t,
			"side": "right" if lean > SIDE_ANGLE else ("left" if lean < -SIDE_ANGLE else "center"),
			"lean": lean,
			"hasuji": hasuji,
			"edge": edge,
			"peak": _peak,
			"stop_y": f.mono.y / _k,
			"stop_time": f.t - _peak_t,
			"clean": hasuji < CLEAN_HASUJI and edge > 0.0,
		}
		reps.append(res)
	_cancel()
	_top_y = f.mono.y
	_top = f.mono
	return res

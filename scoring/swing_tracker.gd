class_name SwingTracker
extends RefCounted
## Выделяет отдельные взмахи из потока метрик рабочей части клинка
## (BladeMath.monouchi_state) и считает итог взмаха. Без сцены — тестируется.
##
## Взмах начинается, когда скорость моноути выше start_speed, и
## заканчивается, когда она держится ниже порога end_quiet секунд.
## Хасудзи взмаха — средний угол, взвешенный по скорости: быстрые участки
## (где и происходит рез) важнее медленного замаха и остановки.

var start_speed := 4.0
var end_quiet := 0.18
var active := false

var _quiet := 0.0
var _peak_speed := 0.0
var _peak_hasuji := 0.0
var _angle_w := 0.0
var _w := 0.0
var _lead_w := 0.0
var _duration := 0.0


func reset() -> void:
	active = false
	_quiet = 0.0
	_peak_speed = 0.0
	_peak_hasuji = 0.0
	_angle_w = 0.0
	_w = 0.0
	_lead_w = 0.0
	_duration = 0.0


## Возвращает итог взмаха в кадре, когда он закончился, иначе пустой словарь.
func feed(st: Dictionary, delta: float) -> Dictionary:
	var speed := float(st.get("speed", 0.0))
	if speed > start_speed:
		active = true
		_quiet = 0.0
		_duration += delta
		var w := speed * delta
		_angle_w += float(st.get("hasuji_deg", 0.0)) * w
		_lead_w += float(st.get("edge_lead", 0.0)) * w
		_w += w
		if speed > _peak_speed:
			_peak_speed = speed
			_peak_hasuji = float(st.get("hasuji_deg", 0.0))
		return {}
	if not active:
		return {}
	_quiet += delta
	if _quiet < end_quiet:
		return {}
	var mean := _angle_w / maxf(_w, 1e-6)
	var lead := _lead_w / maxf(_w, 1e-6)
	var res := {
		"peak_speed": _peak_speed,
		"peak_hasuji": _peak_hasuji,
		"mean_hasuji": mean,
		"edge_lead": lead,
		"duration": _duration,
		"verdict": verdict(mean, lead),
	}
	reset()
	return res


## Словесная оценка положения лезвия.
static func verdict(mean_hasuji: float, edge_lead := 1.0) -> String:
	if edge_lead < 0.0:
		return "обухом вперёд"
	if mean_hasuji < 15.0:
		return "чисто"
	if mean_hasuji < 30.0:
		return "неплохо"
	return "плашмя"

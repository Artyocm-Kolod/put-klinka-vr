class_name HoldEvaluator
extends RefCounted
## Урок стойки: живая подсказка и зачёт за три секунды правильного удержания.

const NEED := 3.0
const PASS_Q := 0.7

var target: ReferenceTrack.Frame
var held := 0.0
var done := false
var info: Dictionary = {"q": 0.0, "hint": ""}
var _sum := 0.0
var _time := 0.0
var _height := 1.75
var _tol := 1.0


func setup(ref: ReferenceTrack, m: BodyMetrics) -> void:
	target = ref.frames.back()
	_height = m.height
	_tol = ref.spec.reach_k
	reset()


func reset() -> void:
	held = 0.0
	done = false
	_sum = 0.0
	_time = 0.0


## Возвращает true в кадре, когда стойка засчитана.
func feed(f: ReferenceTrack.Frame, delta: float) -> bool:
	if done:
		return false
	info = PoseCheck.compare(f, target, _height, _tol)
	if float(info["q"]) >= PASS_Q and f.speed < 0.4 * _tol:
		held += delta
		_sum += float(info["q"]) * delta
		_time += delta
	else:
		held = maxf(held - delta * 2.0, 0.0)
		if held <= 0.0:
			_sum = 0.0
			_time = 0.0
	if held >= NEED:
		done = true
		return true
	return false


func score() -> float:
	return 100.0 * _sum / maxf(_time, 1e-6)

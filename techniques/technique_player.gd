class_name TechniquePlayer
extends RefCounted
## Проигрыватель показа: скорость, пауза, повтор, пошаговый режим.
## Только время — позы берёт тот, кто рисует. Проверяется тестами.

const SPEEDS := [0.25, 0.5, 0.75, 1.0]

var technique: Technique
var time := 0.0
var speed := 0.5
var playing := true
var loop := true
var loop_pause := 0.9
var _wait := 0.0
var _step_to := -1.0             # идём до этого кадра и встаём


func setup(t: Technique) -> void:
	technique = t
	restart()


func restart() -> void:
	time = 0.0
	playing = true
	_step_to = -1.0
	_wait = 0.0


func toggle() -> void:
	if playing:
		playing = false
	else:
		playing = true
		_step_to = -1.0
		if time >= technique.duration() - 1e-3:
			time = 0.0
	_wait = 0.0


func tick(delta: float) -> void:
	if technique == null or not playing:
		return
	if _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0:
			time = 0.0
		return
	time += delta * speed
	if _step_to >= 0.0 and time >= _step_to:
		time = _step_to
		_step_to = -1.0
		playing = false
		return
	if time >= technique.duration():
		time = technique.duration()
		if loop:
			_wait = loop_pause
		else:
			playing = false


## Моменты, на которых показ останавливается по шагам: заметно разные позы.
func stops() -> PackedFloat32Array:
	var out := PackedFloat32Array([0.0])
	var last: Technique.KeyPose = technique.keys[0]
	for i in range(1, technique.keys.size()):
		var k := technique.keys[i]
		if k.via:
			continue
		if k.hand.distance_to(last.hand) > 0.01 or k.dir.angle_to(last.dir) > 0.05 or k.body != last.body or k.feet != last.feet:
			out.append(k.t)
			last = k
	return out


## Следующий шаг: плавно доехать до ключевого кадра и остановиться.
func step_forward() -> void:
	_wait = 0.0
	for s in stops():
		if s > time + 1e-3:
			_step_to = s
			playing = true
			return
	time = 0.0
	playing = false


func step_back() -> void:
	_wait = 0.0
	_step_to = -1.0
	playing = false
	var target := 0.0
	for s in stops():
		if s < time - 1e-3:
			target = s
	time = target


## Номер текущего шага и их число — для подписи «шаг 2 из 5».
func step_info() -> Vector2i:
	var list := stops()
	var n := 0
	for i in range(list.size()):
		if list[i] <= time + 1e-3:
			n = i
	return Vector2i(n + 1, list.size())


func current_note() -> String:
	var i := technique.key_index_at(time)
	# во время движения полезнее пояснение к позе, в которую идём
	if i < technique.keys.size() - 1 and time > technique.keys[i].t + 0.02 and technique.keys[i + 1].note != "":
		return technique.keys[i + 1].note
	while i > 0 and technique.keys[i].note == "":
		i -= 1
	return technique.keys[i].note


func current_phase() -> String:
	var i := technique.key_index_at(time)
	if i < technique.keys.size() - 1 and time > technique.keys[i].t + 0.02:
		i += 1
	return technique.keys[i].phase

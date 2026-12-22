class_name AttemptRecorder
extends RefCounted
## Запись попытки: ждёт исходную стойку, ловит начало и конец движения.
## Не знает о сцене: на вход — поза меча и головы, на выход — кадры для
## TechniqueScorer. Те же правила для человека и для бота в тестах.

enum Verdict { OK, WARN, FLAT, OFF_PATH }
enum State { WAIT, READY, MOVING, DONE }

const LOOK_AHEAD := 0.8          # м пути эталона, где ищем текущее место
const HOLD_READY := 0.35         # с, сколько держать стойку до сигнала
const PRE_ROLL := 0.25
const QUIET_END := 0.75          # с покоя — движение закончено
const START_SPEED := 0.7
const QUIET_SPEED := 0.35

var technique: Technique
var metrics: BodyMetrics
var spec: WeaponSpec
var ref: ReferenceTrack
var state := State.WAIT
var frames: Array[ReferenceTrack.Frame] = []
var match_info: Dictionary = {"q": 0.0, "hint": ""}
var start_frame := Transform3D()   # пол под плечами в исходной стойке
var ref_index := 0                 # где мы сейчас на эталоне (живая оценка)
var live_error := 0.0              # отклонение рабочей части от эталона, м
var footwork := false

var _clock := 0.0
var _held := 0.0
var _quiet := 0.0
var _path := 0.0
var _ref_path := 0.0
var _loose := 0.0
var _ref_cum := PackedFloat32Array()   # путь рабочей части по эталону, м


func setup(t: Technique, m: BodyMetrics, s: WeaponSpec) -> void:
	technique = t
	metrics = m
	spec = s
	ref = ReferenceTrack.build(t, m, s)
	footwork = t.practice_mode() == "footwork"
	_ref_path = _travel(ref.frames)
	_ref_cum.resize(ref.frames.size())
	_ref_cum[0] = 0.0
	for i in range(1, ref.frames.size()):
		_ref_cum[i] = _ref_cum[i - 1] + ref.frames[i].mono.distance_to(ref.frames[i - 1].mono)
	reset()


func reset() -> void:
	state = State.WAIT
	frames = []
	_held = 0.0
	_quiet = 0.0
	_path = 0.0
	_loose = 0.0
	ref_index = 0
	live_error = 0.0


func _travel(list: Array[ReferenceTrack.Frame]) -> float:
	var s := 0.0
	for i in range(1, list.size()):
		s += (list[i].body if footwork else list[i].mono).distance_to(list[i - 1].body if footwork else list[i - 1].mono)
	return s


## Направление «вперёд»: сцена урока, а если человек явно повернулся — взгляд.
static func resolve_forward(head: Transform3D, stage_forward: Vector3) -> Vector3:
	var look := BodyMetrics.head_forward(head)
	var f := stage_forward
	f.y = 0.0
	if f.length() < 0.01:
		return look
	return f.normalized() if look.angle_to(f) < deg_to_rad(35.0) else look


## Один кадр. weapon == null — меч не в руках. Возвращает текущее состояние.
## grips — где руки на древке (сторона -> u), у катаны не нужно.
func feed(delta: float, weapon: Variant, head: Transform3D, stage_forward: Vector3, floor_y := 0.0, grips := {}) -> State:
	_clock += delta
	if state == State.DONE:
		return state
	if weapon == null:
		reset()
		match_info = {"q": 0.0, "hint": "Возьмите оружие"}
		return state
	var xf: Transform3D = weapon
	if state == State.WAIT:
		var fwd := resolve_forward(head, stage_forward)
		var body := metrics.body_frame(head, fwd)
		start_frame = Transform3D(body.basis, Vector3(body.origin.x, floor_y, body.origin.z))
	var f := _make(xf, head)
	f.grips = grips
	_append(f)
	match state:
		State.WAIT:
			match_info = PoseCheck.compare(f, ref.frames[0], metrics.height, spec.reach_k)
			_held = _held + delta if _matches(1.0) and f.speed < 0.45 * spec.reach_k else 0.0
			_trim(PRE_ROLL)
			if _held >= HOLD_READY:
				state = State.READY
				_loose = 0.0
		State.READY:
			match_info = PoseCheck.compare(f, ref.frames[0], metrics.height, spec.reach_k)
			_trim(PRE_ROLL)
			var going := _body_speed() > 0.3 if footwork else f.speed > START_SPEED
			if going:
				state = State.MOVING
				_quiet = 0.0
				_path = 0.0
				ref_index = 0
			elif not _matches(0.75):
				# меч опустили, не начав: снова ждём стойку
				_loose += delta
				if _loose > 0.4:
					reset()
			else:
				_loose = 0.0
		State.MOVING:
			var prev := frames[frames.size() - 2] if frames.size() > 1 else f
			_path += (f.body if footwork else f.mono).distance_to(prev.body if footwork else prev.mono)
			_track_reference(f)
			var speed := _body_speed() if footwork else f.speed
			# рука едет по древку — движение ещё идёт, даже если клинок стоит
			var sliding := false
			for side in f.grips:
				sliding = sliding or absf(float(f.grips[side]) - float(prev.grips.get(side, 9.0))) > 0.05 * delta
			_quiet = _quiet + delta if not sliding and speed < (0.12 if footwork else QUIET_SPEED * spec.reach_k) else 0.0
			var too_long := f.t - frames[0].t > technique.duration() * 3.0 + 3.0
			if _quiet >= (QUIET_END * 1.6 if technique.practice_mode() == "grip" else QUIET_END) or too_long:
				if _path < _ref_path * 0.35 and not too_long:
					reset()
				else:
					_finish()
	return state


## Для уроков стойки: кадр «как есть», без начала и конца попытки.
func observe(delta: float, weapon: Transform3D, head: Transform3D, stage_forward: Vector3, floor_y := 0.0, grips := {}) -> ReferenceTrack.Frame:
	_clock += delta
	var body := metrics.body_frame(head, resolve_forward(head, stage_forward))
	start_frame = Transform3D(body.basis, Vector3(body.origin.x, floor_y, body.origin.z))
	var f := _make(weapon, head)
	f.grips = grips
	_append(f)
	_trim(PRE_ROLL)
	return f


func _finish() -> void:
	var t0 := frames[0].t
	for f in frames:
		f.t -= t0
	ReferenceTrack.derive_speeds(frames, spec)
	state = State.DONE


func _matches(strict: float) -> bool:
	return float(match_info["q"]) >= 0.62 * strict


func _make(weapon: Transform3D, head: Transform3D) -> ReferenceTrack.Frame:
	var inv := start_frame.affine_inverse()
	var shoulders := metrics.body_frame(head, -start_frame.basis.z).origin
	return ReferenceTrack.make_frame(_clock, inv * weapon, inv * shoulders, spec, Vector3(0, metrics.shoulder_height(), 0))


func _append(f: ReferenceTrack.Frame) -> void:
	if not frames.is_empty():
		var p := frames[frames.size() - 1]
		var dt := f.t - p.t
		if dt > 1e-5:
			var v := ((f.mono + f.body) - (p.mono + p.body)) / dt
			f.speed = v.length()
			f.hasuji = BladeMath.hasuji_angle_deg(v, f.flat)
			f.edge = BladeMath.edge_lead(v, f.axis.cross(f.flat), f.axis)
			f.axis_speed = v.dot(f.axis)
	frames.append(f)


## Скорость тела за последние 0,1 с: одиночный кадр слишком шумный.
func _body_speed() -> float:
	var last := frames[frames.size() - 1]
	for i in range(frames.size() - 1, -1, -1):
		var dt := last.t - frames[i].t
		if dt >= 0.1:
			var d := last.body - frames[i].body
			d.y = 0.0
			return d.length() / dt
	return 0.0


func _trim(seconds: float) -> void:
	while frames.size() > 2 and frames[frames.size() - 1].t - frames[0].t > seconds:
		frames.remove_at(0)


## Живая оценка: ближайшее место на эталоне впереди текущего. Вперёд смотрим
## по пройденному пути, а не по времени: паузы эталона пути не добавляют,
## поэтому на них нельзя застрять.
func _track_reference(f: ReferenceTrack.Frame) -> void:
	var best := INF
	var at := ref_index
	var i := ref_index
	while i < ref.frames.size():
		var ahead := _ref_cum[i] - _ref_cum[ref_index]
		if ahead > LOOK_AHEAD * spec.reach_k:
			break
		var d := ref.frames[i].mono.distance_to(f.mono) + ahead * 0.15
		if d < best - 1e-5:
			best = d
			at = i
		i += 1
	ref_index = at
	live_error = ref.frames[at].mono.distance_to(f.mono)


## Путь рабочей части по эталону до этого места, м.
func ref_path_at(index: int) -> float:
	return _ref_cum[clampi(index, 0, _ref_cum.size() - 1)]


## Что показать ученику прямо сейчас: цвет следа и вибрация. Лезвие
## проверяется только внутри удара — на замахе меч и должен идти обухом.
func live_verdict() -> Verdict:
	var f := last_frame()
	if f == null:
		return Verdict.OK
	var k := metrics.height / 1.75 * spec.reach_k
	var warn := false
	var t := ref.frames[ref_index].t
	for s in technique.strikes():
		if str(s["kind"]) != "cut" or t < float(s["from"]) or t > float(s["to"]) or f.speed < 3.0:
			continue
		if f.edge < 0.0 or f.hasuji > 30.0:
			return Verdict.FLAT
		warn = f.hasuji > 15.0
	if live_error > 0.26 * k:
		return Verdict.OFF_PATH
	return Verdict.WARN if warn or live_error > 0.15 * k else Verdict.OK


func last_frame() -> ReferenceTrack.Frame:
	return frames[frames.size() - 1] if not frames.is_empty() else null

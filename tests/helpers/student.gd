class_name TestStudent
extends RefCounted
## «Ученик» для тестов оценки: выполняет технику по эталону, но с заданной
## ошибкой. Даёт те же входы, что и шлем: позу меча и позу головы в мире.

var technique: Technique
var metrics := BodyMetrics.new()
var spec := WeaponSpec.make("katana")
var place := Transform3D(Basis(Vector3.UP, 0.7), Vector3(1.3, 0.0, -2.4))
var fps := 72.0

# ошибки
var speed := 1.0                 # темп исполнения
var roll_deg := 0.0              # разворот лезвия вокруг клинка во время удара
var no_step := false
var step_delay := 0.0            # с, тело отстаёт от меча
var drop_after := false          # бросить меч сразу после удара
var stop_offset := 0.0           # м, конец удара выше (+) или ниже (−)
var tremor := 0.0                # м, дрожь рук
var hand_scale := 1.0            # другой размах рук
var skip_windup := false
var bob := 0.0
var sway := 0.0                  # м, меч гуляет во время движения (в стойке ровно)
var grip_shift := {}             # сторона -> сдвиг руки по древку, м
var swap_grips := false          # перепутал ведущую руку


static func of(id: String, left_handed := false) -> TestStudent:
	var s := TestStudent.new()
	s.technique = TechniqueLibrary.shared().get_technique(id, left_handed)
	s.metrics.left_handed = left_handed
	s.spec = WeaponSpec.make(s.technique.weapon)
	return s


func forward() -> Vector3:
	return -place.basis.z


## Поза в момент t (секунды эталона): [оружие, голова] в мире.
func at(t: float) -> Array:
	var p := technique.sample(_short_swing(t) if skip_windup else t, metrics)
	var last: Dictionary = technique.strikes().back() if not technique.strikes().is_empty() else {"from": 1e9, "to": 1e9}
	var bt := maxf(t - step_delay, 0.0)
	var bp := technique.sample(bt, metrics)
	var w := p.weapon
	var rel := w.origin - p.root.origin
	var in_strike := clampf(inverse_lerp(float(last["from"]), float(last["to"]), t), 0.0, 1.0)
	rel *= hand_scale
	rel.y += stop_offset * in_strike
	if roll_deg != 0.0:
		w.basis = w.basis * Basis(Vector3(0, 0, 1), deg_to_rad(roll_deg))
	if drop_after and t > float(last["to"]):
		var k := clampf((t - float(last["to"])) / 0.4, 0.0, 1.0)
		w.basis = Basis(Vector3.RIGHT, -0.9 * k) * w.basis
		rel += Vector3(0, -0.25, 0.1) * k
	if tremor > 0.0:
		rel += Vector3(sin(t * 31.0), sin(t * 23.0 + 1.0), sin(t * 27.0 + 2.0)) * tremor
	if sway > 0.0:
		rel.x += sin(t * 4.0) * sway * clampf(t, 0.0, 1.0)
	var center := bp.root.origin
	if no_step:
		center = technique.sample(0.0, metrics).root.origin
	center.y += sin(t * 9.0) * bob
	w.origin = center + rel
	var head := metrics.head_from_shoulders(center, bp.facing)
	return [place * w, place * head]


## Замах «на полпути»: меч доходит лишь до середины дуги и сразу бьёт.
func _short_swing(t: float) -> float:
	var s: Dictionary = technique.strikes()[0]
	var a := float(s["from"])
	var b := float(s["to"])
	var mid := lerpf(a, b, 0.62)
	if t < a:
		return lerpf(b, mid, clampf(t / a, 0.0, 1.0)) if t > a * 0.5 else t * 0.0
	return lerpf(mid, b, clampf((t - a) / (b - a), 0.0, 1.0)) if t < b else t


## Прогнать попытку через настоящий рекордер. Возвращает его.
func perform(rec: AttemptRecorder = null) -> AttemptRecorder:
	if rec == null:
		rec = AttemptRecorder.new()
		rec.setup(technique, metrics, spec)
	var dt := 1.0 / fps
	for i in range(int(0.7 * fps)):
		_feed(rec, 0.0, dt)
	var t := 0.0
	while t < technique.duration() and rec.state != AttemptRecorder.State.DONE:
		t += dt * speed
		_feed(rec, t, dt)
	for i in range(int(1.6 * fps)):
		_feed(rec, technique.duration(), dt)
	return rec


func _feed(rec: AttemptRecorder, t: float, dt: float) -> void:
	var x := at(minf(t, technique.duration()))
	rec.feed(dt, x[0], x[1], forward(), 0.0, grips_at(minf(t, technique.duration())))


## Руки на древке; у катаны пусто.
func grips_at(t: float) -> Dictionary:
	if not spec.free_grip:
		return {}
	var g := technique.sample(t, metrics).grips.duplicate()
	for side in g:
		g[side] += float(grip_shift.get(side, 0.0))
	if swap_grips and g.size() == 2:
		var l: float = g[HandState.LEFT]
		g[HandState.LEFT] = g[HandState.RIGHT]
		g[HandState.RIGHT] = l
	return g


func result(use_step := true) -> Dictionary:
	var rec := perform()
	if rec.state != AttemptRecorder.State.DONE:
		return {"score": -1.0, "errors": [], "parts": {}, "measures": {}}
	return TechniqueScorer.evaluate(technique, rec.ref, rec.frames, metrics, use_step)


static func codes(res: Dictionary) -> Array:
	return (res["errors"] as Array).map(func(e: Dictionary) -> String: return e["code"])

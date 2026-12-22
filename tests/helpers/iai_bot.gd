class_name IaiBot
extends RefCounted
## Проходит форму иай без сцены: меч ведут эталонные руки, а ножны считает
## та же модель Saya, что и в игре.

var form: IaiForm
var m := BodyMetrics.new()
var session := IaiSession.new()
var saya := Saya.new()
var fps := 72.0
var speed := 1.0
var roll_deg := 0.0              # лезвие развёрнуто
var frozen := false              # стоит и не достаёт меч
var look_down := 0.0             # градусы: смотрит на ножны при ното
var clock := 0.0
var drawn := []                  # что сообщили ножны
var closed := []
var worst_jump := 0.0            # м, скачок меча за кадр сверх движения рук

var _prev := Transform3D()
var _first := true
var _target_prev := Transform3D()
var _d := {}
var _c := {}


func _init(f: IaiForm, mode := FormSession.Mode.FLOW, k := 1.0) -> void:
	form = f
	speed = k
	session.setup(f, m, mode, k)
	saya.setup(m, f.is_mirrored)
	saya.drawn.connect(func(i: Dictionary) -> void:
		drawn.append(i)
		_d = i)
	saya.closed.connect(func(i: Dictionary) -> void:
		closed.append(i)
		_c = i)


func step(dt: float) -> void:
	# ученик не бежит вперёд формы: доделал фразу — ждёт следующую
	clock = minf(clock + dt * speed, float(session.beat()["t1"]))
	var s := form.me.sample(0.0 if frozen else clock, m)
	var head := Technique.head_of(s, m)
	if look_down > 0.0 and str(session.beat()["kind"]) == "noto":
		head.basis = head.basis * Basis(Vector3.RIGHT, -deg_to_rad(look_down))
	var hold_side := HandState.RIGHT if form.is_mirrored else HandState.LEFT
	var hp := (s.hands[hold_side] as Transform3D).origin
	saya.update(m.body_frame(head), hp if not s.on_weapon[hold_side] and (saya.held or saya.can_hold(hp)) else null, dt)
	var target := s.weapon
	if roll_deg != 0.0:
		target.basis = target.basis * Basis(Vector3(0, 0, 1), deg_to_rad(roll_deg))
	_d = {}
	_c = {}
	var w := saya.solve(target, dt)
	var see := {
		"weapon": w, "prev_weapon": w if _first else _prev, "head": head,
		"hands": [(s.hands[0] as Transform3D).origin, (s.hands[1] as Transform3D).origin],
		"grips": s.grips, "saya": saya.state, "out": saya.out,
	}
	if not _d.is_empty():
		see["drawn"] = _d
	if not _c.is_empty():
		see["closed"] = _c
	if not _first:
		worst_jump = maxf(worst_jump, w.origin.distance_to(_prev.origin) - target.origin.distance_to(_target_prev.origin))
	_prev = w
	_target_prev = target
	_first = false
	session.tick(dt, see)


## Пройти форму до конца; false — застряла.
func run(limit := 90.0) -> bool:
	var dt := 1.0 / fps
	while not session.finished and limit > 0.0:
		step(dt)
		limit -= dt
	return session.finished


func summary() -> String:
	var out := "%s: %.0f, вышел %d, вложен %d, скачок %.3f" % [form.id, session.score(), drawn.size(), closed.size(), worst_jump]
	for i in drawn + closed:
		out += " %s" % JSON.stringify(i)
	for r in session.results:
		if float(r["q"]) < 0.9:
			out += "\n    %d %s %.2f %s" % [r["index"], r["kind"], r["q"], r["note"]]
	return out

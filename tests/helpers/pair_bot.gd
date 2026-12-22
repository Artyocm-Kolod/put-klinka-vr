class_name PairBot
extends RefCounted
## Проходит парную форму без сцены: партнёр движется по данным, ученик —
## по эталону своей роли с заданной ошибкой.

var form: PairForm
var m := BodyMetrics.new()
var session := PairSession.new()
var fps := 72.0
var frozen := false              # ученик стоит столбом в исходной стойке
var roll_deg := 0.0              # лезвие развёрнуто
var lag := 0.0                   # с, опаздывает
var shift := Vector3.ZERO        # стоит не там

var _prev := Transform3D()
var _foe_prev := Transform3D()
var _first := true


func _init(f: PairForm, mode := PairSession.Mode.FLOW, speed := 1.0) -> void:
	form = f
	session.setup(f, m, mode, speed)


func see(t: float) -> Dictionary:
	var s := form.shi.sample(0.0 if frozen else maxf(t - lag, 0.0), m)
	var u := form.uchi.sample(t, m)
	var up := form.uchi_place(m)
	var w := s.weapon
	w.origin += shift
	if roll_deg != 0.0:
		w.basis = w.basis * Basis(Vector3(0, 0, 1), deg_to_rad(roll_deg))
	var head := Technique.head_of(s, m)
	head.origin += shift
	var fw := up * u.weapon
	var out := {
		"weapon": w, "prev_weapon": w if _first else _prev, "head": head,
		"hands": [(s.hands[0] as Transform3D).origin + shift, (s.hands[1] as Transform3D).origin + shift],
		"grips": s.grips, "foe_weapon": fw, "foe_prev": fw if _first else _foe_prev,
		"foe_zones": BodyZones.build(up * Technique.head_of(u, m), [up * (u.hands[0] as Transform3D).origin, up * (u.hands[1] as Transform3D).origin], m, up.basis * -u.root.basis.z),
	}
	_prev = w
	_foe_prev = fw
	_first = false
	return out


## Пройти форму до конца; false — застряла.
func run(limit := 60.0) -> bool:
	var dt := 1.0 / fps
	var left := limit
	var clock := 0.0             # ученик не ждёт часы: опоздание доигрывается
	while not session.finished and left > 0.0:
		clock = session.t + (session._hold * session.speed if lag > 0.0 else 0.0)
		session.tick(dt, see(clock))
		left -= dt
	return session.finished


func summary() -> String:
	var out := "%s: %.0f" % [form.id, session.score()]
	for r in session.results:
		if float(r["q"]) < 0.9:
			out += " | %s %.2f %s" % [r["kind"], r["q"], r["note"]]
	return out

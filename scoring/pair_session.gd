class_name PairSession
extends FormSession
## Ход парной формы. Часы формы общие для партнёра и ученика: партнёр ждёт,
## пока ученик не встал в стойку, а его удар идёт в настоящем темпе.

const TOUCH := 0.065             # м между осями клинков — касание
const REACHED := 0.045           # м: партнёр останавливает удар у самого тела
const MOVED := 0.08              # м: отвод — это движение, а не подставленный меч

var foe: WeaponSpec

var _probe: StrikeProbe
var _probe_for := -1
var _near := INF                 # клинок партнёра до тела
var _near_zone := ""
var _touch := false
var _side := 0.0
var _peak_foe := 0.0
var _from := Vector3.INF         # где была рабочая часть в начале фразы


func setup(f: BeatForm, metrics: BodyMetrics, md: Mode, k: float) -> void:
	foe = WeaponSpec.make((f as PairForm).uchi_weapon())
	super.setup(f, metrics, md, k)


func restart() -> void:
	_probe = null
	_probe_for = -1
	super.restart()


func _begin() -> void:
	super._begin()
	_near = INF
	_near_zone = ""
	_touch = false
	_side = 0.0
	_peak_foe = 0.0
	_from = Vector3.INF


## Дополнительно в see: foe_weapon, foe_prev, foe_zones — партнёр;
## touching — физика сообщила о касании.
func _tick_beat(see: Dictionary, dt: float) -> void:
	var b := beat()
	var t1 := float(b["t1"])
	_watch_foe(see, dt)
	_watch_strike(see, dt)
	match str(b["kind"]):
		"show":
			if waiting:
				_close({"q": 1.0, "code": "", "note": ""})
		"evade":
			if waiting:
				_close(_judge_evade())
		"parry":
			if waiting and (_touch or _hold > 0.15):
				_close(_judge_parry())
		"lock":
			if _touch and waiting:
				_close({"q": 1.0, "code": "", "note": ""})
			elif _hold > _patience():
				_close({"q": 0.2, "code": "distance", "note": "Мечи не встретились"})
		"strike", "thrust":
			if _probe.done and (waiting or t > t1 - 0.12 * speed):
				_close(_judge_strike())
			elif _hold > _patience():
				_close(_judge_strike())
		_:
			_tick_pose(see, dt)


# --- Наблюдение -------------------------------------------------------------------

## Опасная часть оружия партнёра и часть, которой ученик защищается.
static func danger(s: WeaponSpec) -> Array[Vector3]:
	return [s.blade_center(0.12 if s.kind == "katana" else 0.02), s.tip_point()]


static func guard_part(s: WeaponSpec) -> Array[Vector3]:
	return [s.blade_center(0.02) if s.kind == "katana" else WeaponSpec.point_at(-1.45), s.tip_point()]


## Ближайшие точки двух оружий: {d, side} — side: где партнёр относительно
## плоскости клинка ученика (меньше нуля — слева).
static func blades(mine: Transform3D, a: WeaponSpec, other: Transform3D, b: WeaponSpec) -> Dictionary:
	var p := guard_part(a)
	var q := guard_part(b)
	var c := Geometry3D.get_closest_points_between_segments(mine * p[0], mine * p[1], other * q[0], other * q[1])
	return {"d": c[0].distance_to(c[1]), "side": (mine.affine_inverse() * c[1]).x, "point": c[0]}


func _watch_foe(see: Dictionary, dt: float) -> void:
	var fw: Transform3D = see["foe_weapon"]
	var fp: Transform3D = see["foe_prev"]
	var tip := foe.tip_point()
	_peak_foe = maxf(_peak_foe, (fw * tip).distance_to(fp * tip) / dt)
	var d := danger(foe)
	var zones := BodyZones.build(see["head"], see["hands"], m)
	var n := BodyZones.nearest(zones, fw * d[0], fw * d[1])
	if float(n["d"]) < _near:
		_near = n["d"]
		_near_zone = n["zone"]["id"]
	var c := blades(see["weapon"], spec, fw, foe)
	var mono := (see["weapon"] as Transform3D) * spec.edge_point(spec.edge_u0) - (see["head"] as Transform3D).origin
	if _from == Vector3.INF:
		_from = mono
	var moved: bool = str(beat()["kind"]) != "parry" or mono.distance_to(_from) > MOVED
	if moved and (float(c["d"]) < TOUCH * maxf(m.scale(), 1.0) * 1.05 or bool(see.get("touching", false))):
		if not _touch:
			_side = float(c["side"])
		_touch = true


## Удар следим и на предыдущей фразе: ученик мог ударить раньше.
func _watch_strike(see: Dictionary, dt: float) -> void:
	var i := index
	if beat()["kind"] == "show" and index + 1 < form.beats.size():
		i = index + 1
	if not str(form.beats[i]["kind"]) in ["strike", "thrust"]:
		return
	if _probe_for != i:
		_probe = StrikeProbe.new()
		_probe.setup(form.beats[i])
		_probe_for = i
	_probe.feed(spec, see["prev_weapon"], see["weapon"], see["foe_zones"], dt, t + _hold * speed)


func _hit() -> bool:
	return _near < REACHED and _peak_foe > 1.0 * speed and _near_zone != "leg"


# --- Оценка фраз ------------------------------------------------------------------

func _judge_evade() -> Dictionary:
	if _hit():
		return {"q": 0.0, "code": "hit", "note": "Удар вас достал: %s" % BodyZones.TITLES[_near_zone]}
	if _near < REACHED + 0.025:
		return {"q": 0.75, "code": "distance", "note": "Впритирку: отойдите чуть дальше"}
	return {"q": 1.0, "code": "", "note": ""}


func _judge_parry() -> Dictionary:
	if not _touch:
		if _hit():
			return {"q": 0.0, "code": "hit", "note": "Удар не отведён: %s" % BodyZones.TITLES[_near_zone]}
		return {"q": 0.5, "code": "contact", "note": "Оружие не встретилось: получился уход"}
	var want := str(beat().get("side", ""))
	if want != "" and absf(_side) > 0.012 and (_side < 0.0) != (want == "left"):
		return {"q": 0.65, "code": "side", "note": "Принимайте %s стороной клинка" % ("левой" if want == "left" else "правой")}
	return {"q": 1.0, "code": "", "note": ""}


func _judge_strike() -> Dictionary:
	var b := beat()
	var caught: bool = bool(b.get("evade", false)) and _hit()
	var need := float(b.get("speed", 4.5 if b["kind"] == "strike" else 2.0)) * lerpf(0.4, 1.0, speed)
	var r := _probe.judge(need)
	if float(r["q"]) <= 0.0:
		return {"q": 0.0, "code": "hit", "note": "Удар вас достал: %s" % BodyZones.TITLES[_near_zone]} if caught else r
	if mode == Mode.FLOW:
		var late := (_probe.done_at - float(b["t1"])) / maxf(speed, 0.1)
		var q := clampf(1.0 - (absf(late) - 0.3) / 0.9, 0.0, 1.0)
		r["time"] = late
		r["q"] = 0.75 * float(r["q"]) + 0.25 * q
		if q < 0.7 and str(r["code"]) == "":
			r["code"] = "late" if late > 0.0 else "early"
			r["note"] = ("Поздно на %.1f с" if late > 0.0 else "Рано на %.1f с") % absf(late)
	if caught:
		r["q"] = float(r["q"]) * 0.4
		r["code"] = "hit"
		r["note"] = "Ударили, но и вас достали: сначала уйдите с линии"
	return r

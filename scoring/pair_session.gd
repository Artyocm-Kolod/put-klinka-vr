class_name PairSession
extends RefCounted
## Ход парной формы. Часы формы общие для партнёра и ученика: партнёр ждёт,
## пока ученик не встал в стойку, а его удар идёт в настоящем темпе.
## Все позы — в осях ученика (ноль — исходная точка на полу, −Z — к партнёру).

enum Mode { STEPS, FLOW }

const HOLD_POSE := 0.3           # с, сколько стоять в стойке, чтобы она засчиталась
const WAIT_LATE := 1.2           # с, столько часы ждут опоздавшее действие
const TOUCH := 0.065              # м между осями клинков — касание
const WEIGHTS := {"stance": 0.5, "press": 0.7, "zanshin": 0.8, "move": 0.3, "show": 0.0,
	"evade": 1.2, "parry": 1.2, "lock": 1.0, "strike": 1.6, "thrust": 1.6}
const POSE_KINDS := ["stance", "press", "zanshin", "move"]

var form: PairForm
var m: BodyMetrics
var spec: WeaponSpec
var foe: WeaponSpec
var mode := Mode.FLOW
var speed := 1.0
var t := 0.0
var index := 0
var waiting := false
var finished := false
var hint := ""                   # живая подсказка: что поправить сейчас
var results: Array[Dictionary] = []
var just_done := {}              # итог фразы, закрытой в этом кадре

var _hold := 0.0                 # с, часы стоят в конце фразы
var _ok := 0.0
var _probe: StrikeProbe
var _probe_for := -1
var _near := INF                 # клинок партнёра до тела
var _near_zone := ""
var _touch := false
var _side := 0.0
var _origin := Vector3.ZERO
var _peak_foe := 0.0
var _from := Vector3.INF           # где была рабочая часть в начале фразы

const REACHED := 0.045           # м: партнёр останавливает удар у самого тела
const MOVED := 0.08              # м: отвод — это движение, а не подставленный меч


func setup(f: PairForm, metrics: BodyMetrics, md: Mode, k: float) -> void:
	form = f
	m = metrics
	mode = md
	speed = k
	spec = WeaponSpec.make(f.shi_weapon())
	foe = WeaponSpec.make(f.uchi_weapon())
	_origin = Vector3(0.0, m.shoulder_height(), 0.0)
	restart()


func restart() -> void:
	t = 0.0
	index = 0
	finished = false
	results.clear()
	_probe = null
	_probe_for = -1
	_begin()


func beat() -> Dictionary:
	return form.beats[index]


func _begin() -> void:
	_hold = 0.0
	_ok = 0.0
	waiting = false
	hint = ""
	_near = INF
	_near_zone = ""
	_touch = false
	_side = 0.0
	_peak_foe = 0.0
	_from = Vector3.INF


## see: weapon, prev_weapon, head — ученик; hands — [левая, правая] кисть;
## foe_weapon, foe_prev, foe_zones — партнёр; touching — физика сообщила о касании.
func tick(dt: float, see: Dictionary) -> void:
	just_done = {}
	if finished or dt <= 0.0:
		return
	var b := beat()
	var t1 := float(b["t1"])
	var before := t
	t = minf(t + dt * speed, t1)
	waiting = t >= t1 - 1e-5
	if waiting and before >= t1 - 1e-5:
		_hold += dt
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


## Сколько часы ждут в конце фразы: по шагам — пока не получится.
func _patience() -> float:
	return 1e9 if mode == Mode.STEPS else WAIT_LATE


## Пропустить фразу (кнопка).
func skip() -> void:
	if finished:
		return
	t = float(beat()["t1"])
	_close({"q": 0.0, "code": "skip", "note": "Пропущено"})


func _close(r: Dictionary) -> void:
	var b := beat()
	r["kind"] = b["kind"]
	r["say"] = b["say"]
	r["index"] = index
	results.append(r)
	just_done = r
	if index >= form.beats.size() - 1:
		finished = true
		return
	index += 1
	_begin()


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


# --- Стойки -----------------------------------------------------------------------

func _tick_pose(see: Dictionary, dt: float) -> void:
	var b := beat()
	var loose: bool = bool(b.get("loose", false)) or str(b["kind"]) == "move"
	var c := compare_pose(see, float(b["t1"]))
	var need := 0.3 if loose else (0.58 if b["kind"] == "stance" else 0.5)
	var ok := float(c["pose"]) >= need and float(c["place"]) >= 0.25
	hint = "" if ok else str(c["hint"])
	if waiting:
		_ok = _ok + dt if ok else 0.0
	var calm: float = HOLD_POSE if b["kind"] in ["stance", "zanshin"] else 0.05
	if waiting and _ok >= calm:
		var pose := clampf(inverse_lerp(0.0, 0.75 if loose else 0.9, float(c["pose"])), 0.0, 1.0)
		var q := 0.7 * pose + 0.3 * float(c["place"])
		_close({"q": q, "code": str(c["code"]) if q < 0.75 else "", "note": str(c["hint"]) if q < 0.75 else ""})
	elif _hold > _patience() and b["kind"] != "stance":
		_close({"q": 0.25 * float(c["pose"]), "code": str(c["code"]), "note": str(c["hint"])})


## Поза ученика против эталона в момент at: {pose, place, hint, code}.
func compare_pose(see: Dictionary, at: float) -> Dictionary:
	var p := form.shi.sample(at, m)
	var fwd := p.facing * Vector3.FORWARD
	var body := m.body_frame(see["head"], fwd)
	var user := ReferenceTrack.make_frame(at, see["weapon"], body.origin, spec, _origin)
	var ref := ReferenceTrack.make_frame(at, p.weapon, p.root.origin, spec, _origin)
	if spec.free_grip:
		user.grips = see.get("grips", {})
		ref.grips = p.grips
	var c := PoseCheck.compare(user, ref, m.height, spec.reach_k)
	var off := user.body - ref.body
	var flat := Vector2(off.x, off.z).length()
	var place := clampf(1.0 - (flat - 0.15) / 0.5, 0.0, 1.0)
	var out := {"pose": c["q"], "place": place, "hint": c["hint"], "code": c["code"]}
	if place < 0.6 and place < float(c["q"]):
		out["hint"] = _place_hint(p.facing.inverse() * off)
		out["code"] = "distance"
	return out


static func _place_hint(off: Vector3) -> String:
	var cm := int(round(maxf(absf(off.x), absf(off.z)) * 100.0))
	if absf(off.z) >= absf(off.x):
		return ("Подойдите на %d см" if off.z > 0.0 else "Отойдите на %d см") % cm
	return ("Сместитесь влево на %d см" if off.x > 0.0 else "Сместитесь вправо на %d см") % cm


# --- Итог --------------------------------------------------------------------------

func score() -> float:
	var sum := 0.0
	var w := 0.0
	for r in results:
		var k: float = WEIGHTS[r["kind"]]
		sum += k * float(r["q"])
		w += k
	return 100.0 * sum / w if w > 0.0 else 0.0


## Самые слабые фразы: [{say, note, code, q}], не больше трёх.
func errors() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in results:
		if float(r["q"]) < 0.8 and str(r["note"]) != "":
			out.append(r)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (1.0 - float(a["q"])) * WEIGHTS[a["kind"]] > (1.0 - float(b["q"])) * WEIGHTS[b["kind"]])
	return out.slice(0, 3)


## Какую позу показывать контуром: чуть впереди часов, на остановке — конец фразы.
func guide_time() -> float:
	var t1 := float(beat()["t1"])
	return t1 if waiting or mode == Mode.STEPS else minf(t + 0.25 * speed, form.duration())

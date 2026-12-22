class_name FormSession
extends RefCounted
## Ход формы по фразам: общие часы, стойки, итог. Часы ждут ученика в конце
## каждой фразы. Удары, отводы и ножны судят наследники.
## Все позы — в осях ученика (ноль — исходная точка на полу, −Z — вперёд).

enum Mode { STEPS, FLOW }

const HOLD_POSE := 0.3           # с, сколько стоять в стойке, чтобы она засчиталась
const WEIGHTS := {"stance": 0.5, "press": 0.7, "zanshin": 0.8, "move": 0.3, "show": 0.0,
	"evade": 1.2, "parry": 1.2, "lock": 1.0, "strike": 1.6, "thrust": 1.6,
	"draw": 1.4, "cut": 1.6, "block": 1.0, "tsuka": 1.0, "chiburi": 0.8, "noto": 1.2}

var form: BeatForm
var m: BodyMetrics
var spec: WeaponSpec
var mode := Mode.FLOW
var speed := 1.0
var t := 0.0
var index := 0
var waiting := false
var finished := false
var hint := ""                   # живая подсказка: что поправить сейчас
var results: Array[Dictionary] = []
var just_done := {}              # итог фразы, закрытой в этом кадре

var _late := 1.2                 # с, столько часы ждут опоздавшее действие
var _hold := 0.0                 # с, часы стоят в конце фразы
var _ok := 0.0
var _origin := Vector3.ZERO


func setup(f: BeatForm, metrics: BodyMetrics, md: Mode, k: float) -> void:
	form = f
	m = metrics
	mode = md
	speed = k
	spec = WeaponSpec.make(f.my_weapon())
	_origin = Vector3(0.0, m.shoulder_height(), 0.0)
	restart()


func restart() -> void:
	t = 0.0
	index = 0
	finished = false
	results.clear()
	_begin()


func beat() -> Dictionary:
	return form.beats[index]


func _begin() -> void:
	_hold = 0.0
	_ok = 0.0
	waiting = false
	hint = ""


## see — что видно в этом кадре: weapon, prev_weapon, head, hands, grips и то,
## что нужно наследнику.
func tick(dt: float, see: Dictionary) -> void:
	just_done = {}
	if finished or dt <= 0.0:
		return
	var t1 := float(beat()["t1"])
	var before := t
	t = minf(t + dt * speed, t1)
	waiting = t >= t1 - 1e-5
	if waiting and before >= t1 - 1e-5:
		_hold += dt
	_watch(see, dt)
	_tick_beat(see, dt)


func _watch(_see: Dictionary, _dt: float) -> void:
	pass


func _tick_beat(_see: Dictionary, _dt: float) -> void:
	pass


## Сколько часы ждут в конце фразы: по шагам — пока не получится.
func _patience() -> float:
	return 1e9 if mode == Mode.STEPS else _late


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
	var p := form.me.sample(at, m)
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

class_name IaiSession
extends FormSession
## Ход формы иай. Партнёра нет, поэтому часы идут за учеником: сделал
## действие раньше — форма продолжается сразу, позже — часы ждут.
##
## Дополнительно в see: saya — Saya.St, out — сколько клинка снаружи, м;
## drawn, closed — сведения от Saya в кадре, когда меч вышел или вложен.

const SPEED := {"cut": 5.0, "thrust": 1.8, "tsuka": 1.2, "chiburi": 2.0, "draw": 4.5}
const CLOSE_SLOW := 0.7          # м/с, последняя треть ното
const CLOSE_FAST := 1.8
const LOOK_DOWN := 38.0          # градусы: дальше — смотрит на ножны

var _probe := MotionProbe.new("cut")
var _drawn := {}
var _closed := {}
var _look := 0.0                 # с, смотрел вниз
var _time := 0.0
var _tsuka_far := 0.0            # насколько меч вышел во время удара рукоятью
var _best := {}                  # лучшая поза за фразу


func setup(f: BeatForm, metrics: BodyMetrics, md: Mode, k: float) -> void:
	_late = 4.0
	super.setup(f, metrics, md, k)


func _begin() -> void:
	super._begin()
	var kind := str(beat()["kind"])
	_probe = MotionProbe.new("cut" if kind == "draw" else kind)
	_closed = {}
	if kind == "draw":
		_drawn = {}
	_look = 0.0
	_time = 0.0
	_tsuka_far = 0.0
	_best = {}


func _watch(see: Dictionary, dt: float) -> void:
	_time += dt
	if see.has("drawn"):
		_drawn = see["drawn"]
	if see.has("closed"):
		_closed = see["closed"]
	var kind := str(beat()["kind"])
	_probe.feed(spec, see["prev_weapon"], see["weapon"], dt, _need(kind))
	if kind == "tsuka":
		_tsuka_far = maxf(_tsuka_far, float(see["out"]))
	if kind == "noto":
		var look := -(see["head"] as Transform3D).basis.z
		if rad_to_deg(asin(clampf(-look.y, -1.0, 1.0))) > LOOK_DOWN:
			_look += dt


func _need(kind: String) -> float:
	return float(SPEED.get(kind, 3.0)) * lerpf(0.4, 1.0, speed)


func _tick_beat(see: Dictionary, dt: float) -> void:
	var b := beat()
	var kind := str(b["kind"])
	match kind:
		"stance", "zanshin":
			_tick_pose(see, dt)
		"show":
			_tick_show(see)
		"noto":
			_tick_noto(see)
		"draw":
			_tick_draw(see, b)
		_:
			_tick_motion(see, b)


## Проходное движение: достаточно приблизиться к позе.
func _tick_show(see: Dictionary) -> void:
	if t < lerpf(float(beat()["t0"]), float(beat()["t1"]), 0.6):
		return
	var c := compare_pose(see, float(beat()["t1"]))
	if float(c["pose"]) > 0.35 or _hold > minf(_patience(), 2.5):
		_finish({"q": 1.0, "code": "", "note": ""})
	else:
		hint = str(c["hint"])


## Действие закрыто раньше срока — часы переводятся на его конец.
func _finish(r: Dictionary) -> void:
	t = float(beat()["t1"])
	_close(r)


func _tick_pose(see: Dictionary, dt: float) -> void:
	var c := compare_pose(see, float(beat()["t1"]))
	var ok := float(c["pose"]) >= 0.5 and float(c["place"]) >= 0.2
	hint = "" if ok else str(c["hint"])
	_ok = _ok + dt if ok else 0.0
	var calm := HOLD_POSE if str(beat()["kind"]) == "stance" else 0.45
	if _ok >= calm and t > lerpf(float(beat()["t0"]), float(beat()["t1"]), 0.5):
		var q := 0.75 * clampf(inverse_lerp(0.0, 0.88, float(c["pose"])), 0.0, 1.0) + 0.25 * float(c["place"])
		_finish({"q": q, "code": str(c["code"]) if q < 0.75 else "", "note": str(c["hint"]) if q < 0.75 else ""})
	elif _hold > _patience():
		_finish({"q": 0.25 * float(c["pose"]), "code": str(c["code"]), "note": str(c["hint"])})


## Поза достигнута: встал точно, замер рядом или уже прошёл через неё.
func _passed(c: Dictionary, enough: float) -> bool:
	var pose := float(c["pose"])
	if _best.is_empty() or pose > float(_best["pose"]):
		_best = c
	var top := float(_best["pose"])
	return pose > 0.85 or (top >= enough and (pose < top - 0.15 or _hold > 0.35))


# --- Удар, укол, рукоять, тибури, защита --------------------------------------------

func _tick_motion(see: Dictionary, b: Dictionary) -> void:
	var c := compare_pose(see, float(b["t1"]))
	var pose := float(c["pose"])
	var kind := str(b["kind"])
	if kind == "block":
		if _passed(c, 0.35) or _hold > _patience():
			_finish(_shape_result(_best, 1.0, "", ""))
		return
	var near := pose >= 0.3
	if kind == "tsuka":
		near = _tsuka_reached(see, b)
	# рука дрогнула при смене хвата — ещё не удар: ждём, пока меч дойдёт до места
	if _probe.stopped and near and (pose >= 0.6 or kind == "tsuka" or _hold > 0.8):
		_finish(_judge(kind, c))
	elif _hold > _patience():
		_finish(_judge(kind, c) if _probe.seen else {"q": 0.0, "code": "", "note": "Движения не было"})
	else:
		hint = str(c["hint"]) if _probe.stopped and _hold > 0.4 else ""


func _tsuka_reached(see: Dictionary, b: Dictionary) -> bool:
	var butt := WeaponSpec.point_at(spec.butt_u)
	var ref := form.me.sample(float(b["t1"]), m).weapon * butt
	return ((see["weapon"] as Transform3D) * butt).distance_to(ref) < 0.28 * m.scale()


func _judge(kind: String, c: Dictionary) -> Dictionary:
	var need := _need(kind)
	var fast := clampf(inverse_lerp(need * 0.3, need * 0.75, _probe.peak), 0.0, 1.0)
	if kind == "tsuka":
		if _tsuka_far > 0.12:
			return {"q": 0.4, "code": "saya", "note": "Меч выскользнул: держите ножны левой рукой и толкайте вместе"}
		return {"q": 0.5 + 0.5 * fast, "code": "slow" if fast < 0.6 else "", "note": "Удар рукоятью вялый" if fast < 0.6 else ""}
	if kind == "chiburi":
		return _shape_result(c, fast, "slow", "Стряхивайте резче и сразу останавливайте")
	if kind == "thrust":
		return _shape_result(c, fast, "slow", "Укол вялый: толкайте корпусом")
	return _cut_result(c, fast)


func _cut_result(c: Dictionary, fast: float) -> Dictionary:
	var edge := BladeMath.alignment_quality(_probe.hasuji(), 15.0, 45.0)
	var pose := clampf(float(c["pose"]) / 0.85, 0.0, 1.0)
	var q := 0.35 * edge + 0.3 * fast + 0.35 * pose
	if edge < 0.6:
		return {"q": q, "code": "flat", "note": "Лезвие развёрнуто на %.0f°" % _probe.hasuji()}
	if fast < 0.6:
		return {"q": q, "code": "slow", "note": "Медленно: %.1f м/с" % _probe.peak}
	if pose < 0.7:
		return {"q": q, "code": c["code"], "note": c["hint"]}
	return {"q": q, "code": "", "note": ""}


func _shape_result(c: Dictionary, fast: float, code: String, note: String) -> Dictionary:
	var pose := clampf(float(c["pose"]) / 0.85, 0.0, 1.0)
	var q := 0.6 * pose + 0.4 * fast
	if fast < 0.6 and note != "":
		return {"q": q, "code": code, "note": note}
	return {"q": q, "code": c["code"] if pose < 0.7 else "", "note": c["hint"] if pose < 0.7 else ""}


# --- Ножны ---------------------------------------------------------------------------

func _tick_draw(see: Dictionary, b: Dictionary) -> void:
	if _drawn.is_empty():
		if _hold > _patience():
			_finish({"q": 0.0, "code": "saya", "note": "Меч остался в ножнах"})
		elif _hold > 0.6:
			hint = "Тяните рукоять вперёд, ножны — назад"
		return
	var c := compare_pose(see, float(b["t1"]))
	var strike := bool(b.get("cut", false))
	var there := float(c["pose"]) >= 0.3 and _probe.stopped if strike else _passed(c, 0.45)
	if not there and _hold <= _patience():
		hint = str(c["hint"]) if _hold > 0.5 else ""
		return
	if not strike:
		c = _best
	var need := _need("draw")
	var fast := clampf(inverse_lerp(need * 0.3, need * 0.75, _probe.peak), 0.0, 1.0)
	var r := _cut_result(c, fast) if strike else _shape_result(c, 1.0, "", "")
	var clean := PoseCheck._q(float(_drawn["scrape"]), Saya.SCRAPE, 70.0)
	r["q"] = 0.7 * float(r["q"]) + 0.3 * clean
	if clean < 0.6 and (str(r["code"]) == "" or clean < float(r["q"])):
		r["code"] = "saya"
		r["note"] = "Меч скребёт ножны: отводите их назад и поворачивайте за клинком"
	elif strike and str(r["code"]) == "" and float(_drawn["speed"]) < 1.0:
		r["note"] = "К концу извлечения ускоряйтесь"
	_finish(r)


func _tick_noto(see: Dictionary) -> void:
	if _closed.is_empty():
		if _hold > _patience() + 4.0:
			_finish({"q": 0.0, "code": "noto", "note": "Меч не вложен"})
		elif int(see["saya"]) == Saya.St.OUT and _hold > 0.5:
			hint = "Остриё — к устью ножен у левой руки"
		else:
			hint = ""
		return
	var angle := PoseCheck._q(float(_closed["angle"]), 55.0, 95.0)
	var slow := clampf(inverse_lerp(CLOSE_FAST, CLOSE_SLOW, float(_closed["speed"])), 0.0, 1.0)
	var eyes := clampf(1.0 - (_look / maxf(_time, 0.1) - 0.25) / 0.5, 0.0, 1.0)
	var q := 0.4 * angle + 0.35 * slow + 0.25 * eyes
	var out := {"q": q, "code": "", "note": ""}
	if slow < 0.6:
		out = {"q": q, "code": "noto", "note": "Последнюю треть вкладывайте медленно"}
	elif angle < 0.6:
		out = {"q": q, "code": "noto", "note": "Меч входил под углом %.0f°: ведите рукоять вправо-вперёд" % _closed["angle"]}
	elif eyes < 0.6:
		out = {"q": q, "code": "metsuke", "note": "Не смотрите на ножны: взгляд вперёд"}
	_finish(out)

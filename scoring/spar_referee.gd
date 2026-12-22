class_name SparReferee
extends RefCounted
## Судья спарринга: кто кого достал, что засчитано, отбит ли удар. Без сцены.
## События: hit_me, hook, point_me, point_foe, weak_me (касание не засчитано), parry, evade.

const ZANSHIN := 0.8             # с, сколько держать угрозу после удара
const ZANSHIN_SHARE := 0.55
const NAMES := {"block": "Блок", "deflect": "Отвод", "beat": "Сбив"}

var me: WeaponSpec
var foe: WeaponSpec
var my_hits: HitDetector
var foe_hits: HitDetector
var score := [0, 0]              # я, противник
var tally := {"tries": 0, "parry": 0, "evade": 0, "zones": {}}
var pending := {}                # мой удар ждёт дзансин
var _zan := 0.0
var _zan_ok := 0.0
var _foe_near := INF
var _was_striking := false
var _strike_done := true         # исход этой атаки уже решён
var _hook_cool := 0.0
var _my_cool := 0.0              # с, пауза между моими ударами
var _bad := {}                   # касание без очка: ждём, не дойдёт ли удар до цели
var _bad_time := 0.0

const HOOK_REACH := 0.10         # м от крюка до древка, клинка или кисти
const COOLDOWN := 0.45
const SETTLE := 0.12             # с, за это время удар доходит до цели после первого касания
const HOOK_PULL := 1.0           # м/с, рывок на себя


func setup(mine: WeaponSpec, theirs: WeaponSpec) -> void:
	me = mine
	foe = theirs
	my_hits = HitDetector.new(me)
	foe_hits = HitDetector.new(foe)


func new_round() -> void:
	pending = {}
	_bad = {}
	_my_cool = 0.0
	my_hits.reset()
	foe_hits.reset()
	_foe_near = INF
	_was_striking = false
	_strike_done = true


## s: my_prev, my_now, my_zones, head; foe_prev, foe_now, foe_zones, foe_chest;
## striking — противник бьёт; touching, touch_point — оружие встретилось;
## k — замедление времени.
func tick(dt: float, s: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if dt <= 0.0:
		return out
	var k := float(s.get("k", 1.0))
	_tick_foe(dt, s, k, out)
	_tick_me(dt, s, k, out)
	if me.has_hook:
		_tick_hook(dt, s, k, out)
	return out


func _tick_foe(dt: float, s: Dictionary, k: float, out: Array[Dictionary]) -> void:
	var striking := bool(s["striking"])
	if striking and not _was_striking:
		_strike_done = false
		_foe_near = INF
		tally["tries"] += 1
	var foe_touch := foe_hits.touches(s["foe_prev"], s["foe_now"], s["my_zones"], dt)
	if striking and not _strike_done:
		var a: Vector3 = (s["foe_now"] as Transform3D) * foe.edge_point(foe.edge_u0)
		var b: Vector3 = (s["foe_now"] as Transform3D) * foe.tip_point()
		_foe_near = minf(_foe_near, float(BodyZones.nearest(s["my_zones"], a, b)["d"]))
		if bool(s.get("touching", false)):
			_strike_done = true
			var p: Vector3 = s["touch_point"]
			var kind := HitJudge.contact_kind(_point_velocity(s["my_prev"], s["my_now"], p, dt), _point_velocity(s["foe_prev"], s["foe_now"], p, dt))
			tally["parry"] += 1
			var side := ((s["foe_now"] as Transform3D).affine_inverse() * p).x
			out.append({"type": "parry", "kind": kind, "text": NAMES[kind], "side": side, "point": p})
		else:
			for h in foe_touch:
				var r := HitJudge.judge(h, foe, k * float(s.get("foe_speed", 1.0)))
				if r["valid"]:
					_strike_done = true
					score[1] += 1
					pending = {}
					out.append({"type": "point_foe", "text": "Вас достали: %s" % h["title"], "zone": h["zone"], "point": h["point"]})
					break
	elif _was_striking and not striking and not _strike_done:
		_strike_done = true
		if _foe_near < 0.9:
			tally["evade"] += 1
			out.append({"type": "evade", "text": "Ушли с линии"})
	_was_striking = striking


func _tick_me(dt: float, s: Dictionary, k: float, out: Array[Dictionary]) -> void:
	_my_cool -= dt
	var touches := my_hits.touches(s["my_prev"], s["my_now"], s["foe_zones"], dt)
	if not pending.is_empty():
		_zan += dt
		if _threatens(s):
			_zan_ok += dt
		if _zan >= ZANSHIN:
			var good := _zan_ok / _zan >= ZANSHIN_SHARE
			if good:
				score[0] += 1
				var z := str(pending["zone"])
				tally["zones"][z] = int(tally["zones"].get(z, 0)) + 1
				out.append({"type": "point_me", "text": pending["text"], "zone": z, "point": pending["point"]})
			else:
				out.append({"type": "weak_me", "text": "%s — но без дзансина: держите остриё на противнике" % pending["text"], "point": pending["point"]})
			pending = {}
		return
	if _my_cool > 0.0:
		return
	for h in touches:
		if float(h["speed"]) < 0.8:
			continue                  # просто прислонил оружие
		var r := HitJudge.judge(h, me, k)
		if r["valid"]:
			pending = {"zone": h["zone"], "text": r["text"], "point": h["point"]}
			_zan = 0.0
			_zan_ok = 0.0
			_bad = {}
			_my_cool = COOLDOWN
			out.append({"type": "hit_me", "text": "%s — держите угрозу" % r["text"], "zone": h["zone"], "point": h["point"], "speed": h["speed"]})
			return
		if _bad.is_empty():
			_bad_time = 0.0
		_bad = {"type": "weak_me", "text": r["text"], "point": h["point"]}
	if _bad.is_empty():
		return
	_bad_time += dt
	if _bad_time >= SETTLE:
		out.append(_bad)
		_bad = {}
		_my_cool = COOLDOWN


## Крюк на обухе глефы: зацепил оружие или руку и рванул на себя.
func _tick_hook(dt: float, s: Dictionary, k: float, out: Array[Dictionary]) -> void:
	_hook_cool -= dt
	if _hook_cool > 0.0:
		return
	var now: Transform3D = s["my_now"]
	var prev: Transform3D = s["my_prev"]
	var local := me.blade_center(me.hook_u) + Vector3(0.0, 0.085, 0.035)
	var p := now * local
	var pull := (p - prev * local).dot(now.basis.z.normalized()) / dt
	if pull < HOOK_PULL * k:
		return
	var f: Transform3D = s["foe_now"]
	var a := f * WeaponSpec.point_at(foe.rear_u)
	var b := f * foe.tip_point()
	var d := p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, b))
	var grip := BodyZones.nearest(BodyZones.pick(s["foe_zones"], ["kote_r", "kote_l", "arm"]), p, p)
	if minf(d, float(grip["d"])) > HOOK_REACH:
		return
	_hook_cool = 1.2
	var what := "оружие" if d <= float(grip["d"]) else "руку"
	out.append({"type": "hook", "text": "Зацеп: %s сбито, бейте" % what if what == "оружие" else "Зацеп за руку: бейте", "point": p, "side": (f.affine_inverse() * p).x})


## Дзансин: ученик смотрит на противника, а остриё направлено к нему.
func _threatens(s: Dictionary) -> bool:
	var chest: Vector3 = s["foe_chest"]
	var head: Transform3D = s["head"]
	var w: Transform3D = s["my_now"]
	var look := (chest - head.origin)
	look.y = 0.0
	var face := -head.basis.z
	face.y = 0.0
	if look.length() > 0.1 and face.length() > 0.1 and look.angle_to(face) > deg_to_rad(65.0):
		return false
	var mid := w * WeaponSpec.point_at((me.front_u + me.rear_u) * 0.5)
	var to := chest - mid
	return (-w.basis.z).angle_to(to) < deg_to_rad(60.0) or (w * me.tip_point()).distance_to(chest) < 0.6


static func _point_velocity(prev: Transform3D, now: Transform3D, p: Vector3, dt: float) -> Vector3:
	return (p - prev * (now.affine_inverse() * p)) / dt

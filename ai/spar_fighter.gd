class_name SparFighter
extends RefCounted
## Противник в спарринге: автомат состояний и поза. Без сцены — режим только
## рисует его и передаёт, что он видит.
##
## GUARD — стойка и давление: держит дистанцию, подходит и отходит;
## WINDUP — замах, заметный глазу; STRIKE — удар с выпадом;
## RECOVER — застыл после удара, окно для контратаки, остриё держит угрозу;
## PARRY — закрывается; STAGGER — его оружие сбито; DOWN — пропустил удар.

enum St { GUARD, WINDUP, STRIKE, RECOVER, PARRY, STAGGER, DOWN }

const WALK := 1.0                # м/с, шаг в стойке
const TURN := 3.6                # рад/с
const MAX_LUNGE := 0.55          # м, насколько выпад дотягивает до цели
const COMBO_PREP := 0.3          # с, быстрее следующий замах не показать
const HIT_DEPTH := 0.04          # м: клинок чуть входит в цель, иначе удар «впустую»

var m: BodyMetrics
var weapon_kind := "katana"
var spec: WeaponSpec
var level: Dictionary
var tempo := 1.0                 # замедление времени
var can_attack := true
var can_defend := true
var rng := RandomNumberGenerator.new()

var pos := Vector3.ZERO
var yaw := 0.0
var state := St.GUARD
var clock := 0.0
var attack: SparAttack
var attacks: Array[SparAttack] = []
var pose: Technique.Pose         # в осях place()
var log_states: Array[String] = []
var home := Vector3.ZERO         # середина площадки
var limit := 2.6                 # м, дальше от середины не уходит
var last_defence := ""
var feinted := false

var _guard: Technique.Pose
var _from: Technique.Pose
var _to: Technique.Pose
var _blend := 1.0
var _blend_time := 0.3
var _ct := 0.0
var _shift := Vector3.ZERO       # сколько тело уже прошло по данным удара
var _lunge := Vector3.ZERO
var _idle := 1.0
var _plan: SparAttack
var _seen := 0.0                 # с, как давно виден удар ученика
var _ignored := false            # этот удар решил не отбивать
var _hold := 0.0
var _evade := false
var _sway := 0.0
var _feet: Array[Vector3] = []
var _step := [1.0, 1.0]
var _foot_from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _foot_to: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]


func setup(metrics: BodyMetrics, weapon_id: String, lvl: Dictionary, seed_value := 0) -> void:
	m = metrics
	spec = WeaponSpec.make(weapon_id)
	weapon_kind = spec.kind
	level = lvl
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	attacks = SparAttack.book(weapon_kind, m, int(level["attacks"]))
	_guard = strip(TechniqueLibrary.shared().get_technique("g_middle" if weapon_kind == "glaive" else "chudan"), 0.0)
	pose = _guard
	_from = _guard
	_to = _guard
	_enter(St.GUARD)


## Поставить на место лицом к ученику.
func spawn(at: Vector3, facing: Vector3) -> void:
	pos = at
	yaw = atan2(-facing.x, -facing.z)
	_feet.clear()
	_go_guard(0.01)


func place() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), pos)


func speed() -> float:
	return float(level["speed"]) * tempo


## Кадр техники без сдвига тела: плечи стоят над точкой place().
func strip(t: Technique, at: float) -> Technique.Pose:
	var p := t.sample(at, m)
	_unshift(p, Vector3(p.root.origin.x, 0.0, p.root.origin.z))
	return p


static func _unshift(p: Technique.Pose, d: Vector3) -> void:
	p.root.origin -= d
	p.weapon.origin -= d
	for s in p.hands:
		p.hands[s] = Transform3D((p.hands[s] as Transform3D).basis, (p.hands[s] as Transform3D).origin - d)
	for i in range(p.feet.size()):
		p.feet[i] = (p.feet[i] as Vector3) - d


static func mix(a: Technique.Pose, b: Technique.Pose, k: float) -> Technique.Pose:
	if k >= 1.0:
		return b
	var p := Technique.Pose.new()
	p.root = a.root.interpolate_with(b.root, k)
	p.facing = a.facing.slerp(b.facing, k)
	p.weapon = a.weapon.interpolate_with(b.weapon, k)
	for s in b.hands:
		var g: float = lerpf(float(a.grips.get(s, b.grips.get(s, 0.0))), float(b.grips.get(s, 0.0)), k)
		p.on_weapon[s] = b.on_weapon[s]
		if b.grips.has(s):
			p.grips[s] = g
			p.hands[s] = Transform3D(p.weapon.basis, p.weapon * WeaponSpec.point_at(g))
		else:
			p.hands[s] = (a.hands[s] as Transform3D).interpolate_with(b.hands[s], k)
	for i in range(b.feet.size()):
		p.feet.append((a.feet[i] as Vector3).lerp(b.feet[i], k))
		p.foot_yaw[i] = lerpf(a.foot_yaw[i], b.foot_yaw[i], k)
	return p


func _enter(s: St) -> void:
	state = s
	clock = 0.0
	log_states.append(St.keys()[s])
	if log_states.size() > 60:
		log_states.remove_at(0)


func _blend_to(p: Technique.Pose, seconds: float) -> void:
	_from = pose
	_to = p
	_blend = 0.0
	_blend_time = maxf(seconds, 0.02)


func _go_guard(blend := 0.45) -> void:
	_enter(St.GUARD)
	_blend_to(_guard, blend)
	_idle = float(level["pause"]) * rng.randf_range(0.6, 1.4)
	_plan = null


# --- Кадр -------------------------------------------------------------------------

## see: dist — между плечами, м; dir — направление на ученика (y = 0);
## threat — ученик бьёт, line — откуда ("high", "left", "right", "low");
## hands_high, tip_low — что у ученика открыто; reach — длина его оружия от плеч.
func tick(dt: float, see: Dictionary) -> void:
	clock += dt
	_watch(dt, see)
	match state:
		St.GUARD:
			_tick_guard(dt, see)
		St.WINDUP:
			_tick_windup(dt, see)
		St.STRIKE:
			_tick_strike(dt)
		St.RECOVER:
			if clock >= float(level["recover"]) / maxf(tempo, 0.2):
				_go_guard(0.5)
		St.PARRY:
			_tick_parry(dt, see)
		St.STAGGER:
			if clock >= _hold:
				_go_guard(0.35)
		St.DOWN:
			pass
	if state != St.STRIKE and state != St.WINDUP:
		_blend = minf(_blend + dt / _blend_time, 1.0)
		pose = mix(_from, _to, smoothstep(0.0, 1.0, _blend))
	_walk_feet(dt)


func _face(dt: float, dir: Vector3, k := 1.0) -> void:
	var want := atan2(-dir.x, -dir.z)
	yaw = rotate_toward(yaw, want, TURN * k * dt)


func _move(v: Vector3, dt: float) -> void:
	var next := pos + v * dt
	var off := next - home
	off.y = 0.0
	if off.length() > limit:
		next = home + off.normalized() * limit
	pos = Vector3(next.x, 0.0, next.z)


# --- Стойка и давление -------------------------------------------------------------

func _tick_guard(dt: float, see: Dictionary) -> void:
	var dir: Vector3 = see["dir"]
	var dist := float(see["dist"])
	_face(dt, dir)
	_sway += dt
	if can_attack and _blend >= 1.0:
		_idle -= dt * tempo
	if _idle <= 0.0 and _plan == null and can_attack:
		_plan = _choose(see)
	var far := _far(see)
	var want := far + 0.10 * sin(_sway * 1.1)
	if _plan:
		want = _plan.reach + 0.22
	var gap := dist - want
	var k := clampf(gap / 0.25, -1.0, 1.0)
	if k < 0.0:
		# пятится медленнее, чем подходит: иначе до него не достать
		k *= lerpf(0.25, 0.65, float(level["speed"])) if can_attack else 0.25
	# в атаку входит решительно, в стойке ходит спокойно
	var fast := WALK * lerpf(0.7, 1.5, float(level["speed"])) * tempo * (1.4 if _plan else 1.0)
	var side := dir.cross(Vector3.UP) * 0.16 * sin(_sway * 0.45) * (0.0 if _plan else 1.0)
	_move((dir * k + side) * fast, dt)
	if _plan and gap < 0.14:
		_start(_plan, float(level["prep"]))
	elif _plan and clock > 5.0:
		_go_guard(0.2)                # не подпустили — передумал


## Дистанция покоя — один шаг до удара, для ученика и для него.
func _far(see: Dictionary) -> float:
	var mine := float(see.get("reach", 1.2)) + 0.40
	return maxf(attacks[0].reach + 0.20, mine) if can_attack else mine


## Удар выбирает по тому, что открыто.
func _choose(see: Dictionary) -> SparAttack:
	var w := PackedFloat32Array()
	for a in attacks:
		var k := 1.0
		var high := a.id in ["men", "g_cut_over", "g_thrust_high", "kesa_giri_right", "g_cut_diag_right"]
		if bool(see.get("tip_low", false)) and high:
			k = 2.5
		if bool(see.get("hands_high", false)):
			k = 0.5 if high else 2.5
		w.append(k)
	return attacks[rng.rand_weighted(w)]


# --- Атака --------------------------------------------------------------------------

func _start(a: SparAttack, prep: float) -> void:
	attack = a
	_plan = null
	_ct = a.start
	_shift = _drift(a.start)
	_hold = prep / maxf(tempo, 0.1)
	_from = pose
	_blend = 0.0
	feinted = false
	_enter(St.WINDUP)


func _drift(t: float) -> Vector3:
	var o := attack.tech.sample(t, m).root.origin
	return Vector3(o.x, 0.0, o.z)


func _advance_clip(t: float) -> void:
	_ct = t
	var p := attack.tech.sample(t, m)
	var d := Vector3(p.root.origin.x, 0.0, p.root.origin.z)
	_unshift(p, d)
	pos += place().basis * (d - _shift)
	_shift = d
	pose = mix(_from, p, smoothstep(0.0, 1.0, _blend))


func _tick_windup(dt: float, see: Dictionary) -> void:
	_face(dt, see["dir"], 0.7)
	_blend = minf(_blend + dt / maxf(_hold * 0.6, 0.05), 1.0)
	_advance_clip(lerpf(attack.start, attack.from, smoothstep(0.0, 1.0, clock / _hold)))
	if clock < _hold:
		return
	if rng.randf() < float(level["feint"]):
		feinted = true
		_plan = null
		var other := attacks[rng.randi() % attacks.size()]
		if other != attack and rng.randf() < 0.65:
			_start(other, maxf(float(level["prep"]) * 0.7, COMBO_PREP))
		else:
			_go_guard(0.3)
		log_states.append("FEINT")
		return
	var off := 0.075 * m.scale() - HIT_DEPTH
	if attack.id == "kote":
		off = 0.21 * m.scale()        # запястье ближе корпуса
	elif attack.id == "do":
		off = 0.03 * m.scale()
	# если стоим близко — шаг короче, вплоть до удара с отходом
	var step := _shift.z - _drift(attack.to).z
	var lunge := clampf(float(see["dist"]) - off - _remaining(), -step - 0.45, MAX_LUNGE)
	_lunge = -place().basis.z * lunge
	_blend = 1.0
	_enter(St.STRIKE)


## Сколько осталось дотянуться: досягаемость минус уже пройденный шаг.
func _remaining() -> float:
	return attack.reach + _shift.z


func _tick_strike(dt: float) -> void:
	var span := attack.to - attack.from
	var t := minf(_ct + dt * speed(), attack.to)
	pos += _lunge * ((t - _ct) / span)
	_advance_clip(t)
	if t < attack.to - 1e-4:
		return
	if rng.randf() < float(level["combo"]):
		_start(attacks[rng.randi() % attacks.size()], maxf(float(level["prep"]) * 0.6, COMBO_PREP))
		log_states.append("COMBO")
		return
	_blend_to(pose, 0.05)
	_enter(St.RECOVER)


## Удар сейчас опасен.
func is_striking() -> bool:
	return state == St.STRIKE


# --- Защита --------------------------------------------------------------------------

func _watch(dt: float, see: Dictionary) -> void:
	if not bool(see.get("threat", false)):
		_seen = 0.0
		_ignored = false
		return
	_seen += dt
	if _ignored or not can_defend or not state in [St.GUARD, St.WINDUP]:
		return
	if state == St.WINDUP and clock > _hold * 0.5:
		return                        # уже вложился в удар
	if _seen < float(level["reaction"]) * (1.0 if tempo >= 0.99 else 1.0 / maxf(tempo, 0.3)):
		return
	if rng.randf() > float(level["defence"]):
		_ignored = true
		return
	_defend(str(see.get("line", "high")), float(see["dist"]))


func _defend(line: String, dist: float) -> void:
	last_defence = line
	_evade = dist > 1.35 and rng.randf() < 0.35
	_blend_to(_parry_pose(line), lerpf(0.30, 0.13, float(level["speed"])))
	_hold = 0.5
	_enter(St.PARRY)


## Клинок или древко поперёк линии удара.
func _parry_pose(line: String) -> Technique.Pose:
	if weapon_kind == "glaive":
		var tid: String = {"high": "g_parry_roof", "left": "g_parry_left", "right": "g_parry_right", "low": "g_parry_low"}[line]
		var t := TechniqueLibrary.shared().get_technique(tid)
		return strip(t, float(t.strikes()[0]["to"]))
	return strip(_katana_guard(line), 0.0)


static var _guards := {}


static func _katana_guard(line: String) -> Technique:
	if not _guards.has(line):
		var d: Dictionary = {
			"high": {"hand": [0.085, 0.165, -0.205], "aim": [-62, 6], "edge": [0, 0.7, -1]},
			"left": {"hand": [-0.095, -0.085, -0.245], "aim": [-10, 66], "edge": [-1, 0, -0.3]},
			"right": {"hand": [0.095, -0.085, -0.245], "aim": [10, 66], "edge": [1, 0, -0.3]},
			"low": {"hand": [0.02, -0.14, -0.260], "aim": [14, -52], "edge": [0.2, 0, -1]},
		}[line]
		var a := d.duplicate()
		a["t"] = 0
		var b := d.duplicate()
		b["t"] = 1
		_guards[line] = Technique.from_dict({"id": "spar_" + line, "weapon": "katana", "keyframes": [a, b]})
	return _guards[line]


func _tick_parry(dt: float, see: Dictionary) -> void:
	_face(dt, see["dir"])
	if _evade and clock < 0.35:
		_move(-(see["dir"] as Vector3) * 1.7 * speed(), dt)
	if bool(see.get("threat", false)):
		_hold = maxf(_hold, clock + 0.2)
	if clock < _hold:
		return
	if can_attack and rng.randf() < float(level["counter"]):
		_go_guard(0.2)
		_plan = _choose(see)
		_idle = 0.0
	else:
		_go_guard(0.35)


# --- События от судьи -------------------------------------------------------------------

## Удар отбит: kind — block, deflect или beat.
func on_parried(kind: String, side: float) -> void:
	if not state in [St.STRIKE, St.WINDUP]:
		return
	_stagger({"block": 0.45, "deflect": 0.75, "beat": 0.95}[kind], 0.55 if kind == "block" else 0.95, side)


## Оружие зацепили крюком и рванули: открыт дольше всего.
func on_hooked(side: float) -> void:
	if state != St.DOWN:
		_stagger(1.1, 1.05, side)


func _stagger(hold: float, angle: float, side: float) -> void:
	_hold = hold * lerpf(1.3, 0.8, float(level["speed"])) / maxf(tempo, 0.3)
	# оружие уведено: остриё в сторону, угрозы нет
	var a := attack if attack else attacks[0]
	var open := strip(a.tech, a.to)
	var turn := Basis(Vector3.UP, angle * (-1.0 if side > 0.0 else 1.0))
	var pivot := (open.hands[HandState.RIGHT] as Transform3D).origin
	open.weapon = Transform3D(turn * open.weapon.basis, pivot + turn * (open.weapon.origin - pivot))
	for s in open.grips:
		open.hands[s] = Transform3D(open.weapon.basis, open.weapon * WeaponSpec.point_at(float(open.grips[s])))
	_blend_to(open, 0.18)
	_enter(St.STAGGER)


func on_hit() -> void:
	_blend_to(_guard, 0.6)
	_enter(St.DOWN)


func resume() -> void:
	_go_guard(0.3)


# --- Ноги ----------------------------------------------------------------------------------

## Стопы стоят на полу и переставляются по одной; в ударе идут за телом.
func _walk_feet(dt: float) -> void:
	var pl := place()
	var want: Array[Vector3] = [pl * (pose.feet[0] as Vector3), pl * (pose.feet[1] as Vector3)]
	if _feet.is_empty():
		_feet = want.duplicate()
	for i in range(2):
		if state == St.STRIKE:
			_step[i] = 1.0
			_feet[i] = _feet[i].move_toward(want[i], 5.0 * dt)
			continue
		if _step[i] < 1.0:
			_step[i] = minf(_step[i] + dt / 0.2, 1.0)
			_foot_to[i] = want[i]
			_feet[i] = _foot_from[i].lerp(_foot_to[i], smoothstep(0.0, 1.0, _step[i]))
			_feet[i].y = 0.04 * sin(PI * _step[i])
		elif _feet[i].distance_to(want[i]) > 0.17 and _step[1 - i] >= 0.6:
			_foot_from[i] = _feet[i]
			_step[i] = 0.0
	var inv := pl.affine_inverse()
	var p := mix(pose, pose, 0.999)
	p.on_weapon = pose.on_weapon
	p.feet = [inv * _feet[0], inv * _feet[1]]
	pose = p


# --- Зрение --------------------------------------------------------------------------------

## Что противник видит: weapon, vel — оружие ученика и скорость рабочей части,
## head — его глаза, shoulders — центр плеч.
func perceive(weapon: Transform3D, vel: Vector3, s: WeaponSpec, head: Transform3D) -> Dictionary:
	var body := m.body_frame(head)
	var to := body.origin - (pos + Vector3.UP * body.origin.y)
	to.y = 0.0
	var dist := to.length()
	var dir := to / dist if dist > 0.05 else -place().basis.z
	var mono := weapon * s.edge_point((s.edge_u0 + s.edge_u1) * 0.5)
	var inv := place().affine_inverse()
	var local := inv * mono
	var v := inv.basis * vel
	var ahead := Vector2(local.x, local.z).length()
	var axis := -weapon.basis.z.normalized()
	# удар: рабочая часть быстро идёт ко мне или вниз передо мной
	var closing := v.z > 0.8 * tempo or v.y < -1.5 * tempo or absf(v.x) > 2.2 * tempo
	var lead := BladeMath.edge_lead(vel, -weapon.basis.y, axis) > 0.15 or vel.dot(axis) > 0.7 * vel.length()
	var threat := vel.length() > 2.4 * tempo and closing and lead and ahead < 1.5 and dist < s.tip_u + 1.7
	var sh := m.shoulder_height()
	var line := "high"
	if local.y < sh * 0.55:
		line = "low"
	elif absf(v.x) > absf(v.y) * 1.1 or local.y < sh - 0.12:
		# бок, куда придёт удар
		line = "right" if local.x - v.x * 0.02 > 0.0 else "left"
	return {
		"dist": dist, "dir": dir, "threat": threat, "line": line,
		"hands_high": weapon.origin.y > sh + 0.05, "tip_low": (weapon * s.tip_point()).y < sh - 0.35,
		"reach": m.height * 0.28 + (s.edge_u1 + 0.05 if s.kind == "katana" else 1.05),
	}

class_name Saya
extends RefCounted
## Ножны на бедре. Пока клинок внутри, меч движется только вдоль ножен; сами
## ножны поворачиваются за рукой и сдвигаются за левой кистью. Без сцены.
##
## Рама ножен — это поза полностью вложенного меча: −Z — внутрь ножен,
## −Y — лезвие (в покое вверх). out — сколько клинка снаружи, м.

signal drawn(info: Dictionary)      # {speed, scrape, roll}
signal entered(info: Dictionary)    # {angle}
signal closed(info: Dictionary)     # {speed, scrape, angle}

enum St { IN, OUT }

const LENGTH := 0.69             # м, клинок в ножнах
const MOUTH := Vector3(-0.055, -0.245, -0.085)   # место цубы от центра плеч, доли роста
const AIM := Vector2(20.0, -18.0)                # куда смотрят ножны: назад-влево и вниз, градусы
const PIVOT := 0.22              # м от устья: здесь ножны держит пояс
const MAX_SWING := 72.0          # градусы, насколько ножны отходят от покоя
const AUTO_BIKI := 0.09          # м, саябики сам собой, если левая рука не держит ножны
const HOLD_REACH := 0.45         # м, насколько левая рука может увести ножны
const GRAB_DIST := 0.16          # м, как близко к устью взяться левой рукой
const ENTER_NEAR := 0.11         # м от острия до устья
const ENTER_ANGLE := 86.0        # градусы между мечом и ножнами в покое
const ENTER_SPEED := 1.6         # м/с: быстрый взмах мимо устья — не ното
const ALIGN_NEAR := 0.30         # м от острия до устья: ножны поворачиваются навстречу
const SLACK := 0.02              # м, меч считается вынутым чуть раньше острия
const REGRAB := 0.16             # м, запас, чтобы вложенное остриё не выскочило сразу
const MEET := 0.12               # м, насколько ножны сами двигаются к острию
const FREE_OUT := 0.55           # м: дальше клинок уже можно вырвать вбок
const FREE_TILT := 32.0          # градусы
const SCRAPE := 28.0             # градусы: дальше меч скребёт ножны
const CLOSED := 0.012            # м
const BLEND := 0.10              # с, переход между «в ножнах» и «в руке»
const HOLD_AT := Vector3(-0.012, -0.014, 0.012)  # левый кулак от устья, доли роста
const HOLD_BLEND := 0.12         # с, ножны приходят в руку
const YAW_DEAD := 0.35           # рад: взгляд в сторону бедро не поворачивает
const YAW_SPEED := 6.0

var m := BodyMetrics.new()
var left_handed := false
var state := St.IN
var out := 0.0
var rest := Transform3D()        # ножны в покое
var frame := Transform3D()       # ножны сейчас
var held := false                # левая рука держит ножны
var height_fix := 0.0            # поправка высоты пояса, м (настройка)
var side_fix := 0.0
var miss := ""                   # почему остриё не входит

var _hold_k := 0.0               # 0 — ножны на поясе, 1 — устье в левой руке
var _hold_pos := Vector3.ZERO    # устье в осях бедра
var _yaw := 0.0
var _has_yaw := false
var _pose := Transform3D()       # где меч показан сейчас
var _gap := Transform3D()        # отставание меча от новой опоры при переходе
var _fade := 0.0
var _tip := Vector3.INF           # остриё в прошлом кадре
var _clear := false              # остриё отошло от устья, можно вкладывать
var _speed := 0.0
var _scrape := 0.0
var _entry := 0.0
var _was_closed := true
var _roll := 0.0
var _entered := false            # меч вошёл и ещё не продвинулся вглубь
var _entry_at := 0.0             # м от рукояти до устья в этот миг
var _frame_gap := Transform3D()  # ножны плавно переходят к новой опоре

static var _spec: WeaponSpec


func setup(metrics: BodyMetrics, left := false) -> void:
	m = metrics
	left_handed = left
	_has_yaw = false
	insert()


## Меч сразу в ножнах.
func insert() -> void:
	state = St.IN
	out = 0.0
	_fade = 0.0
	_frame_gap = Transform3D.IDENTITY
	_clear = false
	_entered = false
	_was_closed = true
	_scrape = 0.0
	_roll = 0.0


## Ножны в покое в осях тела (центр плеч, −Z вперёд).
static func rest_local(metrics: BodyMetrics, left := false, up := 0.0, aside := 0.0) -> Transform3D:
	var k := -1.0 if left else 1.0
	var p := MOUTH * metrics.height + Vector3(-aside, up, 0.0)
	p.x *= k
	return Transform3D(Technique._frame(Technique.aim_dir(180.0 + AIM.x * k, AIM.y), Vector3.UP), p)


## Поза меча, вытянутого из ножен f на o метров: клинок изогнут, поэтому он
## идёт по дуге — у устья всегда точка клинка u = o.
static func pulled(f: Transform3D, o: float) -> Transform3D:
	return f * _arc(o)


static func _arc(o: float) -> Transform3D:
	if _spec == null:
		_spec = WeaponSpec.make("katana")
	var a := _spec.blade_center(maxf(o - 0.01, 0.0))
	var b := _spec.blade_center(o + 0.01)
	var r := Basis(Vector3.RIGHT, -atan2(b.y - a.y, a.z - b.z))
	return Transform3D(r, r * -_spec.blade_center(o))


## Обратное: где ножны, если меч стоит в pose и вытянут на o.
static func frame_for(pose: Transform3D, o: float) -> Transform3D:
	return pose * _arc(o).affine_inverse()


## Ножны в эталоне в момент t: пока клинок внутри — по мечу, дальше — у
## левой руки или на поясе. Для показа; осей две: пол и направление формы.
static func pose_in_form(form: IaiForm, t: float, metrics: BodyMetrics) -> Transform3D:
	var p := form.me.sample(t, metrics)
	var side := HandState.RIGHT if form.is_mirrored else HandState.LEFT
	var home := Transform3D(p.facing, p.root.origin) * rest_local(metrics, form.is_mirrored)
	if not p.on_weapon[side]:
		var at := HOLD_AT * metrics.height
		if form.is_mirrored:
			at.x = -at.x
		var mouth := (p.hands[side] as Transform3D).origin - p.facing * at
		# рука по дороге к рукояти или обратно ножен не держит
		home.origin = home.origin.lerp(mouth, smoothstep(0.35, 0.12, mouth.distance_to(home.origin)))
	var o := (p.weapon.origin - home.origin).dot(p.weapon.basis.z)
	var inside := frame_for(p.weapon, clampf(o, 0.0, LENGTH))
	var gap := maxf(form.time_out() - t, 0.0) if t < form.time_out() else maxf(t - form.time_in(), 0.0)
	if form.sheathed_at(t):
		return home.interpolate_with(inside, smoothstep(0.0, 0.12, gap))
	return home


## Каждый кадр, до solve(). body — корпус по голове (центр плеч), hold —
## точка левой кисти или null.
func update(body: Transform3D, hold: Variant, dt: float) -> void:
	var want := atan2(body.basis.z.x, body.basis.z.z)
	if not _has_yaw:
		_yaw = want
		_has_yaw = true
	var off := wrapf(want - _yaw, -PI, PI)
	if absf(off) > YAW_DEAD + 0.01:
		_yaw = rotate_toward(_yaw, want - signf(off) * YAW_DEAD, YAW_SPEED * dt)
	elif not held:
		_yaw = rotate_toward(_yaw, want, 0.8 * dt)
	var hip := Transform3D(Basis(Vector3.UP, _yaw), body.origin)
	rest = hip * rest_local(m, left_handed, height_fix, side_fix)
	held = hold != null
	if held:
		var at := HOLD_AT * m.height
		if left_handed:
			at.x = -at.x
		var local: Vector3 = hip.affine_inverse() * (hold as Vector3) - at
		var home := hip.affine_inverse() * rest.origin
		_hold_pos = home + (local - home).limit_length(HOLD_REACH)
	_hold_k = move_toward(_hold_k, 1.0 if held else 0.0, dt / HOLD_BLEND)
	rest.origin = rest.origin.lerp(hip * _hold_pos, smoothstep(0.0, 1.0, _hold_k))


## На сколько надо вытянуть меч: у невысокого человека рука короче.
func full_length() -> float:
	return minf(LENGTH - SLACK, m.height * 0.385)


## Можно ли взяться левой рукой за ножны.
func can_hold(p: Vector3) -> bool:
	return p.distance_to(frame.origin + frame.basis * Vector3(0, 0, -0.03)) < GRAB_DIST


## target — куда меч ведут руки. Возвращает, где меч на самом деле.
func solve(target: Transform3D, dt: float) -> Transform3D:
	var was := state
	var held_at := frame
	if state == St.IN:
		_follow(target, dt)
	else:
		_meet(target, dt)
		_try_enter(target, dt)
	if state != was and state == St.IN:
		_follow(target, dt)
		_frame_gap = frame.affine_inverse() * held_at
	_fade = 1.0 if state != was else move_toward(_fade, 0.0, dt / BLEND)
	if state == St.IN and _fade > 0.0:
		frame = frame * Transform3D.IDENTITY.interpolate_with(_frame_gap, smoothstep(0.0, 1.0, _fade))
	var base := pulled(frame, out) if state == St.IN else target
	if state != was:
		_gap = base.affine_inverse() * _pose
	_pose = base * Transform3D.IDENTITY.interpolate_with(_gap, smoothstep(0.0, 1.0, _fade)) if _fade > 0.0 else base
	return _pose


## Меч никто не держит: ножны висят на поясе вместе с ним.
func idle(dt: float) -> Transform3D:
	_relax(dt)
	_fade = 0.0
	_pose = pulled(frame, out)
	return _pose


func _relax(dt: float) -> void:
	var k := 1.0 - exp(-dt / 0.08)
	frame = Transform3D(frame.basis.orthonormalized().slerp(rest.basis, k), rest.origin)


## Куда смотрят ножны. На поясе они поворачиваются за рукоятью вокруг пояса;
## если устье в левой руке — клинок лежит на прямой между руками.
func _axis_to(target: Transform3D) -> Vector3:
	var z0 := rest.basis.z
	var from_belt := target.origin - (rest.origin - z0 * PIVOT)
	var axis := from_belt.normalized() if from_belt.length() > 0.05 else z0
	# у самого устья направление руки ничего не значит: рука ещё на ножнах
	var limit := deg_to_rad(MAX_SWING) * lerpf(maxf(smoothstep(0.0, 0.12, from_belt.length() - PIVOT), 0.35), 1.0, _hold_k)
	if _hold_k > 0.0:
		var from_hand := target.origin - rest.origin
		var two := target.basis.z.normalized().lerp(from_hand.normalized(), smoothstep(0.05, 0.30, from_hand.length()))
		axis = axis.lerp(two, _hold_k)
		axis = axis.normalized() if axis.length() > 0.1 else z0
	var swing := z0.angle_to(axis)
	return axis if swing <= limit else z0.slerp(axis, limit / swing).normalized()


## Устье при таком повороте: пояс держит ножны за середину, рука — за устье.
func _mouth(axis: Vector3) -> Vector3:
	return rest.origin + (axis - rest.basis.z) * PIVOT * (1.0 - _hold_k)


## Меч снаружи: ножны в покое, но у самого острия поворачиваются ему навстречу.
func _meet(target: Transform3D, dt: float) -> void:
	var near := 0.0
	var tip := target * _spec.blade_center(LENGTH)
	if _clear:
		near = smoothstep(ALIGN_NEAR, ENTER_NEAR, tip.distance_to(rest.origin))
	if near <= 0.0:
		_relax(dt)
		return
	var z0 := rest.basis.z
	var swing := z0.angle_to(target.basis.z)
	var axis := z0.slerp(target.basis.z.normalized(), near * minf(1.0, deg_to_rad(MAX_SWING) / maxf(swing, 0.01))).normalized()
	_roll = _wanted_roll(target, axis) * near
	var up := Vector3.UP.slide(axis).normalized().rotated(axis, _roll)
	var goal := Technique._frame(-axis, up)
	frame = Transform3D(frame.basis.orthonormalized().slerp(goal, 1.0 - exp(-dt / 0.05)),
		rest.origin + (tip - rest.origin).limit_length(MEET) * near * (1.0 - _hold_k))


func _follow(target: Transform3D, dt: float) -> void:
	var axis := _axis_to(target)
	var mouth := _mouth(axis)
	var o := (target.origin - mouth).dot(axis)
	if not held:
		var back := AUTO_BIKI * smoothstep(0.35, 0.95, o / LENGTH)
		mouth -= axis * back
		o += back
	_roll = lerpf(_roll, _wanted_roll(target, axis) * smoothstep(0.0, 0.10, maxf(o, 0.0)), 1.0 - exp(-dt / 0.04))
	var up := Vector3.UP.slide(axis).normalized().rotated(axis, _roll)
	frame = Transform3D(Technique._frame(-axis, up), mouth)
	var before := out
	out = clampf(o, 0.0, LENGTH)
	_speed = lerpf(_speed, (out - before) / maxf(dt, 1e-4), 0.4)
	var tilt := rad_to_deg(target.basis.z.angle_to(axis))
	if out > 0.25:
		_scrape = maxf(_scrape, tilt)
	if out > CLOSED * 3.0:
		_was_closed = false
	if out < LENGTH * 0.5:
		_entered = false
	# рука ушла дальше длины клинка — в ножнах его уже нет; последнюю часть
	# можно вырвать и вбок, это слышно и видно в оценке
	var gone := target.origin.distance_to(mouth) >= (maxf(_entry_at, LENGTH) + REGRAB if _entered else full_length())
	if gone or (out > FREE_OUT and tilt > FREE_TILT and not _entered):
		state = St.OUT
		_tip = Vector3.INF
		_clear = false
		miss = ""
		drawn.emit({"speed": _speed, "scrape": _scrape, "roll": rad_to_deg(_roll) * (-1.0 if left_handed else 1.0)})
	elif out < CLOSED and not _was_closed:
		_was_closed = true
		closed.emit({"speed": absf(_speed), "scrape": _scrape, "angle": _entry})
		_scrape = 0.0


## Куда рука повернула лезвие: от «вверх» влево и вниз, как поворачивают ножны.
func _wanted_roll(target: Transform3D, axis: Vector3) -> float:
	var e := (-target.basis.y).slide(axis)
	if e.length() < 0.2:
		return _roll
	var a := Vector3.UP.slide(axis).signed_angle_to(e, axis) * (-1.0 if left_handed else 1.0)
	# у правши влево — отрицательный поворот вокруг оси рукояти
	if a < 0.0:
		a += TAU
	# теперь 0..360 «вправо»; влево считаем до 190°
	a = a if a < deg_to_rad(80.0) else a - TAU
	return clampf(a, deg_to_rad(-190.0), deg_to_rad(30.0)) * (-1.0 if left_handed else 1.0)


func _try_enter(target: Transform3D, dt: float) -> void:
	var tip := target * _spec.blade_center(LENGTH)
	var d := tip.distance_to(rest.origin)
	var pace := tip.distance_to(_tip) / maxf(dt, 1e-4) if _tip.is_finite() else INF
	_tip = tip
	if d > ALIGN_NEAR:
		_clear = true
		miss = ""
	if not _clear or d > ENTER_NEAR or pace > ENTER_SPEED:
		return
	var angle := rad_to_deg(target.basis.z.angle_to(rest.basis.z))
	if angle > ENTER_ANGLE:
		miss = "Поверните рукоять вправо-вперёд" if not left_handed else "Поверните рукоять влево-вперёд"
		return
	state = St.IN
	out = LENGTH - 0.005
	_entered = true
	_entry_at = target.origin.distance_to(rest.origin)
	_entry = angle
	_scrape = 0.0
	_speed = 0.0
	_was_closed = false
	miss = ""
	entered.emit({"angle": angle})

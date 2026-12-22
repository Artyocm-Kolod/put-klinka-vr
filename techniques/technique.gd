class_name Technique
extends RefCounted
## Техника: данные из JSON и движение по ключевым кадрам.
##
## Оси «начального кадра»: точка на полу под плечами в исходной стойке,
## -Z — к противнику, +X — вправо, +Y — вверх. Длины в файлах — доли роста.
##
## Ключевой кадр:
##   t      — время, с;
##   hand   — точка хвата у цубы (для глефы — передней руки) от центра плеч;
##   at     — какое место оружия описывает hand, метры по оси (по умолчанию
##            у цубы; у глефы меняется, когда рука скользит по древку);
##   aim    — [азимут, подъём] клинка в градусах: 0 — к противнику, + — вправо,
##            180 — назад; подъём от горизонта;
##            Подъём больше 90 — клинок закинут назад через голову;
##   roll   — наклон плоскости удара, градусы вправо: 0 — вертикальный рез,
##            40 — кэса справа сверху, 90 — горизонтальный справа налево,
##            180 — снизу вверх. Лезвие и клинок лежат в этой плоскости, поэтому
##            между кадрами с одинаковым roll хасудзи чистый сам собой;
##   edge   — если лезвие не в плоскости удара: вектор, куда оно смотрит;
##   flow   — "smooth" (плавно), "stop" (резкая остановка удара),
##            "rest" (покой или разворот движения);
##   body   — {x, z, turn, twist, drop}: сдвиг, поворот лицом, доворот плеч
##            (градусы, + вправо), приседание;
##   feet   — {right:[x,z,разворот], left:[...]}, step — "slide"/"stamp";
##   grip   — {right:u, left:u} место хвата на оружии в метрах, null — рука снята;
##   off    — {left:[x,y,z]} где свободная рука;
##   phase, note — название фазы и пояснение для пошагового показа.
## Чего нет в кадре (body, feet, grip, off), берётся из предыдущего.

const DEFAULT_GRIP := {"right": -0.055, "left": -0.215}
const DEFAULT_FEET := {"right": [0.05, -0.075, 0.0], "left": [-0.05, 0.075, 0.0]}
const DEFAULT_OFF := {"right": [0.13, -0.27, -0.03], "left": [-0.13, -0.27, -0.03]}
const HAND_U := -0.055           # точка hand на оси катаны
## Глефа: впереди левая рука и левая нога, корпус вполоборота вправо.
const GLAIVE_GRIP := {"left": -0.50, "right": -1.13}
const GLAIVE_FEET := {"left": [-0.05, -0.12, 0.0], "right": [0.07, 0.13, 55.0]}
const GLAIVE_HAND_U := -0.50
const STOP_GAIN := 1.45          # во сколько раз скорость у «stop» выше средней

var id := ""
var data: Dictionary = {}
var weapon := "katana"
var category := ""
var side := "center"
var is_mirrored := false         # перевёрнута для левши

class KeyPose:
	var t := 0.0
	var phase := ""
	var note := ""
	var flow := "smooth"
	var hand := Vector3.ZERO
	var at := HAND_U
	var dir := Vector3.FORWARD
	var q := Quaternion()
	var body := {"x": 0.0, "z": 0.0, "turn": 0.0, "twist": 0.0, "drop": 0.0}
	var feet := {}
	var stamp := false
	var via := false             # промежуточный кадр: показ по шагам его пропускает
	var grip := {}
	var off := {}
	# касательные: приход и уход
	var hv_in := Vector3.ZERO
	var hv_out := Vector3.ZERO
	var w_in := Vector3.ZERO
	var w_out := Vector3.ZERO

## Поза в момент времени, метры, начальный кадр.
class Pose:
	var phase := ""
	var root := Transform3D()    # центр плеч: положение и разворот плеч
	var facing := Basis()        # куда обращено лицо
	var weapon := Transform3D()
	var hands := {}              # side -> Transform3D (поза хвата) — обе руки
	var on_weapon := {}          # side -> bool
	var grips := {}              # side -> u
	var feet := []               # [левая, правая] — точки на полу
	var foot_yaw := [0.0, 0.0]

var keys: Array[KeyPose] = []


## Голова по позе: смотрит вперёд, на противника.
static func head_of(p: Pose, m: BodyMetrics) -> Transform3D:
	return m.head_from_shoulders(p.root.origin, p.facing)


static func from_dict(d: Dictionary) -> Technique:
	var t := Technique.new()
	t.data = d
	t.id = str(d.get("id", ""))
	t.weapon = str(d.get("weapon", "katana"))
	t.category = str(d.get("category", ""))
	t.side = str(d.get("side", "center"))
	for kd in d.get("keyframes", []):
		t.keys.append(_parse_key(kd, t.keys.back() if not t.keys.is_empty() else null, t.weapon))
	t._build()
	return t


static func _v3(a: Variant) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## Азимут/подъём в градусах -> направление.
static func aim_dir(az_deg: float, el_deg: float) -> Vector3:
	var az := deg_to_rad(az_deg)
	var el := deg_to_rad(el_deg)
	return Vector3(cos(el) * sin(az), sin(el), -cos(el) * cos(az))


## Хват, стопы и точка hand, если в первом кадре их нет.
static func defaults_for(weapon_name: String) -> Dictionary:
	if weapon_name == "glaive":
		return {"grip": GLAIVE_GRIP, "feet": GLAIVE_FEET, "off": DEFAULT_OFF, "at": GLAIVE_HAND_U}
	return {"grip": DEFAULT_GRIP, "feet": DEFAULT_FEET, "off": DEFAULT_OFF, "at": HAND_U}


static func _parse_key(kd: Dictionary, prev: KeyPose, weapon_name := "katana") -> KeyPose:
	var k := KeyPose.new()
	k.t = float(kd["t"])
	k.phase = str(kd.get("phase", prev.phase if prev else ""))
	k.note = str(kd.get("note", ""))
	k.flow = str(kd.get("flow", "smooth"))
	k.hand = _v3(kd["hand"])
	k.dir = aim_dir(float(kd["aim"][0]), float(kd["aim"][1]))
	var tilt := Basis(Vector3.FORWARD, deg_to_rad(float(kd.get("roll", 0.0))))
	if kd.get("edge") is Array:
		k.dir = tilt * k.dir
		k.q = _frame(k.dir, _v3(kd["edge"])).get_rotation_quaternion()
	else:
		k.q = (tilt * _frame(k.dir, k.dir.cross(Vector3.RIGHT))).get_rotation_quaternion()
		k.dir = tilt * k.dir
	if prev:
		k.body = prev.body.duplicate()
		k.feet = prev.feet.duplicate(true)
		k.grip = prev.grip.duplicate()
		k.off = prev.off.duplicate(true)
		k.at = prev.at
	else:
		var std := defaults_for(weapon_name)
		k.feet = (std["feet"] as Dictionary).duplicate(true)
		k.grip = (std["grip"] as Dictionary).duplicate()
		k.off = (std["off"] as Dictionary).duplicate(true)
		k.at = float(std["at"])
	for f in [["body", k.body], ["feet", k.feet], ["grip", k.grip], ["off", k.off]]:
		var src: Dictionary = kd.get(f[0], {})
		for key in src:
			f[1][key] = src[key]
	k.at = float(kd.get("at", k.at))
	k.via = bool(kd.get("via", false))
	k.stamp = str(kd.get("step", "slide")) == "stamp"
	return k


# --- Построение ----------------------------------------------------------------

func _build() -> void:
	if keys.is_empty():
		return
	_tangents()


static func _frame(dir: Vector3, edge: Vector3) -> Basis:
	var z := -dir.normalized()
	var e := edge.slide(z)
	if e.length() < 1e-3:
		e = Vector3.DOWN.slide(z)
	var y := -e.normalized()
	var x := y.cross(z).normalized()
	return Basis(x, z.cross(x).normalized(), z)


## Поворот от a к b вектором в осях a (кратчайший путь).
static func _log_rot(a: Quaternion, b: Quaternion) -> Vector3:
	var q := a.inverse() * b
	if q.w < 0.0:
		q = -q
	var s := Vector3(q.x, q.y, q.z)
	var l := s.length()
	if l < 1e-7:
		return Vector3.ZERO
	return s / l * 2.0 * atan2(l, q.w)


static func _exp_rot(v: Vector3) -> Quaternion:
	var a := v.length()
	return Quaternion(v / a, a) if a > 1e-7 else Quaternion()


func _tangents() -> void:
	var n := keys.size()
	for i in range(n):
		var k := keys[i]
		var hp := Vector3.ZERO
		var hn := Vector3.ZERO
		var wp := Vector3.ZERO
		var wn := Vector3.ZERO
		var dp := 0.0
		var dn := 0.0
		if i > 0:
			dp = k.t - keys[i - 1].t
			hp = (k.hand - keys[i - 1].hand) / dp
			wp = _log_rot(keys[i - 1].q, k.q) / dp
		if i < n - 1:
			dn = keys[i + 1].t - k.t
			hn = (keys[i + 1].hand - k.hand) / dn
			wn = _log_rot(k.q, keys[i + 1].q) / dn
		if i == 0 or i == n - 1 or k.flow == "rest":
			k.hv_in = Vector3.ZERO
			k.hv_out = Vector3.ZERO
			k.w_in = Vector3.ZERO
			k.w_out = Vector3.ZERO
		elif k.flow == "stop":
			k.hv_in = hp * STOP_GAIN
			k.w_in = wp * STOP_GAIN
			k.hv_out = Vector3.ZERO
			k.w_out = Vector3.ZERO
		else:
			k.hv_in = (hp * dn + hn * dp) / (dp + dn)
			k.w_in = (wp * dn + wn * dp) / (dp + dn)
			k.hv_out = k.hv_in
			k.w_out = k.w_in


# --- Вычисление -----------------------------------------------------------------

func duration() -> float:
	return keys.back().t if not keys.is_empty() else 0.0


func key_index_at(t: float) -> int:
	var i := 0
	while i < keys.size() - 1 and keys[i + 1].t <= t + 1e-4:
		i += 1
	return i


static func _hermite(a: Vector3, b: Vector3, va: Vector3, vb: Vector3, dt: float, s: float) -> Vector3:
	var s2 := s * s
	var s3 := s2 * s
	return a * (2.0 * s3 - 3.0 * s2 + 1.0) + va * dt * (s3 - 2.0 * s2 + s) + b * (3.0 * s2 - 2.0 * s3) + vb * dt * (s3 - s2)


## Монотонная касательная (PCHIP): без перелётов там, где тело стоит.
func _body_tangent(i: int, key: String) -> float:
	if i == 0 or i == keys.size() - 1:
		return 0.0
	var a := (float(keys[i].body[key]) - float(keys[i - 1].body[key])) / (keys[i].t - keys[i - 1].t)
	var b := (float(keys[i + 1].body[key]) - float(keys[i].body[key])) / (keys[i + 1].t - keys[i].t)
	return 0.0 if a * b <= 0.0 else 2.0 * a * b / (a + b)


## Сырые значения (доли роста, градусы) в момент t.
func _eval(t: float) -> Dictionary:
	var tt := clampf(t, keys[0].t, keys.back().t)
	var i := mini(key_index_at(tt), maxi(keys.size() - 2, 0))
	var a := keys[i]
	var b: KeyPose = keys[mini(i + 1, keys.size() - 1)]
	var dt := b.t - a.t
	if dt <= 1e-6:
		return {"hand": a.hand, "q": a.q, "at": a.at, "body": a.body, "a": a, "b": a, "s": 0.0}
	var s := clampf((tt - a.t) / dt, 0.0, 1.0)
	var body := {}
	for key in a.body:
		body[key] = _hermite(Vector3(float(a.body[key]), 0, 0), Vector3(float(b.body[key]), 0, 0),
			Vector3(_body_tangent(i, key), 0, 0), Vector3(_body_tangent(i + 1, key), 0, 0), dt, s).x
	var rot := _hermite(Vector3.ZERO, _log_rot(a.q, b.q), a.w_out, b.w_in, dt, s)
	return {
		"hand": _hermite(a.hand, b.hand, a.hv_out, b.hv_in, dt, s),
		"q": (a.q * _exp_rot(rot)).normalized(),
		"at": lerpf(a.at, b.at, smoothstep(0.0, 1.0, s)),
		"body": body, "a": a, "b": b, "s": s,
	}


## Поза для человека с данными метриками, метры, начальный кадр.
func sample(t: float, m: BodyMetrics) -> Pose:
	var r := _eval(t)
	var a: KeyPose = r["a"]
	var b: KeyPose = r["b"]
	var s: float = r["s"]
	var body: Dictionary = r["body"]
	var h := m.height
	var out := Pose.new()
	out.phase = a.phase if s < 0.999 else b.phase
	var center := Vector3(float(body["x"]) * h, m.shoulder_height() - float(body["drop"]) * h, float(body["z"]) * h)
	var facing := Basis(Vector3.UP, -deg_to_rad(float(body["turn"])))
	out.facing = facing
	out.root = Transform3D(facing * Basis(Vector3.UP, -deg_to_rad(float(body["twist"]))), center)
	var wb := facing * Basis(r["q"] as Quaternion)
	var grip_point := center + facing * scale_offset(r["hand"], m)
	out.weapon = Transform3D(wb, grip_point + wb.z * float(r["at"]))
	for sd in [HandState.LEFT, HandState.RIGHT]:
		var name := "left" if sd == HandState.LEFT else "right"
		var ga: Variant = a.grip.get(name)
		var gb: Variant = b.grip.get(name)
		var pa := _hand_place(ga, a, name, out.weapon, center, facing, m)
		var pb := _hand_place(gb, b, name, out.weapon, center, facing, m)
		var k := smoothstep(0.0, 1.0, s)
		out.hands[sd] = pa.interpolate_with(pb, k)
		out.on_weapon[sd] = ga != null and gb != null
		if ga != null and gb != null:
			out.grips[sd] = lerpf(float(ga), float(gb), k)
		var fa: Array = a.feet[name]
		var fb: Array = b.feet[name]
		var moved := Vector2(float(fb[0]) - float(fa[0]), float(fb[1]) - float(fa[1])).length()
		var lift := sin(PI * s) * (0.035 if b.stamp else 0.006) * h if moved > 0.01 else 0.0
		out.feet.append(Vector3(lerpf(float(fa[0]), float(fb[0]), k) * h, lift, lerpf(float(fa[1]), float(fb[1]), k) * h))
		out.foot_yaw[sd] = lerpf(float(fa[2]), float(fb[2]), k)
	return out


func _hand_place(u: Variant, key: KeyPose, name: String, weapon_x: Transform3D, center: Vector3, facing: Basis, m: BodyMetrics) -> Transform3D:
	if u != null:
		return Transform3D(weapon_x.basis, weapon_x * WeaponSpec.point_at(float(u)))
	return Transform3D(facing, center + facing * scale_offset(_v3(key.off[name]), m))


## Масштаб под человека: рост — всё, длина рук — вынос вперёд и вверх.
static func scale_offset(v: Vector3, m: BodyMetrics) -> Vector3:
	var arm := m.get_arm_length() / maxf(m.height * 0.37, 0.1)
	var k := clampf(arm, 0.85, 1.15)
	return Vector3(v.x, v.y * (k if v.y > 0.0 else 1.0), v.z * (k if v.z < 0.0 else 1.0)) * m.height


# --- Описание --------------------------------------------------------------------

func title_ru() -> String:
	return str((data.get("name", {}) as Dictionary).get("ru", id))


func title_orig() -> String:
	return str((data.get("name", {}) as Dictionary).get("orig", ""))


func full_title() -> String:
	return ("%s %s" % [title_ru(), title_orig()]).strip_edges()


func strikes() -> Array:
	return data.get("strikes", [])


## "motion" — движение целиком, "hold" — стойка, "footwork" — шаги.
func practice_mode() -> String:
	return str(data.get("mode", "motion"))


# --- Зеркало ---------------------------------------------------------------------

static func _flip_vec(a: Variant) -> Variant:
	if a is Array:
		var c: Array = a.duplicate()
		c[0] = -float(c[0])
		return c
	return a


static func _swap_sides(d: Dictionary, conv: Callable) -> Dictionary:
	var out := {}
	for k in d:
		var nk := "left" if k == "right" else ("right" if k == "left" else str(k))
		out[nk] = conv.call(d[k])
	return out


## Отражение кадров. swap_hands — поменять руки местами (левша); без него
## отражается только удар: кэса слева вместо кэса справа, хват прежний.
static func flip_keyframes(frames: Array, swap_hands: bool, swap_feet: bool) -> Array:
	var out := []
	for f in frames:
		var k: Dictionary = (f as Dictionary).duplicate(true)
		k["hand"] = _flip_vec(k["hand"])
		k["aim"] = _flip_vec(k["aim"])
		if k.has("edge"):
			k["edge"] = _flip_vec(k["edge"])
		if k.has("roll"):
			k["roll"] = -float(k["roll"])
		if k.has("body"):
			for key in ["x", "turn", "twist"]:
				if k["body"].has(key):
					k["body"][key] = -float(k["body"][key])
		if swap_feet and k.has("feet"):
			k["feet"] = _swap_sides(k["feet"], func(a: Variant) -> Variant: return [-float(a[0]), a[1], -float(a[2])])
		if swap_hands:
			if k.has("grip"):
				k["grip"] = _swap_sides(k["grip"], func(a: Variant) -> Variant: return a)
			if k.has("off"):
				k["off"] = _swap_sides(k["off"], _flip_vec)
		out.append(k)
	return out


## Кадры опираются на значения по умолчанию для правши: перед отражением
## впишем их в первый кадр.
static func with_defaults(frames: Array, weapon_name: String) -> Array:
	var out := frames.duplicate(true)
	var first: Dictionary = out[0]
	var std := defaults_for(weapon_name)
	for f in ["grip", "feet", "off"]:
		var merged: Dictionary = (std[f] as Dictionary).duplicate(true)
		merged.merge(first.get(f, {}), true)
		first[f] = merged
	return out


## Версия для левши: всё наоборот, левая рука у цубы.
func mirrored() -> Technique:
	var d := data.duplicate(true)
	d["keyframes"] = flip_keyframes(with_defaults(d["keyframes"], weapon), true, true)
	d["side"] = {"left": "right", "right": "left"}.get(side, side)
	var out := Technique.from_dict(d)
	out.is_mirrored = not is_mirrored
	return out

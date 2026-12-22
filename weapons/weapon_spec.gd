class_name WeaponSpec
extends RefCounted
## Описание оружия: размеры, распределение массы, зоны хвата и поражения.
##
## Локальная система оружия:
##   -Z — ось клинка/древка к острию; координата вдоль оси u = -z (метры);
##   -Y — направление лезвия (ха), +Y — обух (мунэ);
##   ±X — плоскости клинка.
## Начало координат: у катаны — цуба, у глефы — основание клинка.

var id := ""
var kind := "katana"            # "katana" или "glaive"
var title := ""
var title_orig := ""
var material := "steel"         # "steel" или "wood" — звук и реакция
var sharp := true

var tip_u := 0.70               # острие
var butt_u := -0.27             # конец рукояти / пятка древка
var blade_u0 := 0.0             # клинок от
var blade_u1 := 0.70            # клинок до
var edge_u0 := 0.42             # рабочая часть лезвия (моноути) от
var edge_u1 := 0.68             # рабочая часть лезвия до
var handle_u0 := -0.27          # зона хвата от
var handle_u1 := -0.01          # зона хвата до
var guard_u := 0.0              # цуба (у глефы — нет)
var has_guard := true
var has_hook := false           # глефа с крюком/шипом на обухе
var hook_u := 0.0
var grip_slots: PackedFloat32Array = PackedFloat32Array()  # фиксированные места хвата (катана)
var free_grip := false          # хват в любой точке (глефа)
var front_u := -0.055           # обычное место передней и задней руки: по ним
var rear_u := -0.215            # сравнивается положение оружия с эталоном
var reach_k := 1.0              # поправка допусков: длинное древко усиливает ошибку
var grab_radius := 0.075        # насколько близко рука должна быть к оружию
var sori := 0.0                 # подъём острия над осью рукояти из-за изгиба клинка, м
var blade_width0 := 0.031       # ширина клинка у основания (от лезвия до обуха)
var blade_width1 := 0.022       # ширина у острия
var blade_thick0 := 0.0072
var blade_thick1 := 0.005

## Части для массы и столкновений: {u0, u1, mass, r (радиус/полутолщина), w (полуширина), shape}
var parts: Array[Dictionary] = []

var mass := 1.0
var com_u := 0.0
var inertia := Vector3.ONE      # главный момент инерции в осях (x, y, z) относительно ЦМ


func length() -> float:
	return tip_u - butt_u


func com_local() -> Vector3:
	return Vector3(0.0, 0.0, -com_u)


static func point_at(u: float) -> Vector3:
	return Vector3(0.0, 0.0, -u)


## Доля длины клинка 0..1 для координаты u.
func blade_t(u: float) -> float:
	return clampf((u - blade_u0) / maxf(blade_u1 - blade_u0, 0.01), 0.0, 1.0)


## Средняя линия клинка с учётом изгиба (сори): подъём к обуху (+Y) ~ t².
func blade_center(u: float) -> Vector3:
	var t := blade_t(u)
	return Vector3(0.0, sori * t * t, -u)


## Ширина клинка в точке u.
func blade_width(u: float) -> float:
	return lerpf(blade_width0, blade_width1, blade_t(u))


## Точка на лезвии (режущей кромке) в локальных координатах.
func edge_point(u: float) -> Vector3:
	return blade_center(u) + Vector3(0.0, -blade_width(u) * 0.55, 0.0)


## Направление лезвия в точке u (перпендикуляр к средней линии в плоскости YZ).
func edge_dir(u: float) -> Vector3:
	var t := blade_t(u)
	var l := maxf(blade_u1 - blade_u0, 0.01)
	var slope := 2.0 * sori * t / l       # dy/du
	var tangent := Vector3(0.0, slope, -1.0).normalized()
	return Vector3(0.0, -1.0, 0.0).slide(tangent).normalized()


## Точка острия.
func tip_point() -> Vector3:
	return blade_center(tip_u)


## Пересчёт массы, центра масс и моментов инерции по частям (модель отрезков).
func compute_mass_properties() -> void:
	var m_total := 0.0
	var moment := 0.0
	for p in parts:
		var m: float = p["mass"]
		m_total += m
		moment += m * (float(p["u0"]) + float(p["u1"])) * 0.5
	mass = maxf(m_total, 0.01)
	com_u = moment / mass
	var i_trans := 0.0
	var i_long := 0.0
	for p in parts:
		var m: float = p["mass"]
		var l := float(p["u1"]) - float(p["u0"])
		var c := (float(p["u0"]) + float(p["u1"])) * 0.5 - com_u
		var r: float = p.get("r", 0.01)
		var w: float = p.get("w", r)
		i_trans += m * (l * l / 12.0 + c * c) + m * (r * r + w * w) / 4.0
		i_long += m * (r * r + w * w) / 4.0
	inertia = Vector3(i_trans, i_trans, maxf(i_long, 1e-5))


## Ближайшая точка оси оружия к точке в локальных координатах:
## возвращает {u, dist} — координату вдоль оси (в пределах butt..tip) и расстояние до оси.
func closest_on_axis(local_point: Vector3) -> Dictionary:
	var u := clampf(-local_point.z, butt_u, tip_u)
	var on_axis := point_at(u)
	return {"u": u, "dist": local_point.distance_to(on_axis)}


## Радиус оружия в точке u (для проверки касания рукой).
func radius_at(u: float) -> float:
	for p in parts:
		if u >= float(p["u0"]) - 0.001 and u <= float(p["u1"]) + 0.001:
			return maxf(float(p.get("r", 0.015)), float(p.get("w", 0.015)))
	return 0.015


## Может ли рука в точке local_point (локальные координаты оружия) взять оружие.
func can_grab_at(local_point: Vector3) -> bool:
	var c := closest_on_axis(local_point)
	return float(c["dist"]) <= grab_radius + radius_at(float(c["u"]))


## Место хвата для руки: для глефы — фактическая точка касания, для катаны —
## ближайший свободный слот на рукояти.
func grip_u_for(touch_u: float, occupied: Array) -> float:
	if free_grip:
		return clampf(touch_u, butt_u + 0.02, tip_u - 0.02)
	var best := 0.0
	var best_d := INF
	for s in grip_slots:
		if occupied.has(s):
			continue
		var d := absf(s - touch_u)
		if d < best_d:
			best_d = d
			best = s
	if best_d == INF:
		return grip_slots[0] if grip_slots.size() > 0 else handle_u1
	return best


# --- Каталог оружия -----------------------------------------------------------

static func make(weapon_id: String) -> WeaponSpec:
	match weapon_id:
		"katana":
			return _katana("katana", "Катана", "刀", "steel", 1.0)
		"iaito":
			return _katana("iaito", "Иайто", "居合刀", "steel", 0.88)
		"bokken":
			return _bokken()
		"kodachi":
			return _kodachi()
		"glaive":
			return _glaive(false)
		"glaive_hook":
			return _glaive(true)
	push_warning("Неизвестное оружие %s, беру катану" % weapon_id)
	return _katana("katana", "Катана", "刀", "steel", 1.0)


static func _katana(wid: String, t: String, t_orig: String, mat: String, mass_k: float) -> WeaponSpec:
	var s := WeaponSpec.new()
	s.id = wid
	s.kind = "katana"
	s.title = t
	s.title_orig = t_orig
	s.material = mat
	s.sharp = wid == "katana"
	s.tip_u = 0.70
	s.butt_u = -0.275
	s.blade_u0 = 0.03
	s.blade_u1 = 0.70
	s.edge_u0 = 0.44          # моноути — примерно верхняя треть клинка
	s.edge_u1 = 0.66
	s.handle_u0 = -0.27
	s.handle_u1 = -0.015
	s.guard_u = 0.0
	s.has_guard = true
	s.grip_slots = PackedFloat32Array([-0.055, -0.215])
	s.sori = 0.045
	s.parts = [
		{"u0": 0.03, "u1": 0.36, "mass": 0.45 * mass_k, "r": 0.004, "w": 0.015, "shape": "blade"},
		{"u0": 0.36, "u1": 0.70, "mass": 0.25 * mass_k, "r": 0.0035, "w": 0.013, "shape": "blade"},
		{"u0": 0.0, "u1": 0.03, "mass": 0.05, "r": 0.008, "w": 0.016, "shape": "box"},     # хабаки
		{"u0": -0.006, "u1": 0.006, "mass": 0.13, "r": 0.038, "w": 0.038, "shape": "guard"}, # цуба
		{"u0": -0.275, "u1": -0.006, "mass": 0.30, "r": 0.016, "w": 0.013, "shape": "capsule"},
	]
	s.compute_mass_properties()
	return s


static func _bokken() -> WeaponSpec:
	var s := _katana("bokken", "Боккэн", "木刀", "wood", 1.0)
	s.sharp = false
	s.parts = [
		{"u0": 0.0, "u1": 0.36, "mass": 0.22, "r": 0.011, "w": 0.017, "shape": "blade"},
		{"u0": 0.36, "u1": 0.72, "mass": 0.16, "r": 0.010, "w": 0.015, "shape": "blade"},
		{"u0": -0.006, "u1": 0.006, "mass": 0.03, "r": 0.033, "w": 0.033, "shape": "guard"},
		{"u0": -0.285, "u1": -0.006, "mass": 0.19, "r": 0.016, "w": 0.013, "shape": "capsule"},
	]
	s.tip_u = 0.72
	s.butt_u = -0.285
	s.blade_u0 = 0.0
	s.blade_u1 = 0.72
	s.sori = 0.04
	s.blade_width0 = 0.034
	s.blade_width1 = 0.028
	s.blade_thick0 = 0.022
	s.blade_thick1 = 0.018
	s.compute_mass_properties()
	return s


static func _kodachi() -> WeaponSpec:
	var s := _katana("kodachi", "Кодати", "小太刀", "wood", 1.0)
	s.sharp = false
	s.tip_u = 0.40
	s.blade_u1 = 0.40
	s.edge_u0 = 0.22
	s.edge_u1 = 0.38
	s.butt_u = -0.14
	s.handle_u0 = -0.14
	s.grip_slots = PackedFloat32Array([-0.06])
	s.sori = 0.015
	s.blade_width0 = 0.032
	s.blade_width1 = 0.026
	s.blade_thick0 = 0.02
	s.blade_thick1 = 0.016
	s.parts = [
		{"u0": 0.0, "u1": 0.40, "mass": 0.18, "r": 0.010, "w": 0.016, "shape": "blade"},
		{"u0": -0.005, "u1": 0.005, "mass": 0.02, "r": 0.03, "w": 0.03, "shape": "guard"},
		{"u0": -0.14, "u1": -0.005, "mass": 0.08, "r": 0.015, "w": 0.012, "shape": "capsule"},
	]
	s.compute_mass_properties()
	return s


## Глефа: общая длина ~2.25 м, однолезвийный клинок 55 см на древке,
## подток на пятке. Вариант с крюком — шип на обухе.
static func _glaive(hook: bool) -> WeaponSpec:
	var s := WeaponSpec.new()
	s.id = "glaive_hook" if hook else "glaive"
	s.kind = "glaive"
	s.title = "Глефа с крюком" if hook else "Глефа"
	s.title_orig = "Glaive (Glefe) mit Haken" if hook else "Glaive (Glefe)"
	s.material = "steel"
	s.sharp = true
	s.has_guard = false
	s.has_hook = hook
	s.hook_u = 0.14
	s.tip_u = 0.55
	s.blade_u0 = 0.0
	s.blade_u1 = 0.55
	s.edge_u0 = 0.15
	s.edge_u1 = 0.50
	s.butt_u = -1.70
	s.handle_u0 = -1.70
	s.handle_u1 = 0.55
	s.free_grip = true
	s.front_u = -0.50
	s.rear_u = -1.13
	s.reach_k = 1.5
	s.grab_radius = 0.07
	s.sori = 0.0
	s.blade_width0 = 0.062
	s.blade_width1 = 0.05
	s.blade_thick0 = 0.009
	s.blade_thick1 = 0.006
	s.parts = [
		{"u0": 0.0, "u1": 0.28, "mass": 0.62, "r": 0.005, "w": 0.030, "shape": "blade"},
		{"u0": 0.28, "u1": 0.55, "mass": 0.36, "r": 0.004, "w": 0.026, "shape": "blade"},
		{"u0": -0.16, "u1": 0.0, "mass": 0.26, "r": 0.020, "w": 0.020, "shape": "capsule"},  # втулка и лангеты
		{"u0": -1.58, "u1": -0.16, "mass": 1.25, "r": 0.016, "w": 0.016, "shape": "capsule"}, # древко (ясень)
		{"u0": -1.70, "u1": -1.58, "mass": 0.16, "r": 0.014, "w": 0.014, "shape": "capsule"}, # подток
	]
	if hook:
		s.parts.append({"u0": 0.10, "u1": 0.18, "mass": 0.12, "r": 0.004, "w": 0.04, "shape": "hook"})
	s.compute_mass_properties()
	return s

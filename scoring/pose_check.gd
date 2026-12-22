class_name PoseCheck
extends RefCounted
## Сравнение позы с эталоном: стойка перед ударом, итоговая стойка, урок
## камаэ. Даёт качество 0..1 и понятную подсказку, что поправить.


## user, ref — кадры в осях исходной стойки; h — рост; tol — поправка допусков
## под длину оружия (WeaponSpec.reach_k).
## Возвращает {q, hint, code, hand_err, tip_err, roll_deg}.
static func compare(user: ReferenceTrack.Frame, ref: ReferenceTrack.Frame, h := 1.75, tol := 1.0) -> Dictionary:
	var k := h / 1.75 * lerpf(1.0, tol, 0.5)
	var dh := (user.front + user.rear) * 0.5 - (ref.front + ref.rear) * 0.5
	var angle := rad_to_deg(user.axis.angle_to(ref.axis))
	# разворот лезвия вокруг клинка: сравниваем нормали после совмещения осей
	var flat := user.flat
	var ax := user.axis.cross(ref.axis)
	if ax.length() > 1e-4:
		flat = flat.rotated(ax.normalized(), user.axis.angle_to(ref.axis))
	var roll := rad_to_deg(flat.angle_to(ref.flat))
	var q_hand := _q(dh.length() / k, 0.07, 0.30)
	var q_axis := _q(angle, 9.0, 45.0)
	var q_roll := _q(roll, 14.0, 60.0)
	var q := q_hand * 0.4 + q_axis * 0.4 + q_roll * 0.2
	var hint := ""
	var code := ""
	if minf(q_hand, minf(q_axis, q_roll)) < 0.8:
		if q_hand <= q_axis and q_hand <= q_roll:
			hint = _hand_hint(dh)
			code = "stance"
		elif q_axis <= q_roll:
			var dt := user.axis - ref.axis
			hint = _tip_hint(dt, angle)
			code = "stop_high" if dt.y > 0.0 else "stop_low"
			if absf(dt.y) < maxf(absf(dt.x), absf(dt.z)):
				code = "stance"
		else:
			hint = "Доверните лезвие на %.0f°" % roll
			code = "flat"
	var grip := grip_gap(user.grips, ref.grips)
	if float(grip["q"]) < 1.0:
		q *= lerpf(0.55, 1.0, float(grip["q"]))
		if float(grip["q"]) < 0.6:
			hint = str(grip["hint"])
			code = "grip"
	return {"q": q, "hint": hint, "code": code, "hand_err": dh.length(), "tip_err": angle, "roll_deg": roll}


## Где руки на древке: верная ли рука впереди и на своём ли месте обе.
## У катаны и у записей без рук сравнивать нечего — q = 1.
static func grip_gap(user: Dictionary, ref: Dictionary) -> Dictionary:
	var out := {"q": 1.0, "hint": "", "gap": 0.0}
	if user.is_empty() or ref.is_empty():
		return out
	for side in ref:
		if not user.has(side):
			return {"q": 0.3, "hint": "Возьмитесь и %s рукой" % ("левой" if side == HandState.LEFT else "правой"), "gap": 1.0}
	var l := HandState.LEFT
	var r := HandState.RIGHT
	if ref.size() == 2 and (float(ref[l]) - float(ref[r])) * (float(user[l]) - float(user[r])) < 0.0:
		return {"q": 0.0, "hint": "Смените ведущую руку: ближе к клинку %s" % ("левая" if float(ref[l]) > float(ref[r]) else "правая"), "gap": 1.0}
	for side in ref:
		var d := float(user[side]) - float(ref[side])
		if absf(d) > absf(float(out["gap"])):
			out["gap"] = d
			out["hint"] = "%s рука %s клинка на %d см" % ["Левая" if side == l else "Правая",
				"дальше от" if d > 0.0 else "ближе к", int(round(absf(d) * 100.0))]
	out["hint"] = str(out["hint"]).replace("ближе к клинка", "ближе к клинку")
	out["q"] = _q(absf(float(out["gap"])), 0.12, 0.45)
	return out


static func _q(value: float, good: float, bad: float) -> float:
	return clampf(1.0 - (value - good) / (bad - good), 0.0, 1.0)


static func _hand_hint(d: Vector3) -> String:
	var a := d.abs()
	var cm := int(round(maxf(a.x, maxf(a.y, a.z)) * 100.0))
	if a.y >= a.x and a.y >= a.z:
		return ("Руки ниже на %d см" if d.y > 0.0 else "Руки выше на %d см") % cm
	if a.x >= a.z:
		return ("Руки левее на %d см" if d.x > 0.0 else "Руки правее на %d см") % cm
	return ("Руки дальше от себя на %d см" if d.z > 0.0 else "Руки ближе к себе на %d см") % cm


static func _tip_hint(d: Vector3, angle: float) -> String:
	var a := d.abs()
	if a.y >= a.x and a.y >= a.z:
		return ("Опустите остриё на %.0f°" if d.y > 0.0 else "Поднимите остриё на %.0f°") % angle
	if a.x >= a.z:
		return ("Остриё левее на %.0f°" if d.x > 0.0 else "Остриё правее на %.0f°") % angle
	return ("Остриё вперёд на %.0f°" if d.z > 0.0 else "Остриё назад на %.0f°") % angle

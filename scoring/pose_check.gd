class_name PoseCheck
extends RefCounted
## Сравнение позы с эталоном: стойка перед ударом, итоговая стойка, урок
## камаэ. Даёт качество 0..1 и понятную подсказку, что поправить.


## user, ref — кадры в осях исходной стойки; h — рост.
## Возвращает {q, hint, code, hand_err, tip_err, roll_deg}.
static func compare(user: ReferenceTrack.Frame, ref: ReferenceTrack.Frame, h := 1.75) -> Dictionary:
	var k := h / 1.75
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
	return {"q": q, "hint": hint, "code": code, "hand_err": dh.length(), "tip_err": angle, "roll_deg": roll}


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

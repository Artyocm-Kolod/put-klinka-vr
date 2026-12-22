class_name HitJudge
extends RefCounted
## Засчитан ли удар. Для катаны — по условиям юко-дацуцу: верная цель, рабочая
## часть клинка, лезвие по линии, скорость. Удержание угрозы после удара
## проверяет SparReferee. Для глефы целей больше: длинным оружием бьют и по
## ногам, а пяткой древка — тычком.

const KATANA_ZONES := ["men", "kote_r", "kote_l", "do"]
const KATANA_THRUST := ["tsuki", "do"]
const CUT_SPEED := 3.5           # м/с на рабочей части
const THRUST_SPEED := 1.3
const BUTT_SPEED := 1.2
const HASUJI := 32.0


## hit — от HitDetector, k — замедление времени. Возвращает {valid, text, kind}.
static func judge(hit: Dictionary, spec: WeaponSpec, k := 1.0) -> Dictionary:
	var glaive := spec.kind == "glaive"
	var zone := str(hit["zone"])
	var name := str(hit["title"])
	var part := str(hit["part"])
	var speed := float(hit["speed"])
	var axial := float(hit["axial"])
	# укол: остриё идёт вдоль оружия
	if part in ["tip", "edge"] and axial > 0.75 * speed:
		if axial < THRUST_SPEED * k:
			return _no("Укол слишком медленный", "thrust")
		if glaive or KATANA_THRUST.has(zone):
			return {"valid": true, "text": "Укол: %s" % name, "kind": "thrust"}
		return _no("Укол катаной засчитывается в горло и корпус", "thrust")
	if part == "butt":
		if axial < -BUTT_SPEED * k and zone != "leg":
			return {"valid": true, "text": "Пяткой древка: %s" % name, "kind": "butt"}
		return _no("Пяткой нужно бить тычком", "butt")
	if part == "shaft":
		return _no("Древком — это толчок, а не удар", "cut")
	if part == "base":
		return _no("Основанием клинка: вы слишком близко", "cut")
	if part == "tip":
		return _no("Самым кончиком: подойдите на ладонь ближе", "cut")
	if not glaive and not KATANA_ZONES.has(zone):
		return _no("%s — не цель: бейте в голову, запястье, бок или горло" % name.capitalize(), "cut")
	if float(hit["edge_lead"]) < 0.3:
		return _no("Обухом или плашмя", "cut")
	if float(hit["hasuji"]) > HASUJI:
		return _no("Лезвие развёрнуто на %.0f°" % hit["hasuji"], "cut")
	if speed < CUT_SPEED * k:
		return _no("Слабо: %.1f м/с" % speed, "cut")
	return {"valid": true, "text": "Удар: %s" % name, "kind": "cut"}


static func _no(text: String, kind: String) -> Dictionary:
	return {"valid": false, "text": text, "kind": kind}


## Как ученик встретил оружие противника: блок, отвод или сбив.
## mine, theirs — скорости точек касания.
static func contact_kind(mine: Vector3, theirs: Vector3) -> String:
	if mine.length() < 0.9:
		return "block"
	var against := mine.normalized().dot(-theirs.normalized()) if theirs.length() > 0.1 else 1.0
	return "beat" if mine.length() > 2.6 and against > -0.2 else "deflect"

class_name SparAttack
extends RefCounted
## Атака противника: удар берётся из тех же данных, что и уроки, поэтому он
## рубит так, как показывает призрак. Здесь — где замах, где удар и докуда достаёт.

const KATANA := ["men", "kote", "do", "kesa_giri_right", "morote_tsuki", "kesa_giri_left"]
const GLAIVE := ["g_cut_over", "g_thrust_single", "g_cut_diag_right", "g_cut_diag_left", "g_cut_round_right", "g_thrust_high"]
const WARN := {
	"men": "Замах в голову", "kote": "Метит в запястье", "do": "Метит в бок",
	"kesa_giri_right": "Косой удар", "kesa_giri_left": "Косой удар", "morote_tsuki": "Укол!",
	"g_cut_over": "Рубящий сверху", "g_thrust_single": "Укол!", "g_thrust_high": "Укол сверху!",
	"g_cut_diag_right": "Косой рубящий", "g_cut_diag_left": "Косой рубящий", "g_cut_round_right": "Круговой удар",
}

var id := ""
var tech: Technique
var kind := "cut"
var start := 0.0                 # начало замаха, с
var from := 0.0                  # начало удара
var to := 0.0                    # удар дошёл
var reach := 1.0                 # м, от плеч до ударной точки в конце удара (с шагом)


static func book(weapon_kind: String, m: BodyMetrics, count := 6) -> Array[SparAttack]:
	var out: Array[SparAttack] = []
	var ids: Array = GLAIVE if weapon_kind == "glaive" else KATANA
	for i in range(mini(count, ids.size())):
		out.append(make(ids[i], m))
	return out


static func make(tid: String, m: BodyMetrics) -> SparAttack:
	var a := SparAttack.new()
	a.id = tid
	a.tech = TechniqueLibrary.shared().get_technique(tid)
	var s: Dictionary = a.tech.strikes()[0]
	a.kind = str(s["kind"])
	a.from = float(s["from"])
	a.to = float(s["to"])
	# замах начинается там, где поза впервые уходит от исходной
	var first := a.tech.keys[0]
	for k in a.tech.keys:
		if k.hand.distance_to(first.hand) > 0.005 or k.dir.angle_to(first.dir) > 0.02:
			break
		a.start = k.t
	if a.start >= a.from - 0.05:
		a.start = maxf(a.from - 0.25, 0.0)
	var spec := WeaponSpec.make(a.tech.weapon)
	var p := a.tech.sample(a.to, m)
	var point := spec.tip_point() if a.kind == "thrust" else spec.edge_point(lerpf(spec.edge_u0, spec.edge_u1, 0.6))
	a.reach = -(p.weapon * point).z
	return a


func warning() -> String:
	return str(WARN.get(id, "Атака"))

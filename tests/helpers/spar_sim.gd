class_name SparSim
extends RefCounted
## Бой без сцены: противник против ученика, который стоит, уходит, закрывается
## или бьёт по расписанию. Оружие идёт точно по позам, касания — по геометрии.

var m := BodyMetrics.new()
var fighter := SparFighter.new()
var referee := SparReferee.new()
var me: WeaponSpec
var student_pos := Vector3(0, 0, 1.3)
var student_yaw := 0.0
var pose: Technique.Pose          # поза ученика в его осях
var events: Array[Dictionary] = []
var dt := 1.0 / 72.0
var time := 0.0
var foe_prev := Transform3D()
var my_prev := Transform3D()
var first := true
var min_dist := INF
var max_step := 0.0               # м за кадр, рывки оружия противника


func _init(mine := "katana", foe := "katana", level := 3, rng_seed := 7) -> void:
	me = WeaponSpec.make(mine)
	fighter.setup(m, foe, SparLevel.of(level), rng_seed)
	fighter.home = Vector3.ZERO
	fighter.spawn(Vector3(0, 0, -1.3), Vector3(0, 0, 1))
	referee.setup(me, fighter.spec)
	pose = guard()


func guard() -> Technique.Pose:
	var t := TechniqueLibrary.shared().get_technique("g_middle" if me.kind == "glaive" else "chudan")
	return fighter.strip(t, 0.0)


func student_place() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, student_yaw), student_pos)


func head() -> Transform3D:
	return student_place() * Technique.head_of(pose, m)


func step(touch := true) -> Array[Dictionary]:
	time += dt
	var pl := student_place()
	var mine := pl * pose.weapon
	if first:
		my_prev = mine
	var fast := me.edge_point((me.edge_u0 + me.edge_u1) * 0.5)
	var vel := (mine * fast - my_prev * fast) / dt
	fighter.tick(dt, fighter.perceive(mine, vel, me, head()))
	var fp := fighter.place()
	var fw := fp * fighter.pose.weapon
	if first:
		foe_prev = fw
	first = false
	max_step = maxf(max_step, (fw * fighter.spec.tip_point()).distance_to(foe_prev * fighter.spec.tip_point()))
	min_dist = minf(min_dist, fighter.pos.distance_to(Vector3(student_pos.x, 0, student_pos.z)))
	var c := PairSession.blades(mine, me, fw, fighter.spec)
	var hands := [pl * (pose.hands[0] as Transform3D).origin, pl * (pose.hands[1] as Transform3D).origin]
	var fh := [fp * (fighter.pose.hands[0] as Transform3D).origin, fp * (fighter.pose.hands[1] as Transform3D).origin]
	var out := referee.tick(dt, {
		"my_prev": my_prev, "my_now": mine, "head": head(), "my_zones": BodyZones.build(head(), hands, m),
		"foe_prev": foe_prev, "foe_now": fw,
		"foe_zones": BodyZones.build(fp * Technique.head_of(fighter.pose, m), fh, m, -fp.basis.z),
		"foe_chest": fighter.pos + Vector3.UP * m.shoulder_height() * 0.9,
		"striking": fighter.is_striking(), "touching": touch and float(c["d"]) < 0.045, "touch_point": c["point"],
		"foe_speed": float(fighter.level["speed"]) * 0.8,
	})
	for e in out:
		e["at"] = time
		e["attack"] = fighter.attack.id if fighter.attack else ""
		if e["type"] == "parry":
			fighter.on_parried(e["kind"], e["side"])
		elif e["type"] == "hit_me":
			fighter.on_hit()
		elif e["type"] in ["weak_me", "point_me"] and fighter.state == SparFighter.St.DOWN:
			fighter.resume()
		events.append(e)
	my_prev = mine
	foe_prev = fw
	return out


func count(type: String) -> int:
	return events.filter(func(e: Dictionary) -> bool: return e["type"] == type).size()


## Ударить техникой один раз; между кадрами идёт бой.
func strike(tid: String, stop_on_hit := false) -> void:
	var t := TechniqueLibrary.shared().get_technique(tid)
	var at := 0.0
	var from := student_pos
	while at < t.duration():
		at += dt
		var o := t.sample(at, m).root.origin
		student_pos = from + Vector3(o.x, 0.0, o.z)
		pose = fighter.strip(t, at)
		step()
		if stop_on_hit and count("hit_me") > 0:
			return

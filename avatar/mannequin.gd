class_name Mannequin
extends Node3D
## Процедурный манекен с IK по голове и рукам: аватар в зеркале,
## призрак-инструктор и противник. Сегменты — капсулы, общий материал.
## Ноги стоят на полу; стопы переставляются, когда таз уходит далеко
## (или задаются явно — для разметки шагов в технике).

enum Style { SOLID, GHOST, OPPONENT }

var metrics := BodyMetrics.new()
var style := Style.SOLID
var _parts: Dictionary = {}
var _mat: Material
var _skin_mat: Material
var feet := [Vector3(-0.12, 0, 0), Vector3(0.12, 0, 0)]
var feet_locked := false
var foot_dirs := [Vector3.ZERO, Vector3.ZERO]   # куда смотрят носки (ноль — вперёд)
var _feet_init := false
var pelvis_hint := Vector3.ZERO
var own_hands := true        # false — кисти рисует кто-то другой (копии рук игрока в зеркале)


func setup(m: BodyMetrics, s: Style) -> void:
	metrics = m
	style = s
	_build()


## Другой цвет призрачной фигуры.
func tint(c: Color) -> void:
	(_mat as StandardMaterial3D).albedo_color = c


static func make_material(s: Style) -> Material:
	var mat := StandardMaterial3D.new()
	match s:
		Style.GHOST:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(0.45, 1.0, 0.75, 0.28)
			mat.cull_mode = BaseMaterial3D.CULL_BACK
		Style.OPPONENT:
			mat.albedo_color = Color(0.16, 0.18, 0.28)
			mat.roughness = 0.8
		_:
			# одежда кэйкоги/хакама — тёмно-синяя
			mat.albedo_color = Color(0.14, 0.17, 0.3)
			mat.roughness = 0.85
	return mat


func _build() -> void:
	for c in get_children():
		c.queue_free()
	_parts.clear()
	_mat = make_material(style)
	if style == Style.GHOST:
		_skin_mat = _mat
	else:
		var sk := StandardMaterial3D.new()
		sk.albedo_color = Color(0.85, 0.7, 0.58) if style == Style.SOLID else Color(0.75, 0.72, 0.7)
		sk.roughness = 0.7
		_skin_mat = sk
	var s := metrics.scale()
	_add_capsule("torso", 0.15 * s, 1.0, _mat)
	_add_capsule("pelvis", 0.16 * s, 1.0, _mat)
	_add_capsule("neck", 0.05 * s, 1.0, _skin_mat)
	_add_sphere("head", 0.105 * s, _skin_mat)
	if style != Style.GHOST:
		# волосы и глаза — чтобы в зеркале и у противника читалось, куда смотрит лицо
		var hair := StandardMaterial3D.new()
		hair.albedo_color = Color(0.09, 0.075, 0.065)
		hair.roughness = 0.9
		_add_sphere("hair", 0.11 * s, hair)
		_add_sphere("eye_l", 0.014 * s, hair)
		_add_sphere("eye_r", 0.014 * s, hair)
	for side in ["l", "r"]:
		_add_capsule("upper_arm_" + side, 0.05 * s, 1.0, _mat)
		_add_capsule("forearm_" + side, 0.042 * s, 1.0, _mat)
		if own_hands:
			_add_sphere("hand_" + side, 0.045 * s, _skin_mat)
		_add_capsule("thigh_" + side, 0.075 * s, 1.0, _mat)
		_add_capsule("shin_" + side, 0.06 * s, 1.0, _mat)
		_add_capsule("foot_" + side, 0.045 * s, 1.0, _mat)


func _add_capsule(key: String, radius: float, height: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = radius
	cm.height = maxf(height, radius * 2.0 + 0.01)
	cm.radial_segments = 10
	cm.rings = 2
	mi.mesh = cm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_parts[key] = mi


func _add_sphere(key: String, radius: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 12
	sm.rings = 6
	mi.mesh = sm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_parts[key] = mi


## Размещает капсулу между двумя точками (координаты манекена).
func _segment(key: String, a: Vector3, b: Vector3) -> void:
	var mi: MeshInstance3D = _parts.get(key)
	if mi == null:
		return
	var cm := mi.mesh as CapsuleMesh
	var seg_len := a.distance_to(b)
	var mid := (a + b) * 0.5
	var dir := (b - a) / maxf(seg_len, 1e-5)
	var basis := Basis()
	var up := Vector3.UP
	if absf(dir.dot(up)) > 0.99:
		up = Vector3.FORWARD
	var x := up.cross(dir).normalized()
	var z := x.cross(dir).normalized()
	basis = Basis(x, dir, z)
	var sy := (seg_len + cm.radius * 2.0) / cm.height
	mi.transform = Transform3D(Basis(basis.x, basis.y * sy, basis.z), mid)


func _place(key: String, xf: Transform3D) -> void:
	var mi: MeshInstance3D = _parts.get(key)
	if mi:
		mi.transform = xf


## Поза по голове и кистям. Координаты — в системе родителя манекена (сам
## манекен стоит в начале координат родителя). Так зеркальная копия получает
## те же входы, а отражение задаёт её родитель.
func pose(head: Transform3D, left_hand: Vector3, right_hand: Vector3, forward := Vector3.ZERO,
		delta := 0.016, floor_y := 0.0) -> void:
	var s := metrics.scale()
	var frame := metrics.body_frame(head, forward)
	var fwd := -frame.basis.z
	var right := frame.basis.x
	var shoulder_c := frame.origin
	var neck := metrics.neck_from_head(head)
	var sh_l := metrics.shoulder(frame, HandState.LEFT)
	var sh_r := metrics.shoulder(frame, HandState.RIGHT)
	# таз под плечами, с учётом наклона корпуса
	var torso_len := metrics.shoulder_height() - metrics.hip_height()
	var pelvis := shoulder_c - Vector3.UP * torso_len
	pelvis.y = maxf(pelvis.y, floor_y + metrics.hip_height() * 0.55)
	pelvis += pelvis_hint
	_segment("torso", pelvis + Vector3.UP * 0.08 * s, shoulder_c + Vector3.UP * 0.02 * s)
	_segment("pelvis", pelvis - right * 0.06 * s, pelvis + right * 0.06 * s)
	_segment("neck", shoulder_c + Vector3.UP * 0.03 * s, neck)
	var head_c := head.origin + head.basis * (Vector3(0, 0.02, 0.06) * s)
	_place("head", Transform3D(head.basis, head_c))
	_place("hair", Transform3D(head.basis, head_c + head.basis * (Vector3(0, 0.014, 0.02) * s)))
	_place("eye_l", Transform3D(head.basis, head.origin + head.basis * (Vector3(-0.034, 0.0, -0.036) * s)))
	_place("eye_r", Transform3D(head.basis, head.origin + head.basis * (Vector3(0.034, 0.0, -0.036) * s)))
	# руки
	var l1 := metrics.upper_arm_length()
	var l2 := metrics.forearm_length()
	var lw := IK.clamp_reach(sh_l, left_hand, l1 + l2)
	var rw := IK.clamp_reach(sh_r, right_hand, l1 + l2)
	var le := metrics.elbow(frame, HandState.LEFT, lw)
	var re := metrics.elbow(frame, HandState.RIGHT, rw)
	_segment("upper_arm_l", sh_l, le)
	_segment("forearm_l", le, lw)
	_segment("upper_arm_r", sh_r, re)
	_segment("forearm_r", re, rw)
	_place("hand_l", Transform3D(Basis(), lw))
	_place("hand_r", Transform3D(Basis(), rw))
	# ноги: стопы стоят, пока таз не уйдёт далеко
	var hip_l := pelvis - right * 0.09 * s
	var hip_r := pelvis + right * 0.09 * s
	var want_l := Vector3(hip_l.x, floor_y, hip_l.z) + fwd * 0.08 * s
	var want_r := Vector3(hip_r.x, floor_y, hip_r.z) - fwd * 0.12 * s
	if not _feet_init:
		feet = [want_l, want_r]
		_feet_init = true
	if not feet_locked:
		for i in range(2):
			var want: Vector3 = want_l if i == 0 else want_r
			var cur: Vector3 = feet[i]
			if cur.distance_to(want) > 0.22 * s:
				feet[i] = cur.lerp(want, clampf(delta * 10.0, 0.0, 1.0))
			else:
				feet[i] = cur
	var legs := [[hip_l, feet[0], "l"], [hip_r, feet[1], "r"]]
	for leg in legs:
		var hip: Vector3 = leg[0]
		var foot: Vector3 = leg[1]
		var toe: Vector3 = foot_dirs[0 if leg[2] == "l" else 1]
		if toe == Vector3.ZERO:
			toe = fwd
		var ankle := foot + Vector3.UP * 0.07 * s
		var t1 := metrics.thigh_length()
		var t2 := metrics.shin_length()
		var anc := IK.clamp_reach(hip, ankle, t1 + t2)
		var knee := IK.two_bone(hip, anc, t1, t2, hip + toe * 0.6 + Vector3.DOWN * 0.2)
		_segment("thigh_" + leg[2], hip, knee)
		_segment("shin_" + leg[2], knee, anc)
		_segment("foot_" + leg[2], anc - toe * 0.04 * s, anc + toe * 0.16 * s + Vector3.DOWN * 0.04 * s)


func set_feet(left: Vector3, right: Vector3, left_dir := Vector3.ZERO, right_dir := Vector3.ZERO) -> void:
	feet = [left, right]
	foot_dirs = [left_dir, right_dir]
	feet_locked = true
	_feet_init = true

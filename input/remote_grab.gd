class_name RemoteGrab
extends Node
## Взять оружие на расстоянии: наведите пустую руку, оружие подсветится,
## зажмите хват — оно прилетит в ладонь. Нужно, когда в комнате тесно и до
## стойки не дойти. Рядом с оружием работает обычный хват.

const REACH := 9.0               # м
const AIM_ON := 11.0             # градусы от луча руки до оружия
const AIM_OFF := 15.0            # уже выбранное держится чуть дольше
const FLIGHT := 0.24             # с
const HINT := "зажмите хват"

var grab: GrabController
var enabled := true
var allows := Callable()         # (Weapon) -> bool: что можно притянуть в этом режиме
var busy := Callable()           # (side) -> bool: рука показывает на меню
var targets: Dictionary = {}     # side -> Weapon под прицелом
var flights: Dictionary = {}     # side -> {w, t, from, frozen}

var _glow: StandardMaterial3D
var _lines: Array[MeshInstance3D] = []
var _label: Label3D


func setup(g: GrabController) -> void:
	grab = g
	process_priority = -45           # после обычного хвата: он главнее
	_glow = StandardMaterial3D.new()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow.albedo_color = Color(1.0, 0.78, 0.3, 0.55)
	_glow.grow = true
	_glow.grow_amount = 0.006
	for side in [HandState.LEFT, HandState.RIGHT]:
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.002
		cyl.bottom_radius = 0.002
		cyl.height = 1.0
		cyl.radial_segments = 5
		cyl.rings = 1
		mi.mesh = cyl
		var mat := _glow.duplicate() as StandardMaterial3D
		mat.grow = false
		mat.albedo_color.a = 0.35
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.top_level = true
		mi.visible = false
		add_child(mi)
		_lines.append(mi)
	_label = Label3D.new()
	_label.font = UITheme.font()
	_label.font_size = 40
	_label.outline_size = 14
	_label.outline_modulate = Color(0.04, 0.04, 0.05)
	_label.modulate = UITheme.GOLD
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.render_priority = 30
	_label.outline_render_priority = 29
	_label.top_level = true
	_label.visible = false
	add_child(_label)


## Насколько оружие в стороне от луча руки: {angle, along, point}.
static func aim_error(w: Weapon, from: Vector3, dir: Vector3) -> Dictionary:
	var x := w.pose()
	var a := x * WeaponSpec.point_at(w.spec.butt_u)
	var b := x * w.spec.tip_point()
	var far := from + dir * REACH
	var near := Geometry3D.get_closest_points_between_segments(from, far, a, b)
	var to := near[1] - from
	return {"angle": rad_to_deg(dir.angle_to(to)) if to.length() > 0.02 else 0.0, "along": to.length(), "point": near[1]}


func find_target(side: int) -> Weapon:
	var h: HandState = grab.hands[side]
	if not enabled or not h.tracked or h.grip_down and not h.grip_pressed:
		return null
	if grab.is_holding(side) or grab.is_holding(1 - side) or not flights.is_empty():
		return null
	if busy.is_valid() and busy.call(side):
		return null
	var dir := -h.aim.basis.z.normalized()
	var best: Weapon = null
	var best_angle := INF
	for w in grab.weapons:
		if not is_instance_valid(w) or not w.visible or w.is_held():
			continue
		if allows.is_valid() and not allows.call(w):
			continue
		var e := aim_error(w, h.aim.origin, dir)
		var limit := AIM_OFF if targets.get(side) == w else AIM_ON
		if float(e["angle"]) < minf(limit, best_angle) and float(e["along"]) < REACH:
			best_angle = float(e["angle"])
			best = w
	return best


func _process(delta: float) -> void:
	for side in [HandState.LEFT, HandState.RIGHT]:
		if grab.hands.is_empty():
			return
		var was: Weapon = targets.get(side) if is_instance_valid(targets.get(side)) else null
		var w := find_target(side)
		if w != was:
			targets[side] = w
			if w:
				(grab.hands[side] as HandState).rumble(0.15 * grab.haptics_scale, 0.02)
		if w and (grab.hands[side] as HandState).grip_pressed:
			pull(side, w)
	for side in flights.keys():
		_fly(side, delta)
	_show()


func pull(side: int, w: Weapon) -> void:
	flights[side] = {"w": w, "t": 0.0, "from": w.pose(), "frozen": w.freeze}
	targets.clear()
	(grab.hands[side] as HandState).rumble(0.4 * grab.haptics_scale, 0.05)


## Где оружие окажется в ладони: клинок вперёд, рука у цубы или на середине древка.
static func in_hand(spec: WeaponSpec, hand: Transform3D, pitch := 0.0) -> Transform3D:
	var u := spec.front_u if spec.free_grip else spec.grip_slots[0]
	return KatanaGrip.one_hand(hand, u, pitch)


func _fly(side: int, delta: float) -> void:
	var f: Dictionary = flights[side]
	var w: Weapon = f["w"] if is_instance_valid(f["w"]) else null
	var h: HandState = grab.hands[side]
	if w == null or w.is_held():
		flights.erase(side)
		return
	if not h.grip_down:
		# передумал — оружие возвращается, откуда взято
		flights.erase(side)
		w.rest_at(f["from"])
		if not f["frozen"]:
			w.let_go()
		return
	f["t"] = float(f["t"]) + delta / FLIGHT
	var solver := grab.solvers[w] as KatanaSolver
	var goal := in_hand(w.spec, h.xform, solver.pitch if solver else 0.0)
	if float(f["t"]) < 1.0:
		w.rest_at((f["from"] as Transform3D).interpolate_with(goal, smoothstep(0.0, 1.0, float(f["t"]))))
		return
	flights.erase(side)
	w.rest_at(goal)
	grab.grab(side, w)


func _show() -> void:
	var lit := {}
	_label.visible = false
	for side in [HandState.LEFT, HandState.RIGHT]:
		var w: Weapon = targets.get(side)
		_lines[side].visible = w != null
		if w == null:
			continue
		lit[w] = true
		var h: HandState = grab.hands[side]
		var e := aim_error(w, h.aim.origin, -h.aim.basis.z.normalized())
		var to: Vector3 = e["point"]
		_stretch(_lines[side], h.aim.origin, to)
		_label.visible = true
		_label.text = "%s — %s" % [w.spec.title, HINT]
		_label.global_position = to + Vector3.UP * (0.10 + 0.04 * float(e["along"]))
		_label.pixel_size = 0.0007 * clampf(float(e["along"]), 0.8, 8.0)
	for w in grab.weapons:
		if is_instance_valid(w) and w.mesh_instance:
			w.mesh_instance.material_overlay = _glow if lit.has(w) else null


static func _stretch(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var dir := d.normalized() if d.length() > 1e-3 else Vector3.FORWARD
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var x := up.cross(dir).normalized()
	mi.global_transform = Transform3D(Basis(x, d, x.cross(dir).normalized()), (a + b) * 0.5)

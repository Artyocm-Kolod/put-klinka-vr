class_name GrabController
extends Node
## Взять/отпустить оружие и вести его за руками.
## Оружие берётся кнопкой grip любой рукой, когда рука касается оружия.
## Если отпустить обе руки — оружие падает (физика), поднять можно снова.

signal grabbed(weapon: Weapon, side: int)
signal released(weapon: Weapon, side: int)

var hands: Dictionary = {}           # side -> HandState
var weapons: Array[Weapon] = []
var held: Dictionary = {}            # side -> Weapon
var solvers: Dictionary = {}         # Weapon -> GripSolver
var enabled := true
var haptics_scale := 1.0
var guides: Dictionary = {}          # Weapon -> Callable(поза от рук, dt) -> поза: ножны ведут меч
var veto := Callable()               # (side, HandState) -> true: рука занята другим


func _init() -> void:
	# после рига (он читает контроллеры), до отрисовки кистей и зеркала
	process_priority = -50


func setup(left: HandState, right: HandState) -> void:
	hands[HandState.LEFT] = left
	hands[HandState.RIGHT] = right


func register_weapon(w: Weapon) -> void:
	if weapons.has(w):
		return
	weapons.append(w)
	solvers[w] = _make_solver(w.spec)
	w.contact.connect(_on_weapon_contact.bind(w))


func unregister_weapon(w: Weapon) -> void:
	for side in held.keys():
		if held[side] == w:
			held.erase(side)
	weapons.erase(w)
	solvers.erase(w)
	guides.erase(w)


func _make_solver(spec: WeaponSpec) -> GripSolver:
	if spec.kind == "glaive":
		return GlaiveSolver.new()
	var s := KatanaSolver.new()
	apply_settings_to(s)
	return s


func apply_settings_to(s: GripSolver) -> void:
	if s is KatanaSolver:
		var ks := s as KatanaSolver
		ks.two_hand_mode = str(Store.get_setting("katana_grip_mode", "two")) == "two"
		ks.left_handed = Store.is_left_handed()
		ks.pitch = deg_to_rad(float(Store.get_setting("grip_pitch_deg", 0.0)))
	if s is GlaiveSolver:
		(s as GlaiveSolver).left_handed = Store.is_left_handed()


func refresh_settings() -> void:
	haptics_scale = float(Store.get_setting("haptics", 1.0))
	for w in solvers.keys():
		apply_settings_to(solvers[w])
	for w in weapons:
		w.show_ghost = bool(Store.get_setting("show_ghost", true))


func weapon_in(side: int) -> Weapon:
	return held.get(side, null)


func is_holding(side: int) -> bool:
	return held.has(side)


## Ближайшее оружие, которого касается рука.
func find_grabbable(hand: HandState) -> Weapon:
	var best: Weapon = null
	var best_d := INF
	for w in weapons:
		if not is_instance_valid(w) or not w.visible:
			continue
		var local := w.pose().affine_inverse() * hand.xform.origin
		if not w.spec.can_grab_at(local):
			continue
		var c := w.spec.closest_on_axis(local)
		var d: float = c["dist"]
		if d < best_d:
			best_d = d
			best = w
	return best


func grab(side: int, w: Weapon) -> void:
	var hand: HandState = hands[side]
	var solver: GripSolver = solvers[w]
	if w.holders.is_empty():
		solver.reset()
	var attach := solver.make_attach(w.spec, w.pose(), hand, w.occupied_slots(side))
	var local_hand := w.pose().affine_inverse() * hand.xform
	w.attach_hand(side, float(attach["u"]), local_hand)
	for k in attach.keys():
		w.holders[side][k] = attach[k]
	if attach.has("other_u"):
		for s in w.holders:
			if s != side:
				w.holders[s]["u"] = attach["other_u"]
	held[side] = w
	hand.rumble(0.35 * haptics_scale, 0.05)
	grabbed.emit(w, side)


func release(side: int) -> void:
	if not held.has(side):
		return
	var w: Weapon = held[side]
	held.erase(side)
	w.detach_hand(side)
	if not w.is_held():
		# отпустили обеими руками — передаём скорость рук, оружие летит/падает
		var hand: HandState = hands[side]
		w.linear_velocity = hand.velocity_of(w.global_transform * w.spec.com_local())
		w.angular_velocity = hand.ang_vel
	released.emit(w, side)


func _process(delta: float) -> void:
	if not enabled:
		return
	for side in [HandState.LEFT, HandState.RIGHT]:
		var hand: HandState = hands.get(side)
		if hand == null:
			continue
		if hand.grip_pressed and not held.has(side) and not (veto.is_valid() and veto.call(side, hand)):
			var w := find_grabbable(hand)
			if w:
				grab(side, w)
		elif hand.grip_released and held.has(side):
			release(side)
		elif not hand.tracked and held.has(side) and held[side].holders.size() > 1:
			# потеря трекинга одной руки при хвате двумя — не роняем оружие
			pass
	_update_targets(delta)


func _update_targets(delta: float) -> void:
	var done := {}
	for side in held.keys():
		var w: Weapon = held[side]
		if done.has(w):
			continue
		done[w] = true
		var solver: GripSolver = solvers[w]
		var res := solver.solve(w.spec, w.global_transform, w.holders, hands, maxf(delta, 1e-4))
		if res.is_empty():
			continue
		if guides.has(w):
			_set_guided(w, res, delta)
		else:
			w.set_target(res["xform"], res["lin_vel"], res["ang_vel"], res["gains"],
				bool(res.get("axial_free", false)), bool(res.get("teleported", false)))
		# лёгкая постоянная вибрация, пока оружие упирается
		if w.block_amount > 0.3:
			for s in w.holders.keys():
				(hands[s] as HandState).rumble(0.15 * w.block_amount * haptics_scale, 0.03, 60.0)


## Ножны не дают клинку идти, куда хочет рука: оружие стоит там, куда пустили,
## а кисть рисуется на рукояти.
func _set_guided(w: Weapon, res: Dictionary, delta: float) -> void:
	var free: Transform3D = res["xform"]
	var x: Transform3D = guides[w].call(free, maxf(delta, 1e-4))
	var kept := x.origin.distance_to(free.origin) > 1e-3 or x.basis.z.angle_to(free.basis.z) > 1e-3
	w.slip = x * free.affine_inverse() if kept else Transform3D.IDENTITY
	if kept:
		w.set_target(x, Vector3.ZERO, Vector3.ZERO, res["gains"], false, true)
	else:
		w.set_target(x, res["lin_vel"], res["ang_vel"], res["gains"], false, bool(res.get("teleported", false)))


func _on_weapon_contact(other: Object, point: Vector3, impulse: float, _u: float, w: Weapon) -> void:
	var strength := clampf(impulse / 3.0, 0.05, 1.0)
	for s in w.holders.keys():
		(hands[s] as HandState).rumble((0.3 + 0.7 * strength) * haptics_scale, 0.04 + 0.06 * strength)
	var kind := "wood" if w.spec.material == "wood" else "steel"
	if other is Weapon:
		var ow := other as Weapon
		if ow.spec.material == "wood" or w.spec.material == "wood":
			kind = "wood"
	elif other and other.has_meta("sound"):
		kind = str(other.get_meta("sound"))
	elif other is StaticBody3D:
		kind = "thud" if impulse < 1.0 else ("wood" if w.spec.material == "wood" else "steel")
	if impulse > 0.08:
		Sfx.play_at(kind, point, strength)


## Поза кисти для отрисовки: всегда контроллер. Исключение — оружие упёрлось.
func hand_visual_xform(side: int) -> Transform3D:
	var hand: HandState = hands[side]
	if held.has(side):
		return (held[side] as Weapon).hand_pose(hand.xform)
	return hand.xform

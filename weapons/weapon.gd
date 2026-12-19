class_name Weapon
extends RigidBody3D
## Физическое оружие. Следует за руками через PD-регулятор с ограничением
## силы и момента хвата (PDFollow), упирается в чужое оружие и цели,
## показывает призрачный контур там, где реальный контроллер.

signal contact(other: Object, point: Vector3, impulse: float, u: float)

var spec: WeaponSpec
var mesh_instance: MeshInstance3D
var ghost: MeshInstance3D
var swoosh: SwooshSynth

## Удерживающие руки: side (0 — левая, 1 — правая) -> {u, local_hand}
var holders: Dictionary = {}

# Цель, которую задаёт решатель хвата каждый физический шаг.
var has_target := false
var target_xform := Transform3D()
var target_lin_vel := Vector3.ZERO    # скорость точки начала координат оружия
var target_ang_vel := Vector3.ZERO
var target_hand_point := Vector3.ZERO # точка приложения хвата (средняя между руками)
var gains := PDFollow.Gains.new()
var axial_free := false               # древко скользит через ослабленный хват

# Отклонение физического оружия от цели (0 — нет, 1 — сильно заблокировано).
var block_amount := 0.0
var torque_saturation := 0.0
var owner_is_player := true
var show_ghost := true

var _contact_cooldown := {}
var _last_contact_time := -10.0


func setup(weapon_spec: WeaponSpec, is_player := true) -> void:
	spec = weapon_spec
	owner_is_player = is_player
	name = "Weapon_" + spec.id
	mass = spec.mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = spec.com_local()
	inertia = spec.inertia
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 6
	can_sleep = true
	angular_damp = 0.2
	linear_damp = 0.05
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6 if spec.material == "wood" else 0.35
	pm.bounce = 0.15
	physics_material_override = pm
	_set_layers(false)

	mesh_instance = MeshInstance3D.new()
	mesh_instance.mesh = WeaponMesh.build(spec)
	mesh_instance.name = "Mesh"
	add_child(mesh_instance)
	_build_collision()

	ghost = MeshInstance3D.new()
	ghost.mesh = mesh_instance.mesh
	ghost.material_override = WeaponMaterials.get_mat("ghost")
	ghost.top_level = true
	ghost.visible = false
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ghost)

	swoosh = SwooshSynth.new()
	swoosh.position = spec.blade_center((spec.edge_u0 + spec.edge_u1) * 0.5)
	add_child(swoosh)
	swoosh.setup(self)


func _set_layers(free: bool) -> void:
	if free:
		collision_layer = Layers.FREE_WEAPON
		collision_mask = Layers.ENV | Layers.PLAYER_WEAPON | Layers.OPP_WEAPON | Layers.FREE_WEAPON
	else:
		collision_layer = Layers.PLAYER_WEAPON if owner_is_player else Layers.OPP_WEAPON
		collision_mask = Layers.weapon_mask(owner_is_player)


func _build_collision() -> void:
	for p in spec.parts:
		var u0: float = p["u0"]
		var u1: float = p["u1"]
		var shape_kind: String = p.get("shape", "capsule")
		var r: float = p.get("r", 0.01)
		var w: float = p.get("w", r)
		match shape_kind:
			"blade":
				# изогнутый клинок — цепочка коробок вдоль средней линии
				var pieces := 3
				for i in range(pieces):
					var a := lerpf(u0, u1, float(i) / pieces)
					var b := lerpf(u0, u1, float(i + 1) / pieces)
					var ca := spec.blade_center(a)
					var cb := spec.blade_center(b)
					var dir := (cb - ca).normalized()
					var box := BoxShape3D.new()
					var width := spec.blade_width((a + b) * 0.5)
					box.size = Vector3(maxf(r * 2.0, 0.006), width, (cb - ca).length() + 0.004)
					var cs := CollisionShape3D.new()
					cs.shape = box
					var basis := Basis.looking_at(dir, Vector3.UP)
					cs.transform = Transform3D(basis, (ca + cb) * 0.5)
					add_child(cs)
			"guard":
				var cyl := CylinderShape3D.new()
				cyl.radius = r
				cyl.height = maxf(u1 - u0, 0.006)
				var cs := CollisionShape3D.new()
				cs.shape = cyl
				cs.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), WeaponSpec.point_at((u0 + u1) * 0.5))
				add_child(cs)
			"hook":
				var box := BoxShape3D.new()
				box.size = Vector3(0.008, 0.08, 0.05)
				var cs := CollisionShape3D.new()
				cs.shape = box
				cs.position = spec.blade_center((u0 + u1) * 0.5) + Vector3(0, spec.blade_width(u0) * 0.4 + 0.04, 0)
				add_child(cs)
			_:
				var cap := CapsuleShape3D.new()
				var rr := maxf(r, w)
				cap.radius = rr
				cap.height = maxf(u1 - u0, rr * 2.0 + 0.001)
				var cs := CollisionShape3D.new()
				cs.shape = cap
				cs.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), WeaponSpec.point_at((u0 + u1) * 0.5))
				add_child(cs)


# --- Хват ----------------------------------------------------------------------

## Средняя координата хвата по всем держащим рукам.
func grip_u_center() -> float:
	if holders.is_empty():
		return spec.com_u
	var sum := 0.0
	for side in holders:
		sum += float(holders[side]["u"])
	return sum / holders.size()


func is_held() -> bool:
	return not holders.is_empty()


func attach_hand(side: int, u: float, local_hand: Transform3D) -> void:
	holders[side] = {"u": u, "local_hand": local_hand}
	freeze = false
	sleeping = false
	_set_layers(false)


func detach_hand(side: int) -> void:
	holders.erase(side)
	if holders.is_empty():
		has_target = false
		ghost.visible = false
		_set_layers(true)


func detach_all() -> void:
	holders.clear()
	has_target = false
	if ghost:
		ghost.visible = false


func occupied_slots(except_side := -1) -> Array:
	var out := []
	for s in holders.keys():
		if s != except_side:
			out.append(float(holders[s]["u"]))
	return out


## Поставить на стойку: заморозить в заданной позе.
func rest_at(xform: Transform3D) -> void:
	detach_all()
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	global_transform = xform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_set_layers(true)


func set_target(xform: Transform3D, lin_vel: Vector3, ang_vel: Vector3, hand_point: Vector3, g: PDFollow.Gains, slide := false) -> void:
	has_target = true
	axial_free = slide
	target_xform = xform
	target_lin_vel = lin_vel
	target_ang_vel = ang_vel
	target_hand_point = hand_point
	gains = g


# --- Физика --------------------------------------------------------------------

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var dt := state.step
	if has_target and is_held():
		var xf := state.transform
		var com_w := xf * spec.com_local()
		var target_com := target_xform * spec.com_local()
		# скорость ЦМ цели: v + ω × r
		var target_com_vel := target_lin_vel + target_ang_vel.cross(target_com - target_xform.origin)
		# Сила рук приложена в точке хвата НА оружии (а не там, где сейчас
		# контроллеры): иначе при отставании оружия плечо r уходит с оси и
		# появляется ложный момент вдоль древка — тонкая глефа раскручивается.
		var hand_point := xf * WeaponSpec.point_at(grip_u_center())
		var res := PDFollow.compute(spec.mass, spec.inertia, com_w, xf.basis,
			state.linear_velocity, state.angular_velocity, target_com, target_xform.basis,
			target_com_vel, target_ang_vel, state.total_gravity, dt, gains, hand_point)
		var force: Vector3 = res[0]
		if axial_free:
			# ослабленный хват: вдоль оси рука не держит — только трение ладони
			var axis := (-xf.basis.z).normalized()
			force -= axis * force.dot(axis)
			force -= axis * state.linear_velocity.dot(axis) * 4.0
		state.apply_central_force(force)
		state.apply_torque(res[1])
		torque_saturation = res[2]
		var pos_err := com_w.distance_to(target_com)
		var rot_err := PDFollow.rotation_error(xf.basis, target_xform.basis).length()
		var raw_block := clampf(maxf((pos_err - 0.02) / 0.08, (rot_err - 0.12) / 0.5), 0.0, 1.0)
		block_amount = lerpf(block_amount, raw_block, 0.3)
	else:
		block_amount = 0.0
		torque_saturation = 0.0
	_process_contacts(state)


func _process_contacts(state: PhysicsDirectBodyState3D) -> void:
	var count := state.get_contact_count()
	if count == 0:
		return
	var now := Time.get_ticks_msec() / 1000.0
	for i in range(count):
		var impulse := state.get_contact_impulse(i).length()
		if impulse < 0.02:
			continue
		var other := state.get_contact_collider_object(i)
		var key := other.get_instance_id() if other else 0
		var last: float = _contact_cooldown.get(key, -10.0)
		if now - last < 0.08:
			continue
		_contact_cooldown[key] = now
		_last_contact_time = now
		var p := state.get_contact_collider_position(i)
		var local := state.transform.affine_inverse() * p
		contact.emit(other, p, impulse, -local.z)


func _process(_delta: float) -> void:
	if ghost == null:
		return
	var want_ghost := show_ghost and has_target and is_held() and block_amount > 0.25
	ghost.visible = want_ghost
	if want_ghost:
		ghost.global_transform = target_xform
		var mat := ghost.material_override as StandardMaterial3D
		if mat:
			mat.albedo_color.a = 0.15 + 0.3 * block_amount


# --- Кинематика для оценки ----------------------------------------------------

## Скорость точки оружия, заданной в локальных координатах.
func velocity_at_local(local_point: Vector3) -> Vector3:
	var com_w := global_transform * spec.com_local()
	var p := global_transform * local_point
	return linear_velocity + angular_velocity.cross(p - com_w)


func world_point(local_point: Vector3) -> Vector3:
	return global_transform * local_point


func tip_world() -> Vector3:
	return global_transform * spec.tip_point()

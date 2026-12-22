class_name Weapon
extends RigidBody3D
## Физическое оружие.
##
## Пока оружие ничего не касается, оно жёстко сидит в руках: меш рисуется
## ровно в позе от контроллеров, без задержки и без «центра масс».
## Физическое тело идёт следом и нужно для столкновений. При контакте
## рисуется тело: оно упирается с ограниченной силой рук, а призрачный
## контур показывает, где настоящий контроллер. После контакта оружие
## плавно возвращается в руки.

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
var gains := HandFollow.Gains.new()
var axial_free := false               # древко скользит через ослабленный хват

# Отклонение физического оружия от цели (0 — нет, 1 — сильно заблокировано).
var block_amount := 0.0
var owner_is_player := true
var show_ghost := true

var _contact_cooldown := {}
var _last_contact_time := -10.0

const CONTACT_HOLD := 0.05       # с, сколько после касания оружие ещё считается упёртым
const REJOIN_TIME := 0.12        # с, возврат в руки после упора или при взятии
const REJOIN_TAU := 0.04
const MAX_PREDICT := 0.025       # с, упреждение цели между кадрами
const SLIDE_FRICTION := 4.0      # Н·с/м, трение ладони при ослабленном хвате
const GRAVITY := Vector3(0.0, -9.8, 0.0)

## Клинок режет: мишени его не держат. Решает режим рубки (BladeCutter).
var pass_targets := false:
	set(v):
		if v != pass_targets:
			pass_targets = v
			_apply_target_mask()

var pinned := false              # застряло в мишени: стоит, пока не выдернут
var _pin := Transform3D()
var _pin_time := 0.0
const PIN_RELEASE := 0.17        # м, насколько увести руки, чтобы выдернуть
const PIN_MAX := 1.5             # с

var slip := Transform3D.IDENTITY   # на сколько ножны увели оружие от рук

var _contact_hold := 0.0
var _rejoin := 0.0               # 0 — оружие ещё не в руках, 1 — жёстко в руках
var _was_blocked := false        # возврат идёт после упора (а не после взятия)
var _target_age := 0.0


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
	_set_free_dynamics(true)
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
		collision_mask = Layers.ENV | Layers.RACK | Layers.PLAYER_WEAPON | Layers.OPP_WEAPON | Layers.FREE_WEAPON
	else:
		collision_layer = Layers.PLAYER_WEAPON if owner_is_player else Layers.OPP_WEAPON
		collision_mask = Layers.weapon_mask(owner_is_player)
		_apply_target_mask()


func _apply_target_mask() -> void:
	if is_held() and owner_is_player:
		collision_mask = (collision_mask & ~Layers.TARGET) if pass_targets else (collision_mask | Layers.TARGET)


## Застрять в позе xform: оружие видно там, контур — на контроллере.
func pin(xform: Transform3D) -> void:
	pinned = true
	_pin = xform
	_pin_time = 0.0
	_was_blocked = true
	_rejoin = 0.0
	global_transform = xform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	sync_visual()


func _update_pin(dt: float) -> void:
	_pin_time += dt
	var u := (spec.edge_u0 + spec.edge_u1) * 0.5
	var away := (target_xform * spec.edge_point(u)).distance_to(_pin * spec.edge_point(u))
	if away > PIN_RELEASE or _pin_time > PIN_MAX:
		pinned = false
	block_amount = clampf(away / PIN_RELEASE, 0.3, 1.0)


## Свободное оружие падает само, в руках тяжесть и трение воздуха выключены.
func _set_free_dynamics(free: bool) -> void:
	gravity_scale = 1.0 if free else 0.0
	angular_damp = 0.2 if free else 0.0
	linear_damp = 0.05 if free else 0.0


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

func is_held() -> bool:
	return not holders.is_empty()


func attach_hand(side: int, u: float, local_hand: Transform3D) -> void:
	if holders.is_empty():
		_contact_hold = 0.0
		_rejoin = 0.0
		_was_blocked = false
		block_amount = 0.0
		_set_free_dynamics(false)
	holders[side] = {"u": u, "local_hand": local_hand}
	freeze = false
	sleeping = false
	_set_layers(false)


func detach_hand(side: int) -> void:
	holders.erase(side)
	if holders.is_empty():
		detach_all()
		_set_layers(true)


func detach_all() -> void:
	holders.clear()
	if has_target and mesh_instance and mesh_instance.top_level:
		# дальше оружие летит оттуда, где его видел игрок
		global_transform = mesh_instance.global_transform
	has_target = false
	slip = Transform3D.IDENTITY
	pinned = false
	pass_targets = false
	block_amount = 0.0
	_set_free_dynamics(true)
	if mesh_instance:
		mesh_instance.top_level = false
		mesh_instance.transform = Transform3D.IDENTITY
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
	# на стойке ни с чем не сталкивается: не мешает снимать соседнее оружие
	collision_layer = 0
	collision_mask = 0


## Снова свободно падает: после rest_at.
func let_go() -> void:
	freeze = false
	sleeping = false
	_set_free_dynamics(true)
	_set_layers(true)


## Поза от рук на текущий кадр. teleported — игрока перенесли (поворот рывком):
## тело ставится в цель сразу, а не летит через зал.
func set_target(xform: Transform3D, lin_vel: Vector3, ang_vel: Vector3, g: HandFollow.Gains, slide := false, teleported := false) -> void:
	has_target = true
	axial_free = slide
	target_xform = xform
	target_lin_vel = lin_vel
	target_ang_vel = ang_vel
	gains = g
	_target_age = 0.0
	if teleported:
		global_transform = xform
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
	sync_visual()


## Меш: в свободном воздухе — точно в цели, при упоре — там, где тело.
func sync_visual() -> void:
	if not has_target or not is_held():
		return
	mesh_instance.top_level = true
	mesh_instance.global_transform = _pin if pinned else global_transform.interpolate_with(target_xform, _rejoin)


func is_blocked() -> bool:
	return _contact_hold > 0.0


## Где рисовать кисть, держащую оружие: на контроллере. Только при упоре
## кисть останавливается вместе с оружием.
func hand_pose(controller: Transform3D) -> Transform3D:
	controller = slip * controller
	if not has_target or not _was_blocked or _rejoin >= 1.0:
		return controller
	var stopped := mesh_instance.global_transform * target_xform.affine_inverse() * controller
	return stopped.interpolate_with(controller, _rejoin)


# --- Физика --------------------------------------------------------------------

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if has_target and is_held():
		_follow_hands(state)
	_process_contacts(state)


func _follow_hands(state: PhysicsDirectBodyState3D) -> void:
	var dt := state.step
	if pinned:
		_update_pin(dt)
		state.transform = _pin
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		return
	if _is_touching(state):
		_contact_hold = CONTACT_HOLD
		_rejoin = 0.0
		_was_blocked = true
	else:
		_contact_hold = maxf(_contact_hold - dt, 0.0)
		if _contact_hold <= 0.0:
			_rejoin = minf(_rejoin + dt / REJOIN_TIME, 1.0)
	# цель пришла в прошлом кадре — сдвигаем её на конец этого шага
	_target_age = minf(_target_age + dt, MAX_PREDICT)
	var tgt := HandFollow.advance(target_xform, target_lin_vel, target_ang_vel, _target_age)
	var xf := state.transform
	var pos_err := tgt * spec.com_local() - xf * spec.com_local()
	var rot_err := HandFollow.rotation_error(xf.basis, tgt.basis)
	var com_vel := _target_com_velocity()
	var v: Vector3
	var w: Vector3
	if is_blocked():
		v = HandFollow.drive_limited(state.linear_velocity, pos_err, com_vel, REJOIN_TAU, dt, gains.max_force / spec.mass)
		w = HandFollow.drive_limited(state.angular_velocity, rot_err, target_ang_vel, REJOIN_TAU, dt, gains.max_torque / spec.inertia.x)
	else:
		var tau := 1.0 / lerpf(1.0 / REJOIN_TAU, 1.0 / dt, _rejoin)
		v = HandFollow.drive(pos_err, com_vel, tau, dt)
		w = HandFollow.drive(rot_err, target_ang_vel, tau, dt)
	if axial_free:
		# ослабленный хват: вдоль оси рука не держит — тяжесть и трение ладони
		var axis := (-xf.basis.z).normalized()
		var along := (state.linear_velocity + GRAVITY * dt).dot(axis) * exp(-SLIDE_FRICTION / spec.mass * dt)
		v = v.slide(axis) + axis * along
	state.linear_velocity = v
	state.angular_velocity = w
	var raw_block := 0.0
	if is_blocked():
		raw_block = clampf(maxf((pos_err.length() - 0.02) / 0.08, (rot_err.length() - 0.12) / 0.5), 0.0, 1.0)
	block_amount = lerpf(block_amount, raw_block, 0.3)


## Настоящее касание: Jolt сообщает и о телах, которые лишь рядом (импульс 0).
static func _is_touching(state: PhysicsDirectBodyState3D) -> bool:
	for i in range(state.get_contact_count()):
		if state.get_contact_impulse(i).length() > 1e-4:
			return true
	return false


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


# --- Кинематика для оценки и звука ---------------------------------------------
# В руках скорость берётся от движения рук: у тела она скачет от шага к шагу.

func _target_com_velocity() -> Vector3:
	return target_lin_vel + target_ang_vel.cross(target_xform.basis * spec.com_local())


func _moves_with_hands() -> bool:
	return has_target and is_held() and not is_blocked() and not pinned


## Поза, которую видит игрок.
func pose() -> Transform3D:
	return mesh_instance.global_transform if mesh_instance else global_transform


## Скорость центра масс.
func com_velocity() -> Vector3:
	return _target_com_velocity() if _moves_with_hands() else linear_velocity


func spin() -> Vector3:
	return target_ang_vel if _moves_with_hands() else angular_velocity


## Скорость точки оружия, заданной в локальных координатах.
func velocity_at_local(local_point: Vector3) -> Vector3:
	return com_velocity() + spin().cross(pose().basis * (local_point - spec.com_local()))


func world_point(local_point: Vector3) -> Vector3:
	return pose() * local_point


func tip_world() -> Vector3:
	return pose() * spec.tip_point()

class_name Partner
extends Node3D
## Партнёр или противник: манекен с настоящим физическим оружием. Позу задаёт
## режим; оружие идёт за ней силой рук, поэтому при встрече с мечом ученика
## останавливается, а не проходит насквозь. Кисти держатся за оружие.

var app: Node
var body: Mannequin
var weapon: Weapon
var spec: WeaponSpec
var metrics: BodyMetrics
var prev := Transform3D()        # поза оружия в прошлом кадре
var head := Transform3D()
var hands := [Vector3.ZERO, Vector3.ZERO]
var chest := Vector3.FORWARD
var touching := false            # касается оружия ученика в этом кадре
var touch_point := Vector3.ZERO
var trail: BladeTrail

var _target := Transform3D()
var _has_target := false
var _touch_time := 0.0
var _last: Technique.Pose
var _last_place := Transform3D()

const TELEPORT := 0.6            # м за кадр: больше — это перестановка, а не удар


func setup(a: Node, m: BodyMetrics, weapon_id: String) -> void:
	app = a
	metrics = m
	body = Mannequin.new()
	add_child(body)
	body.setup(m, Mannequin.Style.OPPONENT)
	set_weapon(weapon_id)


func set_weapon(weapon_id: String) -> void:
	if weapon and weapon.spec.id == weapon_id:
		return
	drop_weapon()
	weapon = app.call("spawn_weapon", weapon_id, false)
	spec = weapon.spec
	weapon.show_ghost = false
	for side in [HandState.LEFT, HandState.RIGHT]:
		weapon.attach_hand(side, spec.front_u if side == HandState.RIGHT else spec.rear_u, Transform3D())
	weapon.contact.connect(_on_contact)
	_has_target = false


func drop_weapon() -> void:
	if weapon:
		app.call("remove_weapon", weapon)
		weapon = null


func _exit_tree() -> void:
	drop_weapon()


func _on_contact(other: Object, point: Vector3, _impulse: float, _u: float) -> void:
	if other is Weapon and (other as Weapon).owner_is_player:
		touch_point = point
		_touch_time = 0.06


## p — поза в осях place (мир). firm 0..1 — насколько крепко держит оружие.
func show_pose(p: Technique.Pose, place: Transform3D, delta: float, firm := 1.0) -> void:
	_last = p
	_last_place = place
	_touch_time -= delta
	touching = _touch_time > 0.0
	var x := place * p.weapon
	prev = weapon.pose() if _has_target else x
	var jump: bool = not _has_target or _target.origin.distance_to(x.origin) > TELEPORT
	var lin := Vector3.ZERO
	var ang := Vector3.ZERO
	if not jump and delta > 1e-5:
		lin = (x.origin - _target.origin) / delta
		ang = HandFollow.rotation_error(_target.basis, x.basis) / delta
	weapon.set_target(x, lin, ang, HandFollow.Gains.new(260.0 * firm, 38.0 * firm), false, jump)
	if jump:
		weapon.sync_visual()
		prev = x
	_target = x
	_has_target = true
	# кисти — там, где оружие на самом деле
	var fix := weapon.pose() * x.affine_inverse()
	for side in [HandState.LEFT, HandState.RIGHT]:
		var h := place * (p.hands[side] as Transform3D).origin
		hands[side] = fix * h if p.on_weapon[side] else h
	head = place * Technique.head_of(p, metrics)
	chest = place.basis * -p.root.basis.z
	var toes := [place.basis * Instructor._toe(p, 0), place.basis * Instructor._toe(p, 1)]
	body.set_feet(place * (p.feet[0] as Vector3), place * (p.feet[1] as Vector3), toes[0], toes[1])
	body.pose(head, hands[0], hands[1], chest, delta, place.origin.y)


## Замереть в последней позе (открыто меню).
func hold(delta: float) -> void:
	if _last:
		show_pose(_last, _last_place, delta)


func zones() -> Array[Dictionary]:
	return BodyZones.build(head, hands, metrics, chest, 0.0)

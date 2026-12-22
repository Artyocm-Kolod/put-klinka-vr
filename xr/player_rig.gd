class_name PlayerRig
extends XROrigin3D
## Риг игрока в VR: камера, два контроллера (позы grip и aim), чтение кнопок
## в HandState, вибрация, поворот рывком, перецентровка.

var camera: XRCamera3D
var grip_nodes: Array[XRController3D] = []
var aim_nodes: Array[XRController3D] = []
var hands: Array[HandState] = [HandState.new(HandState.LEFT), HandState.new(HandState.RIGHT)]
var snap_turn_enabled := true
var _turn_latched := false
var _prev_local: Array = [null, null]   # поза контроллера в осях рига, прошлый кадр


func _ready() -> void:
	process_priority = -100      # первым в кадре: остальные берут уже свежие руки
	camera = XRCamera3D.new()
	camera.name = "Camera"
	camera.near = 0.03
	camera.far = 120.0
	add_child(camera)
	for side in [HandState.LEFT, HandState.RIGHT]:
		var tracker := &"left_hand" if side == HandState.LEFT else &"right_hand"
		var g := XRController3D.new()
		g.name = "Grip%d" % side
		g.tracker = tracker
		g.pose = &"grip"
		add_child(g)
		grip_nodes.append(g)
		var a := XRController3D.new()
		a.name = "Aim%d" % side
		a.tracker = tracker
		a.pose = &"aim"
		add_child(a)
		aim_nodes.append(a)


func get_hand(side: int) -> HandState:
	return hands[side]


func head_xform() -> Transform3D:
	return camera.global_transform


## Имена поз в трекере зависят от карты действий OpenXR («grip» или
## «grip_pose»): берём то, что реально есть у трекера.
const GRIP_POSES: Array[StringName] = [&"grip", &"grip_pose"]
const AIM_POSES: Array[StringName] = [&"aim", &"aim_pose"]


static func _resolve_pose(c: XRController3D, candidates: Array[StringName]) -> void:
	if c.get_has_tracking_data():
		return
	var tracker := XRServer.get_tracker(c.tracker) as XRPositionalTracker
	if tracker == null:
		return
	for name in candidates:
		if tracker.has_pose(name):
			if c.pose != name:
				c.pose = name
			return


## Скорость руки — по изменению позы внутри рига: не зависит от того, в каких
## осях её отдаёт система, и не скачет при повороте игрока рывком.
func _update_velocity(h: HandState, local: Transform3D, delta: float) -> void:
	var prev: Variant = _prev_local[h.side]
	_prev_local[h.side] = local if h.tracked else null
	if prev == null or not h.tracked or delta < 1e-5:
		h.lin_vel = Vector3.ZERO
		h.ang_vel = Vector3.ZERO
		return
	var b := global_transform.basis
	var lin := b * ((local.origin - (prev as Transform3D).origin) / delta)
	var ang := b * (HandFollow.rotation_error((prev as Transform3D).basis, local.basis) / delta)
	h.lin_vel = h.lin_vel.lerp(lin, 0.6)
	h.ang_vel = h.ang_vel.lerp(ang, 0.6)


func _process(delta: float) -> void:
	for side in [HandState.LEFT, HandState.RIGHT]:
		var h: HandState = hands[side]
		var g: XRController3D = grip_nodes[side]
		var a: XRController3D = aim_nodes[side]
		_resolve_pose(g, GRIP_POSES)
		_resolve_pose(a, AIM_POSES)
		h.tracked = g.get_has_tracking_data()
		h.xform = g.global_transform
		h.aim = a.global_transform if a.get_has_tracking_data() else g.global_transform
		_update_velocity(h, g.transform, delta)
		h.grip = g.get_float(&"grip")
		h.trigger = g.get_float(&"trigger")
		h.stick = g.get_vector2(&"primary")
		h.ax = g.is_button_pressed(&"ax_button")
		h.by = g.is_button_pressed(&"by_button")
		h.menu = g.is_button_pressed(&"menu_button")
		h.stick_click = g.is_button_pressed(&"primary_click")
		h.update_edges()
	_send_haptics()
	_snap_turn()


func _send_haptics() -> void:
	for side in [HandState.LEFT, HandState.RIGHT]:
		var h: HandState = hands[side]
		if h.haptic_amp > 0.01:
			grip_nodes[side].trigger_haptic_pulse(&"haptic", h.haptic_freq, clampf(h.haptic_amp, 0.0, 1.0), maxf(h.haptic_dur, 0.01), 0.0)
		h.haptic_amp = 0.0


func _snap_turn() -> void:
	if not snap_turn_enabled:
		return
	# поворот — стиком неведущей руки, чтобы не мешать работе оружием
	var side := HandState.LEFT if not Store.is_left_handed() else HandState.RIGHT
	var x := hands[side].stick.x
	if absf(x) > 0.75 and not _turn_latched:
		_turn_latched = true
		rotate_around_head(-signf(x) * deg_to_rad(45.0))
	elif absf(x) < 0.3:
		_turn_latched = false


func rotate_around_head(angle: float) -> void:
	var pivot := camera.global_position
	pivot.y = global_position.y
	var t := Transform3D(Basis(Vector3.UP, angle), Vector3.ZERO)
	global_transform = Transform3D.IDENTITY.translated(pivot) * t * Transform3D.IDENTITY.translated(-pivot) * global_transform


## Поставить игрока так, чтобы голова оказалась над точкой spot и смотрела вдоль forward.
func place_player(spot: Vector3, forward: Vector3) -> void:
	var head := camera.global_transform
	var cur_fwd := BodyMetrics.head_forward(head)
	var want := forward
	want.y = 0.0
	want = want.normalized()
	var angle := cur_fwd.signed_angle_to(want, Vector3.UP)
	rotate_around_head(angle)
	var head_pos := camera.global_position
	var shift := spot - head_pos
	shift.y = 0.0
	global_position += shift


func recenter() -> void:
	XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, true)

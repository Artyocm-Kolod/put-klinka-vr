class_name DesktopRig
extends Node3D
## Режим без шлема (отладка на ПК и автотесты). Камера на высоте глаз,
## руки задаются мышью/клавишами или скриптом (бот), интерфейс тот же,
## что у PlayerRig: get_hand(), head_xform(), place_player(), recenter().
##
## Управление: ПКМ — обзор; ЛКМ + мышь — двигать правую руку; колесо —
## ближе/дальше; Q/E — хват левой/правой; Пробел — курок правой;
## Tab — меню (кнопка меню левой руки); 1 — пробный удар сверху.

var camera: Camera3D
var hands: Array[HandState] = [HandState.new(HandState.LEFT), HandState.new(HandState.RIGHT)]
var scripted := false                     # позы задаёт внешний скрипт
var eye_height := 1.64
var _yaw := 0.0
var _pitch := -0.15
var _hand_local: Array[Transform3D] = []
var _prev_xf: Array[Transform3D] = []
var _swing_t := -1.0
var _keys := {}


func _ready() -> void:
	process_priority = -100
	camera = Camera3D.new()
	camera.fov = 80.0
	camera.near = 0.03
	camera.far = 120.0
	add_child(camera)
	camera.position = Vector3(0, eye_height, 0)
	# стойка тюдан: правая рука у цубы, левая у касиры, клинок вперёд-вверх
	var b := Basis(Vector3.RIGHT, deg_to_rad(35.0))
	_hand_local = [
		Transform3D(b, Vector3(0.0, -0.58, -0.30)),
		Transform3D(b, Vector3(0.0, -0.49, -0.43)),
	]
	_prev_xf = [Transform3D(), Transform3D()]
	for h in hands:
		h.tracked = true


func get_hand(side: int) -> HandState:
	return hands[side]


func head_xform() -> Transform3D:
	return camera.global_transform


func set_hand_xform(side: int, xf: Transform3D) -> void:
	scripted = true
	hands[side].xform = xf
	hands[side].aim = xf


func _unhandled_input(event: InputEvent) -> void:
	if scripted:
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_yaw -= mm.relative.x * 0.004
			_pitch = clampf(_pitch - mm.relative.y * 0.004, -1.4, 1.4)
		elif mm.button_mask & MOUSE_BUTTON_MASK_LEFT:
			var t := _hand_local[HandState.RIGHT]
			t.origin += Vector3(mm.relative.x, -mm.relative.y, 0.0) * 0.0015
			_hand_local[HandState.RIGHT] = t
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var d := -0.02 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 0.02
			for i in range(2):
				var t := _hand_local[i]
				t.origin.z += d
				_hand_local[i] = t
	elif event is InputEventKey:
		var k := event as InputEventKey
		_keys[k.keycode] = k.pressed
		if k.pressed and k.keycode == KEY_1:
			_swing_t = 0.0


func _process(delta: float) -> void:
	camera.rotation = Vector3(_pitch, _yaw, 0.0)
	if not scripted:
		var head := Transform3D(Basis(Vector3.UP, _yaw), camera.global_position)
		var swing := Basis()
		if _swing_t >= 0.0:
			_swing_t += delta
			var a := sin(clampf(_swing_t / 0.45, 0.0, 1.0) * PI) * 1.6
			swing = Basis(Vector3.RIGHT, -a)
			if _swing_t > 0.45:
				_swing_t = -1.0
		for i in range(2):
			var lx := _hand_local[i]
			hands[i].xform = head * Transform3D(swing * lx.basis, swing * lx.origin)
			hands[i].aim = hands[i].xform
		hands[HandState.LEFT].grip = 1.0 if _keys.get(KEY_Q, false) else 0.0
		hands[HandState.RIGHT].grip = 1.0 if _keys.get(KEY_E, false) else 0.0
		hands[HandState.RIGHT].trigger = 1.0 if _keys.get(KEY_SPACE, false) else 0.0
		hands[HandState.LEFT].menu = _keys.get(KEY_TAB, false)
		hands[HandState.LEFT].stick = Vector2(
			float(_keys.get(KEY_D, false)) - float(_keys.get(KEY_A, false)),
			float(_keys.get(KEY_W, false)) - float(_keys.get(KEY_S, false)))
	for i in range(2):
		var h := hands[i]
		if delta > 0.0:
			h.lin_vel = (h.xform.origin - _prev_xf[i].origin) / delta
			h.ang_vel = HandFollow.rotation_error(_prev_xf[i].basis, h.xform.basis) / delta
		_prev_xf[i] = h.xform
		h.update_edges()
		h.haptic_amp = 0.0


func place_player(spot: Vector3, forward: Vector3) -> void:
	# как в шлеме: над точкой оказывается голова, а не начало рига
	var shift := spot - camera.global_position
	global_position = Vector3(global_position.x + shift.x, 0.0, global_position.z + shift.z)
	var f := forward
	f.y = 0.0
	_yaw = atan2(-f.x, -f.z)


func rotate_around_head(angle: float) -> void:
	_yaw += angle


func recenter() -> void:
	pass

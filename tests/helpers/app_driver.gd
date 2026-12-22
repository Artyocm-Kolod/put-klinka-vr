class_name AppDriver
extends Node
## Водит настоящее приложение без шлема: ставит голову и контроллеры так,
## как стоял бы ученик, выполняющий технику. Время — настоящее.

var app: Node3D
var student: TestStudent
var t := 0.0
var playing := false
var _last_u := {}
var iai := false                 # свободная рука держит ножны, меч берётся из них
var _role := {}                  # сторона -> что держит: меч, ножны, ничего
var _pause := {}
var follow := Callable()         # чужие часы: функция, дающая время техники


func setup(a: Node3D) -> void:
	app = a
	process_priority = -200      # до рига: он читает руки этого кадра
	app.rig._pitch = 0.0
	app.rig._yaw = 0.0
	app.rig.scripted = true


func use(id: String, props := {}) -> void:
	_use(TestStudent.of(id, Store.is_left_handed()), props)


## Готовая техника вместо записи из библиотеки (роль ученика в парной форме).
func use_technique(tech: Technique) -> void:
	var s := TestStudent.new()
	s.technique = tech
	s.metrics.left_handed = Store.is_left_handed()
	s.spec = WeaponSpec.make(tech.weapon)
	_use(s, {})


func _use(s: TestStudent, props: Dictionary) -> void:
	student = s
	student.metrics = app.metrics
	student.place = (app.mode as StageMode).stage
	for k in props:
		student.set(k, props[k])
	t = 0.0
	playing = false
	iai = false
	_last_u = {}


## Форма иай: руки сами берут рукоять и ножны, когда этого требует эталон.
func use_iai(form: IaiForm) -> void:
	use_technique(form.me)
	iai = true
	_role = {}
	_pause = {}


## Взять меч обеими руками: руки приходят к мечу, а не наоборот.
func grab_sword() -> void:
	student = null
	for side in [HandState.LEFT, HandState.RIGHT]:
		app.rig.get_hand(side).grip = 0.0
		app.rig.get_hand(side).trigger = 0.0
	for i in range(3):
		await get_tree().process_frame
	(app.mode as StageMode).offer_sword()
	var w: Weapon = (app.mode as StageMode).find_sword()
	var x := w.global_transform
	for side in [HandState.LEFT, HandState.RIGHT]:
		app.rig.set_hand_xform(side, Transform3D(x.basis, x * WeaponSpec.point_at(_home(w.spec.kind, side))))
	for i in range(2):
		await get_tree().process_frame
	for side in [HandState.LEFT, HandState.RIGHT]:
		app.rig.get_hand(side).grip = 1.0
	for i in range(3):
		await get_tree().process_frame


## Обычное место руки на оружии; у левши стороны меняются.
static func _home(kind: String, side: int) -> float:
	var own := side if not Store.is_left_handed() else 1 - side
	return float(Technique.defaults_for(kind)["grip"]["left" if own == HandState.LEFT else "right"])


func press(button: String) -> void:
	var h: HandState = app.rig.get_hand(HandState.RIGHT)
	h.set(button, true)
	for i in range(2):
		await get_tree().process_frame
	h.set(button, false)
	await get_tree().process_frame


func _process(delta: float) -> void:
	if student == null:
		return
	if follow.is_valid():
		t = float(follow.call())
	elif playing:
		t = minf(t + delta * student.speed, student.technique.duration())
	var x := student.at(t)
	var p := student.technique.sample(t, student.metrics)
	app.rig.camera.global_position = (x[1] as Transform3D).origin
	var w: Transform3D = x[0]
	var glaive := student.technique.weapon == "glaive"
	if iai:
		_iai_hands(p, w)
		return
	for side in [HandState.LEFT, HandState.RIGHT]:
		var u: float = p.grips.get(side, _home(student.technique.weapon, side))
		var h := Transform3D(w.basis, w * WeaponSpec.point_at(u))
		if glaive:
			# рука снята — отпускает, едет по древку — ослабляет хват курком
			var on: bool = p.on_weapon[side]
			var state: HandState = app.rig.get_hand(side)
			state.grip = 1.0 if on else 0.0
			state.trigger = 1.0 if on and absf(u - float(_last_u.get(side, u))) > 1e-4 else 0.0
			_last_u[side] = u
			if not on:
				h = student.place * (p.hands[side] as Transform3D)
		app.rig.set_hand_xform(side, h)


func _iai_hands(p: Technique.Pose, w: Transform3D) -> void:
	var koi := HandState.RIGHT if Store.is_left_handed() else HandState.LEFT
	for side in [HandState.LEFT, HandState.RIGHT]:
		var role := "меч" if p.on_weapon[side] else ("ножны" if side == koi else "")
		if role != _role.get(side):
			_role[side] = role
			_pause[side] = 2         # разжать кулак и взять другое
		_pause[side] = maxi(int(_pause[side]) - 1, 0)
		var h: Transform3D = student.place * (p.hands[side] as Transform3D)
		var ready: bool = role == "меч" or role == "ножны" and ((app.mode as IaiMode)._hold or (app.mode as IaiMode).saya.can_hold(h.origin))
		(app.rig.get_hand(side) as HandState).grip = 1.0 if ready and _pause[side] == 0 else 0.0
		if role == "меч":
			h = Transform3D(w.basis, w * WeaponSpec.point_at(p.grips[side]))
		app.rig.set_hand_xform(side, h)


## Постоять в исходной стойке, выполнить технику, постоять в конце.
func perform() -> void:
	t = 0.0
	playing = false
	await get_tree().create_timer(0.8).timeout
	playing = true
	while student and t < student.technique.duration():
		await get_tree().process_frame
	playing = false


func wait_for(cond: Callable, timeout := 5.0) -> bool:
	var left := timeout
	while left > 0.0:
		if cond.call():
			return true
		await get_tree().process_frame
		left -= get_process_delta_time()
	return false

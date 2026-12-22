class_name AppDriver
extends Node
## Водит настоящее приложение без шлема: ставит голову и контроллеры так,
## как стоял бы ученик, выполняющий технику. Время — настоящее.

var app: Node3D
var student: TestStudent
var t := 0.0
var playing := false


func setup(a: Node3D) -> void:
	app = a
	process_priority = -200      # до рига: он читает руки этого кадра
	app.rig._pitch = 0.0
	app.rig._yaw = 0.0
	app.rig.scripted = true


func use(id: String, props := {}) -> void:
	student = TestStudent.of(id, Store.is_left_handed())
	student.metrics = app.metrics
	student.place = (app.mode as StageMode).stage
	for k in props:
		student.set(k, props[k])
	t = 0.0
	playing = false


## Взять меч обеими руками: руки приходят к мечу, а не наоборот.
func grab_sword() -> void:
	var w: Weapon = (app.mode as StageMode).find_sword()
	var x := w.global_transform
	for side in [HandState.LEFT, HandState.RIGHT]:
		var front: bool = (side == HandState.RIGHT) != Store.is_left_handed()
		app.rig.set_hand_xform(side, Transform3D(x.basis, x * WeaponSpec.point_at(-0.055 if front else -0.215)))
	for i in range(2):
		await get_tree().process_frame
	for side in [HandState.LEFT, HandState.RIGHT]:
		app.rig.get_hand(side).grip = 1.0
	for i in range(3):
		await get_tree().process_frame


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
	if playing:
		t = minf(t + delta * student.speed, student.technique.duration())
	var x := student.at(t)
	var p := student.technique.sample(t, student.metrics)
	app.rig.camera.global_position = (x[1] as Transform3D).origin
	var w: Transform3D = x[0]
	for side in [HandState.LEFT, HandState.RIGHT]:
		var u: float = p.grips.get(side, -0.055 if (side == HandState.RIGHT) != Store.is_left_handed() else -0.215)
		app.rig.set_hand_xform(side, Transform3D(w.basis, w * WeaponSpec.point_at(u)))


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

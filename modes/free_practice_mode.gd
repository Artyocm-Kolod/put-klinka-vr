class_name FreePracticeMode
extends GameMode
## Свободная практика: зеркало с аватаром, оружие на стойках, звук и
## вибрация. Показывает скорость рабочей части клинка и хасудзи последнего
## взмаха — удобная обратная связь даже без урока.

var _tracker := SwingTracker.new()
var _info: Label3D


func _init() -> void:
	id = "free"
	title = "Свободная практика"


func enter(a: Node) -> void:
	super.enter(a)
	_info = Label3D.new()
	_info.font = UITheme.font()
	_info.font_size = 40
	_info.pixel_size = 0.0012
	_info.outline_size = 8
	_info.modulate = UITheme.TEXT
	_info.text = ""
	var hall: Hall = app.get("hall")
	_info.position = Vector3(hall.mirror_x1 + 0.55, 1.9, hall.z_min + 0.05)
	app.add_child(_info)
	app.call("show_notice", "Свободная практика. Возьмите меч со стойки справа.", 4.0)


func exit() -> void:
	if _info:
		_info.queue_free()


func tick(delta: float) -> void:
	var grab: GrabController = app.get("grab")
	var w: Weapon = null
	for s in [HandState.RIGHT, HandState.LEFT]:
		if grab.weapon_in(s):
			w = grab.weapon_in(s)
			break
	if w == null:
		return
	var st := BladeMath.monouchi_state(w.spec, w.global_transform, w.linear_velocity, w.angular_velocity)
	var res := _tracker.feed(st, delta)
	if not res.is_empty():
		_report(res)


func _report(res: Dictionary) -> void:
	var angle := float(res["mean_hasuji"])
	_info.text = "Последний взмах\nскорость %.1f м/с\nхасудзи %.0f° — %s" % [float(res["peak_speed"]), angle, str(res["verdict"])]
	_info.modulate = UITheme.GOOD if angle < 15.0 else (UITheme.GOLD if angle < 30.0 else UITheme.BAD)

class_name CalibrationMode
extends GameMode
## Калибровка при первом запуске: рост, длина рук, ведущая рука.
## Шаги: 1) встать прямо и нажать курок; 2) Т-поза и курок;
## 3) выбрать ведущую руку курком этой руки.

enum Step { INTRO, HEIGHT, TPOSE, HAND, DONE }

var step := Step.INTRO
var panel: Panel3D
var _eye_samples := PackedFloat32Array()
var _span := 0.0
var _hold := 0.0
var _hint: Label
var _body: Label
var _result: BodyMetrics


func _init() -> void:
	id = "calibration"
	title = "Калибровка"


func enter(a: Node) -> void:
	super.enter(a)
	panel = Panel3D.new()
	app.add_child(panel)
	panel.setup(Vector2i(1000, 560), 0.8)
	_build_ui()
	_set_step(Step.INTRO)


func exit() -> void:
	if panel:
		panel.queue_free()


func blocks_menu() -> bool:
	return true


func _build_ui() -> void:
	var root := UIKit.panel()
	var v := UIKit.vbox(16)
	v.add_child(UIKit.title("Калибровка", "Эталоны техник подстраиваются под ваш рост и руки"))
	_body = UIKit.label("", 32)
	v.add_child(_body)
	_hint = UIKit.label("", 28, UITheme.GOLD)
	v.add_child(_hint)
	root.add_child(v)
	panel.set_content(root)


func _set_step(s: Step) -> void:
	step = s
	_hold = 0.0
	match s:
		Step.INTRO:
			_body.text = "Встаньте в центре свободного места. Нужен круг диаметром около 2,5 м.\nНажмите курок любой рукой, чтобы начать."
			_hint.text = ""
		Step.HEIGHT:
			_eye_samples.clear()
			_body.text = "1/3. Встаньте прямо, смотрите вперёд, руки опущены.\nЗажмите курок и держите 1 секунду."
			_hint.text = ""
		Step.TPOSE:
			_body.text = "2/3. Разведите руки в стороны на уровне плеч (Т-поза).\nЗажмите оба курка и держите 1 секунду."
			_hint.text = ""
		Step.HAND:
			_body.text = "3/3. Какой рукой вы держите меч у цубы (ведущая рука)?\nНажмите курок этой рукой."
			_hint.text = ""
		Step.DONE:
			var m := _result
			_body.text = "Готово!\nРост: %.0f см · длина руки: %.0f см · ведущая рука: %s" % [m.height * 100.0, m.get_arm_length() * 100.0, "левая" if m.left_handed else "правая"]
			_hint.text = "Нажмите курок, чтобы продолжить. Повторить калибровку можно в меню."


func tick(delta: float) -> void:
	var rig: Node = app.get("rig")
	var head: Transform3D = rig.call("head_xform")
	var left: HandState = rig.call("get_hand", HandState.LEFT)
	var right: HandState = rig.call("get_hand", HandState.RIGHT)
	if panel and not panel.visible:
		panel.set_active(true)
	if panel:
		var fwd := BodyMetrics.head_forward(head)
		var want := head.origin + fwd * 1.1 + Vector3.UP * -0.1
		if panel.global_position.distance_to(want) > 0.35 or step == Step.INTRO:
			panel.place_in_front(head, 1.1, -0.1)
	var origin_y: float = (rig as Node3D).global_position.y
	match step:
		Step.INTRO:
			if left.trigger_pressed or right.trigger_pressed:
				_set_step(Step.HEIGHT)
		Step.HEIGHT:
			if left.trigger_down or right.trigger_down:
				_eye_samples.append(head.origin.y - origin_y)
				_hold += delta
				_hint.text = "Замер… %.0f%%" % (minf(_hold, 1.0) * 100.0)
				if _hold >= 1.0:
					_set_step(Step.TPOSE)
			else:
				_hold = 0.0
				_eye_samples.clear()
		Step.TPOSE:
			var height := CalibrationLogic.height_from_eye_samples(_eye_samples)
			var problem := CalibrationLogic.check_tpose(left.xform.origin, right.xform.origin, head.origin, height)
			if left.trigger_down and right.trigger_down:
				if problem != "":
					_hint.text = problem
					_hold = 0.0
				else:
					_hold += delta
					_span = maxf(_span, left.xform.origin.distance_to(right.xform.origin))
					_hint.text = "Замер… %.0f%%" % (minf(_hold, 1.0) * 100.0)
					if _hold >= 1.0:
						_set_step(Step.HAND)
			else:
				_hold = 0.0
				_span = 0.0
				_hint.text = problem
		Step.HAND:
			if left.trigger_pressed or right.trigger_pressed:
				var lefty := left.trigger_pressed and not right.trigger_pressed
				_result = CalibrationLogic.build_metrics(_eye_samples, _span, lefty)
				Store.set_body_metrics(_result)
				app.call("on_settings_changed")
				Sfx.play_ui("ui_ok")
				_set_step(Step.DONE)
		Step.DONE:
			if left.trigger_pressed or right.trigger_pressed:
				app.call("finish_calibration")

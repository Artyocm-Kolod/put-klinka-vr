class_name LessonMode
extends StageMode
## Разбор техники: призрак показывает, ученик повторяет, программа ставит
## оценку и называет 1–3 главные ошибки.
##
## A/X — показ и пауза, B/Y — начать или закончить попытки. После оценки
## следующая попытка начинается сама, когда меч вернулся в исходную стойку.

enum Stage { DEMO, TRY }

const REARM := 1.3               # с после оценки до новой попытки

var technique_id := "chudan"
var technique: Technique
var state := Stage.DEMO
var instructor: Instructor
var recorder := AttemptRecorder.new()
var hold := HoldEvaluator.new()
var panel: Panel3D
var last_result: Dictionary = {}

var _guide: MeshInstance3D       # призрачный меч в исходной позе у ученика
var _guide_mat: StandardMaterial3D
var _guide_marks: GripMarks
var _own_marks: GripMarks        # кольца на оружии ученика: куда ставить руки
var _trail: BladeTrail           # след удара ученика
var _ideal: BladeTrail           # та же дуга по эталону
var _status: Label
var _result: RichTextLabel
var _play_btn: Button
var _try_btn: Button
var _rearm := 0.0
var _task := -1
var _task_out: Dictionary = {}
var _was := AttemptRecorder.State.WAIT


func _init() -> void:
	id = "lesson"
	title = "Разбор техники"


func enter(a: Node) -> void:
	weapon_kind = TechniqueLibrary.shared().get_technique(technique_id).weapon
	super.enter(a)
	_guide = MeshInstance3D.new()
	_guide.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_guide_mat = (WeaponMaterials.get_mat("ghost") as StandardMaterial3D).duplicate()
	_guide.material_override = _guide_mat
	_guide.visible = false
	app.add_child(_guide)
	_guide_marks = GripMarks.new()
	_guide.add_child(_guide_marks)
	_own_marks = GripMarks.new()
	_own_marks.visible = false
	app.add_child(_own_marks)
	_trail = BladeTrail.new()
	app.add_child(_trail)
	_ideal = BladeTrail.new()
	app.add_child(_ideal)
	panel = make_panel(Vector2i(1000, 1060), 1.05)
	open(technique_id)


func exit() -> void:
	_finish_task()
	for n in [instructor, _guide, _own_marks, _trail, _ideal, panel]:
		if n:
			n.queue_free()


func refresh() -> void:
	super.refresh()
	if panel:
		open(technique_id)


func world_changed() -> void:
	super.world_changed()
	if instructor:
		instructor.global_transform = stage
		_place_panel(panel)


## Открыть технику: призрак, эталон, панель.
func open(tid: String) -> void:
	_finish_task()
	technique_id = tid
	technique = TechniqueLibrary.shared().get_technique(tid, left_handed)
	switch_weapon(technique.weapon)
	var need := str(technique.data.get("variant", ""))
	if need != "" and spec.id != need:
		# зацепы делают глефой с крюком: выдаём её вместо обычной
		app.call_deferred("set_weapon_variant", "%s_variant" % weapon_kind, need)
	if instructor:
		instructor.queue_free()
	instructor = Instructor.new()
	app.add_child(instructor)
	instructor.global_transform = stage
	instructor.setup(metrics, spec)
	instructor.view = str(Store.get_setting("lesson_view", "back"))
	instructor.show_technique(technique)
	instructor.player.speed = float(Store.get_setting("lesson_speed", 0.5))
	recorder.setup(technique, metrics, spec)
	hold.setup(recorder.ref, metrics)
	_guide.mesh = WeaponMesh.build(spec)
	_ideal.build_reference(technique, metrics, spec, Color(0.75, 0.85, 1.0, 0.35), 1.0)
	_ideal.visible = false
	_trail.clear()
	last_result = {}
	_build_panel()
	set_state(Stage.DEMO)


func set_state(s: Stage) -> void:
	_finish_task()
	state = s
	_guide.visible = false
	_own_marks.visible = false
	_rearm = 0.0
	recorder.reset()
	hold.reset()
	_was = AttemptRecorder.State.WAIT
	instructor.caption_text = ""
	if s == Stage.DEMO:
		instructor.set_view(instructor.view)
		instructor.player.restart()
		_set_status("Смотрите показ. B или Y — попробовать самому.")
	else:
		_trail.clear()
		_ideal.visible = false
		instructor.player.playing = false
		instructor.player.time = technique.duration() if is_hold() else 0.0
		instructor.apply_pose()
	_try_btn.text = "Повторить самому" if s == Stage.DEMO else "Закончить попытки"
	_sync_play()


func is_hold() -> bool:
	return technique.practice_mode() == "hold"


# --- Кадр ------------------------------------------------------------------------

func tick(delta: float) -> void:
	if app.get("menu_open"):
		return
	var w := keep_sword(delta)
	_poll_task()
	if button_a():
		if state == Stage.TRY:
			set_state(Stage.DEMO)
		else:
			_toggle_play()
	if button_b():
		set_state(Stage.TRY if state == Stage.DEMO else Stage.DEMO)
	if state == Stage.DEMO:
		instructor.tick(delta)
		_follow_self_view()
		return
	if is_hold():
		_tick_hold(w, delta)
	else:
		_tick_attempt(w, delta)
	_show_own_marks(w)


## Ракурс «на себе»: призрачный меч держится там, где стоит ученик.
func _follow_self_view() -> void:
	if instructor.view != "self":
		return
	var body := metrics.body_frame(head(), AttemptRecorder.resolve_forward(head(), forward()))
	instructor.global_transform = Transform3D(body.basis, Vector3(body.origin.x, 0.0, body.origin.z))


## Кольца на оружии ученика: где руки должны быть прямо сейчас.
func _show_own_marks(w: Weapon) -> void:
	_own_marks.visible = w != null and spec.free_grip
	if not _own_marks.visible:
		return
	_own_marks.global_transform = w.pose()
	var at := technique.duration() if is_hold() else 0.0
	if recorder.state == AttemptRecorder.State.MOVING:
		at = recorder.ref.frames[recorder.ref_index].t
	_own_marks.show_grips(technique.sample(at, metrics).grips)


func _show_guide(pose_time: float, q: float) -> void:
	var p := technique.sample(pose_time, metrics)
	_guide.visible = true
	_guide.global_transform = recorder.start_frame * p.weapon
	_guide_marks.show_grips(p.grips if spec.free_grip else {})
	_guide_mat.albedo_color = Color(1.0, 0.75, 0.35, 0.3).lerp(Color(0.4, 1.0, 0.6, 0.4), clampf(inverse_lerp(0.3, 0.7, q), 0.0, 1.0))


func _tick_attempt(w: Weapon, delta: float) -> void:
	if _task >= 0:
		return
	if _rearm > 0.0:
		_rearm -= delta
		if _rearm <= 0.0:
			recorder.reset()
			_was = AttemptRecorder.State.WAIT
		return
	var xf: Variant = null
	if w:
		xf = w.pose()
	var st := recorder.feed(delta, xf, head(), forward(), 0.0, held_grips(w))
	match st:
		AttemptRecorder.State.WAIT:
			_show_guide(0.0, float(recorder.match_info["q"]))
			var hint := str(recorder.match_info["hint"])
			_set_status("Встаньте в исходную стойку: совместите %s с контуром.\n%s" % [weapon_word(), hint])
			instructor.caption_text = "Исходная стойка\n%s" % hint
			instructor.player.time = 0.0
			instructor.apply_pose()
		AttemptRecorder.State.READY:
			_guide.visible = false
			if _was != st:
				Sfx.play_ui("metronome")
				buzz(0.4, 0.05)
				_set_status("Готово. Начинайте, когда удобно.")
				instructor.caption_text = "Начинайте"
				instructor.apply_pose()
		AttemptRecorder.State.MOVING:
			if _was != st:
				_guide.visible = false
				_trail.clear()
				_ideal.visible = false
				_set_status("Идёт запись…")
				instructor.caption_text = " "
			_live_feedback(w)
		AttemptRecorder.State.DONE:
			_start_scoring()
	_was = st


## Призрак идёт вместе с учеником, след окрашен по ошибке, плашмя — вибрация.
func _live_feedback(w: Weapon) -> void:
	var f := recorder.last_frame()
	instructor.player.time = recorder.ref.frames[recorder.ref_index].t
	instructor.apply_pose()
	if recorder.footwork or w == null:
		return
	var verdict := recorder.live_verdict()
	if verdict == AttemptRecorder.Verdict.FLAT:
		buzz(0.25, 0.02)
	var c := UITheme.GOOD
	if verdict == AttemptRecorder.Verdict.WARN:
		c = UITheme.GOLD
	elif verdict != AttemptRecorder.Verdict.OK:
		c = UITheme.BAD
	var x := w.pose()
	_trail.add(x * spec.edge_point(lerpf(spec.edge_u0, spec.edge_u1, 0.6)), x * spec.tip_point(), Color(c, 0.6))


# --- Оценка: считается в фоне, чтобы кадр не дёрнулся ------------------------------

func _start_scoring() -> void:
	var t := technique
	var ref := recorder.ref
	var frames := recorder.frames
	var m := metrics
	var use_step := bool(Store.get_setting("score_step", true))
	var out := {}
	_task_out = out
	_ideal.global_transform = recorder.start_frame
	_task = WorkerThreadPool.add_task(func() -> void:
		out["result"] = TechniqueScorer.evaluate(t, ref, frames, m, use_step))
	_set_status("Считаю…")


func _poll_task() -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_finish_task()
		if _task_out.has("result"):
			_show_result(_task_out["result"])
			_ideal.visible = not recorder.footwork
			_ideal.set_now(-10.0)
			_rearm = REARM


func _finish_task() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _show_result(res: Dictionary) -> void:
	last_result = res
	var score := float(res["score"])
	Store.record_attempt(technique_id, score, technique.side, res["measures"])
	Sfx.play_ui("point" if score >= 75.0 else ("ui_ok" if score >= 55.0 else "ui_bad"))
	_result.text = result_text(res)
	var tip := "Чисто!"
	if not (res["errors"] as Array).is_empty():
		tip = str(res["errors"][0]["text"])
	instructor.caption_text = "%.0f — %s\n%s" % [score, TechniqueScorer.grade(score), tip]
	instructor.apply_pose()
	_set_status("Вернитесь в исходную стойку — новая попытка начнётся сама.")


func result_text(res: Dictionary) -> String:
	var score := float(res["score"])
	var col := UITheme.GOOD if score >= 75.0 else (UITheme.GOLD if score >= 55.0 else UITheme.BAD)
	var s := "[font_size=44][color=#%s]%.0f — %s[/color][/font_size]\n" % [col.to_html(false), score, TechniqueScorer.grade(score)]
	if (res["errors"] as Array).is_empty():
		s += "Ошибок нет: держите тот же темп.\n"
	var n := 1
	for e in res["errors"]:
		var d := str(e["detail"])
		s += "[b]%d.[/b] %s%s\n" % [n, e["text"], " [color=#%s](%s)[/color]" % [UITheme.TEXT_DIM.to_html(false), d] if d != "" else ""]
		n += 1
	var row := PackedStringArray()
	for p in res["parts"]:
		row.append("%s %.0f" % [TechniqueScorer.part_title(p, spec != null and spec.free_grip), float(res["parts"][p]) * 100.0])
	s += "[color=#%s]%s[/color]" % [UITheme.TEXT_DIM.to_html(false), " · ".join(row)]
	return s


# --- Урок стойки -------------------------------------------------------------------

func _tick_hold(w: Weapon, delta: float) -> void:
	if w == null:
		_set_status("Возьмите %s перед собой." % weapon_word())
		_guide.visible = false
		return
	var f := recorder.observe(delta, w.pose(), head(), forward(), 0.0, held_grips(w))
	if hold.done:
		_rearm -= delta
		if _rearm <= 0.0 and float(PoseCheck.compare(f, hold.target, metrics.height, spec.reach_k)["q"]) < 0.5:
			hold.reset()
		return
	var passed := hold.feed(f, delta)
	_show_guide(technique.duration(), float(hold.info["q"]))
	if passed:
		var score := hold.score()
		_guide.visible = false
		_rearm = REARM
		Store.record_attempt(technique_id, score, technique.side, {})
		Sfx.play_ui("point")
		buzz(0.5, 0.08)
		last_result = {"score": score, "errors": [], "parts": {}, "measures": {}}
		_result.text = result_text(last_result)
		instructor.caption_text = "%.0f — стойка засчитана" % score
		_set_status("Опустите %s и встаньте в стойку ещё раз." % weapon_word())
	elif hold.held > 0.0:
		instructor.caption_text = "Держите… %.1f с" % maxf(HoldEvaluator.NEED - hold.held, 0.0)
		_set_status("Верно, держите. %s" % hold.info["hint"])
	else:
		instructor.caption_text = str(hold.info["hint"])
		_set_status("Совместите %s с контуром.\n%s" % [weapon_word(), hold.info["hint"]])
	instructor.apply_pose()


# --- Панель -----------------------------------------------------------------------

func _build_panel() -> void:
	var root := UIKit.panel()
	var v := UIKit.vbox(10)
	v.add_child(UIKit.title(technique.full_title(), TechniqueSchema.reliability_text(technique.data)))
	var row := UIKit.hbox()
	row.add_child(UIKit.button("◀ Шаг", func() -> void: _step(-1), 64, 27))
	_play_btn = UIKit.button("Пауза", _toggle_play, 64, 27)
	row.add_child(_play_btn)
	row.add_child(UIKit.button("Шаг ▶", func() -> void: _step(1), 64, 27))
	row.add_child(UIKit.button("Сначала", func() -> void: _replay(), 64, 27))
	v.add_child(row)
	var speeds := []
	for s in TechniquePlayer.SPEEDS:
		speeds.append([s, "%s×" % str(s).trim_suffix(".0")])
	v.add_child(UIKit.selector("Скорость", speeds, instructor.player.speed, func(val: Variant) -> void:
		instructor.player.speed = float(val)
		Store.set_setting("lesson_speed", float(val))))
	v.add_child(UIKit.selector("Ракурс", Instructor.VIEWS, instructor.view, func(val: Variant) -> void:
		Store.set_setting("lesson_view", str(val))
		instructor.global_transform = stage
		instructor.set_view(str(val))))
	_try_btn = UIKit.button("Повторить самому", func() -> void: set_state(Stage.TRY if state == Stage.DEMO else Stage.DEMO), 72, 32)
	v.add_child(_try_btn)
	_status = UIKit.label("", 26, UITheme.GOLD)
	_status.custom_minimum_size = Vector2(0, 76)
	v.add_child(_status)
	_result = UIKit.rich(_intro_text(), 25)
	_result.fit_content = false
	_result.scroll_active = true
	_result.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_result)
	var nav := UIKit.hbox()
	nav.add_child(UIKit.button("◀ Пред.", func() -> void: _neighbour(-1), 60, 25))
	nav.add_child(UIKit.button("К списку", func() -> void: app.call("open_techniques", technique.category), 60, 25))
	nav.add_child(UIKit.button("След. ▶", func() -> void: _neighbour(1), 60, 25))
	v.add_child(nav)
	root.add_child(v)
	panel.set_content(root)


func _intro_text() -> String:
	var s := str(technique.data["summary"]) + "\n"
	for h in technique.data["hints"]:
		s += "• %s\n" % h
	return s


func _set_status(text: String) -> void:
	text = text.strip_edges()
	if _status.text != text:
		_status.text = text


func _toggle_play() -> void:
	if state == Stage.TRY:
		set_state(Stage.DEMO)
		return
	instructor.player.toggle()
	_sync_play()


func _replay() -> void:
	set_state(Stage.DEMO)


func _step(dir: int) -> void:
	if state == Stage.TRY:
		set_state(Stage.DEMO)
	if dir > 0:
		instructor.player.step_forward()
	else:
		instructor.player.step_back()
	_sync_play()


func _sync_play() -> void:
	_play_btn.text = "Пауза" if instructor.player.playing and state == Stage.DEMO else "Показ"


## Соседняя техника в том же порядке, что и в списке.
func _neighbour(dir: int) -> void:
	var list := TechniqueLibrary.shared().of_weapon(technique.weapon)
	open(list[posmod(list.find(technique_id) + dir, list.size())])

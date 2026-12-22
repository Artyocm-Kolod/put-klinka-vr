class_name SuburiMode
extends StageMode
## Субури: подходы на счёт или на время, метроном, счётчик, разбор сторон.
## B/Y — закончить раньше, A/X — начать заново.

const SIDE_NAMES := {"right": "справа", "left": "слева", "center": "прямо"}

var technique: Technique
var session := SuburiSession.new()
var counter := SuburiCounter.new()
var instructor: Instructor
var panel: Panel3D
var _big: Label3D
var _small: Label3D
var _panel_text: RichTextLabel
var _shown_done := false


func _init() -> void:
	id = "suburi"
	title = "Субури"


func enter(a: Node) -> void:
	var t := TechniqueLibrary.shared().get_technique(str(Store.get_setting("suburi_id", "joge_buri")))
	weapon_kind = t.weapon if t else "katana"
	super.enter(a)
	_big = _label(200, Vector3(0, metrics.height + 0.95, -3.0), UITheme.GOLD)
	_small = _label(58, Vector3(0, metrics.height + 0.58, -3.0), UITheme.TEXT)
	panel = make_panel(Vector2i(900, 860), 0.95)
	_build_panel()
	_setup_exercise()
	start()


func exit() -> void:
	for n in [instructor, _big, _small, panel]:
		if n:
			n.queue_free()


func _label(size: int, pos: Vector3, color: Color) -> Label3D:
	var l := Label3D.new()
	l.font = UITheme.font()
	l.font_size = size
	l.pixel_size = 0.0016
	l.outline_size = 22
	l.outline_modulate = Color(0.04, 0.04, 0.05)
	l.modulate = color
	l.width = 1500.0
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	app.add_child(l)
	l.global_transform = stage * Transform3D(Basis(), pos)
	return l


func refresh() -> void:
	super.refresh()
	if panel:
		_setup_exercise()
		start()


func world_changed() -> void:
	super.world_changed()
	if instructor:
		instructor.global_transform = stage


func _setup_exercise() -> void:
	technique = TechniqueLibrary.shared().get_technique(str(Store.get_setting("suburi_id", "joge_buri")), left_handed)
	if technique == null:
		technique = TechniqueLibrary.shared().get_technique("joge_buri", left_handed)
	var opts: Dictionary = technique.data["suburi"]
	session.by_time = bool(Store.get_setting("suburi_by_time", false))
	session.target = int(Store.get_setting("suburi_time" if session.by_time else "suburi_count", 20))
	session.sets = int(Store.get_setting("suburi_sets", 3))
	session.rest = float(Store.get_setting("suburi_rest", 20))
	session.bpm = int(Store.get_setting("suburi_bpm", 0))
	session.sides = str(opts["sides"])
	var ref := ReferenceTrack.build(technique, metrics, spec)
	session.stop_y = ref.frames[ref.index_at(float(technique.strikes()[0]["to"]))].mono.y / (metrics.height / 1.75)
	counter.setup(technique, metrics, spec)
	if instructor:
		instructor.queue_free()
		instructor = null
	if bool(Store.get_setting("suburi_ghost", true)):
		instructor = Instructor.new()
		app.add_child(instructor)
		instructor.global_transform = stage
		instructor.setup(metrics, spec)
		instructor.view = "back"
		instructor.show_technique(technique)
		instructor.caption.visible = false
		var tempo := float(session.bpm if session.bpm > 0 else opts["tempo"])
		instructor.player.speed = clampf(_reference_gap() * tempo / 60.0, 0.4, 1.6)
		instructor.player.loop_pause = 0.35


## Время между ударами в эталоне, с.
func _reference_gap() -> float:
	var s := technique.strikes()
	return float(s[1]["to"]) - float(s[0]["to"]) if s.size() > 1 else technique.duration()


func start() -> void:
	session.start()
	counter.reset()
	_shown_done = false
	_small.text = technique.full_title()
	_update_panel()


func tick(delta: float) -> void:
	if app.get("menu_open"):
		return                       # пока открыто меню, подход на паузе
	var w := keep_sword(delta)
	if button_a():
		start()
	if button_b() and session.phase != SuburiSession.Phase.DONE:
		session.finish_now()
	if instructor:
		instructor.tick(delta)
	# без меча время стоит
	if w == null and session.phase != SuburiSession.Phase.DONE:
		_big.text = ""
		_small.text = "Возьмите %s перед собой" % weapon_word()
		return
	if session.phase != SuburiSession.Phase.DONE:
		_play_events(session.tick(delta))
	if w and session.phase == SuburiSession.Phase.WORK:
		var rep := counter.feed(delta, w.pose(), head(), forward())
		if not rep.is_empty():
			_on_rep(rep)
	_update_big()
	if session.phase == SuburiSession.Phase.DONE and not _shown_done:
		_shown_done = true
		_finish()


func _play_events(ev: Array[String]) -> void:
	for e in ev:
		match e:
			"count":
				Sfx.play_ui("metronome")
			"go":
				counter.reset()
				Sfx.play_ui("metronome_accent")
				buzz(0.5, 0.08)
				_small.text = "Начали!"
			"beat":
				Sfx.play_ui("metronome")
			"set_done":
				Sfx.play_ui("point")
				_small.text = "Подход %d из %d готов" % [session.set_index, session.sets]
				_update_panel()


func _on_rep(rep: Dictionary) -> void:
	var ev := session.add_rep(rep)
	var good: bool = rep["clean"]
	Sfx.play_ui("ui_click" if good else "ui_bad")
	buzz(0.3 if good else 0.6, 0.03 if good else 0.09)
	var side := "%s · " % SIDE_NAMES[rep["side"]] if session.sides == "alternate" else ""
	_small.text = "%sлезвие %.0f° · %.1f м/с%s" % [side, rep["hasuji"], rep["peak"], "" if good else " · плашмя"]
	if session.reps.back()["same_side"]:
		_small.text += "\nта же сторона дважды"
	_small.modulate = UITheme.GOOD if good else UITheme.BAD
	_play_events(ev)
	_update_panel()


func _update_big() -> void:
	match session.phase:
		SuburiSession.Phase.COUNTDOWN:
			_big.text = str(int(ceilf(session.clock)))
			_small.modulate = UITheme.TEXT
		SuburiSession.Phase.REST:
			_big.text = str(int(ceilf(session.clock)))
			_small.text = "Отдых. Дальше подход %d из %d" % [session.set_index + 1, session.sets]
			_small.modulate = UITheme.TEXT
		SuburiSession.Phase.WORK:
			_big.text = "%d с" % session.remaining() if session.by_time else str(session.reps_in_set)
		SuburiSession.Phase.DONE:
			_big.text = ""


func _finish() -> void:
	var s := session.summary()
	_small.modulate = UITheme.TEXT
	if int(s["reps"]) == 0:
		_small.text = "Взмахов не было"
		_update_panel()
		return
	Sfx.play_ui("point")
	Store.record_suburi(technique.id, s)
	_small.text = "Готово: %.0f — %s" % [s["score"], TechniqueScorer.grade(s["score"])]
	_update_panel()


# --- Панель -----------------------------------------------------------------------

func _build_panel() -> void:
	var root := UIKit.panel()
	var v := UIKit.vbox(12)
	_panel_text = UIKit.rich("", 28)
	_panel_text.fit_content = false
	_panel_text.scroll_active = true
	_panel_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_panel_text)
	var row := UIKit.hbox()
	row.add_child(UIKit.button("Сначала (A)", start, 66, 28))
	row.add_child(UIKit.button("Закончить (B)", func() -> void: session.finish_now(), 66, 28))
	v.add_child(row)
	v.add_child(UIKit.button("Настроить подход", func() -> void: app.call("open_suburi"), 66, 28))
	root.add_child(v)
	panel.set_content(root)


func _update_panel() -> void:
	_panel_text.text = summary_text(technique, session)


static func summary_text(t: Technique, s: SuburiSession) -> String:
	var gold := UITheme.GOLD.to_html(false)
	var dim := UITheme.TEXT_DIM.to_html(false)
	var out := "[font_size=38][color=#%s]%s[/color][/font_size]\n" % [gold, t.full_title()]
	var plan := "%d с" % s.target if s.by_time else "%d взмахов" % s.target
	out += "[color=#%s]%d × %s%s%s[/color]\n" % [dim, s.sets, plan, ", отдых %.0f с" % s.rest if s.sets > 1 else "", ", метроном %d" % s.bpm if s.bpm > 0 else ""]
	var sum := s.summary()
	if int(sum["reps"]) == 0:
		for h in t.data["hints"]:
			out += "• %s\n" % h
		return out
	out += "\nВзмахов: [b]%d[/b], чистых: [b]%d[/b]\n" % [sum["reps"], sum["clean"]]
	out += "Лезвие: %.0f° · скорость: %.1f м/с\n" % [sum["hasuji"], sum["peak"]]
	if float(sum["tempo"]) > 0.0:
		out += "Темп: %.0f в минуту, разброс %.0f%%\n" % [sum["tempo"], float(sum["tempo_spread"]) * 100.0]
	var sides: Dictionary = sum["sides"]
	if s.sides == "alternate":
		for sd in ["right", "left"]:
			if sides.has(sd):
				var x: Dictionary = sides[sd]
				out += "%s: %d шт., лезвие %.0f°, %.1f м/с, оценка %.0f\n" % [str(SIDE_NAMES[sd]).capitalize(), x["reps"], x["hasuji"], x["peak"], x["score"]]
	if s.phase == SuburiSession.Phase.DONE:
		out += "\n[font_size=38][color=#%s]Оценка %.0f — %s[/color][/font_size]\n" % [gold, sum["score"], TechniqueScorer.grade(sum["score"])]
		for a in sum["advice"]:
			out += "• %s\n" % a
	return out

class_name FormMode
extends StageMode
## Общее для форм по фразам — ката с партнёром и иай: показ со стороны,
## «По шагам» и «В темпе», круг на полу, подсказки, оценка и панель.
## A/X — показ или пауза, B/Y — начать или закончить.

enum Stage { DEMO, STEPS, FLOW }

const NEXT_DELAY := 2.4          # с, посмотреть итог перед новым повтором

var form_id := ""
var form: BeatForm
var session: FormSession
var state := Stage.DEMO
var ghost: Instructor            # роль ученика: в показе — фигура, в повторе — контур меча и следы
var panel: Panel3D
var player := TechniquePlayer.new()
var last_result := {}
var prefix := ""                 # настройки и статистика: kata, iai
var tempo_title := "Темп"

var _prev := Transform3D()
var _has_prev := false
var _text: RichTextLabel
var _buttons: Array[Button] = []
var _again := 0.0
var _label: Label3D
var _spot: MeshInstance3D        # круг «встаньте сюда»


func enter(a: Node) -> void:
	_pick_form()
	super.enter(a)
	_make_props()
	_label = make_label()
	_spot = _ring()
	app.add_child(_spot)
	panel = make_panel(Vector2i(1000, 1060), 1.05)
	open(form_id)


func exit() -> void:
	for n in [ghost, panel, _label, _spot]:
		if n:
			n.queue_free()


# --- Что решает наследник -----------------------------------------------------------

func _pick_form() -> void:
	pass


## Партнёр, ножны — всё, что нужно до первого показа.
func _make_props() -> void:
	pass


## Порядок форм для кнопок «Пред.» и «След.».
func _order() -> Array[String]:
	return []


func _open_list() -> void:
	pass


## Свои строки в панели.
func _extra_rows(_v: VBoxContainer) -> void:
	pass


func _show_demo(_delta: float) -> void:
	pass


## Дополнить то, что видит сеанс.
func _add_seen(_see: Dictionary, _w: Weapon, _inv: Transform3D) -> void:
	pass


## Каждый кадр повтора, до проверки оружия в руках.
func _tick_props(_delta: float) -> void:
	pass


func _paused(_delta: float) -> void:
	pass


func _record(_score: float) -> void:
	pass


func _setting(key: String, def: Variant) -> Variant:
	return Store.get_setting("%s_%s" % [prefix, key], def)


# --- Форма ---------------------------------------------------------------------------

func open(new_id: String) -> void:
	form_id = new_id
	_pick_form()
	_load_setup()
	_show_form()


func _show_form() -> void:
	if ghost:
		ghost.queue_free()
	ghost = Instructor.new()
	app.add_child(ghost)
	ghost.setup(metrics, spec)
	ghost.show_technique(form.me)
	ghost.caption.visible = false
	ghost.trail.visible = false
	last_result = {}
	_build_panel()
	set_state(Stage.DEMO)


func refresh() -> void:
	super.refresh()
	if panel:
		open(form_id)


func place() -> void:
	super.place()
	if panel:
		_place_panel(panel)


func set_state(s: Stage) -> void:
	state = s
	_has_prev = false
	_again = 0.0
	if s == Stage.DEMO:
		player.setup(form.me)
		player.speed = float(_setting("demo_speed", 0.5))
	else:
		session.setup(form, metrics, FormSession.Mode.STEPS if s == Stage.STEPS else FormSession.Mode.FLOW,
			float(_setting("speed", 0.75)))
	ghost.body.visible = s == Stage.DEMO
	_update_panel()


## Где стоит призрак в показе.
func demo_place() -> Transform3D:
	return stage


# --- Кадр ------------------------------------------------------------------------

func tick(delta: float) -> void:
	if app.get("menu_open"):
		_has_prev = false
		_paused(delta)
		return
	var w := keep_sword(delta)
	_read_buttons()
	if state == Stage.DEMO:
		_tick_demo(delta)
	else:
		_tick_practice(w, delta)


func _read_buttons() -> void:
	if button_b():
		if state == Stage.DEMO:
			set_state(Stage.STEPS if str(_setting("mode", "steps")) == "steps" else Stage.FLOW)
		else:
			set_state(Stage.DEMO)
	elif button_a():
		if state == Stage.DEMO:
			player.toggle()
		elif session.finished:
			place()                  # в тесной комнате не надо отходить назад самому
			set_state(state)
		else:
			session.skip()


func _tick_demo(delta: float) -> void:
	player.tick(delta)
	ghost.global_transform = demo_place()
	ghost.stage.transform = Transform3D.IDENTITY
	ghost.player.time = player.time
	ghost.apply_pose()
	_show_demo(delta)
	var b: Dictionary = form.beats[form.beat_at(player.time)]
	_label.global_transform = stage * Transform3D(Basis(), Vector3(0.0, metrics.height + 0.35, -2.9))
	_label.text = "%s\n%s" % [b.get("uchi", ""), b["say"]]
	_label.modulate = UITheme.TEXT
	_spot.visible = false


func _tick_practice(w: Weapon, delta: float) -> void:
	ghost.global_transform = stage
	ghost.stage.transform = Transform3D.IDENTITY
	var guide := session.guide_time() if not session.finished else form.duration()
	ghost.player.time = guide
	ghost.apply_pose()
	ghost.blade.visible = bool(_setting("guide", true)) and not session.finished
	_tick_props(delta)
	_show_spot(guide)
	if session.finished:
		_again -= delta
		if _again <= 0.0 and w != null and _back_home():
			set_state(state)
		return
	if w == null:
		_say("Возьмите %s" % weapon_word(), UITheme.GOLD)
		_has_prev = false
		return
	var inv := stage.affine_inverse()
	var cur := inv * w.pose()
	if not _has_prev:
		_prev = cur
		_has_prev = true
	var see := {
		"weapon": cur, "prev_weapon": _prev, "head": inv * head(),
		"hands": [inv * hand(HandState.LEFT).xform.origin, inv * hand(HandState.RIGHT).xform.origin],
		"grips": held_grips(w),
	}
	_add_seen(see, w, inv)
	session.tick(delta, see)
	_prev = cur
	if not session.just_done.is_empty():
		_on_beat(session.just_done)
	if session.finished:
		_finish()
	else:
		_live_text()


func _back_home() -> bool:
	var p := stage.affine_inverse() * head().origin
	return Vector2(p.x, p.z).length() < 0.45


func _live_text() -> void:
	var b := session.beat()
	var foe := str(b.get("uchi", ""))
	var text := ("%s\n" % foe if foe != "" else "") + str(b["say"])
	if session.hint != "" and session.waiting:
		text += "\n" + session.hint
	_say(text, UITheme.GOLD if session.waiting else UITheme.TEXT)


func _on_beat(r: Dictionary) -> void:
	var q := float(r["q"])
	if str(r["kind"]) not in ["stance", "zanshin", "show", "move", "press"]:
		if str(r["code"]) == "hit":
			buzz(1.0, 0.25)
			Sfx.play_at("thud", head().origin + forward() * 0.3, 0.8)
		elif q > 0.7:
			Sfx.play_ui("point")
			buzz(0.4, 0.05)
		else:
			buzz(0.6, 0.12)
	_update_panel()


func _finish() -> void:
	_again = NEXT_DELAY
	var score := session.score()
	last_result = {"score": score, "errors": session.errors()}
	_say("%.0f — %s" % [score, TechniqueScorer.grade(score)], UITheme.GOLD)
	if state == Stage.FLOW:
		_record(score)
	_update_panel()


func _say(text: String, color: Color) -> void:
	_label.global_transform = stage * Transform3D(Basis(), Vector3(0.0, metrics.height + 0.42, -2.3))
	_label.text = text
	_label.modulate = color


# --- Где стоять -------------------------------------------------------------------

func _ring() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.17
	tm.outer_radius = 0.20
	tm.rings = 28
	tm.ring_segments = 4
	mi.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.8, 0.3, 0.75)
	mi.material_override = mat
	mi.scale = Vector3(1, 0.12, 1)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Круг на полу — где должен быть корпус в конце фразы; зелёный, когда вы там.
func _show_spot(t: float) -> void:
	var c := form.me.sample(t, metrics).root.origin
	var goal := stage * Vector3(c.x, 0.008, c.z)
	_spot.visible = true
	_spot.global_position = goal
	var me := head().origin
	var near := Vector2(me.x - goal.x, me.z - goal.z).length() < 0.3
	(_spot.material_override as StandardMaterial3D).albedo_color = Color(0.4, 0.95, 0.6, 0.6) if near else Color(1.0, 0.8, 0.3, 0.8)


# --- Панель ------------------------------------------------------------------------

func _build_panel() -> void:
	var root := UIKit.panel()
	var v := UIKit.vbox(10)
	v.add_child(UIKit.title(form.title(), "%s · %s" % [form.data["name"]["romaji"], form.group_title()]))
	var row := UIKit.hbox()
	_buttons.clear()
	for s in [["Показ", Stage.DEMO], ["По шагам", Stage.STEPS], ["В темпе", Stage.FLOW]]:
		var btn := UIKit.button(s[0], _choose_state.bind(s[1]), 64, 28)
		row.add_child(btn)
		_buttons.append(btn)
	v.add_child(row)
	v.add_child(UIKit.selector(tempo_title, [[0.5, "0.5×"], [0.75, "0.75×"], [1.0, "1×"]],
		float(_setting("speed", 0.75)), func(val: Variant) -> void: _set_speed(float(val))))
	v.add_child(UIKit.selector("Контур меча", [[true, "Показывать"], [false, "Скрыть"]],
		bool(_setting("guide", true)), func(val: Variant) -> void: Store.set_setting(prefix + "_guide", bool(val))))
	_extra_rows(v)
	_text = UIKit.rich("", 26)
	_text.fit_content = false
	_text.scroll_active = true
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_text)
	var row2 := UIKit.hbox()
	row2.add_child(UIKit.button("◀ Пред.", func() -> void: open(_neighbour(-1)), 60, 26))
	row2.add_child(UIKit.button("К списку", _open_list, 60, 26))
	row2.add_child(UIKit.button("След. ▶", func() -> void: open(_neighbour(1)), 60, 26))
	v.add_child(row2)
	root.add_child(v)
	panel.set_content(root)


func _choose_state(s: Stage) -> void:
	if s != Stage.DEMO:
		Store.set_setting(prefix + "_mode", "steps" if s == Stage.STEPS else "flow")
	set_state(s)


func _set_speed(k: float) -> void:
	Store.set_setting(prefix + "_speed", k)
	if state != Stage.DEMO:
		set_state(state)


func _neighbour(step: int) -> String:
	var order := _order()
	return order[posmod(order.find(form_id) + step, order.size())]


func _update_panel() -> void:
	if _text == null:
		return
	for i in range(_buttons.size()):
		_buttons[i].disabled = i == int(state)
	var gold := UITheme.GOLD.to_html(false)
	var out := ""
	if state != Stage.DEMO and session.finished:
		out += "[font_size=38][color=#%s]%.0f — %s[/color][/font_size]\n" % [gold, session.score(), TechniqueScorer.grade(session.score())]
		var errs := session.errors()
		if errs.is_empty():
			out += "Ошибок нет. Попробуйте быстрее.\n"
		for e in errs:
			out += "• %s\n   %s\n" % [e["note"], e["say"]]
		out += "\nНажмите A — вы вернётесь в начало, и форма пойдёт снова. Или встаньте в круг сами.\n"
	elif state == Stage.DEMO:
		out += "%s\n\n" % form.data["summary"]
		for h in form.data["hints"]:
			out += "• %s\n" % h
		if form.data.has("space"):
			out += "\n[color=#%s]Место:[/color] %s.\n" % [gold, form.data["space"]]
		out += "\nA — пауза, B — попробовать самому.\n\n[color=#a8a49a]%s\n%s[/color]" % [form.reliability_text(), _source_text()]
	if state != Stage.DEMO:
		out += "\n"
		for i in range(form.beats.size()):
			var mark := "·"
			if i < session.results.size():
				var q := float(session.results[i]["q"])
				mark = "[color=#%s]●[/color]" % (UITheme.GOOD if q >= 0.8 else (UITheme.GOLD if q >= 0.5 else UITheme.BAD)).to_html(false)
			elif i == session.index:
				mark = "[color=#%s]▶[/color]" % gold
			out += "%s %s\n" % [mark, form.beats[i]["say"]]
	_text.text = out


func _source_text() -> String:
	var titles := PackedStringArray()
	for s in form.data["source"]:
		titles.append(str((TechniqueLibrary.shared().sources[s] as Dictionary)["title"]))
	return "Источники: " + "; ".join(titles)

class_name SparringMode
extends StageMode
## Спарринг с противником любого уровня и любой парой оружия.
## Решения противника — SparFighter, судейство — SparReferee; здесь только
## сцена: видимая фигура, надписи, звук, вибрация и счёт.
## A/X — начать заново, B/Y — закончить и посмотреть итог.

enum Phase { READY, FIGHT, PAUSE, OVER }

const READY_TIME := 1.6
const PAUSE_TIME := 2.0
const DEFEND_TRIES := 10         # атак в упражнении «Только защита»
const ATTACK_GOAL := 10
const PRAISE := {"block": "Блок", "deflect": "Отвод: отвечайте", "beat": "Сбив: отвечайте"}

var fighter := SparFighter.new()
var referee := SparReferee.new()
var partner: Partner
var panel: Panel3D
var phase := Phase.READY
var kind := "fight"
var goal := 3
var level_no := 1
var foe_kind := "katana"
var lost := {}                   # id атаки -> сколько раз пропустил
var weak := 0                    # касания, которые не засчитали
var last_event := ""

var _prev := Transform3D()
var _has_prev := false
var _vel := Vector3.ZERO
var _timer := 0.0
var _label: Label3D
var _label_time := 0.0
var _text: RichTextLabel
var _saved := false


func _init() -> void:
	id = "sparring"
	title = "Спарринг"
	panel_spot = Vector3(1.7, 0.78, -0.75)


func enter(a: Node) -> void:
	weapon_kind = str(Store.get_setting("spar_weapon", "katana"))
	super.enter(a)
	foe_kind = str(Store.get_setting("spar_foe", "katana"))
	partner = Partner.new()
	app.add_child(partner)
	partner.setup(app, metrics, foe_kind)
	_label = make_label()
	panel = make_panel(Vector2i(860, 900), 0.9)
	_build_panel()
	start()


func exit() -> void:
	_save()
	for n in [partner, _label, panel]:
		if n:
			n.queue_free()


func refresh() -> void:
	super.refresh()
	if panel:
		partner.metrics = metrics
		partner.body.setup(metrics, Mannequin.Style.OPPONENT)
		start()


func start() -> void:
	_save()
	_saved = false
	kind = str(Store.get_setting("spar_kind", "fight"))
	goal = int(Store.get_setting("spar_goal", 3))
	level_no = int(Store.get_setting("spar_level", 1))
	var level := SparLevel.of(level_no)
	var k := float(Store.get_setting("spar_speed", 0.0))
	if k > 0.0:
		level["speed"] = k
	fighter = SparFighter.new()
	fighter.setup(metrics, foe_kind, level)
	fighter.tempo = float(Store.get_setting("slow_motion", 1.0))
	fighter.can_defend = kind != "defend"
	fighter.home = stage * Vector3(0.0, 0.0, -1.0)
	fighter.spawn(stage * Vector3(0.0, 0.0, -2.6), -forward())
	referee = SparReferee.new()
	referee.setup(spec, partner.spec)
	lost.clear()
	weak = 0
	_has_prev = false
	_phase(Phase.READY, READY_TIME)
	_update_panel()


func _phase(p: Phase, seconds := 0.0) -> void:
	phase = p
	_timer = seconds


# --- Кадр --------------------------------------------------------------------------

func tick(delta: float) -> void:
	if app.get("menu_open"):
		_has_prev = false
		partner.hold(delta)
		return
	var w := keep_sword(delta)
	if button_a():
		start()
	elif button_b() and phase != Phase.OVER:
		_finish()
	_label_time -= delta
	var cur := w.pose() if w else stage * Transform3D(Basis(), Vector3(0.0, 0.9, 0.0))
	if w == null:
		_has_prev = false
	if not _has_prev:
		_prev = cur
		_vel = Vector3.ZERO
	var fast := spec.edge_point((spec.edge_u0 + spec.edge_u1) * 0.5)
	_vel = _vel.lerp((cur * fast - _prev * fast) / maxf(delta, 1e-4), 0.5)
	var see := fighter.perceive(cur, _vel, spec, head())
	fighter.can_attack = phase == Phase.FIGHT and kind != "attack" and w != null
	if w == null:
		see["threat"] = false
	fighter.tick(delta, see)
	partner.show_pose(fighter.pose, fighter.place(), delta, _firmness())
	match phase:
		Phase.READY:
			_tick_ready(w, delta)
		Phase.FIGHT:
			if w and _has_prev:
				_tick_fight(cur, delta)
			elif w == null:
				_say("Возьмите %s" % weapon_word(), UITheme.GOLD, 0.2)
		Phase.PAUSE:
			_timer -= delta
			if _timer <= 0.0:
				_phase(Phase.FIGHT)
				fighter.resume()
				referee.new_round()
	_prev = cur
	_has_prev = w != null
	if _label_time <= 0.0:
		_label.text = _idle_text()
		_label.modulate = UITheme.TEXT
	_place_label()


## Как крепко противник держит оружие: сбитое не упирается.
func _firmness() -> float:
	if fighter.state == SparFighter.St.STAGGER:
		return 0.25
	return 0.6 if partner.touching else 1.0


func _tick_ready(w: Weapon, delta: float) -> void:
	if w == null:
		_say("Возьмите %s" % weapon_word(), UITheme.GOLD, 0.2)
		_timer = READY_TIME
		return
	_timer -= delta
	_say("Приготовьтесь", UITheme.TEXT, 0.2)
	if _timer <= 0.0:
		_phase(Phase.FIGHT)
		referee.new_round()
		Sfx.play_ui("metronome_accent")
		_say("Хадзимэ!", UITheme.GOLD, 1.0)


func _tick_fight(cur: Transform3D, delta: float) -> void:
	var hd := head()
	var mine := [hand(HandState.LEFT).xform.origin, hand(HandState.RIGHT).xform.origin]
	var events := referee.tick(delta, {
		"my_prev": _prev, "my_now": cur, "head": hd, "my_zones": BodyZones.build(hd, mine, metrics),
		"foe_prev": partner.prev, "foe_now": partner.weapon.pose(), "foe_zones": partner.zones(),
		"foe_chest": fighter.pos + Vector3.UP * metrics.shoulder_height() * 0.9,
		"striking": fighter.is_striking() and kind != "attack",
		"touching": partner.touching, "touch_point": partner.touch_point,
		"k": lerpf(0.4, 1.0, fighter.tempo), "foe_speed": float(fighter.level["speed"]) * 0.8,
	})
	for e in events:
		_on_event(e)
	if phase == Phase.FIGHT and kind == "defend" and int(referee.tally["tries"]) >= DEFEND_TRIES and not fighter.is_striking():
		_finish()


func _on_event(e: Dictionary) -> void:
	last_event = str(e["type"])
	match last_event:
		"parry":
			fighter.on_parried(e["kind"], float(e["side"]))
			_say(PRAISE[e["kind"]], UITheme.GOOD, 1.0)
		"evade":
			_say(e["text"], UITheme.GOOD, 1.0)
		"hook":
			fighter.on_hooked(float(e["side"]))
			buzz(0.8, 0.12)
			_say(e["text"], UITheme.GOOD, 1.2)
		"hit_me":
			fighter.on_hit()
			Sfx.play_at("thud", e["point"], 1.0)
			buzz(0.9, 0.1)
			_say(e["text"], UITheme.GOLD, 1.0)
		"point_me":
			Sfx.play_ui("point")
			_say("Очко! %s" % e["text"], UITheme.GOOD, PAUSE_TIME)
			_after_point()
		"weak_me":
			weak += 1
			buzz(0.4, 0.06)
			_say(e["text"], UITheme.BAD, 1.6)
			if fighter.state == SparFighter.St.DOWN:
				fighter.resume()
		"point_foe":
			var aid := fighter.attack.id
			lost[aid] = int(lost.get(aid, 0)) + 1
			Sfx.play_at("thud", e["point"], 1.0)
			buzz(1.0, 0.3)
			_say(e["text"], UITheme.BAD, PAUSE_TIME)
			_after_point()
	_update_panel()


func _after_point() -> void:
	var target := goal if kind == "fight" else (ATTACK_GOAL if goal == 0 else goal)
	if kind == "defend":
		_phase(Phase.PAUSE, PAUSE_TIME * 0.6)
	elif target > 0 and maxi(referee.score[0], referee.score[1]) >= target:
		_finish()
	else:
		_phase(Phase.PAUSE, PAUSE_TIME)


func _finish() -> void:
	_phase(Phase.OVER)
	fighter.on_hit()
	_save()
	var s := summary()
	_say("%s\n%s" % [_verdict(s), "A — ещё раз"], UITheme.GOLD, 1e9)
	_update_panel()


func _verdict(s: Dictionary) -> String:
	if kind == "defend":
		return "Отбито %d из %d" % [s["parry"] + s["evade"], s["tries"]]
	if kind == "attack":
		return "Засчитано ударов: %d" % s["me"]
	if s["me"] == s["foe"]:
		return "Ничья %d : %d" % [s["me"], s["foe"]]
	return ("Победа %d : %d" if s["me"] > s["foe"] else "Поражение %d : %d") % [s["me"], s["foe"]]


## Итог для статистики. Очки 0..100: доля удачных действий.
func summary() -> Dictionary:
	var t := referee.tally
	var good := int(referee.score[0])
	var all := good + int(referee.score[1])
	if kind == "defend":
		good = int(t["parry"]) + int(t["evade"])
		all = maxi(int(t["tries"]), 1)
	elif kind == "attack":
		all = good + weak
	return {"score": snappedf(100.0 * good / maxi(all, 1), 0.1), "kind": kind, "level": level_no,
		"me": int(referee.score[0]), "foe": int(referee.score[1]), "tries": int(t["tries"]),
		"parry": int(t["parry"]), "evade": int(t["evade"]), "weak": weak,
		"zones": (t["zones"] as Dictionary).duplicate(), "lost": lost.duplicate()}


func _save() -> void:
	if _saved or partner == null:
		return
	_saved = true
	var s := summary()
	if int(s["tries"]) + int(s["me"]) + weak > 0:
		Store.record_spar("%s_%s" % [weapon_kind, foe_kind], s)


# --- Надписи ------------------------------------------------------------------------

func _say(text: String, color: Color, seconds: float) -> void:
	_label.text = text
	_label.modulate = color
	_label_time = seconds


func _idle_text() -> String:
	if phase == Phase.FIGHT and bool(Store.get_setting("spar_hints", true)):
		if fighter.state == SparFighter.St.WINDUP:
			return fighter.attack.warning()
		if fighter.state == SparFighter.St.RECOVER:
			return "Открыт — бейте!" if kind != "defend" else ""
	return ""


## Надпись — над противником, лицом к ученику.
func _place_label() -> void:
	var at := fighter.pos + Vector3.UP * (metrics.height + 0.38)
	var eye := head().origin
	var look := at - eye
	look.y = 0.0
	if look.length() > 0.2:
		_label.global_transform = Transform3D(Basis.looking_at(look, Vector3.UP), at)


func _build_panel() -> void:
	var root := UIKit.panel()
	var v := UIKit.vbox(10)
	v.add_child(UIKit.title("Спарринг", "%s против %s · %s" % ["Катана" if weapon_kind == "katana" else "Глефа",
		"катаны" if foe_kind == "katana" else "глефы", SparLevel.of(int(Store.get_setting("spar_level", 1)))["title"]]))
	_text = UIKit.rich("", 28)
	_text.fit_content = false
	_text.scroll_active = true
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_text)
	var row := UIKit.hbox()
	row.add_child(UIKit.button("Заново", start, 64, 28))
	row.add_child(UIKit.button("Настроить", func() -> void: app.call("open_sparring"), 64, 28))
	v.add_child(row)
	root.add_child(v)
	panel.set_content(root)


func _update_panel() -> void:
	if _text == null:
		return
	var s := summary()
	var gold := UITheme.GOLD.to_html(false)
	var out := ""
	if kind != "defend":
		out += "[font_size=60][color=#%s]%d : %d[/color][/font_size]\n" % [gold, s["me"], s["foe"]]
	else:
		out += "[font_size=60][color=#%s]%d из %d[/color][/font_size]\n" % [gold, s["parry"] + s["evade"], DEFEND_TRIES]
	out += "Отбито оружием %d · ушли с линии %d · атак %d\n" % [s["parry"], s["evade"], s["tries"]]
	out += "Не засчитано касаний: %d\n" % weak
	if phase == Phase.OVER:
		if not (s["zones"] as Dictionary).is_empty():
			out += "\n[b]Ваши удары[/b]\n"
			for z in s["zones"]:
				out += "• %s — %d\n" % [BodyZones.TITLES[z], s["zones"][z]]
		if not lost.is_empty():
			out += "\n[b]Что пропустили[/b]\n"
			for a in lost:
				out += "• %s — %d\n" % [TechniqueLibrary.shared().get_technique(a).title_ru(), lost[a]]
	else:
		out += "\nA — заново, B — закончить.\n\nПосле удара держите остриё на противнике: дзансин 0.8 с."
	_text.text = out

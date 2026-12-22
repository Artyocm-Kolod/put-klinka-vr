class_name KataMode
extends FormMode
## Ката и вадза с партнёром. Партнёр играет утидати строго по форме, вы —
## ситидати. «По шагам» — партнёр ждёт каждое действие; «В темпе» — его
## удары идут по-настоящему, ждёт он только стойки.

var partner: Partner
var pair: PairForm:
	get:
		return form as PairForm


func _init() -> void:
	id = "kata"
	title = "Ката с партнёром"
	prefix = "kata"
	tempo_title = "Темп партнёра"
	form_id = "kata_1"
	session = PairSession.new()
	panel_spot = Vector3(1.55, 0.78, -1.15)   # сбоку: спереди работает партнёр


func _make_props() -> void:
	partner = Partner.new()
	app.add_child(partner)
	partner.setup(app, metrics, pair.uchi_weapon())


func exit() -> void:
	super.exit()
	if partner:
		partner.queue_free()


func _pick_form() -> void:
	form = PairLibrary.shared().get_form(form_id, Store.is_left_handed())
	weapon_kind = PairForm.kind_of(pair.shi_weapon())


## Для кодати ученик берёт короткий меч, для остальных — свой.
func suits(w: Weapon) -> bool:
	if pair.shi_weapon() == "kodachi":
		return w.spec.id == "kodachi"
	return super.suits(w)


func _load_setup() -> void:
	super._load_setup()
	if pair.shi_weapon() == "kodachi":
		spec = WeaponSpec.make("kodachi")


func weapon_word() -> String:
	return "кодати" if pair.shi_weapon() == "kodachi" else super.weapon_word()


func open(new_id: String) -> void:
	form_id = new_id
	var grab: GrabController = app.get("grab")
	var had := pair.shi_weapon()
	_pick_form()
	if had != pair.shi_weapon():
		for s in [HandState.LEFT, HandState.RIGHT]:
			grab.release(s)
		app.call("return_weapons", false)
	_load_setup()
	if held_weapon() == null:
		offer_sword()
	partner.set_weapon(pair.uchi_weapon())
	_show_form()


func refresh() -> void:
	if panel:
		partner.metrics = app.get("metrics")
		partner.body.setup(partner.metrics, Mannequin.Style.OPPONENT)
	super.refresh()


func _order() -> Array[String]:
	return PairLibrary.shared().order


func _open_list() -> void:
	app.call("open_pairs", form.group)


func _record(score: float) -> void:
	Store.record_pair(form_id, score, session.speed)


## Показ идёт сбоку, перед учеником: слева вы, справа партнёр.
func demo_place() -> Transform3D:
	var half := pair.distance * metrics.height * 0.5
	return stage * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-half, 0.0, -2.7))


func _show_demo(delta: float) -> void:
	partner.show_pose(pair.uchi.sample(player.time, metrics), demo_place() * pair.uchi_place(metrics), delta)


func _paused(delta: float) -> void:
	partner.hold(delta)


func _tick_props(delta: float) -> void:
	var p := pair.uchi.sample(session.t, metrics)
	# после касания партнёр поддаётся: сбитый меч не упирается, как в стену
	partner.show_pose(p, stage * pair.uchi_place(metrics), delta, 0.35 if partner.touching else 1.0)


func _add_seen(see: Dictionary, _w: Weapon, inv: Transform3D) -> void:
	see["touching"] = partner.touching
	see["foe_weapon"] = inv * partner.weapon.pose()
	see["foe_prev"] = inv * partner.prev
	see["foe_zones"] = _stage_zones(inv)


func _stage_zones(inv: Transform3D) -> Array[Dictionary]:
	var out := partner.zones()
	for z in out:
		z["a"] = inv * (z["a"] as Vector3)
		z["b"] = inv * (z["b"] as Vector3)
	return out

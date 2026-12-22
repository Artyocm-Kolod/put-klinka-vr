class_name IaiMode
extends FormMode
## Иай: меч в ножнах на поясе. Правая рука берёт рукоять, левая — ножны у
## устья (зажать хват). Пока клинок внутри, меч ходит только вдоль ножен;
## ножны поворачиваются за рукой. Противники — воображаемые силуэты.

const VIEWS := [["side", "Сбоку"], ["front", "Спереди"], ["back", "Сзади"]]
const LABEL_TURN := 0.9          # рад: дальше надпись переезжает за взглядом

var saya := Saya.new()
var iai: IaiForm:
	get:
		return form as IaiForm

var _saya_node: MeshInstance3D
var _saya_ghost: MeshInstance3D
var _teki: Array[Mannequin] = []
var _pending := {}               # что ножны сообщили в этом кадре
var _hold := false               # рука держит ножны
var _sword: Weapon
var _label_yaw := 0.0
var _slid := 0.0


func _init() -> void:
	id = "iai"
	title = "Иай"
	prefix = "iai"
	form_id = "i_noto"
	session = IaiSession.new()
	panel_spot = Vector3(1.35, 0.78, -1.3)


func _pick_form() -> void:
	form = IaiLibrary.shared().get_form(form_id, Store.is_left_handed())


func _make_props() -> void:
	_saya_node = MeshInstance3D.new()
	_saya_node.mesh = SayaMesh.build(WeaponSpec.make("katana"))
	app.add_child(_saya_node)
	saya.drawn.connect(_on_drawn)
	saya.closed.connect(_on_closed)
	saya.entered.connect(func(_i: Dictionary) -> void: _feel(0.35, 0.05))
	_wear()


func exit() -> void:
	super.exit()
	var grab: GrabController = app.get("grab")
	grab.guides.erase(_sword)
	grab.veto = Callable()
	for n in [_saya_node]:
		if n:
			n.queue_free()
	_clear_teki()


func _order() -> Array[String]:
	return IaiLibrary.shared().order


func _open_list() -> void:
	app.call("open_iai", form.group)


func _record(score: float) -> void:
	Store.record_iai(form_id, score, session.speed)


func refresh() -> void:
	super.refresh()
	_wear()


# --- Ножны и меч ---------------------------------------------------------------------

## Надеть ножны и вложить меч, если он не в руках.
func _wear() -> void:
	saya.setup(metrics, left_handed)
	_apply_fit()
	_sword = find_sword()
	var grab: GrabController = app.get("grab")
	grab.guides[_sword] = _guide
	grab.veto = _wants_saya
	_sheathe()


## Меч в ножны, руки свободны: начало любой формы.
func _sheathe() -> void:
	_hold = false
	for s in [HandState.LEFT, HandState.RIGHT]:
		(app.get("grab") as GrabController).release(s)
	saya.insert()
	_carry(0.0)


func _apply_fit() -> void:
	saya.height_fix = float(_setting("saya_up", 0.0)) * 0.01
	saya.side_fix = float(_setting("saya_side", 0.0)) * 0.01


func _saya_hand() -> int:
	return HandState.RIGHT if left_handed else HandState.LEFT


## Левая рука у устья берёт ножны, а не рукоять.
func _wants_saya(side: int, h: HandState) -> bool:
	if side != _saya_hand() or not saya.can_hold(h.xform.origin):
		return false
	if saya.state == Saya.St.IN or _saya_hand_due():
		return true
	var hilt := _sword.pose() * WeaponSpec.point_at(-0.20)
	return h.xform.origin.distance_to(saya.frame.origin) < h.xform.origin.distance_to(hilt)


## Форма ждёт левую руку на ножнах (тибури, ното): конец рукояти в этот миг
## бывает к ней ближе, чем устье, и по расстоянию не угадать.
func _saya_hand_due() -> bool:
	if state == Stage.DEMO or session == null or session.finished:
		return false
	return not form.me.sample(float(session.beat()["t1"]), metrics).on_weapon[_saya_hand()]


func _update_saya(delta: float) -> void:
	var h := hand(_saya_hand())
	if h.grip_pressed and not _hold and _wants_saya(_saya_hand(), h):
		_hold = true
		h.rumble(0.3, 0.04)
	elif not h.grip_down:
		_hold = false
	saya.update(metrics.body_frame(head()), h.xform.origin if _hold else null, delta)


## Поза от рук -> поза с учётом ножен. Зовёт GrabController каждый кадр.
func _guide(target: Transform3D, delta: float) -> Transform3D:
	_update_saya(delta)
	var before := saya.out
	var out := saya.solve(target, delta)
	_saya_node.global_transform = saya.frame
	_slid += absf(saya.out - before)
	if saya.state == Saya.St.IN and _slid > 0.03:
		_slid = 0.0
		_feel(0.12, 0.02)
	return out


## Меч никто не держит: он на поясе или упал.
func _carry(delta: float) -> void:
	_update_saya(delta)
	var x := saya.idle(delta)
	_saya_node.global_transform = saya.frame
	if saya.state == Saya.St.IN:
		_sword.rest_at(x)


## Меч в ножнах берут рукой, а упавший сам вернётся на пояс.
func allows_remote(_w: Weapon) -> bool:
	return false


func offer_sword() -> void:
	if _saya_node == null or _sword == null or _sword.is_held():
		return
	saya.insert()
	_carry(0.0)


func keep_sword(delta: float) -> Weapon:
	if _sword.is_held():
		_lost = 0.0
		return _sword
	_carry(delta)
	if saya.state == Saya.St.IN:
		return _sword
	_lost += delta
	if _lost > LOST_TIME:
		_lost = 0.0
		offer_sword()
	return null


func _on_drawn(info: Dictionary) -> void:
	_pending["drawn"] = info
	Sfx.play_at("steel", saya.frame.origin, 0.25)
	_feel(0.5, 0.06)


func _on_closed(info: Dictionary) -> void:
	_pending["closed"] = info
	Sfx.play_at("wood", saya.frame.origin, 0.5)
	_feel(0.7, 0.05)


func _feel(amplitude: float, seconds: float) -> void:
	var k := float(Store.get_setting("haptics", 1.0))
	for s in [HandState.LEFT, HandState.RIGHT]:
		if (app.get("grab") as GrabController).is_holding(s) or (s == _saya_hand() and _hold):
			hand(s).rumble(amplitude * k, seconds)


func _add_seen(see: Dictionary, _w: Weapon, _inv: Transform3D) -> void:
	see["saya"] = saya.state
	see["out"] = saya.out
	see.merge(_pending)
	_pending = {}


func set_state(s: Stage) -> void:
	super.set_state(s)
	_pending = {}
	if s != Stage.DEMO and saya.state == Saya.St.OUT:
		_sheathe()
	if _saya_ghost:
		_saya_ghost.visible = s == Stage.DEMO


# --- Показ -----------------------------------------------------------------------------

func _show_form() -> void:
	super._show_form()
	_saya_ghost = MeshInstance3D.new()
	_saya_ghost.mesh = _saya_node.mesh
	var mat := WeaponMaterials.get_mat("ghost_instructor").duplicate() as StandardMaterial3D
	mat.albedo_color = Color(0.25, 0.55, 0.75, 0.6)
	_saya_ghost.material_override = mat
	_saya_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.stage.add_child(_saya_ghost)
	_build_teki()


## Бок с ножнами повёрнут к ученику.
func demo_place() -> Transform3D:
	var side := -1.0 if left_handed else 1.0
	var yaw := 100.0 * side
	match str(_setting("view", "side")):
		"front":
			yaw = 180.0 - 20.0 * side
		"back":
			yaw = 0.0
	return stage * Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), Vector3(0.0, 0.0, -2.7))


func _show_demo(_delta: float) -> void:
	_saya_ghost.transform = Saya.pose_in_form(iai, player.time, metrics)
	_show_teki(demo_place(), player.time)


func _tick_props(delta: float) -> void:
	_show_teki(stage, session.t if not session.finished else form.duration())
	var fwd := BodyMetrics.head_forward(stage.affine_inverse() * head())
	var want := atan2(-fwd.x, -fwd.z)
	if absf(wrapf(want - _label_yaw, -PI, PI)) > LABEL_TURN:
		_label_yaw = lerp_angle(_label_yaw, want, 1.0 - exp(-delta / 0.15))


## Надпись едет за взглядом: в формах есть повороты кругом.
func _say(text: String, color: Color) -> void:
	super._say(text, color)
	_label.global_transform = stage * Transform3D(Basis(Vector3.UP, _label_yaw), Vector3.ZERO) \
		* Transform3D(Basis(), Vector3(0.0, metrics.height + 0.42, -2.3))


# --- Воображаемые противники --------------------------------------------------------------

func _clear_teki() -> void:
	for n in _teki:
		n.queue_free()
	_teki.clear()


func _build_teki() -> void:
	_clear_teki()
	for d in iai.data["teki"]:
		var b := Mannequin.new()
		app.add_child(b)
		b.setup(metrics, Mannequin.Style.GHOST)
		b.tint(Color(1.0, 0.45, 0.35, 0.10))
		_teki.append(b)


func _show_teki(base: Transform3D, t: float) -> void:
	for i in range(_teki.size()):
		var d: Dictionary = iai.data["teki"][i]
		var az := float(d["az"])
		var dir := Technique.aim_dir(az, 0.0)
		var alive := t < float(d["t1"])
		_teki[i].visible = alive
		if not alive:
			continue
		var x := base * Transform3D(Basis.looking_at(-dir, Vector3.UP), dir * float(d["d"]) * metrics.height)
		var shoulders := x * Vector3(0, metrics.shoulder_height(), 0)
		_teki[i].pose(metrics.head_from_shoulders(shoulders, x.basis), x * Vector3(-0.12, metrics.height * 0.55, -0.25),
			x * Vector3(0.12, metrics.height * 0.57, -0.28), -x.basis.z)


# --- Панель -------------------------------------------------------------------------------

func _extra_rows(v: VBoxContainer) -> void:
	v.add_child(UIKit.selector("Вид показа", VIEWS, str(_setting("view", "side")),
		func(val: Variant) -> void: Store.set_setting("iai_view", str(val))))
	var row := UIKit.hbox()
	for b in [["Ножны выше", "up", 2.0], ["ниже", "up", -2.0], ["ближе", "side", -2.0], ["дальше", "side", 2.0]]:
		row.add_child(UIKit.button(b[0], _fit.bind(b[1], b[2]), 54, 24))
	v.add_child(row)


func _fit(axis: String, cm: float) -> void:
	var key := "saya_" + axis
	Store.set_setting("iai_" + key, clampf(float(_setting(key, 0.0)) + cm, -16.0, 16.0))
	_apply_fit()

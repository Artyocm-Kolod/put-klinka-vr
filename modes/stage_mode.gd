class_name StageMode
extends GameMode
## Общее для уроков, субури и рубки: ученик стоит в центре зала лицом вперёд,
## оружие ждёт его перед собой, если выпало — возвращается само.

const LOST_TIME := 1.5           # с, сколько меч лежит, прежде чем вернуться

var stage := Transform3D()       # точка ученика на полу, -Z — вперёд
var spec: WeaponSpec
var metrics: BodyMetrics
var left_handed := false
var weapon_kind := "katana"       # какое оружие нужно режиму: katana или glaive
var panel_spot := Vector3(1.2, 0.78, -1.5)   # x, доля роста, z
var _lost := 0.0


func enter(a: Node) -> void:
	super.enter(a)
	_load_setup()
	place()
	if held_weapon() == null:
		offer_sword()


func _load_setup() -> void:
	metrics = app.get("metrics")
	left_handed = Store.is_left_handed()
	spec = WeaponSpec.make(str(Store.get_setting("%s_variant" % weapon_kind, weapon_kind)))


## Поставить ученика в центр зала.
func place() -> void:
	var hall: Hall = app.get("hall")
	(app.get("rig") as Node).call("place_player", hall.center_spot, hall.player_forward)
	stage = Transform3D(Basis.looking_at(hall.player_forward, Vector3.UP), Vector3(hall.center_spot.x, 0.0, hall.center_spot.z))


func world_changed() -> void:
	refresh()
	place()
	offer_sword()


func forward() -> Vector3:
	return -stage.basis.z


func head() -> Transform3D:
	return (app.get("rig") as Node).call("head_xform")


func hand(side: int) -> HandState:
	return (app.get("rig") as Node).call("get_hand", side)


static func is_long_sword(w: Weapon) -> bool:
	return w.spec.kind == "katana" and w.spec.id != "kodachi"


func suits(w: Weapon) -> bool:
	return w.spec.kind == "glaive" if weapon_kind == "glaive" else is_long_sword(w)


## На стойках лежит и лишнее для этого режима — его не притягиваем.
func allows_remote(w: Weapon) -> bool:
	return suits(w)


## Оружие в руках ученика, если оно подходит режиму.
func held_weapon() -> Weapon:
	var grab: GrabController = app.get("grab")
	for s in [HandState.RIGHT, HandState.LEFT]:
		var w := grab.weapon_in(s)
		if w and suits(w):
			return w
	return null


## Где руки ученика на древке: сторона -> место на оси. У катаны пусто.
func held_grips(w: Weapon) -> Dictionary:
	var out := {}
	if w and w.spec.free_grip:
		for s in w.holders:
			out[s] = float(w.holders[s]["u"])
	return out


## Сменить вид оружия на ходу (урок катаны -> урок глефы).
func switch_weapon(kind: String) -> void:
	if kind == weapon_kind:
		return
	weapon_kind = kind
	var grab: GrabController = app.get("grab")
	for s in [HandState.LEFT, HandState.RIGHT]:
		grab.release(s)
	_load_setup()
	offer_sword()


## Как называть оружие в подсказках.
func weapon_word() -> String:
	return "глефу" if weapon_kind == "glaive" else "меч"


func find_sword() -> Weapon:
	for w: Weapon in app.get("weapons"):
		if is_instance_valid(w) and suits(w):
			return w
	return null


## Меч висит перед учеником рукоятью к нему: протянул руку — взял.
func offer_sword() -> void:
	var w := find_sword()
	if w == null or w.is_held():
		return
	w.rest_at(stage * offer_pose(w.spec, metrics.height, left_handed))
	_lost = 0.0


## Поза оружия, поданного ученику, от точки на полу под ним.
static func offer_pose(s: WeaponSpec, h: float, left := false) -> Transform3D:
	var side := 1.0 if left else -1.0
	if s.free_grip:
		# древко лежит поперёк на уровне пояса, клинок со стороны слабой руки
		return Transform3D(Basis.looking_at(Vector3(side, 0.0, -0.25), Vector3.UP), Vector3(side * 0.62, h * 0.60, -0.62))
	return Transform3D(Basis(Vector3.RIGHT, deg_to_rad(22.0)), Vector3(-0.05 * side, h * 0.66, -0.42))


## true — меч в руках. Иначе следит, чтобы его было легко взять.
func keep_sword(delta: float) -> Weapon:
	var w := held_weapon()
	if w:
		_lost = 0.0
		return w
	var lying := find_sword()
	if lying and not lying.freeze:
		_lost += delta
		if _lost > LOST_TIME:
			offer_sword()
	return null


func buzz(amplitude: float, seconds: float) -> void:
	var grab: GrabController = app.get("grab")
	var k := float(Store.get_setting("haptics", 1.0))
	for s in [HandState.LEFT, HandState.RIGHT]:
		if grab.is_holding(s):
			hand(s).rumble(amplitude * k, seconds)


## Нажатия A/X и B/Y любой рукой.
func button_a() -> bool:
	return hand(HandState.LEFT).ax_pressed or hand(HandState.RIGHT).ax_pressed


func button_b() -> bool:
	return hand(HandState.LEFT).by_pressed or hand(HandState.RIGHT).by_pressed


## Панель справа от призрака, повёрнутая к ученику.
func make_panel(px: Vector2i, width: float) -> Panel3D:
	var p := Panel3D.new()
	app.add_child(p)
	p.setup(px, width)
	_place_panel(p)
	p.set_active(true)
	return p


func _place_panel(p: Panel3D) -> void:
	var eye := stage.origin + Vector3.UP * metrics.eye_height()
	var pos := stage * Vector3(panel_spot.x, metrics.height * panel_spot.y, panel_spot.z)
	p.global_transform = Transform3D(Basis.looking_at(pos - eye, Vector3.UP), pos)


## Крупная надпись в зале: подсказка или итог.
func make_label(size := 52, width := 1300.0) -> Label3D:
	var l := Label3D.new()
	l.font = UITheme.font()
	l.font_size = size
	l.pixel_size = 0.0013
	l.outline_size = 18
	l.outline_modulate = Color(0.04, 0.04, 0.05)
	l.width = width
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	app.add_child(l)
	return l


## Настройки поменялись (левша, другой меч, калибровка).
func refresh() -> void:
	_load_setup()

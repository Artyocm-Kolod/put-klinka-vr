extends Node3D
## Приложение «Путь клинка»: собирает XR, зал, оружие, интерфейс и режимы.
## Режимы получают общие службы через этот узел (app).

var xr_boot: XRBoot
var is_xr := false
var rig: Node3D            # PlayerRig (VR) или DesktopRig (ПК)
var grab: GrabController
var hall: Hall
var mirror: VirtualMirror
var menu: MenuHub
var wrist: WristMenu
var notice: Notice
var remote: RemoteGrab
var walk: Locomotion
var lasers: Array[LaserPointer] = []
var hand_visuals: Array[HandVisual] = []
var metrics: BodyMetrics
var weapons: Array[Weapon] = []
var sword_rack: WeaponRack
var pole_rack: WeaponRack
var mode: GameMode
var menu_open := false
var _mirror_weapon_copies: Dictionary = {}
var _menu_place_pending := false


func _ready() -> void:
	metrics = Store.body_metrics()
	xr_boot = XRBoot.new()
	add_child(xr_boot)
	is_xr = xr_boot.start(get_viewport())
	if not is_xr:
		Engine.physics_ticks_per_second = 90
	_build_world()
	_build_player()
	_build_ui()
	_spawn_weapons()
	on_settings_changed()
	# первый запуск — калибровка
	if not bool(Store.profile().get("calibrated", false)):
		start_calibration()
	else:
		start_mode("free")
		open_menu()


# --- Сборка --------------------------------------------------------------------

func _build_world() -> void:
	hall = _make_hall(str(Store.get_setting("hall", "dojo")))
	add_child(hall)
	hall.build()
	mirror = VirtualMirror.new()
	mirror.name = "Mirror"
	add_child(mirror)
	mirror.setup(hall.mirror_plane_z(), metrics)
	for mi in hall.mirrorable:
		mirror.add_static(mi)
	for child in hall.get_children():
		if child is Label3D:
			mirror.add_static_node(child)
	sword_rack = WeaponRack.new()
	sword_rack.name = "SwordRack"
	add_child(sword_rack)
	sword_rack.setup(WeaponRack.Kind.SWORDS)
	sword_rack.global_transform = hall.rack_xform
	pole_rack = WeaponRack.new()
	pole_rack.name = "PoleRack"
	add_child(pole_rack)
	pole_rack.setup(WeaponRack.Kind.POLE)
	pole_rack.global_transform = hall.pole_rack_xform
	for rack in [sword_rack, pole_rack]:
		var mi := rack.get_child(0) as MeshInstance3D
		if mi:
			mirror.track(mi, mi.mesh, null)


func _make_hall(hall_id: String) -> Hall:
	match hall_id:
		"euro":
			return EuroHall.new()
	return Dojo.new()


func _build_player() -> void:
	if is_xr:
		var r := PlayerRig.new()
		r.name = "PlayerRig"
		add_child(r)
		rig = r
	else:
		var d := DesktopRig.new()
		d.name = "DesktopRig"
		add_child(d)
		d.eye_height = metrics.eye_height()
		rig = d
	_place_rig()
	grab = GrabController.new()
	grab.name = "Grab"
	add_child(grab)
	grab.setup(rig.call("get_hand", HandState.LEFT), rig.call("get_hand", HandState.RIGHT))
	remote = RemoteGrab.new()
	remote.name = "RemoteGrab"
	add_child(remote)
	remote.setup(grab)
	remote.allows = func(w: Weapon) -> bool: return mode == null or mode.allows_remote(w)
	remote.busy = _points_at_ui
	walk = Locomotion.new()
	walk.name = "Walk"
	add_child(walk)
	walk.setup(rig, hall)
	walk.blocked = func(side: int) -> bool: return _points_at_ui(side) or (mode != null and mode.blocks_menu())
	for side in [HandState.LEFT, HandState.RIGHT]:
		var hv := HandVisual.new()
		hv.name = "Hand%d" % side
		add_child(hv)
		hv.setup(side)
		hand_visuals.append(hv)
		mirror.track_hand(hv)
		var lp := LaserPointer.new()
		lp.name = "Laser%d" % side
		add_child(lp)
		lp.setup(rig.call("get_hand", side))
		lasers.append(lp)


func _points_at_ui(side: int) -> bool:
	return side < lasers.size() and lasers[side].is_pointing_at_ui()


## Поставить игрока на его точку в зале. В VR смещается начало координат
## (XROrigin): голова пользователя в момент запуска — около начала.
func _place_rig() -> void:
	if rig is DesktopRig:
		rig.call("place_player", hall.player_spot, hall.player_forward)
	else:
		rig.global_transform = Transform3D(Basis.looking_at(hall.player_forward, Vector3.UP), hall.player_spot)


func _build_ui() -> void:
	menu = MenuHub.new()
	menu.name = "Menu"
	add_child(menu)
	menu.init(self)
	menu.reset_to(menu.main_screen)
	menu.set_active(false)
	wrist = WristMenu.new()
	wrist.name = "Wrist"
	add_child(wrist)
	notice = Notice.new()
	notice.name = "Notice"
	add_child(notice)
	_rebind_wrist()


func _rebind_wrist() -> void:
	var side := HandState.RIGHT if Store.is_left_handed() else HandState.LEFT
	wrist.init(self, rig.call("get_hand", side))


# --- Оружие ------------------------------------------------------------------

func _spawn_weapons() -> void:
	for w in weapons:
		grab.unregister_weapon(w)
		mirror.untrack(w.mesh_instance)
		w.queue_free()
	weapons.clear()
	var katana_id := str(Store.get_setting("katana_variant", "katana"))
	var ids := [katana_id, "bokken" if katana_id != "bokken" else "katana", "kodachi"]
	for i in range(ids.size()):
		var w := spawn_weapon(ids[i])
		w.rest_at(sword_rack.slot_global(i))
	var g := spawn_weapon(str(Store.get_setting("glaive_variant", "glaive")))
	g.rest_at(pole_rack.slot_global(0))


func spawn_weapon(weapon_id: String, for_player := true) -> Weapon:
	var w := Weapon.new()
	add_child(w)
	w.setup(WeaponSpec.make(weapon_id), for_player)
	if for_player:
		grab.register_weapon(w)
		weapons.append(w)
	mirror.track(w.mesh_instance, w.mesh_instance.mesh)
	return w


func return_weapons(say := true) -> void:
	for side in [HandState.LEFT, HandState.RIGHT]:
		grab.release(side)
	var si := 0
	for w in weapons:
		if w.spec.kind == "glaive":
			w.rest_at(pole_rack.slot_global(0))
		else:
			w.rest_at(sword_rack.slot_global(si))
			si += 1
	if mode is StageMode:
		# в уроке стойки далеко: меч возвращается прямо к ученику
		(mode as StageMode).offer_sword()
	elif say:
		show_notice("Оружие возвращено на стойки", 2.0)


## Подать оружие прямо к рукам: оно висит перед игроком, пока не возьмут.
func bring_weapon(index: int) -> void:
	close_menu()
	if mode is StageMode:
		(mode as StageMode).offer_sword()
		return
	for side in [HandState.LEFT, HandState.RIGHT]:
		grab.release(side)
	var w := weapons[index]
	var head: Transform3D = rig.call("head_xform")
	var x := Transform3D(Basis.looking_at(BodyMetrics.head_forward(head), Vector3.UP), Vector3(head.origin.x, 0.0, head.origin.z))
	w.rest_at(x * StageMode.offer_pose(w.spec, metrics.height, Store.is_left_handed()))


func set_weapon_variant(key: String, val: Variant) -> void:
	Store.set_setting(key, val)
	_spawn_weapons()
	if mode:
		mode.world_changed()


func set_hall(hall_id: String) -> void:
	if hall_id == str(Store.get_setting("hall", "dojo")) and hall != null:
		return
	Store.set_setting("hall", hall_id)
	_rebuild_world()


## Пересобрать зал без перезапуска: зал, зеркало, стойки, оружие.
func _rebuild_world() -> void:
	for side in [HandState.LEFT, HandState.RIGHT]:
		grab.release(side)
	for w in weapons:
		grab.unregister_weapon(w)
		w.queue_free()
	weapons.clear()
	for n in [hall, mirror, sword_rack, pole_rack]:
		if n:
			n.queue_free()
	_build_world()
	for hv in hand_visuals:
		mirror.track_hand(hv)
	_place_rig()
	walk.hall = hall
	_spawn_weapons()
	on_settings_changed()
	if mode:
		mode.world_changed()
	show_notice("Зал: %s" % ("европейский" if str(Store.get_setting("hall", "dojo")) == "euro" else "додзё"), 2.0)


# --- Режимы -------------------------------------------------------------------

func available_modes() -> Array:
	return [
		{"id": "free", "title": "Свободная практика", "enabled": true},
		{"id": "lesson", "title": "Разбор техники", "enabled": true},
		{"id": "suburi", "title": "Субури 素振り", "enabled": true},
		{"id": "cutting", "title": "Рубка мишеней 試し斬り", "enabled": true},
		{"id": "kata", "title": "Ката с партнёром 形", "enabled": true},
		{"id": "iai", "title": "Иай: меч из ножен 居合", "enabled": true},
		{"id": "sparring", "title": "Спарринг с противником", "enabled": true},
	]


## Выбор в главном меню: у урока и субури сначала свой экран настройки.
func choose_mode(mode_id: String) -> void:
	match mode_id:
		"lesson":
			menu.show_screen(menu.categories_screen)
		"suburi":
			menu.show_screen(menu.suburi_screen)
		"cutting":
			menu.show_screen(menu.cutting_screen)
		"kata":
			menu.show_screen(menu.pairs_screen)
		"iai":
			menu.show_screen(menu.iai_screen)
		"sparring":
			menu.show_screen(menu.sparring_screen)
		_:
			start_mode(mode_id)


func start_mode(mode_id: String) -> void:
	match mode_id:
		"free":
			_set_mode(FreePracticeMode.new())
		"calibration":
			_set_mode(CalibrationMode.new())
		"suburi":
			_set_mode(SuburiMode.new())
		"cutting":
			_set_mode(CuttingMode.new())
		"sparring":
			_set_mode(SparringMode.new())


## Урок по технике. Если урок уже идёт — просто меняет технику.
func start_lesson(technique_id: String) -> void:
	if mode is LessonMode:
		(mode as LessonMode).open(technique_id)
		close_menu()
		return
	var m := LessonMode.new()
	m.technique_id = technique_id
	_set_mode(m)


## Парная форма: ката, вадза, упражнение с глефой.
func start_kata(form_id: String) -> void:
	if mode is KataMode:
		(mode as KataMode).open(form_id)
		close_menu()
		return
	var m := KataMode.new()
	m.form_id = form_id
	_set_mode(m)


## Форма иай: меч в ножнах, противники воображаемые.
func start_iai(form_id: String) -> void:
	if mode is IaiMode:
		(mode as IaiMode).open(form_id)
		close_menu()
		return
	var m := IaiMode.new()
	m.form_id = form_id
	_set_mode(m)


## Меню сразу на нужном экране — кнопки «К списку» и «Настроить подход».
func open_techniques(category: String) -> void:
	open_menu()
	menu.show_screen(menu.categories_screen)
	menu.show_screen(menu.technique_list.bind(category))


func open_suburi() -> void:
	open_menu()
	menu.show_screen(menu.suburi_screen)


func open_cutting() -> void:
	open_menu()
	menu.show_screen(menu.cutting_screen)


func open_pairs(group: String) -> void:
	open_menu()
	menu.show_screen(menu.pairs_screen)
	menu.show_screen(menu.pair_list.bind(group))


func open_iai(group: String) -> void:
	open_menu()
	menu.show_screen(menu.iai_screen)
	menu.show_screen(menu.iai_list.bind(group))


func open_sparring() -> void:
	open_menu()
	menu.show_screen(menu.sparring_screen)


## Оружие партнёра: своё, игрок его взять не может.
func remove_weapon(w: Weapon) -> void:
	mirror.untrack(w.mesh_instance)
	w.queue_free()


func _set_mode(m: GameMode) -> void:
	var from_stage := mode is StageMode
	if mode:
		mode.exit()
		mode.queue_free()
	mode = m
	notice.clear()
	add_child(mode)
	if from_stage and not (m is StageMode):
		# урок держал игрока в центре зала — возвращаем к зеркалу и стойкам
		if m is FreePracticeMode:
			_place_rig_back()
		return_weapons(false)
	mode.enter(self)
	close_menu()


func _place_rig_back() -> void:
	rig.call("place_player", hall.player_spot, hall.player_forward)


func start_calibration() -> void:
	close_menu()
	start_mode("calibration")


func finish_calibration() -> void:
	metrics = Store.body_metrics()
	mirror.set_metrics(metrics)
	if rig is DesktopRig:
		(rig as DesktopRig).eye_height = metrics.eye_height()
	start_mode("free")
	open_menu()


# --- Меню ---------------------------------------------------------------------

func open_menu() -> void:
	if mode and mode.blocks_menu():
		return
	menu.reset_to(menu.main_screen)
	menu.set_active(true)
	menu_open = true
	_menu_place_pending = true
	_try_place_menu()


## В первые кадры VR поза головы ещё не пришла — ставим меню, когда она есть.
func _try_place_menu() -> void:
	if not _menu_place_pending:
		return
	var head: Transform3D = rig.call("head_xform")
	if head.origin.y - rig.global_position.y < 0.5:
		return
	menu.place_in_front(head, 1.0, -0.15)
	_menu_place_pending = false


func close_menu() -> void:
	menu.set_active(false)
	menu_open = false


func toggle_menu() -> void:
	if menu_open:
		close_menu()
	else:
		open_menu()


func recenter() -> void:
	rig.call("recenter")
	if mode is StageMode:
		(mode as StageMode).place()
	else:
		rig.call("place_player", hall.player_spot, hall.player_forward)


func show_notice(text: String, seconds := 3.0) -> void:
	notice.show_text(text, seconds)


# --- Настройки ---------------------------------------------------------------

func on_settings_changed() -> void:
	metrics = Store.body_metrics()
	grab.refresh_settings()
	walk.speed = float(Store.get_setting("walk_speed", 1.6))
	walk.turn = bool(Store.get_setting("snap_turn", true))
	walk.swapped = bool(Store.get_setting("swap_sticks", false))
	walk.shade = bool(Store.get_setting("walk_shade", true))
	remote.enabled = bool(Store.get_setting("remote_grab", true))
	mirror.visible = bool(Store.get_setting("mirror", true))
	mirror.set_process(mirror.visible)


func set_left_handed(on: bool) -> void:
	Store.profile()["left_handed"] = on
	Store.mark_dirty()
	on_settings_changed()
	_rebind_wrist()
	if mode:
		mode.refresh()


func set_refresh_rate(hz: int) -> void:
	Store.set_setting("refresh_rate", hz)
	xr_boot.apply_refresh_rate(float(hz))
	show_notice("Частота экрана: %d Гц" % int(xr_boot.current_refresh_rate()), 2.0)


# --- Кадр ---------------------------------------------------------------------

func _process(delta: float) -> void:
	var head: Transform3D = rig.call("head_xform")
	var lh: HandState = rig.call("get_hand", HandState.LEFT)
	var rh: HandState = rig.call("get_hand", HandState.RIGHT)
	# меню: кнопка ≡ левого контроллера
	if lh.menu_pressed or rh.menu_pressed:
		toggle_menu()
	_try_place_menu()
	var body := metrics.body_frame(head)
	for side in [HandState.LEFT, HandState.RIGHT]:
		var hv := hand_visuals[side]
		var h: HandState = rig.call("get_hand", side)
		hv.visible = h.tracked
		hv.global_transform = grab.hand_visual_xform(side)
		hv.aim_forearm(metrics.elbow(body, side, hv.wrist_world()))
		# луч не мешает, пока рука держит оружие и меню закрыто
		lasers[side].enabled = menu_open or wrist.visible or not grab.is_holding(side)
	if mirror.visible:
		mirror.pose_avatar(head, hand_visuals[HandState.LEFT].wrist_world(), hand_visuals[HandState.RIGHT].wrist_world(), delta)
	wrist.update_pose(head, delta)
	notice.follow(head, delta)
	if mode:
		mode.tick(delta)
	_check_fallen_weapons()


func _check_fallen_weapons() -> void:
	for w in weapons:
		if w.is_held() or w.freeze:
			continue
		var p := w.global_position
		if p.y < -1.0 or p.x < hall.x_min - 1.0 or p.x > hall.x_max + 1.0 or p.z < hall.z_min - 1.0 or p.z > hall.z_max + 1.0:
			return_weapons()
			return

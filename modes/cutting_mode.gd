class_name CuttingMode
extends StageMode
## Рубка свёрнутых матов. Мат режется, только если лезвие идёт точно и
## быстро: плашмя меч отскакивает, медленный удар застревает.
## A/X — новый мат, B/Y — закончить и посмотреть итог.

const NEXT_DELAY := 1.3          # с, полюбоваться резом перед новым матом
const MAT_RADIUS := 0.05
const KEEP_TIME := 9.0           # с, сколько отрезанное лежит на полу
const MAX_PIECES := 12

var drill := CutDrill.new()
var pieces: Array[MatPiece] = []
var stand: StaticBody3D
var panel: Panel3D
var finished := false
var last_event := ""

var _cutters: Dictionary = {}    # MatPiece -> BladeCutter
var _prev := Transform3D()
var _has_prev := false
var _label: Label3D
var _guide: MeshInstance3D
var _text: RichTextLabel
var _next := 0.0
var _miss_cooldown := 0.0
var _base_y := 0.7
var _top_y := 1.6


func _init() -> void:
	id = "cutting"
	title = "Рубка мишеней"


func enter(a: Node) -> void:
	weapon_kind = str(Store.get_setting("cut_weapon", "katana"))
	super.enter(a)
	_label = Label3D.new()
	_label.font = UITheme.font()
	_label.font_size = 52
	_label.pixel_size = 0.0012
	_label.outline_size = 18
	_label.outline_modulate = Color(0.04, 0.04, 0.05)
	_label.width = 1000.0
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	app.add_child(_label)
	_guide = MeshInstance3D.new()
	_guide.mesh = _arrow_mesh()
	_guide.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	app.add_child(_guide)
	panel = make_panel(Vector2i(900, 860), 0.95)
	_build_panel()
	start()


func exit() -> void:
	_save()
	_clear_pieces()
	var w := held_weapon()
	if w:
		w.pass_targets = false
	for n in [stand, _label, _guide, panel]:
		if n:
			n.queue_free()


func refresh() -> void:
	super.refresh()
	if panel:
		start()


func start() -> void:
	drill = CutDrill.new()
	drill.setup(str(Store.get_setting("cut_drill", "free")), int(Store.get_setting("cut_count", 12)))
	if weapon_kind == "katana" and drill.kind == "reach":
		drill.setup("free")
	finished = false
	_say("Рубите, когда готовы" if drill.is_free() else "Рубите по стрелке", UITheme.TEXT)
	new_mat()
	_update_panel()


## Дистанция до мата: рабочая часть клинка приходится на его середину.
func distance_to_mat(place: String) -> float:
	var arm := metrics.height * 0.26
	var d := arm + (spec.edge_u0 + spec.edge_u1) * 0.5 + 0.1
	if weapon_kind == "glaive":
		d = arm + 1.05 + (0.55 if place == "far" else 0.0)
	return d


func new_mat() -> void:
	_next = 0.0
	for p in pieces:
		if p.standing:
			p.standing = false
			p.age = KEEP_TIME
			p.visible = false
			p.collision_layer = 0
	var task := drill.current()
	var place := str(task.get("place", "high"))
	var k := metrics.height / 1.75
	_base_y = (0.12 if place == "low" else 0.70) * k
	_top_y = (0.62 if place == "low" else 1.60) * k
	var at := stage * Transform3D(Basis(), Vector3(0.0, 0.0, -distance_to_mat(place)))
	_build_stand(at)
	var mat := MatPiece.new()
	app.add_child(mat)
	mat.global_transform = at
	mat.setup(ConvexSolid.cylinder(MAT_RADIUS, _base_y, _top_y), true)
	_add_piece(mat)
	_place_guide(at)
	_label.global_transform = at * Transform3D(Basis(Vector3.UP, deg_to_rad(18.0)), Vector3(-0.75, metrics.eye_height(), -0.1))


func _add_piece(p: MatPiece) -> void:
	pieces.append(p)
	var c := BladeCutter.new(spec)
	c.ignore = false
	_cutters[p] = c


func _clear_pieces() -> void:
	for p in pieces:
		p.queue_free()
	pieces.clear()
	_cutters.clear()


func _build_stand(at: Transform3D) -> void:
	if stand:
		stand.queue_free()
	stand = StaticBody3D.new()
	stand.collision_layer = Layers.TARGET
	stand.collision_mask = 0
	stand.set_meta("sound", "wood")
	var st := MeshKit.begin()
	var h := _base_y - 0.02
	var post := Vector3(0.05, h, 0.05)
	MeshKit.box(st, Transform3D(Basis(), Vector3(0, h * 0.5, 0)), post)
	MeshKit.box(st, Transform3D(Basis(), Vector3(0, 0.03, 0)), Vector3(0.5, 0.05, 0.07))
	MeshKit.box(st, Transform3D(Basis(), Vector3(0, 0.03, 0)), Vector3(0.07, 0.05, 0.5))
	MeshKit.box(st, Transform3D(Basis(), Vector3(0, h, 0)), Vector3(0.13, 0.03, 0.13))
	var mesh := ArrayMesh.new()
	MeshKit.commit_to(st, mesh, WeaponMaterials.get_mat("leather"))
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stand.add_child(mi)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = post
	cs.shape = box
	cs.position = Vector3(0, h * 0.5, 0)
	stand.add_child(cs)
	app.add_child(stand)
	stand.global_transform = at


# --- Стрелка нужной линии -------------------------------------------------------

static func _arrow_mesh() -> ArrayMesh:
	var st := MeshKit.begin()
	var n := Vector3.BACK
	MeshKit.quad(st, Vector3(-0.26, -0.007, 0), Vector3(0.16, -0.007, 0), Vector3(0.16, 0.007, 0), Vector3(-0.26, 0.007, 0), n)
	MeshKit.tri(st, Vector3(0.15, -0.035, 0), Vector3(0.24, 0.0, 0), Vector3(0.15, 0.035, 0), n)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(1.0, 0.72, 0.2, 0.9)
	var mesh := ArrayMesh.new()
	MeshKit.commit_to(st, mesh, m)
	return mesh


func _place_guide(at: Transform3D) -> void:
	var task := drill.current()
	_guide.visible = not task.is_empty() and not finished
	if task.is_empty():
		return
	var d: Array = CutJudge.LINES[task["line"]]["dir"]
	# в серии каждый следующий рез ниже
	var step := 0
	var i := drill.index
	while i > 0 and not bool(drill.tasks[i]["fresh"]):
		step += 1
		i -= 1
	var y := lerpf(_top_y, _base_y, 0.3 + 0.22 * step if drill.kind == "combo" else 0.42)
	_guide.global_transform = at * Transform3D(Basis(Vector3.BACK, atan2(d[1], d[0])), Vector3(0.0, y, MAT_RADIUS + 0.03))


# --- Кадр ------------------------------------------------------------------------

func tick(delta: float) -> void:
	if app.get("menu_open"):
		_has_prev = false
		return
	var w := keep_sword(delta)
	if button_a():
		if finished:
			start()
		else:
			new_mat()
	if button_b() and not finished:
		finish()
	_miss_cooldown -= delta
	_drop_old_pieces()
	if _next > 0.0:
		_next -= delta
		if _next <= 0.0:
			if drill.done():
				finish()
			else:
				new_mat()
	if w == null:
		_has_prev = false
		return
	var cur := w.target_xform if w.has_target else w.pose()
	if _has_prev and delta > 0.0:
		_cut_step(w, _prev, cur, delta)
	_prev = cur
	_has_prev = true


func _cut_step(w: Weapon, prev: Transform3D, cur: Transform3D, delta: float) -> void:
	var busy := w.pinned
	for p: MatPiece in pieces.duplicate():
		if p.age > KEEP_TIME or not p.can_cut():
			continue
		var c: BladeCutter = _cutters[p]
		c.spec = w.spec
		if w.pinned:
			c.inside = false
			c.ignore = true
			continue
		var ev := c.feed(p.solid, p.global_transform, prev, cur, delta)
		busy = busy or c.inside or c.ignore
		if not ev.is_empty():
			_on_event(ev, p, w)
			busy = busy or w.pinned
	# пока лезвие готово резать, физика его не держит; иначе мат — препятствие
	var st := BladeMath.monouchi_state(w.spec, cur, w.com_velocity(), w.spin())
	w.pass_targets = busy or CutJudge.entry(w.spec, st) == "cut"


func _on_event(ev: Dictionary, p: MatPiece, w: Weapon) -> void:
	var type := str(ev["type"])
	if type == "blocked" and (float(ev["state"]["speed"]) <= CutJudge.CONTACT_SPEED or _miss_cooldown > 0.0):
		return                       # лёгкое касание или остаток прошлого удара
	last_event = type
	match type:
		"cut":
			_split(ev, p, w)
		"stuck":
			w.pin(ev["pose"])
			Sfx.play_at("mat", ev["point"], 1.0)
			buzz(0.9, 0.12)
			_miss("Клинок застрял, прошёл %.0f%%\n%s" % [float(ev["depth"]) * 100.0, CutJudge.fail_text(w.spec, ev["state"])], p)
		"blocked":
			_miss(CutJudge.fail_text(w.spec, ev["state"]), p)


func _miss(text: String, p: MatPiece) -> void:
	if _miss_cooldown > 0.0 or not p.standing or finished:
		return
	_miss_cooldown = 0.8
	drill.add_miss()
	_say(text, UITheme.BAD)
	_update_panel()


func _split(ev: Dictionary, p: MatPiece, w: Weapon) -> void:
	var parts := p.solid.slice(ev["plane"])
	if parts[0] == null or parts[1] == null:
		return
	var motion: Vector3 = ev["motion"]
	var was_standing := p.standing
	var low: ConvexSolid = parts[0]
	var high: ConvexSolid = parts[1]
	if low.centroid().y > high.centroid().y:
		low = parts[1]
		high = parts[0]
	var body := MatPiece.new()
	app.add_child(body)
	body.global_transform = p.global_transform
	body.setup(high, false)
	var away := (p.global_transform.basis * (high.centroid() - low.centroid())).normalized()
	body.linear_velocity = (Vector3.ZERO if was_standing else p.linear_velocity) + motion * 0.7 + away * 0.35
	body.angular_velocity = motion.cross(Vector3.UP) * -1.2
	_add_piece(body)
	# лезвие только что вышло — новый кусок не режем тем же движением
	(_cutters[body] as BladeCutter).ignore = true
	p.set_solid(low)
	_miss_cooldown = 0.6
	Sfx.play_at("cut", ev["point"], clampf(float(ev["speed"]) / 10.0, 0.4, 1.0))
	buzz(0.55, 0.05)
	if not was_standing or finished:
		if not finished:
			_say("Второй рез в воздухе!", UITheme.GOLD)
		return
	var local := stage.basis.inverse() * motion
	var res := CutJudge.judge(w.spec, ev["speed"], ev["hasuji"], ev["twist"], local, str(drill.current().get("line", "")))
	var fresh := drill.add_cut(res)
	_say("%s\n%.0f° к полу · лезвие %.0f° · %.1f м/с\nчистота %.0f — %s" % [CutJudge.LINES[res["line"]]["title"],
		res["slope"], res["hasuji"], res["speed"], res["clean"], res["hint"]],
		UITheme.GOOD if float(res["score"]) >= 75.0 else (UITheme.GOLD if float(res["score"]) >= 50.0 else UITheme.BAD))
	if fresh or p.top() < _base_y + 0.28:
		_next = NEXT_DELAY
		_guide.visible = false
	else:
		_place_guide(stand.global_transform)
	_update_panel()


func _drop_old_pieces() -> void:
	var loose := 0
	for i in range(pieces.size() - 1, -1, -1):
		var p := pieces[i]
		if p.standing:
			continue
		loose += 1
		if p.age >= KEEP_TIME or loose > MAX_PIECES:
			pieces.remove_at(i)
			_cutters.erase(p)
			p.queue_free()


func finish() -> void:
	finished = true
	_guide.visible = false
	_next = 0.0
	_save()
	var s := drill.summary()
	_say("Готово: %.0f — %s" % [s["score"], TechniqueScorer.grade(s["score"])] if int(s["cuts"]) > 0 else "Резов не было", UITheme.GOLD)
	Sfx.play_ui("point")
	_update_panel()


func _save() -> void:
	if drill.cuts.size() >= 3 and not drill.has_meta("saved"):
		drill.set_meta("saved", true)
		Store.record_cutting("cut_%s_%s" % [weapon_kind, drill.kind], drill.summary())


func _say(text: String, color: Color) -> void:
	_label.text = text
	_label.modulate = color


# --- Панель -----------------------------------------------------------------------

func _build_panel() -> void:
	var root := UIKit.panel()
	var v := UIKit.vbox(12)
	_text = UIKit.rich("", 28)
	_text.fit_content = false
	_text.scroll_active = true
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_text)
	var row := UIKit.hbox()
	row.add_child(UIKit.button("Новый мат (A)", func() -> void: start() if finished else new_mat(), 66, 28))
	row.add_child(UIKit.button("Закончить (B)", func() -> void: finish(), 66, 28))
	v.add_child(row)
	v.add_child(UIKit.button("Другое упражнение", func() -> void: app.call("open_cutting"), 66, 28))
	root.add_child(v)
	panel.set_content(root)


func _update_panel() -> void:
	var gold := UITheme.GOLD.to_html(false)
	var out := "[font_size=38][color=#%s]Рубка: %s[/color][/font_size]\n" % [gold, CutDrill.TITLES[drill.kind].to_lower()]
	var task := drill.current()
	if not task.is_empty() and not finished:
		out += "Рез %d из %d: [b]%s[/b]\n" % [drill.index + 1, drill.tasks.size(), CutJudge.LINES[task["line"]]["title"]]
	var s := drill.summary()
	if int(s["cuts"]) == 0:
		out += "\n• Лезвие — точно по линии удара, иначе меч отскочит.\n• Разгоняйте остриё и ведите рез до конца, не тормозите в мате.\n• Режет верхняя треть клинка.\n• Не крутите кисти во время реза.\n"
	else:
		out += "\nРезов: [b]%d[/b], неудачных ударов: [b]%d[/b]\nЧистота: %.0f · лезвие %.0f° · %.1f м/с\n" % [s["cuts"], s["misses"], s["clean"], s["hasuji"], s["speed"]]
		for sd in s["sides"]:
			out += "%s: %d шт., оценка %.0f\n" % ["Справа" if sd == "right" else "Слева", s["sides"][sd]["reps"], s["sides"][sd]["score"]]
	if finished and int(s["cuts"]) > 0:
		out += "\n[font_size=38][color=#%s]Итог %.0f — %s[/color][/font_size]\n" % [gold, s["score"], TechniqueScorer.grade(s["score"])]
		if s["weak_side"] != "":
			out += "• Слабее рез %s: начинайте с него.\n" % ("слева" if s["weak_side"] == "left" else "справа")
	_text.text = out

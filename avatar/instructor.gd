class_name Instructor
extends Node3D
## Призрак-инструктор: манекен с призрачным оружием проигрывает технику.
## Узел стоит на полу в точке ученика и смотрит туда же, куда он;
## ракурс задаёт, где и как развёрнут призрак.

const VIEWS := [["back", "Сзади"], ["mirror", "Зеркало"], ["side", "Сбоку"], ["self", "На себе"]]
const COLOR := Color(0.4, 0.95, 0.7, 0.55)

var technique: Technique
var metrics: BodyMetrics
var spec: WeaponSpec
var player := TechniquePlayer.new()
var view := "back"
var stage: Node3D
var body: Mannequin
var blade: MeshInstance3D
var trail: BladeTrail
var marks: GripMarks             # места рук на древке, только у глефы
var caption: Label3D
var caption_text := ""           # урок показывает здесь подсказки; пусто — подпись к показу
var _prints: Node3D
var _foot_marks: Array[MeshInstance3D] = []


func setup(m: BodyMetrics, s: WeaponSpec) -> void:
	metrics = m
	spec = s
	stage = Node3D.new()
	add_child(stage)
	body = Mannequin.new()
	stage.add_child(body)
	body.setup(m, Mannequin.Style.GHOST)
	blade = MeshInstance3D.new()
	blade.mesh = WeaponMesh.build(s)
	blade.material_override = WeaponMaterials.get_mat("ghost_instructor")
	blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(blade)
	if s.free_grip:
		marks = GripMarks.new()
		blade.add_child(marks)
	trail = BladeTrail.new()
	stage.add_child(trail)
	_prints = Node3D.new()
	stage.add_child(_prints)
	for i in range(2):
		var mark := _foot_mesh(Color(0.4, 0.95, 0.7, 0.55))
		stage.add_child(mark)
		_foot_marks.append(mark)
	caption = Label3D.new()
	caption.font = UITheme.font()
	caption.font_size = 48
	caption.pixel_size = 0.0014
	caption.outline_size = 18
	caption.outline_modulate = Color(0.04, 0.04, 0.05)
	caption.modulate = UITheme.TEXT
	caption.width = 1200.0
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	add_child(caption)


func show_technique(t: Technique) -> void:
	technique = t
	player.setup(t)
	trail.build_reference(t, metrics, spec, COLOR)
	_build_prints()
	set_view(view)
	apply_pose()


## Где стоит призрак относительно ученика (ученик — в начале координат,
## смотрит в -Z).
static func view_transform(v: String) -> Transform3D:
	match v:
		"mirror":
			return Transform3D(Basis.from_scale(Vector3(1, 1, -1)), Vector3(0, 0, -2.6))
		"side":
			return Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.45, 0, -2.3))
		"self":
			return Transform3D.IDENTITY
	return Transform3D(Basis(), Vector3(0, 0, -1.9))


func set_view(v: String) -> void:
	view = v
	stage.transform = view_transform(v)
	# внутри призрачного тела ничего не видно: на себе остаются меч и кисти
	body.visible = v != "self"
	caption.position = Vector3(0, metrics.height + 0.42, -2.3)


func tick(delta: float) -> void:
	if technique == null:
		return
	player.tick(delta)
	apply_pose()


func apply_pose() -> void:
	var p := technique.sample(player.time, metrics)
	blade.transform = p.weapon
	if marks:
		marks.show_grips(p.grips)
	trail.set_now(player.time)
	var l: Vector3 = p.feet[0]
	var r: Vector3 = p.feet[1]
	var dl := _toe(p, 0)
	var dr := _toe(p, 1)
	body.set_feet(l, r, dl, dr)
	body.pose(Technique.head_of(p, metrics), (p.hands[HandState.LEFT] as Transform3D).origin,
		(p.hands[HandState.RIGHT] as Transform3D).origin, -p.root.basis.z)
	_foot_marks[0].transform = _print_xform(l, dl)
	_foot_marks[1].transform = _print_xform(r, dr)
	if caption_text != "":
		caption.text = caption_text
		return
	var step := player.step_info()
	caption.text = "%s\n%s" % [player.current_phase(), player.current_note()]
	if not player.playing:
		caption.text += "\nшаг %d из %d" % [step.x, step.y]


static func _toe(p: Technique.Pose, side: int) -> Vector3:
	return p.facing * Basis(Vector3.UP, -deg_to_rad(p.foot_yaw[side])) * Vector3.FORWARD


# --- Следы на полу ---------------------------------------------------------------

func _foot_mesh(color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.5
	cm.bottom_radius = 0.5
	cm.height = 1.0
	cm.radial_segments = 16
	cm.rings = 1
	mi.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _print_xform(p: Vector3, dir: Vector3) -> Transform3D:
	var s := metrics.scale()
	var b := Basis.looking_at(dir, Vector3.UP) * Basis.from_scale(Vector3(0.10 * s, 0.004, 0.26 * s))
	return Transform3D(b, Vector3(p.x, 0.006, p.z) + dir * 0.05 * s)


## Все места, куда встают стопы: бледные отпечатки, цвет — левая и правая.
func _build_prints() -> void:
	for c in _prints.get_children():
		c.queue_free()
	var seen := {}
	for k in technique.keys:
		var p := technique.sample(k.t, metrics)
		for side in [0, 1]:
			var f: Vector3 = p.feet[side]
			var key := "%d %.2f %.2f" % [side, f.x, f.z]
			if seen.has(key):
				continue
			seen[key] = true
			var mi := _foot_mesh(Color(0.55, 0.75, 1.0, 0.2) if side == 0 else Color(1.0, 0.8, 0.5, 0.2))
			mi.transform = _print_xform(f, _toe(p, side))
			_prints.add_child(mi)

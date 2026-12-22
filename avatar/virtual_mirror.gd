class_name VirtualMirror
extends Node3D
## Зеркало как «окно в отражённый зал». За проёмом в стене строится
## зеркальная копия зала (те же меши с отражающим преобразованием), в ней —
## аватар игрока с IK и копии оружия. Отражение стереокорректно и стоит
## лишь несколько дополнительных вызовов отрисовки — без второго рендера сцены.

var plane_z := -4.0
var root: Node3D
var avatar: Mannequin
var _tracked: Array[Dictionary] = []   # {source: Node3D, copy: Node3D}


func setup(z: float, metrics: BodyMetrics) -> void:
	process_priority = 50        # после кистей и оружия — отражение без отставания
	plane_z = z
	root = Node3D.new()
	root.name = "Reflected"
	add_child(root)
	root.transform = reflection()
	avatar = Mannequin.new()
	avatar.name = "Avatar"
	avatar.own_hands = false
	root.add_child(avatar)
	avatar.setup(metrics, Mannequin.Style.SOLID)


## Отражение относительно плоскости z = plane_z: (x, y, z) -> (x, y, 2·plane_z − z).
func reflection() -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3(1.0, 1.0, -1.0)), Vector3(0.0, 0.0, 2.0 * plane_z))


func set_metrics(m: BodyMetrics) -> void:
	avatar.setup(m, Mannequin.Style.SOLID)


## Статический меш зала — копируется один раз.
func add_static(mi: MeshInstance3D) -> void:
	var copy := MeshInstance3D.new()
	copy.mesh = mi.mesh
	copy.material_override = mi.material_override
	copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(copy)
	copy.transform = mi.global_transform


func add_static_node(node: Node3D) -> void:
	var copy := node.duplicate() as Node3D
	root.add_child(copy)
	copy.transform = node.global_transform


## Подвижный объект: копия меша, поза обновляется каждый кадр.
func track(source: Node3D, mesh: Mesh, material_override: Material = null) -> MeshInstance3D:
	var copy := MeshInstance3D.new()
	copy.mesh = mesh
	copy.material_override = material_override
	copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(copy)
	_tracked.append({"source": source, "copy": copy})
	return copy


## Подвижный узел целиком (например, кисть из нескольких мешей).
func track_node(source: Node3D) -> Node3D:
	var copy := source.duplicate() as Node3D
	root.add_child(copy)
	_tracked.append({"source": source, "copy": copy})
	return copy


## Кисть игрока в отражении. Рукав не нужен: предплечье есть у аватара.
func track_hand(hv: HandVisual) -> void:
	var copy := track_node(hv)
	(copy.get_node("Sleeve") as Node3D).visible = false


func untrack(source: Node3D) -> void:
	for i in range(_tracked.size() - 1, -1, -1):
		if _tracked[i]["source"] == source:
			var c: Node3D = _tracked[i]["copy"]
			c.queue_free()
			_tracked.remove_at(i)


func _process(_delta: float) -> void:
	for t in _tracked:
		var src: Node3D = t["source"]
		var copy: Node3D = t["copy"]
		if not is_instance_valid(src):
			continue
		copy.visible = src.is_visible_in_tree()
		copy.transform = src.global_transform


## Обновить аватар по голове и кистям игрока (мировые координаты).
func pose_avatar(head: Transform3D, left_hand: Vector3, right_hand: Vector3, delta: float) -> void:
	if avatar:
		avatar.pose(head, left_hand, right_hand, Vector3.ZERO, delta)

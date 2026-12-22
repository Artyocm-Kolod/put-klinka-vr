class_name GripMarks
extends Node3D
## Кольца на древке: где держать левую (голубое) и правую (оранжевое) руку.
## Узел ставится в позу оружия; у катаны не нужен.

const COLORS := [Color(0.45, 0.72, 1.0, 0.75), Color(1.0, 0.72, 0.35, 0.75)]

var _rings: Array[MeshInstance3D] = []


func _init() -> void:
	for side in [HandState.LEFT, HandState.RIGHT]:
		var mi := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.026
		c.bottom_radius = 0.026
		c.height = 0.10
		c.radial_segments = 16
		c.rings = 1
		mi.mesh = c
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = COLORS[side]
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		add_child(mi)
		_rings.append(mi)


## grips: сторона -> место на оси. Снятая рука — кольца нет.
func show_grips(grips: Dictionary) -> void:
	for side in [HandState.LEFT, HandState.RIGHT]:
		_rings[side].visible = grips.has(side)
		if grips.has(side):
			_rings[side].position = WeaponSpec.point_at(float(grips[side]))

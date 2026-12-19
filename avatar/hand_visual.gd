class_name HandVisual
extends Node3D
## Кисть игрока: перчатка в стиле котэ (тёмно-синяя с кожаной ладонью).
## Строится из примитивов; ориентирована по позе хвата OpenXR:
## -Z — ось трубки пальцев, -Y — костяшки, X — нормаль ладони.

var side := HandState.RIGHT


func setup(s: int) -> void:
	side = s
	var glove := StandardMaterial3D.new()
	glove.albedo_color = Color(0.1, 0.12, 0.22)
	glove.roughness = 0.75
	var palm_mat := StandardMaterial3D.new()
	palm_mat.albedo_color = Color(0.55, 0.42, 0.3)
	palm_mat.roughness = 0.7
	var sign_x := 1.0 if side == HandState.RIGHT else -1.0
	# тыльная часть кисти — кулак вокруг рукояти
	_add_box(Vector3(0.024 * -sign_x, -0.012, 0.0), Vector3(0.03, 0.07, 0.085), glove)
	# пальцы, обхватывающие рукоять (со стороны костяшек)
	_add_box(Vector3(0.0, -0.032, 0.0), Vector3(0.05, 0.025, 0.08), glove)
	# ладонь
	_add_box(Vector3(0.018 * sign_x, 0.0, 0.0), Vector3(0.012, 0.05, 0.075), palm_mat)
	# большой палец
	_add_box(Vector3(0.012 * sign_x, 0.01, -0.045), Vector3(0.02, 0.02, 0.035), glove)
	# манжета
	var cuff := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.042
	cyl.bottom_radius = 0.048
	cyl.height = 0.09
	cyl.radial_segments = 12
	cuff.mesh = cyl
	cuff.material_override = glove
	cuff.position = Vector3(0.045 * -sign_x, 0.03, 0.03)
	cuff.rotation = Vector3(0, 0, deg_to_rad(70.0 * sign_x))
	cuff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cuff)


func _add_box(pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

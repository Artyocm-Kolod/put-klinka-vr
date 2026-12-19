class_name EuroHall
extends Hall
## Европейский фехтовальный зал: светлый дубовый пол, каменный цоколь,
## оштукатуренные стены, высокие окна, тёмные балки, гербовые полотнища.

func _init() -> void:
	x_min = -5.5
	x_max = 5.5
	z_max = 11.0
	height = 5.2
	mirror_x0 = -1.7
	mirror_x1 = 1.7
	mirror_y1 = 2.7


func _setup_materials() -> void:
	var floor_mat := ShaderMaterial.new()
	floor_mat.shader = load("res://env/wood_floor.gdshader")
	floor_mat.set_shader_parameter("color_a", Color(0.66, 0.5, 0.33))
	floor_mat.set_shader_parameter("color_b", Color(0.52, 0.38, 0.24))
	floor_mat.set_shader_parameter("plank_w", 0.12)
	floor_mat.set_shader_parameter("plank_l", 0.6)
	floor_mat.set_shader_parameter("along_x", true)
	main_builder.add_material("floor", floor_mat)

	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.46, 0.44, 0.41)
	stone.roughness = 0.95
	main_builder.add_material("stone", stone)
	wall_builder.add_material("stone", stone)

	var plaster := StandardMaterial3D.new()
	plaster.albedo_color = Color(0.84, 0.8, 0.72)
	plaster.roughness = 0.95
	main_builder.add_material("plaster", plaster)
	wall_builder.add_material("plaster", plaster)

	var beam := StandardMaterial3D.new()
	beam.albedo_color = Color(0.2, 0.13, 0.08)
	beam.roughness = 0.75
	main_builder.add_material("beam", beam)
	wall_builder.add_material("beam", beam)

	var window := StandardMaterial3D.new()
	window.albedo_color = Color(0.85, 0.9, 1.0)
	window.emission_enabled = true
	window.emission = Color(0.95, 0.97, 1.0)
	window.emission_energy_multiplier = 1.4
	main_builder.add_material("window", window)

	var banner_red := StandardMaterial3D.new()
	banner_red.albedo_color = Color(0.5, 0.08, 0.07)
	banner_red.roughness = 0.9
	main_builder.add_material("banner_red", banner_red)
	var banner_gold := StandardMaterial3D.new()
	banner_gold.albedo_color = Color(0.8, 0.62, 0.25)
	banner_gold.roughness = 0.6
	main_builder.add_material("banner_gold", banner_gold)


func _build_shell() -> void:
	var b := main_builder
	b.quad("floor", Vector3(x_min, 0, z_min), Vector3(x_max, 0, z_min), Vector3(x_max, 0, z_max), Vector3(x_min, 0, z_max), Vector3.UP)
	b.quad("plaster", Vector3(x_min, height, z_min), Vector3(x_max, height, z_min), Vector3(x_max, height, z_max), Vector3(x_min, height, z_max), Vector3.DOWN)
	var base_h := 0.8
	var walls := [
		[Vector3(x_max, 0, z_max), Vector3(x_min, 0, z_max), Vector3.FORWARD],
		[Vector3(x_min, 0, z_max), Vector3(x_min, 0, z_min), Vector3.RIGHT],
		[Vector3(x_max, 0, z_min), Vector3(x_max, 0, z_max), Vector3.LEFT],
	]
	for w in walls:
		b.wall("stone", w[0], w[1], 0.0, base_h, w[2])
		b.wall("plaster", w[0], w[1], base_h, height, w[2])
	build_mirror_wall("stone", 0.0, base_h)
	build_mirror_wall("plaster", base_h, height)
	build_mirror_frame("beam")
	# высокие окна на западной и восточной стенах
	var z := z_min + 2.0
	while z < z_max - 1.0:
		for side in [-1.0, 1.0]:
			var x: float = (x_min + 0.02) if side < 0.0 else (x_max - 0.02)
			b.box("window", Vector3(x, 2.6, z), Vector3(0.02, 2.4, 1.1))
			b.box("beam", Vector3(x - side * 0.02, 2.6, z), Vector3(0.04, 2.5, 0.08))
			b.box("beam", Vector3(x - side * 0.02, 2.6, z - 0.58), Vector3(0.05, 2.55, 0.08))
			b.box("beam", Vector3(x - side * 0.02, 2.6, z + 0.58), Vector3(0.05, 2.55, 0.08))
			b.box("beam", Vector3(x - side * 0.02, 1.37, z), Vector3(0.06, 0.08, 1.25))
			b.box("beam", Vector3(x - side * 0.02, 3.83, z), Vector3(0.06, 0.08, 1.25))
		z += 3.0
	# балки потолка
	z = z_min + 1.5
	while z < z_max:
		b.box("beam", Vector3(0, height - 0.18, z), Vector3(x_max - x_min, 0.3, 0.24))
		z += 3.0
	b.box("beam", Vector3(0, base_h, z_max - 0.03), Vector3(x_max - x_min, 0.08, 0.06))
	b.box("beam", Vector3(x_min + 0.03, base_h, (z_min + z_max) * 0.5), Vector3(0.06, 0.08, z_max - z_min))
	b.box("beam", Vector3(x_max - 0.03, base_h, (z_min + z_max) * 0.5), Vector3(0.06, 0.08, z_max - z_min))


func _build_decor() -> void:
	var b := main_builder
	# полотнища на южной стене
	for x in [-3.0, 0.0, 3.0]:
		b.box("banner_red", Vector3(x, 3.4, z_max - 0.04), Vector3(1.1, 2.2, 0.02))
		b.box("banner_gold", Vector3(x, 3.4, z_max - 0.055), Vector3(0.18, 1.8, 0.01))
		b.box("banner_gold", Vector3(x, 3.6, z_max - 0.056), Vector3(0.8, 0.14, 0.01))
		b.box("beam", Vector3(x, 4.55, z_max - 0.06), Vector3(1.3, 0.06, 0.06))
	# скамьи у стен
	for z in [3.0, 7.0]:
		b.box("beam", Vector3(x_min + 0.35, 0.45, z), Vector3(0.4, 0.06, 2.0))
		b.box("beam", Vector3(x_min + 0.35, 0.22, z - 0.9), Vector3(0.35, 0.44, 0.06))
		b.box("beam", Vector3(x_min + 0.35, 0.22, z + 0.9), Vector3(0.35, 0.44, 0.06))


func _sky_shader_params() -> Dictionary:
	return {
		"floor_color": Color(0.5, 0.38, 0.25),
		"wall_color": Color(0.66, 0.63, 0.57),
		"window_color": Color(1.7, 1.75, 1.85),
		"windows": 8.0,
		"band_lo": 0.1,
		"band_hi": 0.55,
	}


func _ambient_energy() -> float:
	return 1.0

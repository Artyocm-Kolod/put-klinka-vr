class_name Dojo
extends Hall
## Японское додзё: дощатый пол, нижние деревянные панели (коси-ита),
## светящиеся сёдзи, колонны и балки, камидза со свитком на восточной
## стене, доска с именными табличками (нафудакакэ) на западной.

func _setup_materials() -> void:
	var floor_mat := ShaderMaterial.new()
	floor_mat.shader = load("res://env/wood_floor.gdshader")
	main_builder.add_material("floor", floor_mat)

	var shoji_x := ShaderMaterial.new()
	shoji_x.shader = load("res://env/shoji.gdshader")
	main_builder.add_material("shoji_x", shoji_x)
	var shoji_z := ShaderMaterial.new()
	shoji_z.shader = load("res://env/shoji.gdshader")
	shoji_z.set_shader_parameter("along_z", true)
	main_builder.add_material("shoji_z", shoji_z)
	wall_builder.add_material("shoji_x", shoji_x)

	var panel := ShaderMaterial.new()
	panel.shader = load("res://env/wood_floor.gdshader")
	panel.set_shader_parameter("color_a", Color(0.33, 0.21, 0.12))
	panel.set_shader_parameter("color_b", Color(0.26, 0.16, 0.09))
	panel.set_shader_parameter("plank_w", 0.3)
	panel.set_shader_parameter("plank_l", 9.0)
	panel.set_shader_parameter("along_x", true)
	main_builder.add_material("panel", panel)
	wall_builder.add_material("panel", panel)

	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.22, 0.14, 0.08)
	dark.roughness = 0.7
	main_builder.add_material("dark_wood", dark)
	wall_builder.add_material("dark_wood", dark)

	var ceiling := StandardMaterial3D.new()
	ceiling.albedo_color = Color(0.36, 0.26, 0.17)
	ceiling.roughness = 0.85
	main_builder.add_material("ceiling", ceiling)

	var plaster := StandardMaterial3D.new()
	plaster.albedo_color = Color(0.86, 0.82, 0.73)
	plaster.roughness = 0.95
	main_builder.add_material("plaster", plaster)
	wall_builder.add_material("plaster", plaster)

	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color(0.92, 0.89, 0.8)
	paper.roughness = 0.95
	main_builder.add_material("paper", paper)

	var tatami := StandardMaterial3D.new()
	tatami.albedo_color = Color(0.68, 0.66, 0.42)
	tatami.roughness = 0.9
	main_builder.add_material("tatami", tatami)

	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.78, 0.62, 0.3)
	gold.metallic = 0.8
	gold.roughness = 0.35
	main_builder.add_material("gold", gold)


func _build_shell() -> void:
	var b := main_builder
	# пол и потолок
	b.quad("floor", Vector3(x_min, 0, z_min), Vector3(x_max, 0, z_min), Vector3(x_max, 0, z_max), Vector3(x_min, 0, z_max), Vector3.UP)
	b.quad("ceiling", Vector3(x_min, height, z_min), Vector3(x_max, height, z_min), Vector3(x_max, height, z_max), Vector3(x_min, height, z_max), Vector3.DOWN)
	var koshi := 0.95
	var shoji_top := 3.3
	# южная, восточная, западная стены: панели снизу, сёдзи, штукатурка сверху
	var walls := [
		[Vector3(x_max, 0, z_max), Vector3(x_min, 0, z_max), Vector3.FORWARD, "shoji_x"],
		[Vector3(x_min, 0, z_max), Vector3(x_min, 0, z_min), Vector3.RIGHT, "shoji_z"],
		[Vector3(x_max, 0, z_min), Vector3(x_max, 0, z_max), Vector3.LEFT, "shoji_z"],
	]
	for w in walls:
		b.wall("panel", w[0], w[1], 0.0, koshi, w[2])
		b.wall(w[3], w[0], w[1], koshi, shoji_top, w[2])
		b.wall("plaster", w[0], w[1], shoji_top, height, w[2])
	# северная стена с зеркалом
	build_mirror_wall("panel", 0.0, koshi)
	build_mirror_wall("shoji_x", koshi, shoji_top)
	build_mirror_wall("plaster", shoji_top, height)
	build_mirror_frame("dark_wood")
	# колонны (хасира) по периметру
	var step := 2.0
	var x := x_min
	while x <= x_max + 0.01:
		for z in [z_min + 0.08, z_max - 0.08]:
			if z < z_min + 0.1 and x > mirror_x0 - 0.2 and x < mirror_x1 + 0.2:
				continue
			b.box("dark_wood", Vector3(clampf(x, x_min + 0.08, x_max - 0.08), height * 0.5, z), Vector3(0.16, height, 0.16))
		x += step
	var z := z_min
	while z <= z_max + 0.01:
		for xx in [x_min + 0.08, x_max - 0.08]:
			b.box("dark_wood", Vector3(xx, height * 0.5, clampf(z, z_min + 0.08, z_max - 0.08)), Vector3(0.16, height, 0.16))
		z += step
	# поперечные балки потолка
	z = z_min + 1.0
	while z < z_max:
		b.box("dark_wood", Vector3(0, height - 0.12, z), Vector3(x_max - x_min, 0.24, 0.18))
		z += 2.5
	# пояс над панелями и над сёдзи
	for y in [koshi, shoji_top]:
		b.box("dark_wood", Vector3(0, y, z_max - 0.03), Vector3(x_max - x_min, 0.07, 0.06))
		b.box("dark_wood", Vector3(x_min + 0.03, y, (z_min + z_max) * 0.5), Vector3(0.06, 0.07, z_max - z_min))
		b.box("dark_wood", Vector3(x_max - 0.03, y, (z_min + z_max) * 0.5), Vector3(0.06, 0.07, z_max - z_min))
		wall_builder.box("dark_wood", Vector3((x_min + mirror_x0) * 0.5, y, z_min + 0.03), Vector3(mirror_x0 - x_min, 0.07, 0.06))
		wall_builder.box("dark_wood", Vector3((x_max + mirror_x1) * 0.5, y, z_min + 0.03), Vector3(x_max - mirror_x1, 0.07, 0.06))


func _build_decor() -> void:
	var b := main_builder
	# камидза на восточной стене: ниша, полка, свиток
	var kx := x_max - 0.05
	var kz := 3.0
	b.box("dark_wood", Vector3(kx - 0.35, 0.25, kz), Vector3(0.7, 0.5, 2.6))           # возвышение
	b.box("tatami", Vector3(kx - 0.35, 0.505, kz), Vector3(0.66, 0.01, 2.5))
	b.box("dark_wood", Vector3(kx - 0.2, 2.35, kz), Vector3(0.4, 0.06, 1.6))           # полка (камидана)
	b.box("gold", Vector3(kx - 0.22, 2.48, kz), Vector3(0.22, 0.2, 0.34))              # маленькое святилище
	b.box("paper", Vector3(kx - 0.015, 1.55, kz), Vector3(0.01, 1.3, 0.48))            # свиток
	b.box("dark_wood", Vector3(kx - 0.02, 2.22, kz), Vector3(0.03, 0.03, 0.56))
	b.box("dark_wood", Vector3(kx - 0.02, 0.88, kz), Vector3(0.03, 0.03, 0.56))
	var label := Label3D.new()
	label.text = "剣\n心\n一\n如"
	label.font = load("res://assets/fonts/NotoSansJP-UI.ttf")
	label.font_size = 96
	label.pixel_size = 0.0022
	label.line_spacing = -8.0
	label.modulate = Color(0.08, 0.07, 0.07)
	label.outline_size = 0
	label.shaded = true
	label.double_sided = false
	label.position = Vector3(kx - 0.03, 1.56, kz)
	label.rotation = Vector3(0, -PI * 0.5, 0)
	add_child(label)
	# нафудакакэ — доска с табличками на западной стене
	var nx := x_min + 0.05
	var nz := 4.0
	b.box("dark_wood", Vector3(nx + 0.02, 2.0, nz), Vector3(0.04, 0.9, 2.2))
	for row in range(4):
		for col in range(12):
			var tz := nz - 0.99 + col * 0.18
			var ty := 2.33 - row * 0.21
			b.box("paper", Vector3(nx + 0.05, ty, tz), Vector3(0.012, 0.17, 0.13))
	# скамья у южной стены
	b.box("dark_wood", Vector3(0, 0.42, z_max - 0.5), Vector3(4.0, 0.06, 0.4))
	for sx in [-1.8, 1.8]:
		b.box("dark_wood", Vector3(sx, 0.2, z_max - 0.5), Vector3(0.08, 0.4, 0.35))


func _sky_shader_params() -> Dictionary:
	return {
		"floor_color": Color(0.36, 0.25, 0.15),
		"wall_color": Color(0.6, 0.55, 0.46),
		"window_color": Color(1.45, 1.4, 1.28),
	}

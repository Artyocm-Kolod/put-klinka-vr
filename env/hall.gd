class_name Hall
extends Node3D
## Базовый зал: пол, стены, потолок, коллизии, окружение, свет, проём
## зеркала в северной стене. Наследники (Dojo, EuroHall) задают материалы
## и убранство. Игрок стоит в (0, 0, 0) лицом к зеркалу (-Z).

var x_min := -5.0
var x_max := 5.0
var z_min := -4.0          # северная стена с зеркалом
var z_max := 10.0
var height := 4.4
var mirror_x0 := -1.6
var mirror_x1 := 1.6
var mirror_y0 := 0.06
var mirror_y1 := 2.55

var static_mesh: MeshInstance3D      # отражается в зеркале
var mirror_wall_mesh: MeshInstance3D # стена с проёмом (не отражается)
var mirrorable: Array[MeshInstance3D] = []
var world_env: WorldEnvironment
var sun: DirectionalLight3D
var main_builder := EnvBuilder.new()
var wall_builder := EnvBuilder.new()

## Опорные точки для режимов
## Игрок стоит в 1,9 м от зеркала: отражение на расстоянии ~3,8 м,
## как в настоящем зале с зеркальной стеной.
var player_spot := Vector3(0.0, 0.0, -2.1)
var player_forward := Vector3.FORWARD
var rack_xform := Transform3D(Basis(), Vector3(0.95, 0.0, -2.95))
var pole_rack_xform := Transform3D(Basis(), Vector3(-1.1, 0.0, -2.95))
## Центр зала для мишеней и партнёра (режимы ставят игрока сюда сами)
var center_spot := Vector3(0.0, 0.0, 3.0)
var target_spot := Vector3(0.0, 0.0, 1.4)
var partner_spot := Vector3(0.0, 0.0, 0.4)


func build() -> void:
	_setup_materials()
	_build_shell()
	_build_decor()
	static_mesh = MeshInstance3D.new()
	static_mesh.name = "Static"
	static_mesh.mesh = main_builder.build()
	static_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(static_mesh)
	mirrorable.append(static_mesh)
	if not wall_builder.is_empty():
		mirror_wall_mesh = MeshInstance3D.new()
		mirror_wall_mesh.name = "MirrorWall"
		mirror_wall_mesh.mesh = wall_builder.build()
		mirror_wall_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mirror_wall_mesh)
	_build_collision()
	_build_environment()
	_build_lights()


# --- Переопределяется в наследниках ------------------------------------------

func _setup_materials() -> void:
	pass


func _build_shell() -> void:
	pass


func _build_decor() -> void:
	pass


func _sky_shader_params() -> Dictionary:
	return {}


func _ambient_energy() -> float:
	return 0.9


# --- Общие части -------------------------------------------------------------

## Северная стена с проёмом под зеркало: четыре куска вокруг проёма.
func build_mirror_wall(key: String, y0: float, y1: float) -> void:
	var z := z_min
	var n := Vector3.BACK
	# слева и справа от проёма
	wall_builder.wall(key, Vector3(x_min, 0, z), Vector3(mirror_x0, 0, z), y0, y1, n)
	wall_builder.wall(key, Vector3(mirror_x1, 0, z), Vector3(x_max, 0, z), y0, y1, n)
	# над и под проёмом
	if y1 > mirror_y1:
		wall_builder.wall(key, Vector3(mirror_x0, 0, z), Vector3(mirror_x1, 0, z), maxf(y0, mirror_y1), y1, n)
	if y0 < mirror_y0:
		wall_builder.wall(key, Vector3(mirror_x0, 0, z), Vector3(mirror_x1, 0, z), y0, minf(y1, mirror_y0), n)


func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = Layers.ENV
	body.collision_mask = 0
	add_child(body)
	var cx := (x_min + x_max) * 0.5
	var cz := (z_min + z_max) * 0.5
	var sx := x_max - x_min
	var sz := z_max - z_min
	_add_box_shape(body, Vector3(cx, -0.25, cz), Vector3(sx + 2.0, 0.5, sz + 2.0))           # пол
	_add_box_shape(body, Vector3(cx, height + 0.25, cz), Vector3(sx + 2.0, 0.5, sz + 2.0))   # потолок
	_add_box_shape(body, Vector3(x_min - 0.25, height * 0.5, cz), Vector3(0.5, height, sz))
	_add_box_shape(body, Vector3(x_max + 0.25, height * 0.5, cz), Vector3(0.5, height, sz))
	_add_box_shape(body, Vector3(cx, height * 0.5, z_min - 0.25), Vector3(sx, height, 0.5))
	_add_box_shape(body, Vector3(cx, height * 0.5, z_max + 0.25), Vector3(sx, height, 0.5))
	var pm := PhysicsMaterial.new()
	pm.friction = 0.8
	pm.bounce = 0.1
	body.physics_material_override = pm


func _add_box_shape(body: StaticBody3D, center: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = center
	body.add_child(cs)


func _build_environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://env/interior_sky.gdshader")
	var params := _sky_shader_params()
	for k in params.keys():
		sm.set_shader_parameter(k, params[k])
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = _ambient_energy()
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.glow_enabled = false
	env.ssao_enabled = false
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	env.fog_enabled = false
	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)


func _build_lights() -> void:
	sun = DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-55.0), deg_to_rad(35.0), 0.0)
	sun.light_energy = 0.55
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.shadow_enabled = false
	sun.light_specular = 0.6
	add_child(sun)


## Плоскость зеркала (для отражения).
func mirror_plane_z() -> float:
	return z_min


## Стекло и рама зеркала (на стороне зала).
func build_mirror_frame(frame_key: String) -> void:
	var t := 0.05
	var z := z_min + 0.025
	var w := mirror_x1 - mirror_x0
	var cx := (mirror_x0 + mirror_x1) * 0.5
	var h := mirror_y1 - mirror_y0
	var cy := (mirror_y0 + mirror_y1) * 0.5
	main_builder.box(frame_key, Vector3(cx, mirror_y1 + t * 0.5, z), Vector3(w + t * 2.0, t, 0.05))
	main_builder.box(frame_key, Vector3(cx, mirror_y0 - t * 0.5 + 0.01, z), Vector3(w + t * 2.0, t, 0.05))
	main_builder.box(frame_key, Vector3(mirror_x0 - t * 0.5, cy, z), Vector3(t, h + t * 2.0, 0.05))
	main_builder.box(frame_key, Vector3(mirror_x1 + t * 0.5, cy, z), Vector3(t, h + t * 2.0, 0.05))
	var glass := MeshInstance3D.new()
	glass.name = "MirrorGlass"
	var qm := QuadMesh.new()
	qm.size = Vector2(w, h)
	glass.mesh = qm
	glass.position = Vector3(cx, cy, z_min + 0.003)
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.albedo_color = Color(0.75, 0.85, 0.95, 0.05)
	glass.material_override = gm
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glass)

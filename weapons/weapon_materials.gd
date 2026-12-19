class_name WeaponMaterials
extends RefCounted
## Общие материалы оружия (кэшируются, чтобы не плодить копии).

static var _cache: Dictionary = {}


static func get_mat(key: String) -> Material:
	if _cache.has(key):
		return _cache[key]
	var m := _make(key)
	_cache[key] = m
	return m


static func _std(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m


static func _make(key: String) -> Material:
	match key:
		"blade":
			var m := ShaderMaterial.new()
			m.shader = load("res://weapons/blade.gdshader")
			return m
		"blade_iaito":
			var m := ShaderMaterial.new()
			m.shader = load("res://weapons/blade.gdshader")
			m.set_shader_parameter("hamon_color", Color(0.8, 0.81, 0.83))
			m.set_shader_parameter("ji_color", Color(0.66, 0.67, 0.7))
			m.set_shader_parameter("metallic_amount", 0.8)
			return m
		"blade_wood":
			var m := ShaderMaterial.new()
			m.shader = load("res://weapons/blade.gdshader")
			m.set_shader_parameter("wooden", true)
			return m
		"blade_wood_dark":
			var m := ShaderMaterial.new()
			m.shader = load("res://weapons/blade.gdshader")
			m.set_shader_parameter("wooden", true)
			m.set_shader_parameter("wood_light", Color(0.42, 0.26, 0.16))
			m.set_shader_parameter("wood_dark", Color(0.24, 0.14, 0.08))
			return m
		"glaive_blade":
			var m := ShaderMaterial.new()
			m.shader = load("res://weapons/blade.gdshader")
			m.set_shader_parameter("hamon_amp", 0.0)
			m.set_shader_parameter("hamon_base", 0.12)
			m.set_shader_parameter("hamon_color", Color(0.8, 0.8, 0.8))
			m.set_shader_parameter("ji_color", Color(0.6, 0.6, 0.62))
			m.set_shader_parameter("shinogi_line", 2.0)
			return m
		"tsuka":
			var m := ShaderMaterial.new()
			m.shader = load("res://weapons/tsuka.gdshader")
			return m
		"iron":
			return _std(Color(0.16, 0.15, 0.14), 0.75, 0.55)
		"brass":
			return _std(Color(0.78, 0.6, 0.3), 1.0, 0.3)
		"copper":
			return _std(Color(0.72, 0.42, 0.28), 1.0, 0.35)
		"gold":
			return _std(Color(0.9, 0.74, 0.35), 1.0, 0.25)
		"black_lacquer":
			return _std(Color(0.03, 0.03, 0.035), 0.0, 0.2)
		"steel":
			return _std(Color(0.62, 0.63, 0.66), 0.9, 0.3)
		"ash_wood":
			var m := ShaderMaterial.new()
			m.shader = load("res://weapons/blade.gdshader")
			m.set_shader_parameter("wooden", true)
			m.set_shader_parameter("wood_light", Color(0.7, 0.55, 0.36))
			m.set_shader_parameter("wood_dark", Color(0.5, 0.36, 0.22))
			return m
		"leather":
			return _std(Color(0.28, 0.16, 0.09), 0.0, 0.8)
		"ghost":
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(0.55, 0.85, 1.0, 0.28)
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.no_depth_test = false
			return m
		"ghost_instructor":
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(0.4, 0.95, 0.7, 0.45)
			return m
	push_warning("Нет материала %s" % key)
	return _std(Color.MAGENTA, 0.0, 1.0)

class_name Panel3D
extends Node3D
## Плавающая панель интерфейса: Control-интерфейс рисуется в SubViewport,
## текстура натягивается на прямоугольник в мире. Нажатия лучом контроллера
## переводятся в события мыши внутри SubViewport.

signal closed

var viewport: SubViewport
var quad: MeshInstance3D
var body: StaticBody3D
var size_px := Vector2i(1100, 760)
var size_m := Vector2(0.9, 0.62)
var content: Control
var _hover_px := Vector2(-1, -1)
var _mat: StandardMaterial3D


func setup(px: Vector2i, width_m: float) -> void:
	size_px = px
	size_m = Vector2(width_m, width_m * float(px.y) / float(px.x))
	viewport = SubViewport.new()
	viewport.size = size_px
	viewport.transparent_bg = true
	viewport.gui_embed_subwindows = true
	viewport.handle_input_locally = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport)

	quad = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size_m
	quad.mesh = qm
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.albedo_texture = viewport.get_texture()
	_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	_mat.cull_mode = BaseMaterial3D.CULL_BACK
	_mat.render_priority = 10
	quad.material_override = _mat
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(quad)

	body = StaticBody3D.new()
	body.collision_layer = Layers.UI
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(size_m.x, size_m.y, 0.01)
	cs.shape = bs
	body.add_child(cs)
	add_child(body)
	body.set_meta("panel", self)


func set_content(c: Control) -> void:
	if content:
		content.queue_free()
	content = c
	c.theme = UITheme.get_theme()
	viewport.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func set_active(on: bool) -> void:
	visible = on
	body.collision_layer = Layers.UI if on else 0
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if on else SubViewport.UPDATE_DISABLED


## Мировая точка на панели -> пиксели SubViewport.
func world_to_px(p: Vector3) -> Vector2:
	var local := global_transform.affine_inverse() * p
	var uv := Vector2(local.x / size_m.x + 0.5, 0.5 - local.y / size_m.y)
	return uv * Vector2(size_px)


func pointer_move(p: Vector3) -> void:
	var px := world_to_px(p)
	if px.distance_to(_hover_px) < 0.5:
		return
	_hover_px = px
	var ev := InputEventMouseMotion.new()
	ev.position = px
	ev.global_position = px
	viewport.push_input(ev)


func pointer_button(p: Vector3, pressed: bool) -> void:
	var px := world_to_px(p)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = px
	ev.global_position = px
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	viewport.push_input(ev)


func pointer_scroll(p: Vector3, amount: float) -> void:
	var px := world_to_px(p)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_WHEEL_UP if amount > 0.0 else MOUSE_BUTTON_WHEEL_DOWN
	ev.pressed = true
	ev.factor = absf(amount)
	ev.position = px
	ev.global_position = px
	viewport.push_input(ev)


func pointer_exit() -> void:
	_hover_px = Vector2(-1, -1)
	var ev := InputEventMouseMotion.new()
	ev.position = Vector2(-100, -100)
	ev.global_position = ev.position
	viewport.push_input(ev)


## Поставить панель перед головой на расстоянии dist, повернув к пользователю.
func place_in_front(head: Transform3D, dist := 0.95, height_offset := -0.12) -> void:
	var fwd := BodyMetrics.head_forward(head)
	var pos := head.origin + fwd * dist + Vector3.UP * height_offset
	# панель перпендикулярна линии взгляда на неё (чуть наклонена к глазам)
	var to_panel := (pos - head.origin).normalized()
	global_transform = Transform3D(Basis.looking_at(to_panel, Vector3.UP), pos)

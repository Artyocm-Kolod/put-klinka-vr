class_name LaserPointer
extends Node3D
## Луч от позы aim контроллера. Нажатие курка — щелчок по панели,
## стик вверх/вниз — прокрутка. Луч виден, только когда указывает на панель.

const MAX_DIST := 4.0

var hand: HandState
var enabled := true
var _beam: MeshInstance3D
var _dot: MeshInstance3D
var _panel: Panel3D
var _hit := Vector3.ZERO
var _pressed := false
var _scroll_acc := 0.0


func setup(h: HandState) -> void:
	hand = h
	_beam = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.0015
	cyl.bottom_radius = 0.0015
	cyl.height = 1.0
	cyl.radial_segments = 6
	cyl.rings = 1
	_beam.mesh = cyl
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.55, 0.45, 0.6)
	_beam.material_override = m
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.top_level = true
	add_child(_beam)
	_dot = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.006
	sm.height = 0.012
	sm.radial_segments = 8
	sm.rings = 4
	_dot.mesh = sm
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_color = Color(1.0, 0.85, 0.7)
	dm.no_depth_test = true
	dm.render_priority = 20
	_dot.material_override = dm
	_dot.top_level = true
	add_child(_dot)
	_beam.visible = false
	_dot.visible = false


func is_pointing_at_ui() -> bool:
	return _panel != null


func _physics_process(_delta: float) -> void:
	if hand == null:
		return
	var new_panel: Panel3D = null
	if enabled and hand.tracked:
		var from := hand.aim.origin
		var dir := -hand.aim.basis.z.normalized()
		var space := get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * MAX_DIST, Layers.UI)
		q.collide_with_areas = false
		q.collide_with_bodies = true
		var res := space.intersect_ray(q)
		if not res.is_empty():
			var col: Object = res["collider"]
			if col and col.has_meta("panel"):
				new_panel = col.get_meta("panel")
				_hit = res["position"]
	if new_panel != _panel:
		if _panel and is_instance_valid(_panel):
			if _pressed:
				_panel.pointer_button(_hit, false)
				_pressed = false
			_panel.pointer_exit()
		_panel = new_panel
	_update_visual()


func _process(delta: float) -> void:
	if _panel == null or not is_instance_valid(_panel):
		_panel = null
		return
	_panel.pointer_move(_hit)
	if hand.trigger_pressed:
		_panel.pointer_button(_hit, true)
		_pressed = true
		hand.rumble(0.25, 0.02)
		Sfx.play_ui("ui_click")
	elif hand.trigger_released and _pressed:
		_panel.pointer_button(_hit, false)
		_pressed = false
	if absf(hand.stick.y) > 0.4:
		_scroll_acc += hand.stick.y * delta * 8.0
		if absf(_scroll_acc) >= 1.0:
			_panel.pointer_scroll(_hit, signf(_scroll_acc))
			_scroll_acc = 0.0


func _update_visual() -> void:
	var show := _panel != null
	_beam.visible = show
	_dot.visible = show
	if not show:
		return
	var from := hand.aim.origin
	var seg_len := from.distance_to(_hit)
	var dir := (_hit - from) / maxf(seg_len, 1e-4)
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var x := up.cross(dir).normalized()
	var z := x.cross(dir).normalized()
	_beam.global_transform = Transform3D(Basis(x, dir * seg_len, z), from + dir * seg_len * 0.5)
	_dot.global_position = _hit

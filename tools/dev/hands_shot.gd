extends Node3D
## Крупные планы кистей на рукояти: глаза игрока и вид спереди (проверка на ПК).
## godot --path . --xr-mode off res://tools/dev/hands_shot.tscn -- <папка>

var out_dir := "user://shots"
var cam := Camera3D.new()
var views := {
	"hands_eyes": [Vector3(0.0, 1.62, 0.05), Vector3(0.0, 1.12, -0.42)],
	"hands_front": [Vector3(0.0, 1.25, -1.0), Vector3(0.0, 1.12, -0.35)],
	"hands_left": [Vector3(-0.6, 1.3, -0.35), Vector3(0.0, 1.12, -0.35)],
	"hands_right": [Vector3(0.6, 1.3, -0.35), Vector3(0.0, 1.12, -0.35)],
}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.75, 0.73, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.5, 0)
	add_child(sun)
	# тюдан: рукоять наклонена вперёд, правая у цубы, левая у касиры
	var axis := Vector3(0.0, 0.62, -0.78).normalized()
	var edge := Vector3(0.0, -0.78, -0.62)
	var z := -axis
	var y := -edge.normalized()
	var b := Basis(y.cross(z).normalized(), y, z)
	var sword := MeshInstance3D.new()
	var spec := WeaponSpec.make("katana")
	var m := BodyMetrics.new()
	var body := m.body_frame(Transform3D(Basis(), Vector3(0, 1.62, 0.05)))
	sword.mesh = WeaponMesh.build(spec)
	add_child(sword)
	sword.global_transform = Transform3D(b, Vector3(0, 1.2, -0.42))
	for side in [HandState.RIGHT, HandState.LEFT]:
		var hv := HandVisual.new()
		add_child(hv)
		hv.setup(side)
		var u := spec.grip_slots[0] if side == HandState.RIGHT else spec.grip_slots[1]
		hv.global_transform = Transform3D(b, sword.global_transform * WeaponSpec.point_at(u))
		hv.aim_forearm(m.elbow(body, side, hv.wrist_world()))
		# та же кисть отдельно, большим пальцем вверх
		var free := HandVisual.new()
		add_child(free)
		free.setup(side)
		var x := 0.2 if side == HandState.RIGHT else -0.2
		free.global_transform = Transform3D(Basis(Vector3.RIGHT, Vector3(0, 0, 1), Vector3(0, -1, 0)), Vector3(x, 1.12, -0.42))
		free.aim_forearm(m.elbow(body, side, free.wrist_world()))
	cam.fov = 50.0
	add_child(cam)
	cam.make_current()
	for v in views:
		cam.look_at_from_position(views[v][0], views[v][1])
		for i in range(4):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out_dir.path_join(v + ".png"))
		print("shot ", v)
	get_tree().quit()

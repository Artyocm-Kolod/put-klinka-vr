extends Node3D
## Снимки призрака по ключевым позам всех техник (для проверки глазами).
## godot --path . --xr-mode off res://tools/dev/tech_sheet.tscn -- <папка> [категория]

var out_dir := "user://tech"
var ids: Array[String] = []
var inst: Array[Instructor] = []
var cam: Camera3D
var idx := -1
var wait := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_window().size = Vector2i(1500, 420)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.17, 0.2)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	add_child(env)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.7
	add_child(cam)
	cam.position = Vector3(0, 1.2, 8)
	cam.make_current()
	for id in TechniqueLibrary.shared().order:
		var t: Technique = TechniqueLibrary.shared().techniques[id]
		if args.size() < 2 or t.category == args[1]:
			ids.append(id)


func _process(_d: float) -> void:
	if idx >= ids.size():
		return                      # выход уже запрошен
	wait -= 1
	if wait > 0:
		return
	if idx >= 0:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out_dir.path_join("%02d_%s.png" % [idx, ids[idx]]))
	idx += 1
	if idx >= ids.size():
		get_tree().quit()
		return
	wait = 3
	var pole: bool = TechniqueLibrary.shared().techniques[ids[idx]].weapon == "glaive"
	cam.size = 5.8 if pole else 2.7
	cam.position.y = -0.15 if pole else 1.2
	get_window().size = Vector2i(1900, 800) if pole else Vector2i(1500, 420)
	for n in inst:
		n.queue_free()
	inst.clear()
	var t: Technique = TechniqueLibrary.shared().techniques[ids[idx]]
	var pl := TechniquePlayer.new()
	pl.setup(t)
	var stops := pl.stops()
	var n := mini(stops.size(), 5)
	for i in range(n):
		var at := stops[int(round(float(i) * (stops.size() - 1) / maxf(n - 1, 1)))]
		for v in range(2):
			var g := Instructor.new()
			add_child(g)
			g.setup(BodyMetrics.new(), WeaponSpec.make(str(t.data.get("variant", t.weapon))))
			g.show_technique(t)
			g.stage.transform = Transform3D.IDENTITY
			g.caption.visible = false
			g.body.visible = true
			g.player.playing = false
			g.player.time = at
			g.apply_pose()
			# сбоку (лицом вправо) и спереди
			g.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5 if v == 0 else PI), Vector3(-4.0 + i * 1.95 + v * 1.0, 0, 0))
			if t.weapon == "glaive":
				# древко длинное: два ряда, сбоку и спереди
				g.position = Vector3(-5.9 + i * 2.75, 0.0 if v == 0 else -2.9, 0)
			inst.append(g)

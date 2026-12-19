extends Node
## Снимки экрана для визуальной проверки на ПК (без шлема).
## godot --path . --xr-mode off res://tools/dev/shots.tscn -- <папка>

var app: Node3D
var out_dir := "user://shots"
var frame := 0
var cam: Camera3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	Store.profile()["calibrated"] = true
	Store.set_setting("hall", "dojo")
	app = load("res://main/main.tscn").instantiate()
	add_child(app)
	cam = Camera3D.new()
	cam.fov = 70.0
	add_child(cam)


func _physics_process(_d: float) -> void:
	frame += 1
	match frame:
		20:
			_shot("01_menu")
			app.menu.show_screen(app.menu.settings_screen)
		23:
			_shot("01b_settings")
			app.menu.show_screen(app.menu.help_screen)
		26:
			_shot("01c_help")
			app.menu.show_screen(app.menu.weapon_screen)
		29:
			_shot("01d_weapons")
		32:
			app.close_menu()
			var katana: Weapon = app.weapons[0]
			app.grab.grab(HandState.RIGHT, katana)
			app.grab.grab(HandState.LEFT, katana)
		95:
			_shot("02_katana_mirror")
			cam.global_transform = Transform3D(Basis(), _p(1.6, 1.5, -1.2)).looking_at(_p(0, 1.1, -0.3))
			cam.make_current()
		98:
			_shot("03_katana_side")
			cam.global_transform = Transform3D(Basis(), _p(-0.2, 1.7, 1.8)).looking_at(_p(0.6, 1.0, -1.2))
		100:
			_shot("04_racks")
			cam.global_transform = Transform3D(Basis(), _p(0.0, 1.6, 2.5)).looking_at(_p(0, 1.4, -6))
		105:
			_shot("05_hall_wide")
			app.set_hall("euro")
		150:
			_shot("06_euro_wide")
			cam.clear_current()
			var glaive: Weapon = null
			for w in app.weapons:
				if w.spec.kind == "glaive":
					glaive = w
			app.grab.release(HandState.RIGHT)
			app.grab.release(HandState.LEFT)
			if glaive:
				app.grab.grab(HandState.RIGHT, glaive)
				app.grab.grab(HandState.LEFT, glaive)
		230:
			_shot("07_glaive_mirror")
			cam.global_transform = Transform3D(Basis(), _p(2.4, 1.6, -0.8)).looking_at(_p(0, 1.0, -0.6))
			cam.make_current()
		235:
			_shot("08_glaive_side")
			get_tree().quit()


func _shot(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("shot ", name)


func _p(x: float, y: float, z: float) -> Vector3:
	return app.hall.player_spot + Vector3(x, y, z)

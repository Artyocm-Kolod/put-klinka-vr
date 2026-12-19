extends Node
## Проверка: все скрипты и шейдеры проекта загружаются без ошибок.
## Запуск (с автозагрузками): godot --headless --path . res://tools/ci/check_scripts.tscn

const SKIP := ["res://addons", "res://.godot", "res://android", "res://build"]

var _failed: Array[String] = []
var _count := 0


func _ready() -> void:
	_scan("res://")
	print("Проверено файлов: %d" % _count)
	if _failed.is_empty():
		print("CHECK OK: ошибок нет")
		get_tree().quit(0)
	else:
		for f in _failed:
			printerr("ОШИБКА: ", f)
		get_tree().quit(1)


func _scan(dir_path: String) -> void:
	for s in SKIP:
		if dir_path.begins_with(s):
			return
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if fname.begins_with("."):
			fname = dir.get_next()
			continue
		var path := dir_path.path_join(fname)
		if dir.current_is_dir():
			_scan(path)
		elif fname.ends_with(".gd") or fname.ends_with(".gdshader"):
			_count += 1
			var res := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REUSE)
			if res == null:
				_failed.append(path)
			elif res is GDScript and not (res as GDScript).can_instantiate():
				_failed.append(path + " (ошибка компиляции)")
		fname = dir.get_next()

extends GutTest
## Все символы интерфейса (кириллица, знаки, кана, кандзи) есть во
## встроенных шрифтах. Если тест упал — запустите tools/subset_fonts.py.

const SKIP_DIRS := ["res://addons", "res://.godot", "res://android", "res://build", "res://tests", "res://tools"]
const EXTS := ["gd", "json", "tscn", "tres", "cfg"]


func _collect(dir_path: String, out: Dictionary) -> void:
	for s in SKIP_DIRS:
		if dir_path.begins_with(s):
			return
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != "":
		if not f.begins_with("."):
			var p := dir_path.path_join(f)
			if dir.current_is_dir():
				_collect(p, out)
			elif f.get_extension() in EXTS:
				var text := FileAccess.get_file_as_string(p)
				for i in range(text.length()):
					var c := text.unicode_at(i)
					if c >= 0x80:
						out[c] = p
		f = dir.get_next()


func test_all_ui_chars_have_glyphs() -> void:
	var main: FontFile = load("res://assets/fonts/NotoSans-UI.ttf")
	var jp: FontFile = load("res://assets/fonts/NotoSansJP-UI.ttf")
	assert_not_null(main)
	assert_not_null(jp)
	var chars := {}
	_collect("res://", chars)
	var missing := []
	for c in chars.keys():
		# эмодзи и служебные символы в комментариях не рисуются интерфейсом
		if c >= 0x1F000 or (c >= 0xFE00 and c <= 0xFE0F) or c == 0xFEFF:
			continue
		if not main.has_char(c) and not jp.has_char(c):
			missing.append("%s U+%04X (%s)" % [String.chr(c), c, chars[c]])
	assert_eq(missing.size(), 0, "нет глифов: " + ", ".join(missing.slice(0, 20)))
	assert_gt(chars.size(), 50)

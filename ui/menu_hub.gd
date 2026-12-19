class_name MenuHub
extends Panel3D
## Главная плавающая панель: стек экранов (главное меню, выбор оружия,
## настройки, справка). Экраны строятся кодом, все настройки — внутри VR.

var app: Node
var _stack: Array[Callable] = []


func init(a: Node) -> void:
	app = a
	setup(Vector2i(1100, 900), 0.92)


func show_screen(builder: Callable, push := true) -> void:
	if push:
		_stack.append(builder)
	var root := UIKit.panel()
	var content: Control = builder.call()
	# длинные экраны прокручиваются стиком
	root.add_child(UIKit.scroll(content))
	set_content(root)


func back() -> void:
	if _stack.size() > 1:
		_stack.pop_back()
		show_screen(_stack.back(), false)
	else:
		app.call("close_menu")


func reset_to(builder: Callable) -> void:
	_stack.clear()
	show_screen(builder)


func _footer(v: VBoxContainer, with_back := true) -> void:
	v.add_child(UIKit.spacer(6))
	if with_back:
		v.add_child(UIKit.button("◀  Назад", back, 64, 28))


# --- Экраны ------------------------------------------------------------------

func main_screen() -> Control:
	var v := UIKit.vbox(10)
	v.add_child(UIKit.title("Путь клинка  道", "VR-тренажёр: катана и глефа · версия %s" % ProjectSettings.get_setting("application/config/version", "")))
	var modes: Array = app.call("available_modes")
	for m in modes:
		var btn := UIKit.button(str(m["title"]), func() -> void: app.call("start_mode", m["id"]), 62, 30)
		btn.disabled = not bool(m.get("enabled", true))
		v.add_child(btn)
	var row := UIKit.hbox()
	row.add_child(UIKit.button("Оружие", func() -> void: show_screen(weapon_screen), 62, 28))
	row.add_child(UIKit.button("Настройки", func() -> void: show_screen(settings_screen), 62, 28))
	row.add_child(UIKit.button("Справка", func() -> void: show_screen(help_screen), 62, 28))
	v.add_child(row)
	var row2 := UIKit.hbox()
	row2.add_child(UIKit.button("Калибровка", func() -> void: app.call("start_calibration"), 58, 26))
	row2.add_child(UIKit.button("Закрыть меню", func() -> void: app.call("close_menu"), 58, 26))
	v.add_child(row2)
	return v


func weapon_screen() -> Control:
	var v := UIKit.vbox(14)
	v.add_child(UIKit.title("Оружие", "Возьмите оружие со стойки кнопкой хвата (grip)"))
	var katana_opts := [
		["katana", "Катана 刀"],
		["iaito", "Иайто 居合刀"],
		["bokken", "Боккэн 木刀"],
	]
	v.add_child(UIKit.selector("Меч на стойке", katana_opts, Store.get_setting("katana_variant", "katana"),
		func(val: Variant) -> void: app.call("set_weapon_variant", "katana_variant", val)))
	var glaive_opts := [
		["glaive", "Глефа"],
		["glaive_hook", "Глефа с крюком"],
	]
	v.add_child(UIKit.selector("Древковое", glaive_opts, Store.get_setting("glaive_variant", "glaive"),
		func(val: Variant) -> void: app.call("set_weapon_variant", "glaive_variant", val)))
	var hall_opts := [["dojo", "Додзё 道場"], ["euro", "Европейский зал"]]
	v.add_child(UIKit.selector("Зал", hall_opts, Store.get_setting("hall", "dojo"),
		func(val: Variant) -> void: app.call("set_hall", val)))
	v.add_child(UIKit.button("Вернуть оружие на стойки", func() -> void: app.call("return_weapons"), 64, 28))
	_footer(v)
	return v


func settings_screen() -> Control:
	var v := UIKit.vbox(10)
	v.add_child(UIKit.title("Настройки"))
	var list := UIKit.vbox(10)
	list.add_child(UIKit.selector("Хват катаны", [["two", "Две руки"], ["one", "Одна рука"]],
		Store.get_setting("katana_grip_mode", "two"), func(val: Variant) -> void: _apply_setting("katana_grip_mode", val)))
	list.add_child(UIKit.selector("Ведущая рука", [[false, "Правая"], [true, "Левая (левша)"]],
		Store.is_left_handed(), func(val: Variant) -> void: app.call("set_left_handed", bool(val))))
	list.add_child(UIKit.slider("Наклон хвата, °", -30, 30, 5, float(Store.get_setting("grip_pitch_deg", 0.0)),
		func(val: float) -> void: _apply_setting("grip_pitch_deg", val), "%+.0f"))
	list.add_child(UIKit.selector("Частота экрана", [[90, "90 Гц"], [120, "120 Гц"]],
		int(Store.get_setting("refresh_rate", 90)), func(val: Variant) -> void: app.call("set_refresh_rate", int(val))))
	list.add_child(UIKit.slider("Вибрация", 0, 1, 0.1, float(Store.get_setting("haptics", 1.0)),
		func(val: float) -> void: _apply_setting("haptics", val), "%.0f%%", 100.0))
	list.add_child(UIKit.slider("Громкость", 0, 1, 0.05, float(Store.get_setting("volume_master", 0.9)),
		func(val: float) -> void: _apply_setting("volume_master", val), "%.0f%%", 100.0))
	list.add_child(UIKit.slider("Свист клинка", 0, 1, 0.05, float(Store.get_setting("volume_swoosh", 1.0)),
		func(val: float) -> void: _apply_setting("volume_swoosh", val), "%.0f%%", 100.0))
	list.add_child(UIKit.slider("Звуки ударов", 0, 1, 0.05, float(Store.get_setting("volume_sfx", 1.0)),
		func(val: float) -> void: _apply_setting("volume_sfx", val), "%.0f%%", 100.0))
	list.add_child(UIKit.selector("Зеркало", [[true, "Включено"], [false, "Выключено"]],
		bool(Store.get_setting("mirror", true)), func(val: Variant) -> void: _apply_setting("mirror", bool(val))))
	list.add_child(UIKit.selector("Поворот стиком", [[true, "Рывком 45°"], [false, "Выключен"]],
		bool(Store.get_setting("snap_turn", true)), func(val: Variant) -> void: _apply_setting("snap_turn", bool(val))))
	list.add_child(UIKit.selector("Контур контроллера", [[true, "Показывать"], [false, "Скрыть"]],
		bool(Store.get_setting("show_ghost", true)), func(val: Variant) -> void: _apply_setting("show_ghost", bool(val))))
	v.add_child(list)
	_footer(v)
	return v


func _apply_setting(key: String, val: Variant) -> void:
	Store.set_setting(key, val)
	app.call("on_settings_changed")


func help_screen() -> Control:
	var v := UIKit.vbox(10)
	v.add_child(UIKit.title("Справка", "Управление контроллерами Touch Plus"))
	var text := """[b]Взять оружие[/b] — коснитесь его рукой и зажмите кнопку хвата (grip). Отпустите обе руки — оружие упадёт.
[b]Катана двумя руками[/b] — правая рука у цубы, левая у касиры (у левши наоборот). Режим меняется в настройках.
[b]Глефа[/b] — хват в любой точке древка. Курок при зажатом хвате ослабляет кисть: древко скользит через ладонь.
[b]Меню[/b] — кнопка ≡ на левом контроллере или меню на запястье: поверните левое запястье к себе.
[b]Луч[/b] — наведите контроллер на панель, курок — нажать, стик — прокрутка.
[b]Поворот[/b] — стик неведущей руки (рывком на 45°).
[b]Призрачный контур[/b] — показывает, где на самом деле ваш контроллер, когда оружие упёрлось.
Безопасность: используется граница Guardian вашего Quest. Освободите место — размах катаны около 2 м, глефы — до 3 м."""
	v.add_child(UIKit.rich(text, 26))
	_footer(v)
	return v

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
		var btn := UIKit.button(str(m["title"]), func() -> void: app.call("choose_mode", m["id"]), 62, 30)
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
	v.add_child(UIKit.title("Оружие", "Наведите руку и зажмите хват — оружие прилетит в ладонь"))
	var katana_opts := [
		["katana", "Катана 刀"],
		["iaito", "Иайто 居合刀"],
		["bokken", "Боккэн 木刀"],
	]
	v.add_child(UIKit.selector("Меч на стойке", katana_opts, Store.get_setting("katana_variant", "katana"),
		func(val: Variant) -> void: _set_variant("katana_variant", val)))
	var glaive_opts := [
		["glaive", "Глефа"],
		["glaive_hook", "Глефа с крюком"],
	]
	v.add_child(UIKit.selector("Древковое", glaive_opts, Store.get_setting("glaive_variant", "glaive"),
		func(val: Variant) -> void: _set_variant("glaive_variant", val)))
	var hall_opts := [["dojo", "Додзё 道場"], ["euro", "Европейский зал"]]
	v.add_child(UIKit.selector("Зал", hall_opts, Store.get_setting("hall", "dojo"),
		func(val: Variant) -> void: app.call("set_hall", val)))
	var row := UIKit.hbox()
	var stock: Array = app.get("weapons")
	for i in range(stock.size()):
		row.add_child(UIKit.button((stock[i] as Weapon).spec.title, func() -> void: app.call("bring_weapon", i), 60, 26))
	v.add_child(UIKit.label("Подать мне:", 26, UITheme.TEXT_DIM))
	v.add_child(row)
	v.add_child(UIKit.button("Вернуть оружие на стойки", func() -> void: app.call("return_weapons"), 64, 28))
	_footer(v)
	return v


func _set_variant(key: String, val: Variant) -> void:
	app.call("set_weapon_variant", key, val)
	show_screen(weapon_screen, false)        # названия на кнопках другие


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
	list.add_child(UIKit.selector("Ходьба стиком", [[0.0, "Выкл."], [1.0, "Медленно"], [1.6, "Обычно"], [2.6, "Быстро"]],
		float(Store.get_setting("walk_speed", 1.6)), func(val: Variant) -> void: _apply_setting("walk_speed", float(val))))
	list.add_child(UIKit.selector("Стик для ходьбы", [[false, "Левый"], [true, "Правый"]],
		bool(Store.get_setting("swap_sticks", false)), func(val: Variant) -> void: _apply_setting("swap_sticks", bool(val))))
	list.add_child(UIKit.selector("Затемнение на ходу", [[true, "Включено"], [false, "Выключено"]],
		bool(Store.get_setting("walk_shade", true)), func(val: Variant) -> void: _apply_setting("walk_shade", bool(val))))
	list.add_child(UIKit.selector("Брать издалека", [[true, "Включено"], [false, "Выключено"]],
		bool(Store.get_setting("remote_grab", true)), func(val: Variant) -> void: _apply_setting("remote_grab", bool(val))))
	list.add_child(UIKit.selector("Поворот стиком", [[true, "Рывком 45°"], [false, "Выключен"]],
		bool(Store.get_setting("snap_turn", true)), func(val: Variant) -> void: _apply_setting("snap_turn", bool(val))))
	list.add_child(UIKit.selector("Шаги в оценке ударов", [[true, "Учитывать"], [false, "Стою на месте"]],
		bool(Store.get_setting("score_step", true)), func(val: Variant) -> void: _apply_setting("score_step", bool(val))))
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
[b]Глефа[/b] — хват в любой точке древка. Курок при зажатом хвате ослабляет кисть: древко скользит через ладонь. В уроке кольца на древке показывают, где держать: голубое — левая рука, оранжевое — правая.
[b]Урок[/b] — A или X: показ и пауза. B или Y: повторить самому. Встаньте в исходную стойку, дождитесь щелчка и бейте; оценка появится сама.
[b]Субури[/b] — A или X: начать заново, B или Y: закончить раньше.
[b]Рубка[/b] — A или X: новый мат, B или Y: закончить. Плашмя меч отскакивает, медленный удар застревает — отведите руки, чтобы выдернуть.
[b]Ката с партнёром[/b] — B или Y: начать или вернуться к показу, A или X: пауза, а в повторе — пропустить действие. Круг на полу показывает, где стоять.
[b]Иай[/b] — правая рука берёт рукоять, левая — ножны у самого устья. Чтобы вложить меч, подведите остриё к устью. B или Y: начать, A или X: пропустить действие.
[b]Спарринг[/b] — A или X: начать заново, B или Y: закончить. После удара держите остриё на противнике: без дзансина очко не засчитают.
[b]Меню[/b] — кнопка ≡ на левом контроллере или меню на запястье: поверните левое запястье к себе.
[b]Луч[/b] — наведите контроллер на панель, курок — нажать, стик — прокрутка.
[b]Взять издалека[/b] — наведите пустую руку на оружие. Оно подсветится; зажмите хват, и оно прилетит в ладонь. Ещё можно выбрать «Оружие» → «Подать мне».
[b]Ходьба[/b] — левый стик: идёте туда, куда смотрите. [b]Поворот[/b] — правый стик, рывком на 45°. Поменять местами, ускорить или выключить можно в настройках.
[b]Призрачный контур[/b] — показывает, где на самом деле ваш контроллер, когда оружие упёрлось.
Безопасность: используется граница Guardian вашего Quest. Освободите место — размах катаны около 2 м, глефы — до 3 м."""
	v.add_child(UIKit.rich(text, 26))
	v.add_child(UIKit.button("Понятия: хасудзи, дзансин, маай…", func() -> void: show_screen(concepts_screen), 62, 27))
	_footer(v)
	return v


# --- Техники и субури ----------------------------------------------------------

func categories_screen() -> Control:
	var lib := TechniqueLibrary.shared()
	var v := UIKit.vbox(12)
	v.add_child(UIKit.title("Разбор техники", "Призрак показывает, вы повторяете, программа ставит оценку"))
	var weapon := str(Store.get_setting("lesson_weapon", "katana"))
	v.add_child(UIKit.selector("Оружие", [["katana", "Катана 刀"], ["glaive", "Глефа"]], weapon, func(val: Variant) -> void:
		Store.set_setting("lesson_weapon", str(val))
		show_screen(categories_screen, false)))
	if weapon == "glaive":
		v.add_child(UIKit.label("Отдельного старинного наставления по глефе найти не удалось. Техники восстановлены по близкому оружию: алебарде, посоху и поллэксу. На каждой карточке указан источник.", 24, UITheme.TEXT_DIM))
	for cat in TechniqueSchema.categories(weapon):
		var list := lib.by_category(cat, weapon)
		if list.is_empty():
			continue
		var tried := 0
		for t in list:
			if int(Store.technique_stats(t.id)["attempts"]) > 0:
				tried += 1
		v.add_child(UIKit.button("%s   %d из %d" % [TechniqueSchema.CATEGORIES[cat], tried, list.size()],
			func() -> void: show_screen(technique_list.bind(cat)), 74, 32))
	v.add_child(UIKit.button("Понятия: хасудзи, дзансин, маай…", func() -> void: show_screen(concepts_screen), 62, 27))
	_footer(v)
	return v


func technique_list(category: String) -> Control:
	var v := UIKit.vbox(10)
	v.add_child(UIKit.title(str(TechniqueSchema.CATEGORIES[category])))
	for t in TechniqueLibrary.shared().by_category(category, "glaive" if category.begins_with("g_") else "katana"):
		var st := Store.technique_stats(t.id)
		var mark := ""
		if int(st["attempts"]) > 0:
			mark = "   лучший %.0f%s" % [st["best"], " ✓" if st["mastered"] else ""]
		var tid := t.id
		v.add_child(UIKit.button("%s%s" % [t.full_title(), mark], func() -> void: show_screen(technique_card.bind(tid)), 68, 28))
	_footer(v)
	return v


func technique_card(tid: String) -> Control:
	var lib := TechniqueLibrary.shared()
	var t := lib.get_technique(tid)
	var v := UIKit.vbox(12)
	v.add_child(UIKit.title(t.full_title(), str(t.data["name"]["romaji"])))
	v.add_child(UIKit.button("Начать урок", func() -> void: app.call("start_lesson", tid), 78, 34))
	var st := Store.technique_stats(tid)
	if int(st["attempts"]) > 0:
		v.add_child(UIKit.label("Попыток %d · лучший %.0f · средний %.0f · последний %.0f" % [st["attempts"], st["best"], st["avg"], st["last"]], 26, UITheme.GOOD))
	var text := str(t.data["summary"]) + "\n\n"
	for h in t.data["hints"]:
		text += "• %s\n" % h
	text += "\n[b]Стойки:[/b] %s → %s\n" % [TechniqueSchema.STANCES[t.data["start_stance"]], TechniqueSchema.STANCES[t.data["end_stance"]]]
	var names := PackedStringArray()
	for c in t.data["concepts"]:
		names.append(str(lib.concepts[c]["name"]))
	if names.size() > 0:
		text += "[b]Понятия:[/b] %s\n" % ", ".join(names)
	text += "%s\n[b]Источники:[/b] %s" % [TechniqueSchema.reliability_text(t.data), lib.source_text(t)]
	v.add_child(UIKit.rich(text, 26))
	_footer(v)
	return v


func concepts_screen() -> Control:
	var v := UIKit.vbox(12)
	v.add_child(UIKit.title("Понятия", "Что они значат и как их видит программа"))
	var concepts := TechniqueLibrary.shared().concepts
	var text := ""
	for c in concepts:
		text += "[color=#%s][b]%s[/b][/color]\n%s\n[color=#%s]%s[/color]\n\n" % [UITheme.GOLD.to_html(false),
			concepts[c]["name"], concepts[c]["text"], UITheme.TEXT_DIM.to_html(false), concepts[c]["check"]]
	v.add_child(UIKit.rich(text.strip_edges(), 26))
	_footer(v)
	return v


func suburi_screen() -> Control:
	var v := UIKit.vbox(10)
	v.add_child(UIKit.title("Субури 素振り", "Подходы взмахов со счётом, метрономом и разбором сторон"))
	var lib := TechniqueLibrary.shared()
	var ex := []
	for t in lib.by_category("suburi"):
		ex.append([t.id, t.title_ru()])
	for t in lib.by_category("g_drills", "glaive"):
		ex.append([t.id, "Глефа: %s" % t.title_ru().to_lower()])
	v.add_child(_choice("Упражнение", ex, "suburi_id"))
	var by_time := bool(Store.get_setting("suburi_by_time", false))
	v.add_child(UIKit.selector("Подход", [[false, "На счёт"], [true, "На время"]], by_time, func(val: Variant) -> void:
		Store.set_setting("suburi_by_time", bool(val))
		show_screen(suburi_screen, false)))
	if by_time:
		v.add_child(_choice("Длительность", [[30, "30 с"], [60, "1 мин"], [120, "2 мин"], [180, "3 мин"]], "suburi_time"))
	else:
		v.add_child(_choice("Взмахов", [[10, "10"], [20, "20"], [30, "30"], [50, "50"], [100, "100"]], "suburi_count"))
	v.add_child(_choice("Подходов", [[1, "1"], [2, "2"], [3, "3"], [5, "5"]], "suburi_sets"))
	v.add_child(_choice("Отдых", [[10, "10 с"], [20, "20 с"], [40, "40 с"], [60, "1 мин"]], "suburi_rest"))
	v.add_child(_choice("Метроном", [[0, "Выключен"], [30, "30 в мин"], [40, "40 в мин"], [50, "50 в мин"], [60, "60 в мин"], [75, "75 в мин"], [90, "90 в мин"]], "suburi_bpm"))
	v.add_child(_choice("Призрак", [[true, "Показывает"], [false, "Скрыт"]], "suburi_ghost"))
	v.add_child(UIKit.button("Начать", func() -> void: app.call("start_mode", "suburi"), 78, 34))
	_footer(v)
	return v


func cutting_screen() -> Control:
	var v := UIKit.vbox(10)
	v.add_child(UIKit.title("Рубка мишеней 試し斬り", "Мат режется, только если лезвие идёт точно и достаточно быстро"))
	v.add_child(UIKit.selector("Оружие", [["katana", "Катана"], ["glaive", "Глефа"]], str(Store.get_setting("cut_weapon")), func(val: Variant) -> void:
		Store.set_setting("cut_weapon", str(val))
		if str(val) != "glaive" and str(Store.get_setting("cut_drill")) == "reach":
			Store.set_setting("cut_drill", "free")
		show_screen(cutting_screen, false)))
	var drills := []
	for k in CutDrill.TITLES:
		if k != "reach" or str(Store.get_setting("cut_weapon")) == "glaive":
			drills.append([k, CutDrill.TITLES[k]])
	v.add_child(UIKit.selector("Упражнение", drills, str(Store.get_setting("cut_drill")), func(val: Variant) -> void:
		Store.set_setting("cut_drill", str(val))
		show_screen(cutting_screen, false)))
	if str(Store.get_setting("cut_drill")) != "free":
		v.add_child(_choice("Резов", [[6, "6"], [12, "12"], [18, "18"], [24, "24"]], "cut_count"))
	var about := {
		"free": "Рубите как хотите: программа называет линию, угол и чистоту каждого реза.",
		"lines": "Стрелка показывает линию. Каждый рез — по новому мату.",
		"combo": "Три реза подряд по одному мату, каждый ниже предыдущего.",
		"reach": "Для глефы: мишени на уровне груди, у самых ног и на дальней дистанции.",
	}
	v.add_child(UIKit.rich(str(about[str(Store.get_setting("cut_drill"))]), 26))
	v.add_child(UIKit.button("Начать", func() -> void: app.call("start_mode", "cutting"), 78, 34))
	_footer(v)
	return v


func pairs_screen() -> Control:
	var v := UIKit.vbox(12)
	v.add_child(UIKit.title("Ката с партнёром 形", "Партнёр ведёт атаку по форме, вы отвечаете"))
	for g in PairForm.GROUPS:
		var list := PairLibrary.shared().by_group(g)
		v.add_child(UIKit.button("%s   %d из %d" % [PairForm.GROUPS[g], _tried(list, "pair/"), list.size()],
			func() -> void: show_screen(pair_list.bind(g)), 74, 32))
	v.add_child(UIKit.label("Первые три шага сближения опущены: формы начинаются с дистанции одного шага. Освободите около двух метров вперёд.", 24, UITheme.TEXT_DIM))
	_footer(v)
	return v


func pair_list(group: String) -> Control:
	return _form_list(str(PairForm.GROUPS[group]), PairLibrary.shared().by_group(group), "pair/", "start_kata")


## Список форм с лучшим результатом: ката и иай.
func _form_list(title: String, forms: Array, prefix: String, start: String) -> Control:
	var v := UIKit.vbox(10)
	v.add_child(UIKit.title(title))
	for f: BeatForm in forms:
		var st := Store.technique_stats(prefix + f.id)
		var mark := ""
		if int(st["attempts"]) > 0:
			mark = "   лучший %.0f%s" % [st["best"], " ✓" if st["mastered"] else ""]
		var fid := f.id
		v.add_child(UIKit.button("%s%s" % [f.title(), mark], func() -> void: app.call(start, fid), 68, 28))
	_footer(v)
	return v


static func _tried(forms: Array, prefix: String) -> int:
	return forms.filter(func(f: BeatForm) -> bool: return int(Store.technique_stats(prefix + f.id)["attempts"]) > 0).size()


func iai_screen() -> Control:
	var v := UIKit.vbox(12)
	v.add_child(UIKit.title("Иай 居合", "Меч из ножен: обнажить с ударом, стряхнуть, вложить"))
	for g in IaiForm.GROUPS:
		var list := IaiLibrary.shared().by_group(g)
		v.add_child(UIKit.button("%s   %d из %d" % [IaiForm.GROUPS[g], _tried(list, "iai/"), list.size()],
			func() -> void: show_screen(iai_list.bind(g)), 74, 30))
	v.add_child(UIKit.label("Правая рука берёт рукоять, левая — ножны у самого устья: поднесите и зажмите хват. Чтобы вложить меч, подведите остриё к устью. В формах есть повороты кругом — освободите место со всех сторон.", 24, UITheme.TEXT_DIM))
	_footer(v)
	return v


func iai_list(group: String) -> Control:
	return _form_list(str(IaiForm.GROUPS[group]), IaiLibrary.shared().by_group(group), "iai/", "start_iai")


func sparring_screen() -> Control:
	var v := UIKit.vbox(10)
	v.add_child(UIKit.title("Спарринг", "Удар засчитывается по правилам: цель, часть клинка, лезвие, скорость, дзансин"))
	var kinds := [["katana", "Катана"], ["glaive", "Глефа"]]
	v.add_child(_choice("Ваше оружие", kinds, "spar_weapon"))
	v.add_child(_choice("У противника", kinds, "spar_foe"))
	var levels := []
	for i in range(SparLevel.LEVELS.size()):
		levels.append([i + 1, "%d. %s" % [i + 1, SparLevel.LEVELS[i]["title"]]])
	v.add_child(_choice("Уровень", levels, "spar_level"))
	v.add_child(_choice("Упражнение", [["fight", "Бой"], ["defend", "Только защита"], ["attack", "Только атака"]], "spar_kind"))
	v.add_child(_choice("Счёт", [[3, "До 3"], [5, "До 5"], [10, "До 10"], [0, "Без счёта"]], "spar_goal"))
	v.add_child(_choice("Темп противника", [[0.0, "По уровню"], [0.25, "0.25×"], [0.5, "0.5×"], [0.75, "0.75×"], [1.0, "1×"]], "spar_speed"))
	v.add_child(_choice("Замедленное время", [[1.0, "Выключено"], [0.6, "0.6×"], [0.35, "0.35×"]], "slow_motion"))
	v.add_child(_choice("Подсказки атак", [[true, "Показывать"], [false, "Скрыть"]], "spar_hints"))
	v.add_child(UIKit.button("Начать", func() -> void: app.call("start_mode", "sparring"), 78, 34))
	_footer(v)
	return v


func _choice(caption: String, options: Array, key: String) -> Control:
	return UIKit.selector(caption, options, Store.get_setting(key), func(val: Variant) -> void: Store.set_setting(key, val))

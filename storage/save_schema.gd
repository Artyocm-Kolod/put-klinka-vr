class_name SaveSchema
extends RefCounted
## Схема сохранения прогресса и миграции между её версиями.
##
## Каждая версия схемы описана функцией _migrate_N_to_N+1. Сохранение старой
## версии последовательно проходит все шаги. Логика не зависит от сцены и
## покрыта тестами (tests/unit/test_save_schema.gd).

const CURRENT_VERSION := 1


static func default_settings() -> Dictionary:
	return {
		"katana_grip_mode": "two",      # "one" — одна рука, "two" — две руки
		"grip_pitch_deg": 0.0,          # поправка угла хвата относительно контроллера
		"refresh_rate": 90,             # 90 или 120 Гц
		"haptics": 1.0,                 # сила вибрации 0..1
		"volume_master": 0.9,
		"volume_sfx": 1.0,
		"volume_swoosh": 1.0,
		"hall": "dojo",                 # "dojo" или "euro"
		"mirror": true,
		"snap_turn": true,
		"walk_speed": 1.6,              # м/с стиком, 0 — выключено
		"walk_shade": true,             # затемнение по краям на ходу
		"swap_sticks": false,           # ходьба правым стиком, поворот левым
		"remote_grab": true,            # притягивать оружие издалека
		"show_ghost": true,
		"katana_variant": "katana",     # "katana", "bokken", "iaito"
		"glaive_variant": "glaive",     # "glaive", "glaive_hook"
		"slow_motion": 1.0,
		"lesson_view": "back",          # ракурс призрака: back, mirror, side, self
		"lesson_speed": 0.5,            # скорость показа
		"score_step": true,             # учитывать шаг в оценке удара
		"lesson_weapon": "katana",      # чей список техник открыт
		"suburi_id": "joge_buri",
		"suburi_by_time": false,
		"suburi_count": 20,
		"suburi_time": 60,
		"suburi_sets": 3,
		"suburi_rest": 20,
		"suburi_bpm": 0,                # 0 — без метронома
		"suburi_ghost": true,
		"cut_weapon": "katana",
		"cut_drill": "free",
		"cut_count": 12,
		"kata_mode": "steps",           # с чего начинать повтор: steps или flow
		"kata_speed": 0.75,
		"kata_demo_speed": 0.5,
		"kata_guide": true,             # контур меча в повторе
		"iai_mode": "steps",
		"iai_speed": 0.75,
		"iai_demo_speed": 0.5,
		"iai_guide": true,
		"iai_view": "side",
		"iai_saya_up": 0.0,             # см, поправка места ножен на поясе
		"iai_saya_side": 0.0,
		"spar_weapon": "katana",        # ваше оружие
		"spar_foe": "katana",           # оружие противника
		"spar_level": 1,
		"spar_speed": 0.0,              # темп противника, 0 — по уровню
		"spar_kind": "fight",           # fight, defend, attack
		"spar_goal": 3,                 # до скольких очков, 0 — без счёта
		"spar_hints": true,             # называть атаку во время замаха
	}


static func default_profile() -> Dictionary:
	return {
		"calibrated": false,
		"height": 1.75,
		"arm_length": 0.0,        # 0 — оценивается по росту
		"shoulder_width": 0.0,
		"left_handed": false,
		"name": "Ученик",
	}


static func default_data() -> Dictionary:
	return {
		"schema_version": CURRENT_VERSION,
		"settings": default_settings(),
		"profile": default_profile(),
		"stats": {},        # id техники -> статистика
		"history": [],      # журнал попыток (ограничен по длине)
		"plan": {},         # интервальные повторения
		"custom_techniques": [],
	}


## Приводит произвольный словарь (в том числе от старой версии) к текущей схеме.
## Возвращает новый словарь; исходный не меняется.
static func migrate(raw: Dictionary) -> Dictionary:
	var data: Dictionary = raw.duplicate(true)
	var version: int = int(data.get("schema_version", 0))
	if version > CURRENT_VERSION:
		push_warning("Сохранение от более новой версии (%d), читаю как есть" % version)
		return _fill_defaults(data)
	while version < CURRENT_VERSION:
		match version:
			0:
				data = _migrate_0_to_1(data)
			_:
				push_error("Нет миграции с версии %d" % version)
				return default_data()
		version += 1
		data["schema_version"] = version
	return _fill_defaults(data)


## Версия 0 — прототип: настройки и профиль лежали в корне словаря.
static func _migrate_0_to_1(data: Dictionary) -> Dictionary:
	var out := default_data()
	var settings: Dictionary = out["settings"]
	var profile: Dictionary = out["profile"]
	for key in settings.keys():
		if data.has(key):
			settings[key] = data[key]
	for key in profile.keys():
		if data.has(key):
			profile[key] = data[key]
	if data.has("stats") and data["stats"] is Dictionary:
		out["stats"] = data["stats"]
	return out


## Добавляет недостающие ключи значениями по умолчанию и чинит типы.
static func _fill_defaults(data: Dictionary) -> Dictionary:
	var defaults := default_data()
	for key in defaults.keys():
		if not data.has(key) or typeof(data[key]) != typeof(defaults[key]):
			data[key] = defaults[key]
	for section in ["settings", "profile"]:
		var d: Dictionary = defaults[section]
		var s: Dictionary = data[section]
		for key in d.keys():
			if not s.has(key):
				s[key] = d[key]
			elif typeof(s[key]) != typeof(d[key]):
				# JSON превращает целые в float — это допустимо для чисел
				var both_numbers := (typeof(s[key]) in [TYPE_INT, TYPE_FLOAT]) and (typeof(d[key]) in [TYPE_INT, TYPE_FLOAT])
				if both_numbers:
					s[key] = int(s[key]) if typeof(d[key]) == TYPE_INT else float(s[key])
				else:
					s[key] = d[key]
	data["schema_version"] = CURRENT_VERSION
	return data

extends Node
## Автозагрузка Store: настройки, профиль и прогресс в user://save.json.
## Запись атомарная (временный файл + переименование), с версией схемы.

signal setting_changed(key: String, value: Variant)
signal profile_changed

const SAVE_PATH := "user://save.json"
const MAX_HISTORY := 2000

var data: Dictionary = {}
var _dirty := false
var _save_timer := 0.0
var save_path := SAVE_PATH


func _ready() -> void:
	load_data()


func load_data() -> void:
	var raw := {}
	if FileAccess.file_exists(save_path):
		var text := FileAccess.get_file_as_string(save_path)
		var parsed: Variant = JSON.parse_string(text)
		if parsed is Dictionary:
			raw = parsed
		else:
			push_warning("Повреждённое сохранение, создаю новое")
			var backup := save_path + ".broken"
			DirAccess.copy_absolute(ProjectSettings.globalize_path(save_path), ProjectSettings.globalize_path(backup))
	data = SaveSchema.migrate(raw) if not raw.is_empty() else SaveSchema.default_data()


func save_now() -> void:
	var tmp := save_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("Не удалось записать сохранение: %s" % FileAccess.get_open_error())
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	var dir := DirAccess.open(save_path.get_base_dir())
	if dir:
		dir.rename(tmp.get_file(), save_path.get_file())
	_dirty = false


func mark_dirty() -> void:
	_dirty = true
	_save_timer = 1.0


func _process(delta: float) -> void:
	if _dirty:
		_save_timer -= delta
		if _save_timer <= 0.0:
			save_now()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_EXIT_TREE:
		if _dirty:
			save_now()


# --- Настройки -------------------------------------------------------------

func get_setting(key: String, fallback: Variant = null) -> Variant:
	var s: Dictionary = data.get("settings", {})
	return s.get(key, fallback)


func set_setting(key: String, value: Variant) -> void:
	var s: Dictionary = data["settings"]
	if s.get(key) == value:
		return
	s[key] = value
	mark_dirty()
	setting_changed.emit(key, value)


# --- Профиль ---------------------------------------------------------------

func profile() -> Dictionary:
	return data["profile"]


func body_metrics() -> BodyMetrics:
	return BodyMetrics.from_dict(profile())


func set_body_metrics(m: BodyMetrics) -> void:
	var p := profile()
	var d := m.to_dict()
	for key in d.keys():
		p[key] = d[key]
	p["calibrated"] = true
	mark_dirty()
	profile_changed.emit()


func is_left_handed() -> bool:
	return bool(profile().get("left_handed", false))


# --- Статистика и история (используются начиная с этапа 2) ------------------

func technique_stats(id: String) -> Dictionary:
	var stats: Dictionary = data["stats"]
	if not stats.has(id):
		stats[id] = {"attempts": 0, "best": 0.0, "avg": 0.0, "last": 0.0, "mastered": false, "side": {"left": [0, 0.0], "right": [0, 0.0]}}
	return stats[id]


## Итог попытки урока: статистика по технике и строка в журнале.
func record_attempt(id: String, score: float, side := "center", measures := {}) -> void:
	var s := technique_stats(id)
	var n := int(s["attempts"])
	s["attempts"] = n + 1
	s["avg"] = (float(s["avg"]) * n + score) / (n + 1)
	s["best"] = maxf(float(s["best"]), score)
	s["last"] = score
	var recent: Array = s.get("recent", [])
	recent.append(snappedf(score, 0.1))
	while recent.size() > 5:
		recent.remove_at(0)
	s["recent"] = recent
	# освоено — пять попыток подряд не ниже 80
	s["mastered"] = bool(s["mastered"]) or (recent.size() == 5 and recent.min() >= 80.0)
	if side != "center":
		_add_side(s, side, 1, score)
	append_history({"t": int(Time.get_unix_time_from_system()), "kind": "lesson", "id": id, "score": snappedf(score, 0.1), "m": measures})


## Итог субури: стороны учитываются по каждому взмаху.
func record_suburi(id: String, summary: Dictionary) -> void:
	record_attempt(id, float(summary["score"]))
	var s := technique_stats(id)
	var sides: Dictionary = summary["sides"]
	for sd in sides:
		_add_side(s, sd, int(sides[sd]["reps"]), float(sides[sd]["score"]))
	var h: Array = data["history"]
	h.back()["kind"] = "suburi"
	h.back()["m"] = {"reps": summary["reps"], "clean": summary["clean"], "time": snappedf(summary["time"], 0.1), "weak": summary["weak_side"]}


## Итог рубки: отдельная строка статистики на каждое упражнение и оружие.
func record_cutting(id: String, summary: Dictionary) -> void:
	record_attempt(id, float(summary["score"]))
	var s := technique_stats(id)
	for sd in summary["sides"]:
		_add_side(s, sd, int(summary["sides"][sd]["reps"]), float(summary["sides"][sd]["score"]))
	var last: Dictionary = data["history"].back()
	last["kind"] = "cut"
	last["m"] = {"cuts": summary["cuts"], "misses": summary["misses"], "hasuji": snappedf(summary["hasuji"], 0.1), "weak": summary["weak_side"]}


## Парная форма. В статистике — отдельно от техник, с приставкой pair/.
func record_pair(id: String, score: float, speed: float) -> void:
	record_attempt("pair/" + id, score, "center", {"speed": speed})
	(data["history"].back() as Dictionary)["kind"] = "pair"


## Форма иай целиком.
func record_iai(id: String, score: float, speed: float) -> void:
	record_attempt("iai/" + id, score, "center", {"speed": speed})
	(data["history"].back() as Dictionary)["kind"] = "iai"


## Бой: id — пара оружий, summary — итог SparringMode.
func record_spar(id: String, summary: Dictionary) -> void:
	record_attempt("spar/" + id, float(summary["score"]), "center", summary)
	(data["history"].back() as Dictionary)["kind"] = "spar"


func _add_side(s: Dictionary, side: String, count: int, score: float) -> void:
	var rec: Array = s["side"][side]
	var n := int(rec[0])
	rec[1] = (float(rec[1]) * n + score * count) / maxf(n + count, 1)
	rec[0] = n + count


func append_history(entry: Dictionary) -> void:
	var h: Array = data["history"]
	h.append(entry)
	if h.size() > MAX_HISTORY:
		h.remove_at(0)
	mark_dirty()

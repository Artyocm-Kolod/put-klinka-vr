class_name TechniqueLibrary
extends RefCounted
## Загружает техники из res://techniques/data. Новая техника — новый файл
## JSON, код менять не нужно. Файлы с ошибками пропускаются с предупреждением.

const DATA_DIR := "res://techniques/data"
const WEAPON_DIRS := ["katana", "glaive"]

var techniques: Dictionary = {}      # id -> Technique
var order: Array[String] = []
var sources: Dictionary = {}
var concepts: Dictionary = {}
var problems: Dictionary = {}        # файл -> список ошибок

static var _shared: TechniqueLibrary


static func shared() -> TechniqueLibrary:
	if _shared == null:
		_shared = TechniqueLibrary.new()
		_shared.load_all()
	return _shared


static func read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func load_all(base := DATA_DIR) -> void:
	sources = read_json(base.path_join("sources.json"))
	concepts = read_json(base.path_join("concepts.json"))
	var raw := {}
	var files := {}
	for sub in WEAPON_DIRS:
		var dir := base.path_join(sub)
		if not DirAccess.dir_exists_absolute(dir):
			continue
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".json"):
				continue
			var path := dir.path_join(f)
			var d := read_json(path)
			var id := str(d.get("id", ""))
			if d.is_empty():
				_problem(path, PackedStringArray(["файл не читается как JSON"]))
			elif raw.has(id):
				_problem(path, PackedStringArray(["id «%s» уже занят файлом %s" % [id, files[id]]]))
			else:
				raw[id] = d
				files[id] = path
	for id in raw:
		var d := resolve(raw[id], raw)
		var errs := TechniqueSchema.validate(d, sources, concepts)
		if errs.is_empty():
			techniques[id] = Technique.from_dict(d)
		else:
			_problem(files[id], errs)
	order.assign(techniques.keys())
	var cats: Array = TechniqueSchema.CATEGORIES.keys()
	order.sort_custom(func(a: String, b: String) -> bool:
		var ta: Technique = techniques[a]
		var tb: Technique = techniques[b]
		var ka := cats.find(ta.category) * 1000 + int(ta.data.get("order", 0))
		var kb := cats.find(tb.category) * 1000 + int(tb.data.get("order", 0))
		return ka < kb if ka != kb else a < b)


func _problem(path: String, errs: PackedStringArray) -> void:
	problems[path] = errs
	push_warning("Техника %s пропущена: %s" % [path, "; ".join(errs)])


## Техника на основе другой: "derive": {"from": id, "flip_feet": true}.
## У глефы бывает и "flip_hands": впереди оказывается другая рука.
## Кадры отражаются слева направо, остальное берётся из своего файла.
static func resolve(d: Dictionary, all: Dictionary) -> Dictionary:
	if not d.get("derive") is Dictionary:
		return d
	var rule: Dictionary = d["derive"]
	var base: Dictionary = all.get(rule.get("from", ""), {})
	if base.is_empty() or base.has("derive"):
		return d
	var out := base.duplicate(true)
	out.merge(d.duplicate(true), true)
	var frames: Array = base["keyframes"]
	if base.get("weapon") == "glaive":
		frames = Technique.with_defaults(frames, "glaive")
	out["keyframes"] = Technique.flip_keyframes(frames, bool(rule.get("flip_hands", false)), bool(rule.get("flip_feet", false)))
	var notes: Dictionary = rule.get("notes", {})
	for i in notes:
		out["keyframes"][int(i)]["note"] = notes[i]
	return out


func get_technique(id: String, left_handed := false) -> Technique:
	var t: Technique = techniques.get(id)
	return t.mirrored() if t and left_handed else t


func by_category(category: String, weapon := "katana") -> Array[Technique]:
	var out: Array[Technique] = []
	for id in order:
		var t: Technique = techniques[id]
		if t.category == category and t.weapon == weapon:
			out.append(t)
	return out


## Все техники одного оружия в порядке списка.
func of_weapon(weapon: String) -> Array[String]:
	var out: Array[String] = []
	for id in order:
		if (techniques[id] as Technique).weapon == weapon:
			out.append(id)
	return out


func source_text(t: Technique) -> String:
	var out := PackedStringArray()
	for id in t.data.get("source", []):
		out.append(str((sources.get(id, {}) as Dictionary).get("title", id)))
	return "; ".join(out)

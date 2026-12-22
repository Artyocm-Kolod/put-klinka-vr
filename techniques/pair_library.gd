class_name PairLibrary
extends RefCounted
## Парные формы из res://techniques/data/pairs. Новая форма — новый файл.

const DIR := "res://techniques/data/pairs"

var forms: Dictionary = {}
var order: Array[String] = []
var problems: Dictionary = {}

static var _shared: PairLibrary


static func shared() -> PairLibrary:
	if _shared == null:
		_shared = PairLibrary.new()
		_shared.load_all()
	return _shared


func load_all(dir := DIR) -> void:
	var lib := TechniqueLibrary.shared()
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".json"):
			continue
		var d := TechniqueLibrary.read_json(dir.path_join(f))
		var errs := PairForm.validate(d, lib.sources, lib.concepts)
		if errs.is_empty():
			forms[str(d["id"])] = PairForm.from_dict(d)
		else:
			problems[f] = errs
			push_warning("Форма %s пропущена: %s" % [f, "; ".join(errs)])
	order.assign(forms.keys())
	var groups := PairForm.GROUPS.keys()
	order.sort_custom(func(a: String, b: String) -> bool:
		var fa: PairForm = forms[a]
		var fb: PairForm = forms[b]
		return groups.find(fa.group) * 100 + int(fa.data["order"]) < groups.find(fb.group) * 100 + int(fb.data["order"]))


func get_form(id: String, left_handed := false) -> PairForm:
	var f: PairForm = forms.get(id)
	return f.mirrored() if f and left_handed else f


func by_group(group: String) -> Array[PairForm]:
	var out: Array[PairForm] = []
	for id in order:
		if (forms[id] as PairForm).group == group:
			out.append(forms[id])
	return out

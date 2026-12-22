class_name IaiLibrary
extends RefCounted
## Формы иай из res://techniques/data/iai. Новая форма — новый файл.

const DIR := "res://techniques/data/iai"

var forms: Dictionary = {}
var order: Array[String] = []
var problems: Dictionary = {}

static var _shared: IaiLibrary


static func shared() -> IaiLibrary:
	if _shared == null:
		_shared = IaiLibrary.new()
		_shared.load_all()
	return _shared


func load_all(dir := DIR) -> void:
	var lib := TechniqueLibrary.shared()
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".json"):
			continue
		var d := TechniqueLibrary.read_json(dir.path_join(f))
		var errs := IaiForm.validate(d, lib.sources, lib.concepts)
		if errs.is_empty():
			forms[str(d["id"])] = IaiForm.from_dict(d)
		else:
			problems[f] = errs
			push_warning("Форма %s пропущена: %s" % [f, "; ".join(errs)])
	order.assign(forms.keys())
	var groups := IaiForm.GROUPS.keys()
	order.sort_custom(func(a: String, b: String) -> bool:
		var fa: IaiForm = forms[a]
		var fb: IaiForm = forms[b]
		return groups.find(fa.group) * 100 + int(fa.data["order"]) < groups.find(fb.group) * 100 + int(fb.data["order"]))


func get_form(id: String, left_handed := false) -> IaiForm:
	var f: IaiForm = forms.get(id)
	return f.mirrored() if f and left_handed else f


func by_group(group: String) -> Array[IaiForm]:
	var out: Array[IaiForm] = []
	for id in order:
		if (forms[id] as IaiForm).group == group:
			out.append(forms[id])
	return out

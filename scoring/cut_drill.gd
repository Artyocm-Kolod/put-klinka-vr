class_name CutDrill
extends RefCounted
## Программа рубки: какие резы просить, когда менять мат, итог. Без сцены.

const TITLES := {"free": "Свободно", "lines": "По заданию", "combo": "Серия на одном мате", "reach": "Низ и даль"}
const COMBOS := [
	["kesa_right", "kesa_left", "yoko_right"],
	["kesa_left", "kesa_right", "yoko_left"],
	["gyaku_left", "kesa_right", "yoko_right"],
	["gyaku_right", "kesa_left", "yoko_left"],
]
const LINE_ORDER := ["kesa_right", "kesa_left", "yoko_right", "yoko_left", "gyaku_left", "gyaku_right"]

var kind := "free"
var tasks: Array[Dictionary] = []        # {line, place: high|low|far, fresh}
var index := 0
var cuts: Array[Dictionary] = []
var misses := 0


func setup(k: String, count := 12) -> void:
	kind = k
	tasks = []
	index = 0
	cuts = []
	misses = 0
	match k:
		"lines":
			for i in range(count):
				tasks.append({"line": LINE_ORDER[i % LINE_ORDER.size()], "place": "high", "fresh": true})
		"combo":
			for i in range(maxi(count / 3, 1)):
				var c: Array = COMBOS[i % COMBOS.size()]
				for j in range(c.size()):
					tasks.append({"line": c[j], "place": "high", "fresh": j == 0})
		"reach":
			var places := ["high", "low", "far"]
			for i in range(count):
				var p: String = places[i % 3]
				var line: String = ["kesa_right", "kesa_left"][int(i / 3.0) % 2]
				if p == "low":
					line = ["yoko_right", "yoko_left"][int(i / 3.0) % 2]
				tasks.append({"line": line, "place": p, "fresh": true})


func is_free() -> bool:
	return kind == "free"


func current() -> Dictionary:
	return tasks[index] if index < tasks.size() else {}


func done() -> bool:
	return not is_free() and index >= tasks.size()


## Рез засчитан: записать и перейти дальше. true — нужен новый мат.
func add_cut(res: Dictionary) -> bool:
	cuts.append(res)
	if is_free():
		return false
	index += 1
	return done() or bool(current()["fresh"])


func add_miss() -> void:
	misses += 1


func summary() -> Dictionary:
	var out := {"cuts": cuts.size(), "misses": misses, "score": 0.0, "clean": 0.0, "hasuji": 0.0, "speed": 0.0, "best": 0.0, "sides": {}, "weak_side": ""}
	if cuts.is_empty():
		return out
	for c in cuts:
		for k in ["score", "clean", "hasuji", "speed"]:
			out[k] += float(c[k]) / cuts.size()
		out["best"] = maxf(out["best"], float(c["score"]))
		var side := "right" if str(c["line"]).ends_with("right") else "left"
		var s: Dictionary = out["sides"].get(side, {"reps": 0, "score": 0.0})
		s["score"] = (float(s["score"]) * s["reps"] + float(c["score"])) / (int(s["reps"]) + 1)
		s["reps"] = int(s["reps"]) + 1
		out["sides"][side] = s
	# неудачные удары снижают итог, но не обнуляют его
	out["score"] *= float(cuts.size()) / (cuts.size() + misses * 0.5)
	var sd: Dictionary = out["sides"]
	if sd.has("left") and sd.has("right") and absf(float(sd["left"]["score"]) - float(sd["right"]["score"])) > 6.0:
		out["weak_side"] = "left" if float(sd["left"]["score"]) < float(sd["right"]["score"]) else "right"
	return out

extends SceneTree
## Отладка оценки: печатает баллы бота для каждой техники и вида ошибки.

func _show(name: String, s: TestStudent) -> void:
	var r := s.result()
	var parts := PackedStringArray()
	for k in r["parts"]:
		parts.append("%s %.2f" % [k, r["parts"][k]])
	print("%-34s %5.1f  %s | %s" % [name, r["score"], TestStudent.codes(r), ", ".join(parts)])


func _initialize() -> void:
	for id in TechniqueLibrary.shared().order:
		var t: Technique = TechniqueLibrary.shared().techniques[id]
		if t.practice_mode() == "hold":
			continue
		_show(id, TestStudent.of(id))
	for c in [["плашмя 60", {"roll_deg": 60.0}], ["обухом", {"roll_deg": 180.0}], ["медленно", {"speed": 0.3}], ["без шага", {"no_step": true}],
			["шаг поздно", {"step_delay": 0.4}], ["бросил меч", {"drop_after": true}], ["ниже", {"stop_offset": -0.35}], ["выше", {"stop_offset": 0.35}],
			["дрожь", {"tremor": 0.01}], ["короткие руки", {"hand_scale": 0.85}], ["без замаха", {"skip_windup": true}], ["лезвие 25", {"roll_deg": 25.0}], ["темп 0.6", {"speed": 0.6}]]:
		for id in ["men", "kesa_giri_right"]:
			var s := TestStudent.of(id)
			for k in c[1]:
				s.set(k, c[1][k])
			_show("%s %s" % [id, c[0]], s)
	quit()

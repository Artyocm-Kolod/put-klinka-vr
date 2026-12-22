extends SceneTree
## Отладка данных: печатает по каждой технике хасудзи, скорость, досягаемость.
## godot --headless --path . --xr-mode off -s tools/dev/tech_probe.gd

func _initialize() -> void:
	var lib := TechniqueLibrary.shared()
	for p in lib.problems:
		print("ОШИБКА ", p, " ", lib.problems[p])
	var m := BodyMetrics.new()
	var spec := WeaponSpec.make("katana")
	for id in lib.order:
		for lefty in [false, true]:
			var t := lib.get_technique(id, lefty)
			var track := ReferenceTrack.build(t, m, spec)
			var line := "%-20s%s %.2f с" % [id, " L" if lefty else "  ", t.duration()]
			for s in t.strikes():
				var r := track.strike_info(s)
				line += " | пик %.1f хасудзи %.1f/%.1f ребро %.2f" % [r["peak"], r["hasuji"], r["hasuji_max"], r["edge"]]
			line += " | дальность %.3f низ острия %.2f" % [track.max_reach(m), track.min_tip(m)]
			print(line)
	quit()

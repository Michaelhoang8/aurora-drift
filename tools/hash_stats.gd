extends SceneTree
## Measures how many neighbour checks the spatial hash saves at peak swarm size.
func _init() -> void:
	var w := World.new()
	root.add_child(w)
	w.reset(25)
	var bot := Autopilot.new(25, 1.0)
	var peak := 0
	var at_peak := [0, 0]
	while w.alive and w.time < 400:
		w.step(1.0 / 60.0, bot.decide(w))
		if w.w_pos.size() > peak:
			peak = w.w_pos.size()
			at_peak = [w.stats["checks"], w.stats["naive_checks"]]
	print("peak wisps %d  checks %d  naive %d  saved %.1f%%" % [peak, at_peak[0], at_peak[1], 100.0 * (1.0 - float(at_peak[0]) / at_peak[1])])
	quit()

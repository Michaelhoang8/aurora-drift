extends SceneTree
## Finds seeds where the autopilot has a long, eventful run at 30 fps
## (the movie recorder's step), for the README demo.
func _init() -> void:
	for seed_value in range(1, 31):
		var w := World.new()
		root.add_child(w)
		w.reset(seed_value)
		var bot := Autopilot.new(seed_value, 1.0)
		var flares := 0
		w.flared.connect(func(_p): flares += 1)
		while w.alive and w.time < 400:
			w.step(1.0 / 30.0, bot.decide(w))
		print("seed %d  wave %d  %.0fs  score %d  flares %d  wardens %d" % [seed_value, w.director.wave, w.time, w.score, flares, w.telemetry.kills_by_kind[2]])
		w.free()
	quit()

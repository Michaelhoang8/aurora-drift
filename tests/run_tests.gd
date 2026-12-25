extends SceneTree
## Headless test runner:  godot --headless --path . --script res://tests/run_tests.gd
## Exits non-zero on any failure so CI blocks the build.

var _failures: Array[String] = []
var _count := 0


func _init() -> void:
	var tests := [
		"test_spatial_hash_matches_brute_force",
		"test_director_budget_grows_and_unlocks",
		"test_director_eases_off_after_hits",
		"test_wave_ends_when_budget_spent_and_sky_clear",
		"test_dash_kills_wisps_on_contact",
		"test_touching_wisp_without_dash_costs_shield",
		"test_invulnerability_after_hit",
		"test_sparks_raise_multiplier_and_hit_resets_it",
		"test_flare_clears_nearby_swarm",
		"test_warden_takes_three_dashes_and_bursts",
		"test_lancer_telegraphs_before_charging",
		"test_telemetry_hotspot_and_save",
		"test_same_seed_same_run",
		"test_autopilot_smoke_playtest",
		"test_slow_hands_act_late",
		"test_slow_hands_do_worse_and_calm_mode_helps",
	]
	for t in tests:
		_count += 1
		var before := _failures.size()
		call(t)
		print(("  ok   " if _failures.size() == before else "  FAIL ") + t)
	print("\n%d tests, %d failed" % [_count, _failures.size()])
	for f in _failures:
		print("  - " + f)
	quit(1 if _failures.size() > 0 else 0)


func check(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func new_world(seed_value: int = 42) -> World:
	var w := World.new()
	root.add_child(w)
	w.reset(seed_value)
	w.invuln = 0.0
	return w


func idle() -> Dictionary:
	return {"move": Vector2.ZERO}


# ------------------------------------------------------------------

func test_spatial_hash_matches_brute_force() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var pts := PackedVector2Array()
	var g := SpatialHash.new(48.0)
	for i in 400:
		var p := Vector2(rng.randf_range(0, 1280), rng.randf_range(0, 720))
		pts.append(p)
		g.insert(i, p)
	for q in 50:
		var c := Vector2(rng.randf_range(0, 1280), rng.randf_range(0, 720))
		var r := rng.randf_range(10, 120)
		var exact := {}
		for i in pts.size():
			if pts[i].distance_to(c) <= r:
				exact[i] = true
		var found := {}
		for i in g.query(c, r):
			if pts[i].distance_to(c) <= r:
				found[i] = true
		check(found.size() == exact.size(), "hash query %d found %d, brute force %d" % [q, found.size(), exact.size()])
	check(g.checks < 400 * 50, "hash should examine fewer candidates than brute force")


func test_director_budget_grows_and_unlocks() -> void:
	check(Director.wave_budget(5) > Director.wave_budget(1), "budget should grow")
	check(Director.unlocked(1) == [Director.WISP], "wave 1 is wisps only")
	check(Director.LANCER in Director.unlocked(2), "lancers from wave 2")
	check(Director.WARDEN in Director.unlocked(4), "wardens from wave 4")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var d := Director.new(rng)
	d.start_wave()
	var spawned := 0
	for i in 60 * 60:
		spawned += d.tick(1.0 / 60.0, 0).size()
	check(d.spent == int(Director.wave_budget(1)) or d.spent >= Director.wave_budget(1) - 1, "wave 1 spends its whole budget (%d)" % d.spent)
	check(spawned == d.spent, "every budget point spawns a wisp in wave 1")


func test_director_eases_off_after_hits() -> void:
	var rng := RandomNumberGenerator.new()
	var d := Director.new(rng)
	d.start_wave()
	d.tick(0.1, 0)
	var calm := d.intensity
	for i in 3:
		d.note_hit()
	d.tick(0.1, 0)
	check(d.intensity < calm, "intensity should drop after hits (%.2f -> %.2f)" % [calm, d.intensity])
	check(d.intensity >= 0.6, "intensity has a floor")


func test_wave_ends_when_budget_spent_and_sky_clear() -> void:
	var rng := RandomNumberGenerator.new()
	var d := Director.new(rng)
	d.start_wave()
	d.spent = int(d.budget)
	check(not d.wave_done(50), "not done with a full sky")
	check(d.wave_done(2), "done when budget spent and nearly clear")
	d.wave_time = 99.0
	check(d.wave_done(50), "long waves end anyway")


func test_dash_kills_wisps_on_contact() -> void:
	var w := new_world()
	w.p_pos = Vector2(400, 360)
	w._add_wisp(Vector2(440, 360), Vector2.ZERO)
	w.w_age[0] = 5.0
	var before := w.score
	for i in 6:
		w.step(1.0 / 60.0, {"move": Vector2.RIGHT, "dash": i == 0, "dash_dir": Vector2.RIGHT})
	check(w.w_pos.size() == 0, "wisp should die to a dash")
	check(w.score > before, "kill scores points")
	check(w.shield == 3, "dash kill costs no shield")
	w.queue_free()


func test_touching_wisp_without_dash_costs_shield() -> void:
	var w := new_world()
	w.p_pos = Vector2(400, 360)
	w._add_wisp(Vector2(405, 360), Vector2.ZERO)
	w.w_age[0] = 5.0
	w.step(1.0 / 60.0, idle())
	check(w.shield == 2, "shield should drop to 2, got %d" % w.shield)
	check(w.telemetry.hits_by_kind[World.WISP] == 1, "telemetry logs the hit")
	w.queue_free()


func test_invulnerability_after_hit() -> void:
	var w := new_world()
	w.p_pos = Vector2(400, 360)
	for k in 5:
		w._add_wisp(Vector2(400 + k, 360), Vector2.ZERO)
		w.w_age[k] = 5.0
	for i in 10:
		w.step(1.0 / 60.0, idle())
	check(w.shield == 2, "only one hit inside the invulnerability window")
	w.queue_free()


func test_sparks_raise_multiplier_and_hit_resets_it() -> void:
	var w := new_world()
	w.p_pos = Vector2(600, 300)
	for k in 5:
		w._add_spark(Vector2(600 + k * 3, 300), Vector2.ZERO)
	w.step(1.0 / 60.0, idle())
	check(is_equal_approx(w.mult, 1.5), "5 sparks -> x1.5, got %.2f" % w.mult)
	check(w.flare > 0.0, "sparks charge the flare")
	w._hurt(World.WISP)
	check(w.mult == 1.0, "a hit resets the multiplier")
	w.queue_free()


func test_flare_clears_nearby_swarm() -> void:
	var w := new_world()
	w.p_pos = Vector2(640, 360)
	for k in 30:
		w._add_wisp(Vector2(640, 360) + Vector2.from_angle(k) * 200.0, Vector2.ZERO)
	w._add_wisp(Vector2(20, 20), Vector2.ZERO)  # far corner: out of range
	w.flare = 100.0
	w.step(1.0 / 60.0, {"move": Vector2.ZERO, "flare": true})
	check(w.w_pos.size() == 1, "flare should leave only the distant wisp, %d left" % w.w_pos.size())
	check(w.flare < 30.0, "flare is spent (only the kills it made refill it a little)")
	w.queue_free()


func test_warden_takes_three_dashes_and_bursts() -> void:
	var w := new_world()
	w.p_pos = Vector2(300, 360)
	w.spawn(World.WARDEN)
	var h: Dictionary = w.heavies[0]
	for hit in 3:
		h["flash"] = 0.0
		w.p_pos = h["pos"] - Vector2(40, 0)
		w.dash_cd = 0.0
		for i in 4:
			w.step(1.0 / 60.0, {"move": Vector2.RIGHT, "dash": i == 0, "dash_dir": Vector2.RIGHT})
	check(w.heavies.is_empty(), "warden should be destroyed after 3 dash hits")
	check(w.w_pos.size() + w.telemetry.kills_by_kind[World.WISP] >= 6, "warden bursts into wisps")
	check(w.telemetry.kills_by_kind[World.WARDEN] == 1, "kill recorded")
	w.queue_free()


func test_lancer_telegraphs_before_charging() -> void:
	var w := new_world()
	w.spawn(World.LANCER)
	var h: Dictionary = w.heavies[0]
	var seen := []
	for i in 60 * 5:
		w.step(1.0 / 60.0, idle())
		if w.heavies.is_empty():
			break
		if seen.is_empty() or seen[-1] != h["state"]:
			seen.append(h["state"])
	var ai := seen.find("aim")
	var ci := seen.find("charge")
	check(ai >= 0 and ci == ai + 1, "lancer should aim then charge, saw %s" % [seen])
	w.queue_free()


func test_telemetry_hotspot_and_save() -> void:
	var t := Telemetry.new()
	for i in 4:
		t.record_hit(Vector2(1200, 60), 2, World.LANCER)
	t.record_hit(Vector2(100, 650), 1, World.WISP)
	check(t.hotspot_label() == "top-right", "hotspot was %s" % t.hotspot_label())
	var s := t.summary(1000, 3)
	check(s["deadliest"] == "lancers", "deadliest was %s" % s["deadliest"])
	var path := t.save(1000, 3, "user://test-playtests")
	check(path != "" and FileAccess.file_exists(path), "telemetry JSON should be written")
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(data is Dictionary and data["summary"]["hits_taken"] == 5, "saved summary round-trips")


func _run(seed_value: int, seconds: float) -> Array:
	var w := new_world(seed_value)
	var bot := Autopilot.new(seed_value)
	var trace := []
	while w.alive and w.time < seconds:
		w.step(1.0 / 60.0, bot.decide(w))
		if int(w.time * 60) % 60 == 0:
			trace.append([snappedf(w.p_pos.x, 0.01), w.w_pos.size(), w.score])
	var out := [w.score, w.director.wave, trace]
	w.queue_free()
	return out


func test_same_seed_same_run() -> void:
	var a := _run(9, 20.0)
	var b := _run(9, 20.0)
	check(a[0] == b[0] and a[2] == b[2], "a seeded bot run must be reproducible (scores %d vs %d)" % [a[0], b[0]])


func test_autopilot_smoke_playtest() -> void:
	var r := _run(5, 90.0)
	check(r[0] > 500, "bot should score something in 90 s (got %d)" % r[0])
	check(r[1] >= 2, "bot should reach wave 2 (got %d)" % r[1])


func test_slow_hands_act_late() -> void:
	check(Autopilot.frames_late(250.0) == 15, "250 ms is 15 frames at 60 a second")
	var w := new_world()
	var quick := Autopilot.new(3)
	var slow := Autopilot.new(3)
	slow.late = 4
	for i in 4:
		check(slow.react(w) == {"move": Vector2.ZERO}, "nothing happens before the hands catch up")
	check(slow.react(w)["move"] == quick.react(w)["move"], "then the first decision arrives")
	w.queue_free()


func _seconds(late: int, pace: float) -> float:
	var total := 0.0
	for s in 6:
		var w := new_world(s)
		var pilot := Autopilot.new(s * 101)
		pilot.late = late
		var frames := 0
		while w.alive and frames < 60 * 240:
			w.step(pace / 60.0, pilot.react(w))
			frames += 1
		total += frames / 60.0
		w.queue_free()
	return total / 6.0


func test_slow_hands_do_worse_and_calm_mode_helps() -> void:
	var quick := _seconds(0, 1.0)
	var slow := _seconds(15, 1.0)
	var calm := _seconds(15, 0.5)
	check(slow < quick * 0.6, "slow hands should die much sooner (%.0f s against %.0f s)" % [slow, quick])
	check(calm > slow * 1.5, "calm mode should buy slow hands real time (%.0f s against %.0f s)" % [calm, slow])

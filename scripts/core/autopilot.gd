class_name Autopilot
extends RefCounted
## A bot that plays the game. It drives the title-screen attract mode, the
## demo recording, and the headless balance playtests in CI.
## Steering is a potential field: sparks and wisp clusters it can dash
## through pull it in; everything that can hurt it pushes it away.

var skill := 1.0  # 0..1: scales reaction (lower = worse player, for balance sweeps)
var late := 0  # frames between seeing something and doing something about it
var _rng := RandomNumberGenerator.new()
var _wander := Vector2.ZERO
var _hands: Array[Dictionary] = []


func _init(seed_value: int = 7, p_skill: float = 1.0) -> void:
	_rng.seed = seed_value
	skill = p_skill


## A person sees something, and their hands catch up a moment later. Milliseconds to 60ths of a second.
static func frames_late(ms: float) -> int:
	return roundi(ms * 60.0 / 1000.0)


## What to do now: whatever was decided `late` frames ago. Until then, nothing.
func react(w: World) -> Dictionary:
	_hands.append(decide(w))
	return _hands.pop_front() if _hands.size() > late else {"move": Vector2.ZERO}


func decide(w: World) -> Dictionary:
	var me := w.p_pos
	var force := Vector2.ZERO
	var threat_r := 150.0 + 60.0 * skill
	# wisps: repel, but remember where a cluster is to dash through it
	var cluster := Vector2.ZERO
	var cluster_n := 0
	for j in w.grid.query(me, threat_r):
		if j >= w.w_pos.size():
			continue
		var off := me - w.w_pos[j]
		var d := off.length()
		if d < threat_r and d > 0.1:
			force += off / d * pow(1.0 - d / threat_r, 2.0) * 3.2
			if d < 130.0:
				cluster += w.w_pos[j]
				cluster_n += 1
	# heavies: wardens are walls; aiming/charging lancers are lines to step off
	for h in w.heavies:
		var off: Vector2 = me - h["pos"]
		var d := off.length()
		if h["kind"] == World.WARDEN:
			if d < 200.0:
				force += off.normalized() * (1.0 - d / 200.0) * 4.0
		elif h["state"] == "aim" or h["state"] == "charge":
			var dir: Vector2 = h["dir"]
			var along := off.dot(dir)
			if along > 0.0:
				var lateral := off - dir * along
				if lateral.length() < 70.0:
					var side := lateral.normalized() if lateral.length() > 0.5 else dir.orthogonal()
					force += side * 5.0 * skill
		elif d < 160.0:
			force += off.normalized() * (1.0 - d / 160.0) * 2.0
	# sparks: go get the nearest one
	var best := Vector2.ZERO
	var best_d := INF
	for i in w.s_pos.size():
		var d := me.distance_to(w.s_pos[i])
		if d < best_d:
			best_d = d
			best = w.s_pos[i]
	if best_d < 500.0:
		force += (best - me).normalized() * 1.1
	# stay off the walls, drift a little so it doesn't look robotic
	var centre := World.ARENA / 2 - me
	force += centre / World.ARENA.length() * 1.6
	_wander = _wander.lerp(Vector2.from_angle(_rng.randf() * TAU), 0.05)
	force += _wander * 0.3
	var input := {"move": force.limit_length(1.0)}
	# dash through clusters (dashing kills), or out of a pinch
	if w.dash_cd <= 0.0 and cluster_n >= 3 and _rng.randf() < 0.35 * skill:
		input["dash"] = true
		input["dash_dir"] = (cluster / cluster_n - me).normalized()
	elif w.dash_cd <= 0.0 and force.length() > 2.5 and _rng.randf() < 0.25 * skill:
		input["dash"] = true
		input["dash_dir"] = force.normalized()
	for h in w.heavies:
		if h["kind"] == World.LANCER and h["state"] == "drift" and me.distance_to(h["pos"]) < 140.0 and w.dash_cd <= 0.0:
			input["dash"] = true
			input["dash_dir"] = (h["pos"] - me).normalized()
	# flare when it's worth it
	if w.flare >= 100.0 and (w.enemy_count() > 30 or force.length() > 3.0):
		input["flare"] = true
	return input

class_name Director
extends RefCounted
## Decides what spawns and when. Each wave has a spawn budget; enemy types
## unlock as waves climb, and an adaptive "intensity" eases off when the
## player is struggling and pushes harder when they're cruising.

const WISP := 0
const LANCER := 1
const WARDEN := 2
const COST := {WISP: 1, LANCER: 6, WARDEN: 14}

var wave := 0
var budget := 0.0
var spent := 0
var wave_time := 0.0
var spawn_timer := 0.0
var intensity := 1.0
var intermission := 0.0
var _rng: RandomNumberGenerator
var _recent_hits: Array[float] = []
var _recent_kills: Array[float] = []
var _clock := 0.0


func _init(rng: RandomNumberGenerator) -> void:
	_rng = rng


static func wave_budget(n: int) -> float:
	return 60.0 + n * 45.0 + pow(n, 1.6) * 8.0


static func unlocked(n: int) -> Array[int]:
	var t: Array[int] = [WISP]
	if n >= 2:
		t.append(LANCER)
	if n >= 4:
		t.append(WARDEN)
	return t


func start_wave() -> void:
	wave += 1
	budget = wave_budget(wave)
	spent = 0
	wave_time = 0.0
	spawn_timer = 0.6
	intermission = 0.0


func note_hit() -> void:
	_recent_hits.append(_clock)


func note_kill() -> void:
	_recent_kills.append(_clock)


## Recent performance -> spawn pacing multiplier in [0.6, 1.4].
func update_intensity() -> void:
	_recent_hits = _recent_hits.filter(func(t): return _clock - t < 30.0)
	_recent_kills = _recent_kills.filter(func(t): return _clock - t < 15.0)
	var pressure := _recent_hits.size() * 0.18
	var mastery := minf(_recent_kills.size() / 40.0, 1.0) * 0.4
	intensity = clampf(1.0 - pressure + mastery, 0.6, 1.4)


## A wave ends when its budget is spent and the sky is nearly clear, or when
## it has run long enough; leftovers carry into the next wave as pressure.
func wave_done(alive_enemies: int) -> bool:
	return spent >= budget and (alive_enemies <= 4 or wave_time > 30.0 + wave * 2.0)


## Advances time and returns the enemy types to spawn this tick.
func tick(dt: float, alive_enemies: int) -> Array[int]:
	_clock += dt
	wave_time += dt
	update_intensity()
	var out: Array[int] = []
	if intermission > 0.0:
		intermission -= dt
		return out
	spawn_timer -= dt
	if spawn_timer > 0.0 or spent >= budget:
		return out
	var cap := 120 + wave * 60
	if alive_enemies >= cap:
		spawn_timer = 0.25
		return out
	var kinds := unlocked(wave)
	var kind: int = kinds[_rng.randi() % kinds.size()]
	if kind == WISP:
		var group := mini(int(9 + wave * 4.0 * intensity), int(budget - spent))
		for i in maxi(group, 1):
			out.append(WISP)
		spent += maxi(group, 1)
	elif spent + COST[kind] <= budget:
		out.append(kind)
		spent += COST[kind]
	else:
		out.append(WISP)
		spent += 1
	spawn_timer = (1.4 - minf(wave * 0.06, 0.8)) / intensity
	return out

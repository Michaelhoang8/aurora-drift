class_name Telemetry
extends RefCounted
## Playtest recorder. Every hit, death, kill and wave is logged with time and
## position so balance problems show up as data: where players get hit, which
## wave ends runs, how long waves take. Runs are saved as JSON and the heatmap
## can be overlaid in-game (H).

const GRID := Vector2i(32, 18)

var arena: Vector2
var events: Array[Dictionary] = []
var hit_grid := PackedInt32Array()
var wave_times: Dictionary = {}  # wave -> seconds
var kills_by_kind := {0: 0, 1: 0, 2: 0}
var hits_by_kind := {0: 0, 1: 0, 2: 0}
var time := 0.0
var player_label := "human"


func _init(p_arena: Vector2 = Vector2(1280, 720)) -> void:
	arena = p_arena
	hit_grid.resize(GRID.x * GRID.y)


func cell(pos: Vector2) -> int:
	var cx := clampi(int(pos.x / arena.x * GRID.x), 0, GRID.x - 1)
	var cy := clampi(int(pos.y / arena.y * GRID.y), 0, GRID.y - 1)
	return cy * GRID.x + cx


func log_event(kind: String, pos: Vector2, wave: int, extra: Dictionary = {}) -> void:
	var e := {"t": snappedf(time, 0.01), "kind": kind, "x": roundi(pos.x), "y": roundi(pos.y), "wave": wave}
	e.merge(extra)
	events.append(e)


func record_hit(pos: Vector2, wave: int, by_kind: int) -> void:
	hit_grid[cell(pos)] += 1
	hits_by_kind[by_kind] += 1
	log_event("hit", pos, wave, {"by": by_kind})


func record_kill(pos: Vector2, wave: int, kind: int) -> void:
	kills_by_kind[kind] += 1
	if kind != 0:  # wisps die by the hundred; only log the interesting ones
		log_event("kill", pos, wave, {"enemy": kind})


func record_wave(wave: int, seconds: float) -> void:
	wave_times[wave] = snappedf(seconds, 0.1)
	log_event("wave_clear", Vector2.ZERO, wave, {"seconds": wave_times[wave]})


func hottest_cell() -> Vector2i:
	var best := 0
	for i in hit_grid.size():
		if hit_grid[i] > hit_grid[best]:
			best = i
	return Vector2i(best % GRID.x, best / GRID.x)


## Where on screen hits cluster, in words a designer can act on. Cells are
## pooled into a 3x3 grid of regions so one unlucky cell can't dominate.
func hotspot_label() -> String:
	var regions := PackedInt32Array()
	regions.resize(9)
	var total := 0
	for i in hit_grid.size():
		var v := hit_grid[i]
		if v == 0:
			continue
		var cx := i % GRID.x
		var cy := i / GRID.x
		regions[mini(cy * 3 / GRID.y, 2) * 3 + mini(cx * 3 / GRID.x, 2)] += v
		total += v
	if total == 0:
		return "no hits taken"
	var best := 0
	for r in 9:
		if regions[r] > regions[best]:
			best = r
	return "%s-%s" % [["top", "middle", "bottom"][best / 3], ["left", "centre", "right"][best % 3]]


func summary(score: int, wave: int) -> Dictionary:
	var deadliest := 0
	for k in hits_by_kind:
		if hits_by_kind[k] > hits_by_kind[deadliest]:
			deadliest = k
	return {
		"player": player_label,
		"score": score,
		"wave_reached": wave,
		"seconds": snappedf(time, 0.1),
		"hits_taken": hits_by_kind[0] + hits_by_kind[1] + hits_by_kind[2],
		"deadliest": ["wisps", "lancers", "wardens"][deadliest] if hits_by_kind[deadliest] > 0 else "none",
		"hit_hotspot": hotspot_label(),
		"kills": {"wisps": kills_by_kind[0], "lancers": kills_by_kind[1], "wardens": kills_by_kind[2]},
		"wave_seconds": wave_times,
	}


func save(score: int, wave: int, dir: String = "user://playtests") -> String:
	DirAccess.make_dir_recursive_absolute(dir)
	var stamp := Time.get_datetime_string_from_system(true).replace(":", "-")
	var path := "%s/run-%s-%d.json" % [dir, stamp, Time.get_ticks_msec() % 1000]
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify({"summary": summary(score, wave), "heatmap": Array(hit_grid), "grid": [GRID.x, GRID.y], "events": events}, "  "))
	return path

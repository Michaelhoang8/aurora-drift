class_name SpatialHash
extends RefCounted
## Uniform grid for broad-phase collision and neighbour queries.
## Hundreds of swarm members would need n² distance checks each frame;
## bucketing them by cell keeps each query to the few cells it overlaps.

var cell_size: float
var _cells: Dictionary = {}  # Vector2i -> PackedInt32Array
var checks := 0  # candidate pairs examined since the last clear (shown in the perf overlay)


func _init(p_cell_size: float = 64.0) -> void:
	cell_size = p_cell_size


func clear() -> void:
	_cells.clear()
	checks = 0


func cell_of(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x / cell_size), floori(pos.y / cell_size))


func insert(id: int, pos: Vector2) -> void:
	var c := cell_of(pos)
	if _cells.has(c):
		var arr: PackedInt32Array = _cells[c]
		arr.append(id)
		_cells[c] = arr
	else:
		_cells[c] = PackedInt32Array([id])


## Ids whose cell overlaps the circle. Callers still do the exact distance test.
func query(pos: Vector2, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var lo := cell_of(pos - Vector2(radius, radius))
	var hi := cell_of(pos + Vector2(radius, radius))
	for cx in range(lo.x, hi.x + 1):
		for cy in range(lo.y, hi.y + 1):
			var key := Vector2i(cx, cy)
			if _cells.has(key):
				out.append_array(_cells[key])
	checks += out.size()
	return out


func cell_count() -> int:
	return _cells.size()

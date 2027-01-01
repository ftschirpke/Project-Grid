class_name PossibilityGrid
extends RefCounted

const AROUND: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
	Vector2i(-1, 0), Vector2i(1, 0),
	Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1),
]
const NOWHERE := Vector2i(-1, -1)
const UNDECIDED_MARK := "?"

var width := 0
var height := 0
var fallback := ""
var contradictions := 0
var _order: Array[String] = []
var _bits: Dictionary = {}
var _masks: PackedInt64Array = PackedInt64Array()
var _option_counts: PackedInt32Array = PackedInt32Array()
var _fixed_counts: Dictionary = {}
var _changed: Array[Vector2i] = []


func _init(grid_width: int, grid_height: int, symbols: Array[String], fallback_symbol: String) -> void:
	width = grid_width
	height = grid_height
	fallback = fallback_symbol
	var every_symbol := 0
	for listed: String in symbols:
		every_symbol |= _register(listed)
	_masks.resize(width * height)
	_masks.fill(every_symbol)
	_option_counts.resize(width * height)
	_option_counts.fill(_order.size())
	if _order.size() == 1:
		_fixed_counts[_order[0]] = width * height


func positions() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in height:
		for x in width:
			out.append(Vector2i(x, y))
	return out


func inside(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.y >= 0 and pos.x < width and pos.y < height


func has_option(pos: Vector2i, wanted: String) -> bool:
	return (_masks[_index(pos)] & _bit(wanted)) != 0


func option_count(pos: Vector2i) -> int:
	return _option_counts[_index(pos)]


func ordered_options(pos: Vector2i) -> Array[String]:
	var mask: int = _masks[_index(pos)]
	var out: Array[String] = []
	for i in _order.size():
		if (mask & (1 << i)) != 0:
			out.append(_order[i])
	return out


func is_fixed(pos: Vector2i) -> bool:
	return _option_counts[_index(pos)] == 1


func symbol(pos: Vector2i) -> String:
	var index := _index(pos)
	if _option_counts[index] != 1:
		return ""
	return _only_symbol(_masks[index])


func is_symbol(pos: Vector2i, wanted: String) -> bool:
	return inside(pos) and _masks[_index(pos)] == _bit(wanted)


func count(fixed_symbol: String) -> int:
	var fixed: int = _fixed_counts.get(fixed_symbol, 0)
	return fixed


func restrict(pos: Vector2i, allowed: Array[String]) -> bool:
	return _restrict_to(pos, _masks[_index(pos)] & _mask_of(allowed))


func remove(pos: Vector2i, symbols: Array[String]) -> bool:
	return _restrict_to(pos, _masks[_index(pos)] & ~_mask_of(symbols))


func fix(pos: Vector2i, only: String) -> bool:
	return _restrict_to(pos, _masks[_index(pos)] & _bit(only))


func overwrite(pos: Vector2i, options: Array[String]) -> void:
	var mask := 0
	for option: String in options:
		mask |= _register(option)
	_store(pos, mask)


func undecided() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in height:
		for x in width:
			if _option_counts[y * width + x] > 1:
				out.append(Vector2i(x, y))
	return out


func has_changes() -> bool:
	return not _changed.is_empty()


func next_change() -> Vector2i:
	var pos: Vector2i = _changed.pop_front()
	return pos


func clear_changes() -> void:
	_changed.clear()


func walking_distances(sources: Array[Vector2i], blocked: Array[String]) -> Dictionary:
	var blocked_mask := _mask_of(blocked)
	var distances := {}
	var queue: Array[Vector2i] = []
	for source: Vector2i in sources:
		distances[source] = 0
		queue.append(source)
	var head := 0
	while head < queue.size():
		var pos: Vector2i = queue[head]
		head += 1
		var one_step_further: int = distances[pos] + 1
		for step: Vector2i in Grid.VECTORS:
			var next := pos + step
			if distances.has(next) or not inside(next) or _is_fixed_to_any(next, blocked_mask):
				continue
			distances[next] = one_step_further
			queue.append(next)
	return distances


func text() -> String:
	var rows: PackedStringArray = []
	for y in height:
		var row := ""
		for x in width:
			var fixed := symbol(Vector2i(x, y))
			row += fixed if fixed != "" else UNDECIDED_MARK
		rows.append(row)
	return "\n".join(rows)


func _index(pos: Vector2i) -> int:
	return pos.y * width + pos.x


func _register(new_symbol: String) -> int:
	if not _bits.has(new_symbol):
		_bits[new_symbol] = 1 << _order.size()
		_order.append(new_symbol)
	return _bit(new_symbol)


func _bit(known_symbol: String) -> int:
	var bit: int = _bits.get(known_symbol, 0)
	return bit


func _mask_of(symbols: Array[String]) -> int:
	var mask := 0
	for listed: String in symbols:
		mask |= _bit(listed)
	return mask


func _bit_count(mask: int) -> int:
	var bits := 0
	for i in _order.size():
		if (mask & (1 << i)) != 0:
			bits += 1
	return bits


func _only_symbol(single_bit_mask: int) -> String:
	for i in _order.size():
		if single_bit_mask == (1 << i):
			return _order[i]
	return ""


func _is_fixed_to_any(pos: Vector2i, mask: int) -> bool:
	var index := _index(pos)
	return _option_counts[index] == 1 and (_masks[index] & mask) != 0


func _restrict_to(pos: Vector2i, mask: int) -> bool:
	if mask == 0:
		contradictions += 1
		return false
	if mask != _masks[_index(pos)]:
		_store(pos, mask)
	return true


func _store(pos: Vector2i, mask: int) -> void:
	var index := _index(pos)
	if _option_counts[index] == 1:
		var before := _only_symbol(_masks[index])
		_fixed_counts[before] = count(before) - 1
	_masks[index] = mask
	_option_counts[index] = _bit_count(mask)
	if _option_counts[index] == 1:
		var after := _only_symbol(mask)
		_fixed_counts[after] = count(after) + 1
	_changed.append(pos)

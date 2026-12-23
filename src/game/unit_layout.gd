class_name UnitLayout
extends RefCounted

## 把"哪种单位、几个、哪块区域"排成具体的格子（设计文档 8.4）。结果是一组 [UnitDef, 格子]。
## 我方近战在前、远程在后；敌方近战和死士在前、远程在后；每行从中间往两边排。
## 区域编号为 -1 的单位在所有区域里轮流分；指定区域放满了就顺延到下一块有空位的区域。


## 我方阵容（参考解、压测）：先按射程排（近战在前），再分到各块部署区，每块里从最前排开始放。
static func allies(map: BattleMap, groups: Array) -> Array:
	var units: Array = _expand(groups)
	# Godot 的排序不保证同射程的先后，所以按射程分桶：写在前面的组站在最前排正中，写在一起的侠客站在一起
	var by_range: Dictionary = {}
	for u in units:
		if not by_range.has(u[0].attack_range):
			by_range[u[0].attack_range] = []
		by_range[u[0].attack_range].append(u)
	var ranges: Array = by_range.keys()
	ranges.sort()
	var ordered: Array = []
	for r in ranges:
		ordered.append_array(by_range[r])
	return _fill(map, ordered, map.deploy_areas, true)


## 关卡的敌人：先打乱（同射程的不同兵种混在一起），再近战在前、远程在后，分到各块出生区。
static func enemies(map: BattleMap, groups: Array, seed_value: int) -> Array:
	var shuffle := RandomNumberGenerator.new()
	shuffle.seed = seed_value * 7919 + 17
	var units: Array = _expand(groups)
	for k in range(units.size() - 1, 0, -1):
		var j: int = shuffle.randi_range(0, k)
		var tmp: Array = units[k]
		units[k] = units[j]
		units[j] = tmp
	var melee: Array = []
	var ranged: Array = []
	for u in units:
		if u[0].attack_range >= 2:
			ranged.append(u)
		else:
			melee.append(u)
	return _fill(map, melee + ranged, map.spawn_areas, false)


static func _fill(map: BattleMap, units: Array, areas: Array[PackedInt32Array], top_first: bool) -> Array:
	var lists: Array = _split_by_area(units, areas)
	var out: Array = []
	for a in areas.size():
		var cells: Array[int] = ordered_cells(map, areas[a], top_first)
		var list: Array = lists[a]
		for k in list.size():
			out.append([list[k], cells[k]])
	return out


## [UnitDef, 区域编号] 列表，按组的顺序展开
static func _expand(groups: Array) -> Array:
	var out: Array = []
	for g in groups:
		for k in g.count:
			out.append([g.unit_def, g.area])
	return out


## 分到各块区域：指定了区域的放进去，-1 的轮流分；某块放满了就顺延到下一块有空位的。
static func _split_by_area(units: Array, areas: Array[PackedInt32Array]) -> Array:
	var lists: Array = []
	for a in areas.size():
		lists.append([])
	var round_robin: int = 0
	for u in units:
		var a: int = u[1]
		if a < 0:
			a = round_robin % areas.size()
			round_robin += 1
		for step in areas.size():
			var b: int = (a + step) % areas.size()
			if lists[b].size() < areas[b].size():
				lists[b].append(u[0])
				break
	return lists


## top_first：我方从最上面一行（离敌人最近）开始排；敌方从最下面一行开始排。每行从中间往两边。
static func ordered_cells(map: BattleMap, area: PackedInt32Array, top_first: bool) -> Array[int]:
	var sum_x: float = 0.0
	for c in area:
		sum_x += map.cell_q[c] + map.cell_r[c] * 0.5
	var center: float = sum_x / area.size()
	var cells: Array[int] = []
	for c in area:
		cells.append(c)
	cells.sort_custom(func(a: int, b: int) -> bool:
		var ra: int = map.cell_r[a]
		var rb: int = map.cell_r[b]
		if ra != rb:
			return ra < rb if top_first else ra > rb
		var xa: float = absf(map.cell_q[a] + ra * 0.5 - center)
		var xb: float = absf(map.cell_q[b] + rb * 0.5 - center)
		if xa != xb:
			return xa < xb
		return a < b)
	return cells

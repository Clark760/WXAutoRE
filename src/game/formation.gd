class_name Formation
extends RefCounted

## 一群人一起拖动时各自落到哪格（设计文档 4.7）：整体平移，保持原来的队形；
## 平移过去站不下的（部署区外、被别人占着）就近找空格。以前没上过场的一组人，近战排前、远程排后，围着落点站。


## members 里每个人落到哪格，-1 = 没地方站或者超出上阵上限。anchor：手里抓着的那个人，他落到 cell。
## 人数超过上限时，已经在场上的优先，然后是侠客。
static func plan(run: RunState, members: Array, anchor: OwnedUnit, cell: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(members.size())
	out.fill(-1)
	var map: BattleMap = run.map()
	if cell < 0 or map.cell_type[cell] != BattleMap.CellType.DEPLOY:
		return out
	var taken: Dictionary = {}
	for u: OwnedUnit in run.units:
		if u.is_deployed() and not members.has(u):
			taken[u.cell] = true
	var order: Array = _by_priority(members).slice(0, maxi(0, run.unit_cap() - taken.size()))
	var goal := Vector2i(map.cell_q[cell], map.cell_r[cell])
	var from: Vector2i = spot_of(run, anchor)
	if from == OwnedUnit.NO_SPOT:
		_cluster(run, members, order, cell, out)
		return out

	# 先整体平移，刚好落在空部署格上的就定下来
	var rest: Array = []
	for k in order:
		var spot: Vector2i = spot_of(run, members[k])
		var c: int = -1
		if spot != OwnedUnit.NO_SPOT:
			c = map.cell_at(goal.x + spot.x - from.x, goal.y + spot.y - from.y)
		if c >= 0 and map.cell_type[c] == BattleMap.CellType.DEPLOY and not taken.has(c):
			out[k] = c
			taken[c] = true
		else:
			rest.append(k)
	# 剩下的就近：队伍还在原来那块部署区里挪的，各回各的区；换了区的都去落点那一块
	var target_area: int = area_of(map, cell)
	var moved: bool = not anchor.is_deployed() or area_of(map, anchor.cell) != target_area
	for k in rest:
		var u: OwnedUnit = members[k]
		var spot: Vector2i = spot_of(run, u)
		var want: Vector2i = goal if spot == OwnedUnit.NO_SPOT else goal + spot - from
		var area: int = target_area if moved or not u.is_deployed() else area_of(map, u.cell)
		var c: int = _nearest_free(map, map.deploy_areas[area], want, taken)
		if c >= 0:
			out[k] = c
			taken[c] = true
	return out


## 从编组条上拖一整组时，抓着谁：站得最靠中间的那个；都没上过场就是第一个
static func center_unit(run: RunState, members: Array) -> OwnedUnit:
	var sum := Vector2.ZERO
	var known: Array = members.filter(func(u: OwnedUnit) -> bool: return spot_of(run, u) != OwnedUnit.NO_SPOT)
	if known.is_empty():
		return members[0]
	for u: OwnedUnit in known:
		sum += Vector2(spot_of(run, u))
	var center: Vector2 = sum / known.size()
	var best: OwnedUnit = known[0]
	for u: OwnedUnit in known:
		if Vector2(spot_of(run, u)).distance_squared_to(center) < Vector2(spot_of(run, best)).distance_squared_to(center):
			best = u
	return best


## 他现在站在哪；没上阵就是最近一次站在哪
static func spot_of(run: RunState, u: OwnedUnit) -> Vector2i:
	return Vector2i(run.map().cell_q[u.cell], run.map().cell_r[u.cell]) if u.is_deployed() else u.spot


static func area_of(map: BattleMap, cell: int) -> int:
	for a in map.deploy_areas.size():
		if map.deploy_areas[a].has(cell):
			return a
	return -1


## 下标按优先级排：在场上的 → 侠客 → 其他，同一档保持原来的先后
static func _by_priority(members: Array) -> Array:
	var tiers: Array = [[], [], []]
	for k in members.size():
		var u: OwnedUnit = members[k]
		tiers[0 if u.is_deployed() else (1 if u.squad < 0 else 2)].append(k)
	return tiers[0] + tiers[1] + tiers[2]


## 第一次上场：落点周围最近的空格，靠前的行给射程短的
static func _cluster(run: RunState, members: Array, order: Array, cell: int, out: PackedInt32Array) -> void:
	var cells: Array = Array(run.squad_cells(cell, order.size(), members))
	order = order.slice(0, cells.size())
	var map: BattleMap = run.map()
	cells.sort_custom(func(a: int, b: int) -> bool:
		return map.cell_r[a] < map.cell_r[b] if map.cell_r[a] != map.cell_r[b] else a < b)
	order.sort_custom(func(a: int, b: int) -> bool:
		var ra: int = members[a].def.attack_range
		var rb: int = members[b].def.attack_range
		return ra < rb if ra != rb else a < b)
	for n in order.size():
		out[order[n]] = cells[n]


static func _nearest_free(map: BattleMap, area: PackedInt32Array, want: Vector2i, taken: Dictionary) -> int:
	var best: int = -1
	var best_d: int = 1 << 30
	for c in area:
		if taken.has(c):
			continue
		var d: int = Hex.distance_qr(want.x, want.y, map.cell_q[c], map.cell_r[c])
		if d < best_d:
			best = c
			best_d = d
	return best

class_name ScenarioBuilder
extends RefCounted

## 按 GameData 里的调试场景搭一场战斗：关卡的地图和敌人 + 我方阵容（压测和演示用）。
## 摆法（auto）：我方近战在前、远程在后；敌方近战和死士在前、远程在后；每行从中间往两边排。
## 区域编号为 -1 的单位在所有区域里轮流分；指定区域放满了就顺延到下一块有空位的区域。


## 按 id 或名称（如 "B2"，不分大小写）找调试场景
static func find(data: GameData, key: String) -> ScenarioDef:
	var s: ScenarioDef = data.scenario(key)
	if s != null:
		return s
	for sc in data.scenarios_sorted():
		if (sc.name as String).to_lower() == key.to_lower():
			return sc
	return null


static func build(data: GameData, scenario: ScenarioDef, seed_override: int = -1) -> BattleSim:
	var seed_value: int = scenario.rng_seed if seed_override < 0 else seed_override
	return build_stage(data, scenario.stage_def, scenario.lineup_def, seed_value)


static func build_stage(data: GameData, stage: StageDef, lineup: LineupDef, seed_value: int) -> BattleSim:
	var map: BattleMap = stage.map_def.battle_map
	var sim := BattleSim.new()
	sim.setup(map, stage.enemy_count() + lineup.unit_count(), seed_value, data.formulas())
	var shuffle := RandomNumberGenerator.new()
	shuffle.seed = seed_value * 7919 + 17
	_place_allies(sim, lineup.units)
	_place_enemies(sim, stage.enemies, shuffle)
	return sim


## 我方：先按射程排（近战在前），再分到各块部署区，每块里从最前排开始放。
static func _place_allies(sim: BattleSim, groups: Array) -> void:
	var units: Array = _expand(groups)
	units.sort_custom(func(a: Array, b: Array) -> bool: return a[0].attack_range < b[0].attack_range)
	var areas: Array[PackedInt32Array] = sim.map.deploy_areas
	var lists: Array = _split_by_area(units, areas)
	for a in areas.size():
		var cells: Array[int] = _ordered_cells(sim.map, areas[a], true)
		var list: Array = lists[a]
		for k in list.size():
			sim.add_unit(list[k], BattleState.TEAM_ALLY, cells[k])


## 敌方：先打乱（同射程的不同兵种混在一起），再近战在前、远程在后，分到各块出生区。
static func _place_enemies(sim: BattleSim, groups: Array, shuffle: RandomNumberGenerator) -> void:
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
	var areas: Array[PackedInt32Array] = sim.map.spawn_areas
	var lists: Array = _split_by_area(melee + ranged, areas)
	for a in areas.size():
		var cells: Array[int] = _ordered_cells(sim.map, areas[a], false)
		var list: Array = lists[a]
		for k in list.size():
			sim.add_unit(list[k], BattleState.TEAM_ENEMY, cells[k])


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
static func _ordered_cells(map: BattleMap, area: PackedInt32Array, top_first: bool) -> Array[int]:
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

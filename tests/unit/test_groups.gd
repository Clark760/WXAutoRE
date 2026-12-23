extends TestCase

## 编组、行为模式和整组平移（设计文档 4.7、6.5）。

var data: GameData = ModLoader.default_data()


func _run(count: int = 0, stage_index: int = 0) -> RunState:
	var run := RunState.new(data, data.chapter("chapter_01"), 1)
	run.level = 6
	while run.stage_index < stage_index:
		run.phase = RunState.Phase.SETTLE
		run.next_stage()
	for k in count:
		run._gain(data.unit("disciple_free_xiangyong"), k / 5)
	return run


## 部署区 area 里坐标偏移 (dq, dr) 的格子
func _cell(run: RunState, from: int, dq: int, dr: int) -> int:
	return run.map().cell_at(run.map().cell_q[from] + dq, run.map().cell_r[from] + dr)


## 部署区正中间的一格
func _middle(run: RunState, area: int = 0) -> int:
	var cells: PackedInt32Array = run.map().deploy_areas[area]
	return UnitLayout.ordered_cells(run.map(), cells, true)[cells.size() / 2]


func test_group_replace_and_add() -> void:
	var run: RunState = _run(10)
	run.set_group(run.units.slice(0, 5), 1)
	check_eq(run.group(1).size(), 5, "编成 1 组")
	run.set_group(run.units.slice(3, 7), 1)
	check_eq(run.group(1).size(), 4, "再编一次就换成新的一批人")
	check_eq(run.units[0].group, 0, "原来的人移出")
	run.set_group(run.units.slice(7, 9), 1, true)
	check_eq(run.group(1).size(), 6, "加进去不影响原来的人")
	run.set_group(run.units.slice(3, 5), 2)
	check_eq([run.group(1).size(), run.group(2).size()], [4, 2], "一个人只在一组里")
	check_eq(run.group_numbers(), [1, 2], "用到的组号")
	check_eq(run.free_group(), 3, "下一个空的组号")
	run.set_group(run.group(1), 0)
	check_eq(run.group_numbers(), [2], "移出编组")


func test_join_group_follows_its_mode() -> void:
	var run: RunState = _run(6)
	var u: Array = run.units
	run.set_group(u.slice(0, 2), 1)
	run.set_guard(u.slice(0, 2), true)
	run.set_group([u[2]], 1, true)
	check(u[2].guard, "加进驻守的组，跟着驻守")
	check_eq(RunState.guard_of(run.group(1)), RunState.Guard.GUARD, "全组驻守")
	run.set_guard([u[0]], false)
	check_eq(RunState.guard_of(run.group(1)), RunState.Guard.MIXED, "有人改了就是混合")
	run.set_group([u[3]], 1, true)
	check(not u[3].guard, "混合的组不改新来的人")


## 平移：每个人和抓着的那个人之间的相对位置不变
func test_move_keeps_formation() -> void:
	var run: RunState = _run(3)
	var mid: int = _middle(run)
	var cells: Array = [mid, _cell(run, mid, 1, 0), _cell(run, mid, 0, 1)]
	for k in 3:
		check(run.place(run.units[k], cells[k]), "先放好")
	var to: int = _cell(run, mid, -2, 0)
	check_eq(run.place_formation(run.units, run.units[0], to), 3, "三个人都动了")
	check_eq([run.units[0].cell, run.units[1].cell, run.units[2].cell], [to, _cell(run, to, 1, 0), _cell(run, to, 0, 1)], "队形不变")


## 平移过去站不下的，就近找空格；不会踢掉别人，也不会叠在一起
func test_move_squeezes_at_edges() -> void:
	var run: RunState = _run(6)
	var map: BattleMap = run.map()
	var row: Array = Array(map.deploy_areas[0].slice(0, 5))
	for k in 5:
		run.place(run.units[k], row[k])
	var other: int = map.deploy_areas[0][-1]
	run.place(run.units[5], other)
	check_eq(run.place_formation(run.units.slice(0, 5), run.units[0], map.deploy_areas[0][-2]), 5, "挤一挤都放得下")
	check_eq(run.units[5].cell, other, "没选中的人不动")
	var used: Dictionary = {}
	for u: OwnedUnit in run.units:
		used[u.cell] = true
		check_eq(map.cell_type[u.cell], BattleMap.CellType.DEPLOY, "都在部署区里")
	check_eq(used.size(), 6, "没有两个人站同一格")


## 目标那块部署区放不下，而且人已经在场上：整个不动
func test_move_refuses_when_no_room() -> void:
	var run: RunState = _run(0, 2)
	var map: BattleMap = run.map()
	var small: int = 0
	for a in map.deploy_areas.size():
		if map.deploy_areas[a].size() < map.deploy_areas[small].size():
			small = a
	var big: int = 0 if small != 0 else 1
	var count: int = map.deploy_areas[small].size() + 1
	if count > run.unit_cap() or count > map.deploy_areas[big].size():
		return
	for k in count:
		run._gain(data.unit("disciple_free_xiangyong"), k / 5)
		run.place(run.units[k], map.deploy_areas[big][k])
	var before: Array = run.units.map(func(u: OwnedUnit) -> int: return u.cell)
	check_eq(run.place_formation(run.units, run.units[0], map.deploy_areas[small][0]), 0, "放不下")
	check_eq(run.units.map(func(u: OwnedUnit) -> int: return u.cell), before, "谁都没动")


## 换关以后整组拖上场，还是上一关的队形
func test_formation_survives_next_stage() -> void:
	var run: RunState = _run(3)
	var mid: int = _middle(run)
	run.place(run.units[0], mid)
	run.place(run.units[1], _cell(run, mid, 1, 0))
	run.place(run.units[2], _cell(run, mid, -1, 1))
	run.set_group(run.units, 1)
	run.set_guard(run.units, true)
	run.phase = RunState.Phase.SETTLE
	run.next_stage()
	check_eq(run.deployed_count(), 0, "站位不带过来")
	check_eq(run.group(1).size(), 3, "编组还在")
	check(run.units[0].guard, "行为模式还在")
	var to: int = _middle(run, 1)
	var anchor: OwnedUnit = Formation.center_unit(run, run.units)
	check_eq(run.place_formation(run.group(1), anchor, to), 3, "整组上场")
	var a: Vector2i = Formation.spot_of(run, run.units[0])
	check_eq(Formation.spot_of(run, run.units[1]) - a, Vector2i(1, 0), "队形和上一关一样")
	check_eq(Formation.spot_of(run, run.units[2]) - a, Vector2i(-1, 1), "队形和上一关一样")


## 没上过场的一组：近战在前、远程在后；超过上限时侠客优先
func test_new_group_melee_in_front() -> void:
	var run: RunState = _run()
	var bow: OwnedUnit = run._gain(data.unit("disciple_tangmen_dizi"), 0)
	var bow2: OwnedUnit = run._gain(data.unit("disciple_tangmen_dizi"), 0)
	var fist: OwnedUnit = run._gain(data.unit("disciple_free_xiangyong"), 1)
	var hero: OwnedUnit = run._gain(data.unit("hero_shaolin_gunseng"))
	var all: Array = [bow, bow2, fist, hero]
	check_eq(run.place_formation(all, Formation.center_unit(run, all), _middle(run)), 4, "都上场")
	var rows: PackedInt32Array = run.map().cell_r
	check(maxi(rows[fist.cell], rows[hero.cell]) <= mini(rows[bow.cell], rows[bow2.cell]), "近战不会站在远程后面")
	for u: OwnedUnit in all:
		run.bench(u)
		u.spot = OwnedUnit.NO_SPOT
	run.level = 1
	for k in run.unit_cap() - 1:
		run.place(run._gain(data.unit("disciple_free_xiangyong"), 2), run.map().deploy_areas[0][k])
	check_eq(run.place_formation(all, bow, _middle(run)), 1, "只剩一个名额")
	check(hero.is_deployed(), "名额给侠客")


func test_no_changes_outside_prep() -> void:
	var run: RunState = _run(2)
	run.place(run.units[0], _middle(run))
	run.start_battle()
	run.set_group(run.units, 1)
	run.set_guard(run.units, true)
	check(run.group(1).is_empty() and not run.units[0].guard, "开战以后不能再改")
	check_eq(run.place_formation(run.units, run.units[0], run.map().deploy_areas[0][0]), 0, "也不能再挪")

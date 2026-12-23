extends TestCase

## 局内循环的规则（设计文档第 4 节）：商店、弟子、等级、布阵、结算。

var data: GameData = ModLoader.default_data()


func _run(seed_value: int = 1) -> RunState:
	return RunState.new(data, data.chapter("chapter_01"), seed_value)


func _hero(run: RunState, id: String) -> OwnedUnit:
	return run._gain(data.unit(id))


## 不真打，直接造一个结果
func _finish(run: RunState, won: bool) -> void:
	var sim: BattleSim = run.start_battle()
	sim.outcome = BattleSim.Outcome.WIN if won else BattleSim.Outcome.LOSS_BREACH
	run.finish_battle(sim)


func _next(run: RunState) -> void:
	if not run.reward.is_empty():
		run.choose_reward(0)
	if not run.manual_reward.is_empty():
		run.choose_manual(0)
	run.next_stage()


func test_start() -> void:
	var run: RunState = _run()
	check_eq(run.silver, 10, "开局银两")
	check_eq([run.level, run.unit_cap(), run.stage_index], [1, 10, 0], "1 级带 10 人，第 1 关")
	check_eq(run.shop.size(), 3, "商店 3 个位置")
	check_eq(run.enemies.size(), 20, "开战前就能看到全部敌人")
	check_eq(run.start_problem(), "还没有布置任何人", "空阵不能开战")


func test_buy_hero_is_unique() -> void:
	var run: RunState = _run()
	var d: UnitDef = run.shop[0]
	var u: OwnedUnit = run.buy(0)
	check(u != null and u.def == d, "买到的就是商店里那个")
	check_eq(run.silver, 10 - d.star, "价钱等于星级")
	check(run.shop[0] == null and run.buy(0) == null, "买走以后位置空着")
	run.silver = 1000
	for k in 60:
		check(run.refresh_shop(), "刷新")
		check(not run.shop.has(d), "买下的侠客不再出现")
	check_eq(run.pool.heroes.size() + run.shop.size(), 17, "其余的都还在")


func test_buy_all_heroes_leaves_empty_shop() -> void:
	var run: RunState = _run()
	run.silver = 1000
	while run.heroes().size() < 18:
		for k in 3:
			run.buy(k)
		run.refresh_shop()
	check_eq(run.shop, [null, null, null], "全买完，商店是空的")


func test_not_enough_silver() -> void:
	var run: RunState = _run()
	run.silver = 0
	check(run.buy(0) == null and not run.refresh_shop() and not run.buy_xp(), "没钱什么都买不了")
	check(run.recruit(data.unit("disciple_free_xiangyong")).is_empty(), "也招不了人")
	check_eq(run.refresh_problem(), "银两不够，要 2 两", "说明差什么")
	check_eq(run.units.size(), 0, "没有多出单位")


func test_recruit_needs_sect_hero() -> void:
	var run: RunState = _run()
	var wuseng: UnitDef = data.unit("disciple_shaolin_wuseng")
	check_eq(run.recruit_problem(wuseng), "先要有一个少林侠客", "没有少林侠客招不了武僧")
	_hero(run, "hero_shaolin_gunseng")
	check_eq(run.recruit(wuseng).size(), 5, "有了就能招，一队 5 人")
	check_eq(run.silver, 8, "一队 2 两")
	check_eq(run.recruit(data.unit("disciple_free_xiangyong")).size(), 5, "乡勇谁都能招")
	check_eq(run.squads().size(), 2, "两队")
	check_eq(run.squad_of(run.squads()[0][0]).size(), 5, "找得到同队的人")


func test_disband() -> void:
	var run: RunState = _run()
	var squad: Array = run.recruit(data.unit("disciple_free_xiangyong"))
	run.place(squad[0], run.map().deploy_cells[0])
	check(run.disband(squad[0].squad), "解散")
	check_eq([run.units.size(), run.silver, run.deployed_count()], [0, 10, 0], "人走了，返还 1 两")
	check(not run.disband(-1), "侠客不能解散")


func test_level_up() -> void:
	var run: RunState = _run()
	run.silver = 100
	check(run.buy_xp(), "买经验")
	check_eq([run.xp, run.level, run.unit_cap(), run.silver], [4, 2, 15, 96], "4 经验升 2 级，带 15 人")
	while run.buy_xp():
		pass
	check(run.is_max_level() and run.unit_cap() == 50, "满级带 50 人")
	check_eq(run.xp_problem(), "门派已经满级", "满级不能再买")


func test_place_and_swap() -> void:
	var run: RunState = _run()
	var a: OwnedUnit = _hero(run, "hero_shaolin_gunseng")
	var b: OwnedUnit = _hero(run, "hero_tangmen_anqi")
	var c: OwnedUnit = _hero(run, "hero_free_daoke")
	var cells: PackedInt32Array = run.map().deploy_cells
	check(not run.place(a, run.map().spawn_cells[0]), "不能放到部署区外面")
	check(run.place(a, cells[0]) and run.place(b, cells[1]), "放下两个")
	run.place(a, cells[1])
	check_eq([a.cell, b.cell], [cells[1], cells[0]], "都在场上就互换位置")
	run.place(c, cells[1])
	check_eq([c.cell, a.cell], [cells[1], -1], "名册里来的顶替他，他回名册")
	run.bench(c)
	check_eq(run.deployed_count(), 1, "下阵")


func test_unit_cap() -> void:
	var run: RunState = _run()
	run.silver = 100
	var cells: PackedInt32Array = run.map().deploy_cells
	for k in 3:
		run.place_squad(run.recruit(data.unit("disciple_free_xiangyong")), cells[0])
	check_eq(run.deployed_count(), 10, "1 级最多 10 人，第三队放不下")
	var hero: OwnedUnit = _hero(run, "hero_shaolin_gunseng")
	var free: int = run.squad_cells(cells[0], 1)[0]
	check(run.place_problem(hero, free).contains("上阵人数已满（10 人）"), "人满了说明原因")
	check(run.place(hero, run.units[0].cell), "顶替一个人可以")
	check_eq(run.deployed_count(), 10, "还是 10 人")


func test_squad_gathers_around_drop_point() -> void:
	var run: RunState = _run()
	var m: BattleMap = run.map()
	var center: int = m.deploy_cells[m.deploy_cells.size() / 2]
	var squad: Array = run.recruit(data.unit("disciple_free_xiangyong"))
	check_eq(run.place_squad(squad, center), 5, "放下 5 人")
	var cells: Dictionary = {}
	for u: OwnedUnit in squad:
		cells[u.cell] = true
		check(m.distance(center, u.cell) <= 2, "围着落点：距离 %d" % m.distance(center, u.cell))
	check(cells.size() == 5 and cells.has(center), "各占一格，落点有人")
	run.place_squad(squad, center)
	check_eq(run.deployed_count(), 5, "再放一次不会多出人")


## 一队只放在落点所在的那一路，不会漏到别的路
func test_squad_stays_in_one_area() -> void:
	var run: RunState = _run()
	_hero(run, "hero_shaolin_gunseng").cell = run.map().deploy_cells[0]
	_finish(run, true)
	_next(run)
	run.silver = 100
	run.buy_xp()
	var area: PackedInt32Array = run.map().deploy_areas[1]
	for k in 3:
		run.place_squad(run.recruit(data.unit("disciple_free_xiangyong")), area[0])
	for u: OwnedUnit in run.deployed():
		check(area.has(u.cell), "都在右路")


func test_settle_income_and_reward() -> void:
	var run: RunState = _run()
	var hero: OwnedUnit = _hero(run, "hero_shaolin_gunseng")
	run.silver = 25
	run.place(hero, run.map().deploy_cells[0])
	_finish(run, true)
	var e: EconomyDef = data.economy()
	check_eq(run.phase, RunState.Phase.SETTLE, "结算")
	check_eq(run.silver, 25 + 2 + e.income(1), "收入 + 25 两的利息 2")
	check_eq(run.xp, e.xp_per_stage, "自动得经验")
	check_eq(run.reward.size(), 3, "第 1 关有三选一")
	check(run.reward.all(func(d: UnitDef) -> bool: return d.star <= 2), "1～2 星")
	check(not run.next_stage(), "没挑奖励不能走")
	var before: int = run.pool.heroes.size()
	var u: OwnedUnit = run.choose_reward(1)
	check(u != null and run.heroes().has(u), "挑中的进名册")
	check_eq(run.pool.heroes.size(), before + 2, "没挑的回卡池")
	check(run.next_stage(), "进入下一关")
	check_eq([run.stage_index, run.phase, run.enemies.size(), hero.cell], [1, RunState.Phase.PREP, 40, -1], "第 2 关，站位清空")


func test_rewards_alternate() -> void:
	var run: RunState = _run()
	var hero: OwnedUnit = _hero(run, "hero_shaolin_gunseng")
	var got: Array = []
	var manuals: Array = []
	while run.phase == RunState.Phase.PREP:
		run.place(hero, run.map().deploy_cells[0])
		_finish(run, true)
		got.append(run.reward.map(func(d: UnitDef) -> int: return d.star))
		manuals.append(run.manual_reward.size())
		_next(run)
	check_eq(run.phase, RunState.Phase.WON, "打完 6 关通关")
	check_eq(got.map(func(l: Array) -> int: return l.size()), [3, 0, 3, 0, 3, 0], "第 1、3、5 关送侠客")
	check_eq(manuals, [0, 3, 0, 3, 0, 0], "第 2、4 关送秘籍")
	check(got[2].min() >= 3 and got[4].min() >= 4, "第 3 关 3 星起，第 5 关 4 星起：%s" % [got])


func test_loss_ends_run() -> void:
	var run: RunState = _run()
	run.place(_hero(run, "hero_shaolin_gunseng"), run.map().deploy_cells[0])
	_finish(run, false)
	check_eq(run.phase, RunState.Phase.LOST, "输一关就结束")
	check(not run.next_stage() and run.buy(0) == null and not run.refresh_shop(), "什么都不能做了")
	check_eq(run.history.size(), 1, "记下这一关")


func test_same_seed_same_run() -> void:
	var a: RunState = _run(5)
	var b: RunState = _run(5)
	var c: RunState = _run(6)
	var differs: bool = false
	for k in 8:
		check_eq(a.shop, b.shop, "同一个种子刷出来的商店一样")
		differs = differs or a.shop != c.shop
		for r in [a, b, c]:
			r.silver = 10
			r.refresh_shop()
	check(differs, "不同种子不一样")
	check_eq(a.enemies, b.enemies, "敌人站位一样")

extends TestCase

## 局内循环接上真实战斗：门派联动、整局流程、失败回放靠重算（设计文档 4、5.2、6.7）。

var data: GameData = ModLoader.default_data()


func _run(seed_value: int = 1) -> RunState:
	return RunState.new(data, data.chapter("chapter_01"), seed_value)


func _deploy(run: RunState, ids: Array) -> Array:
	var out: Array = []
	run.level = 6
	for k in ids.size():
		var u: OwnedUnit = run._gain(data.unit(ids[k]))
		run.place(u, run.map().deploy_cells[k])
		out.append(u)
	return out


## 搭好的战斗里这个单位的下标
func _index(sim: BattleSim, d: UnitDef) -> int:
	for i in sim.st.unit_count:
		if sim.st.unit_def(i) == d:
			return i
	return -1


func test_two_shaolin_buffs_whole_sect() -> void:
	var run: RunState = _run()
	var units: Array = _deploy(run, ["hero_shaolin_gunseng", "disciple_shaolin_wuseng", "disciple_tangmen_dizi"])
	var iron: BuffDef = data.buff("buff_sect_shaolin_tiebu")
	var sim: BattleSim = run.build_battle()
	check(sim.buffs.find(_index(sim, units[1].def), iron) < 0, "1 个侠客不生效，弟子不计数")
	units.append_array(_deploy_more(run, ["hero_shaolin_luohan"]))
	sim = run.build_battle()
	var wuseng: int = _index(sim, units[1].def)
	check(sim.buffs.find(_index(sim, units[0].def), iron) >= 0, "2 个侠客：侠客有")
	check(sim.buffs.find(wuseng, iron) >= 0, "同门弟子也有")
	check(sim.buffs.find(_index(sim, units[2].def), iron) < 0, "别的门派没有")
	check(absf(sim.st.def_ext[wuseng] - units[1].def.def_ext * 1.2) < 0.01, "外防 +20%%：%s" % sim.st.def_ext[wuseng])
	run.bench(units[0])
	sim = run.build_battle()
	check(sim.buffs.find(_index(sim, units[1].def), iron) < 0, "没上阵的不计数")


func _deploy_more(run: RunState, ids: Array) -> Array:
	var out: Array = []
	for id in ids:
		var u: OwnedUnit = run._gain(data.unit(id))
		run.place(u, run.squad_cells(run.map().deploy_cells[0], 1)[0])
		out.append(u)
	return out


## 唐门 4 人：弟子也学会"淬毒"，打一阵以后有敌人中毒；不改动共享的单位定义
func test_four_tangmen_poison() -> void:
	var run: RunState = _run()
	var ids: Array = ["hero_tangmen_feidao", "hero_tangmen_anqi", "hero_tangmen_yingshi", "disciple_tangmen_dizi"]
	_deploy(run, ids)
	var cuidu: SkillDef = data.skill("skill_sect_tangmen_cuidu")
	var has_it := func(sim: BattleSim) -> bool:
		return sim.skills.summary().any(func(row: Array) -> bool: return row[0] == cuidu)
	check(not has_it.call(run.build_battle()), "3 个侠客没有淬毒")
	_deploy_more(run, ["hero_tangmen_dushi"])
	var sim: BattleSim = run.build_battle()
	check(has_it.call(sim), "4 个侠客，全员学会淬毒")
	var poisoned: bool = false
	for k in 200:
		sim.tick()
		for i in sim.st.unit_count:
			if sim.st.team[i] == BattleState.TEAM_ENEMY and sim.st.hp[i] > 0.0 and sim.buffs.find(i, data.buff("buff_zhongdu")) >= 0:
				poisoned = true
		if poisoned or not sim.is_running():
			break
	check(poisoned, "敌人中毒了")
	check_eq(data.unit("disciple_tangmen_dizi").skill_defs.size(), 0, "不会改动弟子的定义")


## 从开局打到结束，中间没有任何卡住的地方；同一个种子两遍完全一样
func test_full_run_is_not_blocked() -> void:
	var results: Array = []
	for k in 2:
		var run: RunState = AutoPlayer.new(_run(3)).play_all()
		check(run.phase == RunState.Phase.WON or run.phase == RunState.Phase.LOST, "一局有结果")
		check(run.history.size() >= 3, "至少打到第 3 关：%d" % run.history.size())
		for h in run.history:
			check(h.won or h.breacher != null, "输只能是因为有人踏上城门，不能是死锁")
			check(h.allies <= 50, "上阵人数不超过上限")
		results.append(run.history.map(func(h: Dictionary) -> Array: return [h.won, h.seconds, h.allies_left, h.casts]))
	check_eq(results[0], results[1], "同一个种子的一局完全一样")


## 失败回放：打完以后按同样的布阵重算，过程和结果完全一致
func test_rebuild_replays_exactly() -> void:
	var run: RunState = _run()
	_deploy(run, ["hero_shaolin_gunseng", "hero_tangmen_anqi"])
	var sim: BattleSim = run.start_battle()
	var hashes: Array = []
	while sim.is_running():
		sim.tick()
		hashes.append(sim.state_hash())
	run.finish_battle(sim)
	check_eq(run.phase, RunState.Phase.LOST, "前提：两个人守不住")
	var replay: BattleSim = run.build_battle()
	var same: bool = true
	for h in hashes:
		replay.tick()
		same = same and replay.state_hash() == h
	check(same and not replay.is_running(), "逐帧哈希一致，同一帧结束")
	check_eq(replay.breach_unit, sim.breach_unit, "破门的是同一个敌人")


## 失败回放：快进到最后 5 秒，再播完，破门的是同一个敌人，脚印从出生走到城门
func test_breach_replay() -> void:
	var run: RunState = _run()
	_deploy(run, ["hero_shaolin_gunseng", "hero_tangmen_anqi"])
	var sim: BattleSim = run.start_battle()
	while sim.is_running():
		sim.tick()
	run.finish_battle(sim)
	var replay := BreachReplay.new(run, sim)
	var rounds: int = 0
	while not replay.warm_up(1.0) and rounds < 10000:
		rounds += 1
	check(rounds > 1, "快进分成好几段算，不会一次卡住：%d 段" % rounds)
	check_eq(sim.tick_index - replay.sim.tick_index, 50, "停在破门前 5 秒")
	check(replay.sim.is_running(), "还没破门")
	while replay.sim.is_running():
		replay.sim.tick()
		replay.record()
	check_eq(replay.sim.state_hash(), sim.state_hash(), "播完和原来那场完全一样")
	check_eq(replay.sim.breach_unit, replay.breacher, "破门的是同一个敌人")
	var map: BattleMap = run.map()
	check_eq(map.cell_type[replay.route[-1]], BattleMap.CellType.GATE, "脚印的终点是城门")
	for k in range(1, replay.route.size()):
		check(map.distance(replay.route[k - 1], replay.route[k]) <= 2, "脚印是连着的（被打退时一次可能退两格）")


## 每一路的战况：人数对得上，最近的步数对得上，不到 5 步才预警
func test_lane_status() -> void:
	var run: RunState = _run()
	_deploy(run, ["hero_shaolin_gunseng"])
	var sim: BattleSim = run.build_battle()
	sim.start()
	var lanes := LaneStatus.new()
	lanes.update(sim)
	check_eq([lanes.enemies[0], lanes.allies[0]], [20, 1], "开局人数")
	check(not lanes.any_danger(), "刚开局不预警")
	var warned: bool = false
	while sim.is_running():
		sim.tick()
		lanes.update(sim)
		if lanes.any_danger():
			warned = true
			break
	check(warned and lanes.nearest[0] == 4, "第一次预警时离城门正好 4 步：%d" % lanes.nearest[0])
	check(sim.is_running(), "预警在破门之前")


## 界面用的时钟：倍速、暂停、一帧最多补 3 个逻辑帧
func test_battle_clock() -> void:
	var run: RunState = _run()
	_deploy(run, ["hero_shaolin_gunseng"])
	var sim: BattleSim = run.build_battle()
	var clock := BattleClock.new()
	clock.advance(sim, 0.25)
	check_eq(sim.tick_index, 2, "0.25 秒走 2 个逻辑帧")
	clock.faster(1)
	clock.advance(sim, 0.1)
	check_eq(sim.tick_index, 4, "2 倍速，加上剩下的 0.05 秒")
	clock.paused = true
	clock.advance(sim, 5.0)
	check_eq(sim.tick_index, 4, "暂停不走")
	clock.paused = false
	clock.advance(sim, 5.0)
	check_eq(sim.tick_index, 7, "卡了很久也只补 3 帧，不会越补越卡")
	check(clock.acc <= BattleSim.TICK, "欠下的不再追")

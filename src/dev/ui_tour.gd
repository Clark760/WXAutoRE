extends Node

## 界面走查：用真实的鼠标事件把正式游戏走一遍，边走边核对结果、截图（开发用）。
## 用法：godot --path . -- --tour=存截图的文件夹 --part=1（或 2、3、4）。前三段互不相干，可以同时跑；第 4 段量耗时，要单独跑。任何一处对不上，退出码为 1。
## 第 1 段：主界面、买侠客、招弟子、拖单人 / 拖整队 / 换位 / 下阵、开战、结算三选一、买秘籍和装秘籍、下一关、失守回放、施法诊断。
## 第 2 段：从头打到通关，第 6 关顺便看伤害数字、画中画和战报。
## 第 3 段：框选、编组、按组迎击 / 驻守、整组保持队形；战斗中点单位、找编组、日志、画中画。
## 第 4 段：第 6 关 4 倍速，小窗、伤害数字、战报、单位状态全开，量画面帧间隔（设计文档 9.4）。

var game: Game
var folder: String = ""
var part: int = 1

var _failed: int = 0
var _shots: int = 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	await _wait(0.6)
	await [_tour_ops, _tour_win, _tour_orders, _tour_frames][part - 1].call()
	print("界面走查第 %d 段：%s（截图 %d 张，%.0f 秒）" % [part, "有 %d 处不对" % _failed if _failed > 0 else "全部对得上", _shots,
		Time.get_ticks_msec() / 1000.0])
	get_tree().quit(1 if _failed > 0 else 0)


func _tour_ops() -> void:
	await _shot("主界面")
	game.menu._seed.text = "3"
	await _click(_button(game.menu, "开始"))
	var run: RunState = game.run
	_check(run != null and game.prep.visible, "点开始进入备战")
	if run == null:
		return

	# 买侠客：悬停看详情，再点
	var card: Control = _tiles(game.prep._shop)[0]
	await _move(_center(card))
	await _wait(0.2)
	_check(game.prep._info.visible, "悬停商店卡片显示详情")
	await _shot("备战_悬停商店")
	for k in 3:
		var list: Array = _tiles(game.prep._shop)
		if not list.is_empty():
			await _click(list[0])
	_check(run.heroes().size() >= 2, "点卡片买到侠客：%d 个" % run.heroes().size())
	run.silver += 4
	game.prep.refresh()
	var before: int = run.squads().size()
	await _click(_tiles(game.prep._recruits)[-1])
	_check(run.squads().size() == before + 1, "点一下招一队弟子")

	# 拖单个侠客上阵
	var hero: OwnedUnit = run.heroes()[0]
	var tile: Control = _roster_tile(hero.def)
	var target: int = run.map().deploy_areas[0][20]
	await _press(_center(tile))
	await _move(_screen_of(target), 6)
	await _shot("备战_拖侠客")
	await _release(_screen_of(target))
	_check(hero.cell == target, "拖侠客到部署区")
	# 拖整队
	var squad: Array = run.squads()[0]
	tile = _roster_tile(squad[0].def)
	var spot: int = run.map().deploy_areas[0][38]
	await _press(_center(tile))
	await _move(_screen_of(spot), 6)
	await _shot("备战_拖整队")
	await _release(_screen_of(spot))
	_check(squad.all(func(u: OwnedUnit) -> bool: return u.is_deployed()), "从名册一拖就是一队")
	# 场上单个弟子和侠客换位
	var one: OwnedUnit = squad[0]
	var from: int = one.cell
	await _press(_screen_of(from))
	await _move(_screen_of(hero.cell), 4)
	await _release(_screen_of(target))
	_check(one.cell == target and hero.cell == from, "场上两个人互换位置")
	# 拖到墙上不行，留在原位
	await _press(_screen_of(hero.cell))
	await _move(_screen_of(run.map().spawn_cells[0]), 4)
	await _release(_screen_of(run.map().spawn_cells[0]))
	_check(hero.cell == from and game.prep._toast.text == "只能放在部署区", "放到部署区外不行，并说明原因")
	# Shift 拖整队回名册 = 下阵
	await _press(_screen_of(one.cell), true)
	await _move(_center(game.prep._panels[3]), 5)
	await _release(_center(game.prep._panels[3]))
	_check(squad.all(func(u: OwnedUnit) -> bool: return not u.is_deployed()), "Shift 拖整队回名册下阵")
	# 右键下阵
	await _click_at(_screen_of(hero.cell), MOUSE_BUTTON_RIGHT)
	_check(not hero.is_deployed(), "右键下阵")

	# 剩下的让自动玩家布置
	var player := AutoPlayer.new(run)
	player.prepare()
	game.prep.refresh()
	await _shot("备战_布置好")
	await _click(game.prep._start)
	_check(game.screen == Game.Screen.BATTLE, "点开战")
	await _wait(3.0)
	await _shot("战斗_第1关")
	await _click(_button(game.hud, "4×"))
	_check(game.clock.speed_index == 2, "点 4 倍速")
	await _until(func() -> bool: return game.screen == Game.Screen.RESULT, 20.0)
	await _wait(0.2)
	_check(run.phase == RunState.Phase.SETTLE and not run.reward.is_empty(), "第 1 关过关，可以挑侠客")
	if run.phase != RunState.Phase.SETTLE:
		print("  实际：画面 %d 阶段 %d 战斗 %.1f 秒 结局 %d" % [game.screen, run.phase, game.sim.time, game.sim.outcome])
		return
	await _move(_center(_tiles(game.result)[-1]))
	await _wait(0.2)
	await _shot("结算_三选一")
	var want: UnitDef = run.reward[-1]
	await _click(_tiles(game.result)[-1])
	_check(run.stage_index == 1 and game.prep.visible, "挑完进入第 2 关")
	_check(run.heroes().any(func(u: OwnedUnit) -> bool: return u.def == want), "挑中的进了名册")

	# 第 2 关按正常打法；第 3 关故意只放两个人，看失守回放
	await _tour_manuals(run)
	await _play_stage(player)
	_check(run.manual_reward.size() == 3 and _manual_tiles(game.result).size() == 3, "第 2 关过关，三本秘籍挑一本")
	await _move(_center(_manual_tiles(game.result)[1]))
	await _wait(0.2)
	_check(game._info.visible, "悬停秘籍显示详情")
	await _shot("结算_秘籍三选一")
	var book: ManualDef = run.manual_reward[1]
	await _click(_manual_tiles(game.result)[1])
	_check(run.stage_index == 2 and run.manuals.has(book), "挑完进入第 3 关，秘籍在手上")
	player.prepare()
	for u: OwnedUnit in run.deployed():
		if run.map().lane_of[u.cell] == 2:
			run.bench(u)
	game.prep.refresh()
	await _shot("备战_第3关")
	await _click(game.prep._start)
	await _until(func() -> bool: return game.hud.lanes.any_danger(), 20.0)
	await _wait(0.1)
	await _shot("战斗_城门预警")
	await _until(func() -> bool: return game.screen == Game.Screen.REPLAY, 30.0)
	_check(run.phase == RunState.Phase.LOST, "小道没人守，城门失守")
	await _wait(3.0)
	await _shot("失守_回放中")
	_check(await _is_drawn(game.replay.breacher), "镜头拉近后棋子还画着")
	game.clock.scale *= 6.0
	await _until(func() -> bool: return game.screen == Game.Screen.RESULT, 20.0)
	await _wait(0.2)
	await _shot("失守_回放完")
	_check(game.sim.breach_unit == game.replay.breacher, "回放里破门的是同一个敌人")
	await _click(_button(game.result, "再看一遍"))
	await _until(func() -> bool: return game.screen == Game.Screen.REPLAY, 20.0)
	_check(game.screen == Game.Screen.REPLAY, "可以再看一遍")
	await _click(_button(game.result, "施法诊断"))
	await _wait(0.4)
	await _shot("失守_施法诊断")
	await _click(_button(game.result, "回主界面"))
	_check(game.screen == Game.Screen.MENU, "回到主界面")

	_check(game.clock.speed_index == 2, "看完回放，选的倍速还在")


## 秘籍：买、拖到名册卡片上、拖到场上棋子上、学不了的说明原因、右键取下
func _tour_manuals(run: RunState) -> void:
	run.silver += 20
	run._gain(run.data.unit("hero_wudang_qingfeng"))
	# 固定刷出心法，才有"学不了"的情况
	var m: ManualDef = run.data.manual("manual_zhenshan")
	run.manual_shop[0] = m
	var had: int = run.manuals.size()
	game.prep.refresh()
	await _wait(0.2)
	await _move(_center(_manual_tiles(game.prep._shop)[0]))
	await _wait(0.2)
	await _shot("备战_悬停秘籍")
	_check(game.prep._info.visible, "悬停商店里的秘籍显示详情")
	await _click(_manual_tiles(game.prep._shop)[0])
	_check(run.manuals.size() == had + 1 and _manual_tile(m) != null, "点一下买到秘籍")
	await _wait(0.2)
	var healer: Control = _roster_tile(run.data.unit("hero_wudang_qingfeng"))
	await _press(_center(_manual_tile(m)))
	await _move(_center(healer), 6)
	_check(game.prep._toast.text.contains("不是打敌人的"), "拖到学不了的人身上，说明原因")
	await _release(_center(healer))
	_check(run.learner_of(m) == null and game.prep._hero_tiles.keys().all(func(t: Control) -> bool: return t.modulate.a >= 0.5),
			"学不了就松手：没装上，灰掉的卡片恢复原样")
	await _press(_center(_manual_tile(m)))
	var hero: OwnedUnit = run.heroes().filter(func(u: OwnedUnit) -> bool: return m.learn_problem(u.def) == "" and u.manual == null)[0]
	await _move(_center(_roster_tile(hero.def)), 4)
	await _wait(0.3)
	_check(game.prep._info.visible and hero.manual == null, "停在能学的人身上，先看到学了以后的样子")
	await _shot("备战_拖秘籍预览")
	await _release(_center(_roster_tile(hero.def)))
	_check(hero.manual == m, "松手就学会")
	await _wait(0.2)
	await _click_at(_center(_manual_tile(m)), MOUSE_BUTTON_RIGHT)
	_check(hero.manual == null and run.manuals.has(m), "右键取下，秘籍还在手上")
	await _wait(0.2)
	# 场上的棋子
	run.place(hero, run.map().deploy_areas[0][20])
	game.prep.refresh()
	await _wait(0.2)
	await _press(_center(_manual_tile(m)))
	await _move(_screen_of(hero.cell), 6)
	await _wait(0.2)
	await _shot("备战_拖秘籍到场上")
	await _release(_screen_of(hero.cell))
	_check(hero.manual == m, "拖到场上的棋子身上也行")
	await _wait(0.2)
	await _press(_center(_manual_tile(m)))
	await _move(_screen_of(run.map().spawn_cells[0]), 4)
	await _release(_screen_of(run.map().spawn_cells[0]))
	_check(hero.manual == null, "拖到空处就是取下")
	run.learn(hero, m)
	game.prep.refresh()


func _tour_win() -> void:
	game.start_run(game.data.sorted("chapters")[0], 1)
	var run: RunState = game.run
	var player := AutoPlayer.new(run)
	game.clock.speed_index = 2
	while run.phase == RunState.Phase.PREP:
		player.prepare()
		game.prep.refresh()
		# 等排完版再点，不然按钮还不在它该在的地方
		await _wait(0.2)
		if run.stage_index == 5:
			await _shot("备战_第6关")
		await _click(game.prep._start)
		if game.screen != Game.Screen.BATTLE:
			_check(false, "第 %d 关没能开战" % (run.stage_index + 1))
			break
		if run.stage_index == 5:
			await _until(func() -> bool: return game.sim.time > 14.0, 20.0)
			await _shot("战斗_第6关")
			await _shot_details()
		# 走查不用看过程，能多快就多快
		game.clock.scale = 12.0
		await _until(func() -> bool: return game.screen == Game.Screen.RESULT, 60.0)
		if run.phase == RunState.Phase.SETTLE:
			player.settle()
			game._show(Game.Screen.PREP)
			game.prep.open(run)
	await _wait(0.3)
	_check(run.phase == RunState.Phase.WON, "通关")
	await _shot("通关")


## 第 6 关正打得热闹时：伤害数字、排行、日志、画中画
func _shot_details() -> void:
	await _key(KEY_TAB)
	await _wait(0.4)
	await _shot("战斗_伤害排行")
	_check(game.hud.rank.visible and game.hud.rank._rows.size() >= 5, "Tab 打开排行：%d 行" % game.hud.rank._rows.size())
	await _key(KEY_L)
	await _wait(0.4)
	await _shot("战斗_日志")
	_check(game.hud.log_panel.visible and not game.hud.rank.visible, "L 打开日志，排行自动收起")
	# 日志盖住了右路：右路开小窗，排在日志左边，而且不来回闪
	var flips: int = 0
	var shown: bool = game.hud.windows._windows[2].visible
	for k in 90:
		await get_tree().process_frame
		if game.hud.windows._windows[2].visible != shown:
			shown = not shown
			flips += 1
	_check(shown and flips <= 1 and game.hud.windows.get_global_rect().end.x <= game.hud.log_panel.position.x,
			"被日志盖住的右路开出小窗，不和日志重叠，变了 %d 次" % flips)
	await _key(KEY_L)
	var hero: int = _living_hero()
	await _click_at(game.view.to_screen(game.view.unit_position(hero)))
	_check(game.hud.status.visible, "点单位看状态")
	for k in 9:
		await _wheel(game.view.to_screen(game.view.unit_position(hero)))
	await _wait(0.8)
	await _shot("战斗_拉近_画中画和数字")
	_check(_any_window(), "镜头拉近以后，别的路开出小窗")
	_check(not game.view.damage_layer._numbers.is_empty(), "有伤害数字")


func _any_window() -> bool:
	return game.hud.windows._windows.any(func(w: LaneWindows.LaneWindow) -> bool: return w.visible)


## 还活着的、离战场中间最近的侠客
func _living_hero() -> int:
	var st: BattleState = game.sim.st
	var best: int = -1
	var middle: Vector2 = game.view.map_size() * 0.5
	for i in st.unit_count:
		if st.alive[i] == 1 and (st.flags[i] & BattleState.FLAG_COMBO) != 0 and (best < 0
				or game.view.unit_position(i).distance_to(middle) < game.view.unit_position(best).distance_to(middle)):
			best = i
	return best


func _tour_orders() -> void:
	game.start_run(game.data.sorted("chapters")[0], 1)
	var run: RunState = game.run
	var player := AutoPlayer.new(run)
	player.prepare()
	game.prep.refresh()
	await _wait(0.3)
	await _shot("备战_还没编组")

	# 框选全部，再点空地取消
	await _box(run.deployed())
	_check(game.prep._selected.size() == run.deployed_count(), "框选全部 %d 人：%d" % [run.deployed_count(), game.prep._selected.size()])
	await _shot("备战_框选以后")
	await _click_at(_screen_of(run.map().spawn_cells[0]))
	_check(game.prep._selected.is_empty(), "点空地取消选中")

	# 点一个、Shift 再点一个、Ctrl+1 编组
	var a: OwnedUnit = run.deployed()[0]
	var b: OwnedUnit = run.deployed()[1]
	await _click_at(_screen_of(a.cell))
	await _click_at(_screen_of(b.cell), MOUSE_BUTTON_LEFT, true)
	_check(game.prep._selected == [a, b], "点一个，再按住 Shift 点一个")
	await _click_at(_screen_of(b.cell), MOUSE_BUTTON_LEFT, true)
	_check(game.prep._selected == [a], "Shift 再点一次就去掉")
	await _box(run.deployed())
	await _key(KEY_1, true)
	_check(run.group(1).size() == run.deployed_count(), "Ctrl+1 编成 1 组")
	await _click(_button(game.prep._groups, "迎击"))
	_check(RunState.guard_of(run.group(1)) == RunState.Guard.GUARD, "点编组条上的「迎击」，整组改成驻守")
	await _key(KEY_G)
	_check(RunState.guard_of(run.group(1)) == RunState.Guard.INTERCEPT, "G 改回迎击")
	await _click(_button(game.prep._picks, "驻守"))
	_check(RunState.guard_of(run.group(1)) == RunState.Guard.GUARD, "选中栏上点「驻守」")

	# 拖其中一个，整群跟着走，队形不变
	var shape: Array = _shape(run.group(1))
	var to: int = _shift_cell(run, a.cell)
	await _press(_screen_of(a.cell))
	await _move(_screen_of(to), 6)
	await _shot("备战_拖整群")
	await _release(_screen_of(to))
	_check(a.cell == to and _shape(run.group(1)) == shape, "整群平移一格，队形不变")
	# 从编组条整组下阵，再拖上来
	var chip: Control = game.prep._groups.get_child(0)
	await _click_at(_center(chip) - Vector2(chip.size.x * 0.35, 0), MOUSE_BUTTON_RIGHT)
	_check(run.deployed_count() == 0, "右键编组标签，整组下阵")
	await _wait(0.1)
	await _drag_group(1, to)
	_check(run.deployed_count() == shape.size() and _shape(run.group(1)) == shape, "从编组条拖上场，还是原来的队形")

	# 换关：编组和行为模式都还在，拖一下整组上场
	await _key(KEY_1)
	await _click(_button(game.prep._picks, "迎击"))
	await _click(game.prep._start)
	game.clock.speed_index = 2
	game.clock.scale = 4.0
	await _until(func() -> bool: return game.screen == Game.Screen.RESULT, 30.0)
	_check(run.phase == RunState.Phase.SETTLE, "第 1 关过关")
	if run.phase != RunState.Phase.SETTLE:
		return
	player.settle()
	game._show(Game.Screen.PREP)
	game.prep.open(run)
	await _wait(0.2)
	_check(run.group(1).size() == shape.size() and run.deployed_count() == 0, "换关以后编组还在，人在名册里")
	await _drag_group(1, _center_cell(run, 0))
	_check(run.deployed_count() == shape.size(), "整组拖到新地图上：%d 人" % run.deployed_count())
	player.prepare()
	var left: Array = run.deployed().filter(func(u: OwnedUnit) -> bool: return run.map().lane_of[u.cell] == 0)
	var right: Array = run.deployed().filter(func(u: OwnedUnit) -> bool: return run.map().lane_of[u.cell] == 1)
	game.prep.refresh()
	await _box(left)
	await _key(KEY_1, true)
	await _box(right)
	await _key(KEY_2, true)
	await _key(KEY_G)
	await _wait(0.2)
	await _shot("备战_第2关两组")
	_check(run.group(1).size() == left.size() and run.group(2).size() == right.size(), "左右两路各编一组")

	# 战斗：找编组、点单位、日志里点一条、画中画
	await _click(game.prep._start)
	game.clock.speed_index = 0
	await _until(func() -> bool: return game.sim.time > 7.0, 20.0)
	await _key(KEY_2)
	await _wait(0.1)
	_check(game.view.marks.group.size() > 0, "按 2 标出 2 组")
	var i: int = game.view.marks.group[0]
	await _click_at(game.view.to_screen(game.view.unit_position(i)))
	await _wait(0.3)
	_check(game.hud.status.visible and game.hud.status._subtitle.text.contains("2 组 · 驻守"), "点单位看状态，写着编组和行为模式")
	await _shot("战斗_编组和单位状态")
	for k in 7:
		await _wheel(game.view.to_screen(game.view.unit_position(i)))
	await _wait(0.8)
	_check(game.hud.windows._windows[0].visible and not game.hud.windows._windows[1].visible, "看着右路时，只有左路开小窗")
	await _shot("战斗_画中画")
	var before: Vector2 = game.camera.position
	await _click(game.hud.windows._windows[0])
	await _wait(0.9)
	_check(game.camera.position.distance_to(before) > 100.0 and game.hud.windows._windows[1].visible, "点小窗，镜头跳到左路")
	await _press(Vector2(700, 500))
	before = game.camera.position
	await _move(Vector2(600, 440), 4)
	await _release(Vector2(600, 440))
	_check(game.camera.position.distance_to(before) > 20.0, "左键拖动平移镜头")
	await _key(KEY_F)
	await _wait(0.9)
	_check(not _any_window(), "F 看全图，小窗都收起来")
	await _key(KEY_L)
	await _wait(0.5)
	await _shot("战斗_第2关日志")
	var entry: BattleLog.Entry = game.hud.log.entries.filter(func(e: BattleLog.Entry) -> bool: return e.unit >= 0)[-1]
	game.hud.log_panel._body.meta_clicked.emit(str(entry.unit))
	_check(game.view.marks.picked == entry.unit, "点日志里的一条，点中说的那个单位")
	game.clock.scale = 8.0
	await _until(func() -> bool: return game.screen == Game.Screen.RESULT, 40.0)
	await _wait(0.2)
	await _click(_button(game.result, "排行"))
	await _wait(0.4)
	await _shot("结算_排行")
	_check(game.hud.rank.visible and game.hud.rank.get_global_rect().end.x <= game.result.position.x, "结算时看排行，不和结算面板重叠")


func _tour_frames() -> void:
	game.start_run(game.data.sorted("chapters")[0], 1)
	var run: RunState = game.run
	var player := AutoPlayer.new(run)
	# 前 5 关不看画面，直接算完
	while run.phase == RunState.Phase.PREP and run.stage_index < 5:
		player.prepare()
		var sim: BattleSim = run.start_battle()
		while sim.is_running():
			sim.tick()
		run.finish_battle(sim)
		player.settle()
	_check(run.stage_index == 5 and run.phase == RunState.Phase.PREP, "到第 6 关")
	player.prepare()
	run.set_group(run.deployed(), 1)
	game.prep.open(run)
	await _wait(0.3)
	game.clock.speed_index = 2
	await _click(game.prep._start)
	await _until(func() -> bool: return game.sim.time > 2.0, 20.0)
	await _click_at(game.view.to_screen(game.view.unit_position(_living_hero())))
	for k in 7:
		await _wheel(_center(game.hud))
	for report in [game.hud.rank, game.hud.log_panel, game.hud.diagnosis]:
		game.hud.toggle_report(report)
		var frames := PackedFloat64Array()
		var logic: float = 0.0
		var until: float = game.sim.time + 7.0
		var most: int = 0
		var last: int = Time.get_ticks_usec()
		while game.sim.time < until and game.sim.is_running():
			await get_tree().process_frame
			var now: int = Time.get_ticks_usec()
			frames.append((now - last) / 1000.0)
			last = now
			logic = maxf(logic, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
			most = maxi(most, game.view.damage_layer._numbers.size())
		var sorted: PackedFloat64Array = frames.duplicate()
		sorted.sort()
		var p95: float = sorted[int(sorted.size() * 0.95)]
		var worst: float = sorted[-1]
		_check(p95 <= 17.2 and worst <= 33.0, "开着%s、小窗 %s、同时最多 %d 个数字：%d 帧，帧间隔 p95 %.2fms，最大 %.2fms；脚本处理最长 %.2fms" % [
			{game.hud.rank: "排行", game.hud.log_panel: "日志", game.hud.diagnosis: "施法诊断"}[report],
			"开着" if _any_window() else "没开", most, frames.size(), p95, worst, logic])


## 用鼠标拉一个框，正好框住这些人
func _box(members: Array) -> void:
	var rect := Rect2(_screen_of(members[0].cell), Vector2.ZERO)
	for u: OwnedUnit in members:
		rect = rect.expand(_screen_of(u.cell))
	rect = rect.grow(BattleView.HEX_SIZE * game.camera.zoom.x * 1.2)
	await _press(rect.position)
	await _move(rect.end, 6)
	if _shots == 1:
		await _shot("备战_正在框选")
	await _release(rect.end)


func _drag_group(n: int, cell: int) -> void:
	var chip: Control = game.prep._groups.get_child(n - 1)
	var at: Vector2 = _center(chip) - Vector2(chip.size.x * 0.35, 0)
	await _press(at)
	await _move(_screen_of(cell), 6)
	await _release(_screen_of(cell))


## 每个人相对第一个人站在哪
func _shape(members: Array) -> Array:
	var first: Vector2i = Formation.spot_of(game.run, members[0])
	return members.map(func(u: OwnedUnit) -> Vector2i: return Formation.spot_of(game.run, u) - first)


## 整群都能平移过去的一格：往旁边或后面挪一格
func _shift_cell(run: RunState, cell: int) -> int:
	for d in Hex.DIRECTIONS:
		var fits: bool = run.deployed().all(func(u: OwnedUnit) -> bool:
			var c: int = run.map().cell_at(run.map().cell_q[u.cell] + d.x, run.map().cell_r[u.cell] + d.y)
			return c >= 0 and run.map().cell_type[c] == BattleMap.CellType.DEPLOY)
		if fits:
			return run.map().cell_at(run.map().cell_q[cell] + d.x, run.map().cell_r[cell] + d.y)
	return cell


func _center_cell(run: RunState, area: int) -> int:
	var cells: Array[int] = UnitLayout.ordered_cells(run.map(), run.map().deploy_areas[area], true)
	return cells[cells.size() / 2]


func _play_stage(player: AutoPlayer) -> void:
	player.prepare()
	game.prep.refresh()
	await _click(game.prep._start)
	game.clock.scale = 6.0
	await _until(func() -> bool: return game.screen == Game.Screen.RESULT, 40.0)
	await _wait(0.2)
	await _shot("结算_第%d关" % (game.run.stage_index + 1))


# ---------- 找控件 ----------

func _button(root: Node, text: String) -> Control:
	for b in root.find_children("*", "Button", true, false):
		if (b as Button).text == text and b.is_visible_in_tree():
			return b
	_check(false, "找不到按钮「%s」" % text)
	return null


func _tiles(root: Node) -> Array:
	return root.find_children("*", "PanelContainer", true, false).filter(func(n: Node) -> bool: return n is UnitTile)


func _manual_tiles(root: Node) -> Array:
	return root.find_children("*", "PanelContainer", true, false).filter(func(n: Node) -> bool: return n is ManualTile)


## 手上那一栏里的某一本
func _manual_tile(m: ManualDef) -> Control:
	for t: ManualTile in _manual_tiles(game.prep._manuals):
		if t.manual == m:
			return t
	return null


func _roster_tile(d: UnitDef) -> Control:
	for t: UnitTile in _tiles(game.prep._roster):
		if t.def.root() == d:
			return t
	return null


func _center(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func _screen_of(cell: int) -> Vector2:
	return game.board.get_global_transform_with_canvas() * game.run.map().to_pixel(cell, BattleView.HEX_SIZE)


# ---------- 真实输入 ----------

var _at: Vector2 = Vector2.ZERO
var _held: int = 0


func _send_motion(to: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = to
	e.global_position = to
	e.relative = to - _at
	e.button_mask = _held
	Input.parse_input_event(e)
	_at = to
	await get_tree().process_frame


func _move(to: Vector2, steps: int = 1) -> void:
	var from: Vector2 = _at
	for k in range(1, steps + 1):
		await _send_motion(from.lerp(to, float(k) / steps))
	await get_tree().process_frame


func _button_event(at: Vector2, pressed: bool, index: int = MOUSE_BUTTON_LEFT, shift: bool = false) -> void:
	var e := InputEventMouseButton.new()
	e.position = at
	e.global_position = at
	e.button_index = index
	e.pressed = pressed
	e.shift_pressed = shift
	_held = MOUSE_BUTTON_MASK_LEFT if pressed and index == MOUSE_BUTTON_LEFT else 0
	e.button_mask = _held
	Input.parse_input_event(e)
	await get_tree().process_frame
	await get_tree().process_frame


func _press(at: Vector2, shift: bool = false) -> void:
	await _move(at)
	await _button_event(at, true, MOUSE_BUTTON_LEFT, shift)


func _release(at: Vector2) -> void:
	await _move(at)
	await _button_event(at, false)


func _click_at(at: Vector2, index: int = MOUSE_BUTTON_LEFT, shift: bool = false) -> void:
	await _move(at)
	await _button_event(at, true, index, shift)
	await _button_event(at, false, index, shift)


func _wheel(at: Vector2) -> void:
	await _move(at)
	await _button_event(at, true, MOUSE_BUTTON_WHEEL_UP)


func _key(key: Key, ctrl: bool = false) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = key
		e.physical_keycode = key
		e.ctrl_pressed = ctrl
		e.pressed = pressed
		Input.parse_input_event(e)
		await get_tree().process_frame
	await get_tree().process_frame


func _click(c: Control) -> void:
	if c != null:
		await _click_at(_center(c))


# ---------- 其他 ----------

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(condition: Callable, timeout: float) -> void:
	var end: int = Time.get_ticks_msec() + int(timeout * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame


func _check(ok: bool, what: String) -> void:
	print("%s %s" % ["✓" if ok else "✗", what])
	if not ok:
		_failed += 1


## 屏幕上单位所在的位置，是不是真有它那种颜色的棋子
func _is_drawn(unit: int) -> bool:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var want: Color = game.sim.st.defs[game.sim.st.def_index[unit]].color
	var xf: Transform2D = game.view.get_global_transform_with_canvas()
	var at: Vector2 = xf * game.view.unit_position(unit)
	var r: int = int(BattleView.HEX_SIZE * 0.6 * xf.get_scale().x)
	var same: int = 0
	var total: int = 0
	for y in range(-r, r + 1, 2):
		for x in range(-r, r + 1, 2):
			var p := Vector2i(at) + Vector2i(x, y)
			if not Rect2i(Vector2i.ZERO, img.get_size()).has_point(p):
				continue
			var c: Color = img.get_pixelv(p)
			total += 1
			if absf(c.r - want.r) + absf(c.g - want.g) + absf(c.b - want.b) < 0.3:
				same += 1
	return total > 0 and same * 4 > total


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	_shots += 1
	get_viewport().get_texture().get_image().save_png("%s/%d_%02d_%s.png" % [folder, part, _shots, shot_name])

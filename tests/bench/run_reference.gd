extends SceneTree

## 压测 B5（设计文档 10.1）：每关的参考解换 10 个种子，至少 8 次通关；阵容不能超出打到这一关能有的银两。
## 用法：godot --headless --path . --script res://tests/bench/run_reference.gd -- [stage_03 …] [--seeds=10] [--from=1]
## 不带关卡时跑全部；种子是 from、from+1……，可以同时开几个进程各跑几关或一段种子。任一关不达标，退出码为 1。

const PASS_RATIO: float = 0.8


func _initialize() -> void:
	var data: GameData = ModLoader.default_data()
	if data.fatal:
		print("本体数据有错，不能压测：\n  " + "\n  ".join(data.problem_lines()))
		quit(1)
		return
	var only := PackedStringArray()
	var seeds: int = 10
	var from: int = 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seeds="):
			seeds = int(arg.substr(8))
		elif arg.begins_with("--from="):
			from = int(arg.substr(7))
		else:
			only.append(arg)
	var failed: bool = false
	for chapter: ChapterDef in data.sorted("chapters"):
		for k in chapter.stage_defs.size():
			var stage: StageDef = chapter.stage_defs[k]
			if (only.is_empty() or only.has(stage.id)) and not _check_stage(data, chapter, k, seeds, from):
				failed = true
	print("参考解 B5：%s" % ("未通过" if failed else "通过"))
	quit(1 if failed else 0)


func _check_stage(data: GameData, chapter: ChapterDef, index: int, seeds: int, from: int) -> bool:
	var stage: StageDef = chapter.stage_defs[index]
	if stage.reference_def == null:
		print("✗ 第 %d 关 %s：没有参考解" % [index + 1, stage.name])
		return false
	var wins: int = 0
	var seconds: float = 0.0
	var left: float = 0.0
	var combos: int = 0
	var lost := PackedStringArray()
	for s in range(from, from + seeds):
		var sim: BattleSim = BattleSetup.build_lineup(data, stage, stage.reference_def, s)
		while sim.is_running():
			sim.tick()
		seconds += sim.time
		left += float(sim.st.alive_count[BattleState.TEAM_ALLY]) / stage.reference_def.unit_count()
		combos += sim.skills.total(BattleSkills.Stat.COMBO, BattleState.TEAM_ALLY)
		if sim.outcome == BattleSim.Outcome.WIN:
			wins += 1
		else:
			lost.append("种子 %d %.0f 秒%s剩 %d 敌" % [s, sim.time,
				"被%s踏上%s城门，" % [sim.st.unit_def(sim.breach_unit).name,
					sim.map.lane_names[sim.map.lane_of[sim.st.cell[sim.breach_unit]]]] if sim.breach_unit >= 0 else "死锁，",
				sim.st.alive_count[BattleState.TEAM_ENEMY]])
	var budget: int = ReferenceBudget.earned(data.economy(), index)
	var cost: int = ReferenceBudget.cost(chapter, index, stage.reference_def, data.economy())
	var ok: bool = wins >= ceili(seeds * PASS_RATIO) and cost <= budget
	print("%s 第 %d 关 %s：%d / %d 次通关 · 平均 %.0f 秒 · 剩 %.0f%% 的人 · 连携 %.1f 次 · 花费 %d / %d 两%s" % [
		"✓" if ok else "✗", index + 1, stage.name, wins, seeds, seconds / seeds, left / seeds * 100.0,
		float(combos) / seeds, cost, budget, "" if lost.is_empty() else "\n    失败：" + "；".join(lost)])
	return ok

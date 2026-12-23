extends SceneTree

## 功法体检：自动玩家打几局，统计每个侠客功法平均一场放几次、没放出来的主要原因。
## 用来发现"写了但几乎放不出来"的功法和连携。只记录，不判定。
## 用法：godot --headless --path . --script res://tests/bench/run_skill_usage.gd -- [--runs=2] [--from=1]


func _initialize() -> void:
	var data: GameData = ModLoader.default_data()
	var runs: int = 2
	var from: int = 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--runs="):
			runs = int(arg.substr(7))
		elif arg.begins_with("--from="):
			from = int(arg.substr(7))
	var totals: Dictionary = {}
	for s in range(from, from + runs):
		var run := RunState.new(data, data.sorted("chapters")[0], s)
		var player := AutoPlayer.new(run)
		while run.phase == RunState.Phase.PREP:
			player.prepare()
			var sim: BattleSim = run.start_battle()
			while sim.is_running():
				sim.tick()
			for row in sim.skills.summary():
				if not totals.has(row[0]):
					totals[row[0]] = [0, PackedInt32Array()]
					totals[row[0]][1].resize(BattleSkills.STAT_COUNT)
				totals[row[0]][0] += 1
				for k in BattleSkills.STAT_COUNT:
					totals[row[0]][1][k] += row[1][k]
			run.finish_battle(sim)
			player.settle()
	for d: SkillDef in totals:
		var n: int = totals[d][0]
		var c: PackedInt32Array = totals[d][1]
		var why: int = -1
		for k in range(BattleSkills.Stat.NO_TARGET, BattleSkills.STAT_COUNT):
			if c[k] > 0 and (why < 0 or c[k] > c[why]):
				why = k
		print("%s\t%s\t%d 场\t每场放 %.1f 次\t触发 %.1f\t%s" % [d.id, d.name, n, float(c[BattleSkills.Stat.CAST]) / n,
			float(c[BattleSkills.Stat.TRIGGERED]) / n, "%s %.1f" % [BattleSkills.STAT_NAMES[why], float(c[why]) / n] if why >= 0 else ""])
	quit()

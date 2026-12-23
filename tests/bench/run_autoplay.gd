extends SceneTree

## 自动玩家（src/dev/auto_player.gd）从开局打到结束，看流程有没有阻断、难度合不合适。
## 用法：godot --headless --path . --script res://tests/bench/run_autoplay.gd -- [--runs=6] [--from=1]
## 种子是 from、from+1……。可以同时开几个进程各跑一段种子。流程卡住时退出码为 1；输赢只记录，不判定。


func _initialize() -> void:
	var data: GameData = ModLoader.default_data()
	if data.fatal:
		print("本体数据有错，不能跑：\n  " + "\n  ".join(data.problem_lines()))
		quit(1)
		return
	var runs: int = 6
	var from: int = 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--runs="):
			runs = int(arg.substr(7))
		elif arg.begins_with("--from="):
			from = int(arg.substr(7))
	var stuck: bool = false
	for chapter: ChapterDef in data.sorted("chapters"):
		for s in range(from, from + runs):
			var run: RunState = AutoPlayer.new(RunState.new(data, chapter, s)).play_all()
			var ended: bool = run.phase == RunState.Phase.WON or run.phase == RunState.Phase.LOST
			stuck = stuck or not ended
			var parts := PackedStringArray()
			for h in run.history:
				parts.append("%.0f 秒剩 %d/%d 人%s" % [h.seconds, h.allies_left, h.allies,
					"" if h.won else "、敌 %d/%d、%s%s破门" % [h.enemies_left, h.enemies, h.lane, h.breacher.name if h.breacher != null else "没有人"]])
			var stars := PackedStringArray()
			for u: OwnedUnit in run.heroes():
				stars.append("%s%d%s" % [u.def.glyph, u.def.star, "+" + u.manual.glyph if u.manual != null else ""])
			print("%s · %s · 种子 %d · 打到第 %d 关 · %d 级 · 余 %d 两 · 侠客 %s · 秘籍 %d 本 · 连携 %d 次 · %s" % [
				chapter.name, "通关" if run.phase == RunState.Phase.WON else ("失败" if ended else "卡住"), s, run.stage_index + 1,
				run.level, run.silver, " ".join(stars), run.manuals.size(),
				run.history.reduce(func(sum: int, h: Dictionary) -> int: return sum + h.combos, 0), " | ".join(parts)])
	quit(1 if stuck else 0)

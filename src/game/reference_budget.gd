class_name ReferenceBudget
extends RefCounted

## 参考解买不买得起（设计文档 4.5、10.1 的 B5）：一套真实的一局里凑不出来的阵容不能当参考解。
## 只算必要的花费：侠客、弟子队、升到能带这么多人的门派等级；不算利息，也不算刷新商店的钱。


## 打到第 index 关（从 0 数）准备阶段，不算利息一共拿到多少银两
static func earned(e: EconomyDef, index: int) -> int:
	var out: int = e.start_silver
	for k in index:
		out += e.income(k + 1)
	return out


## 这套阵容最少要花多少。之前各关送的不要钱：每次侠客奖励抵掉一个星级符合的、最贵的侠客，每次秘籍奖励抵掉最贵的一本
static func cost(chapter: ChapterDef, index: int, lineup: LineupDef, e: EconomyDef) -> int:
	var heroes: Array = []
	var squads: Dictionary = {}
	var manuals: Array = []
	for g: UnitGroupDef in lineup.units:
		if g.unit_def.kind == "hero":
			heroes.append(g.unit_def)
			if g.unit_def.manual_def != null:
				manuals.append(g.unit_def.manual_def.cost)
		else:
			squads[g.unit_def] = int(squads.get(g.unit_def, 0)) + g.count
	# 要求高的奖励先抵，免得低星奖励占掉高星侠客
	var rewards: Array = []
	for k in index:
		if chapter.stage_defs[k].reward_min_star > 0:
			rewards.append(chapter.stage_defs[k])
	rewards.reverse()
	for s: StageDef in rewards:
		var best: UnitDef = null
		for d: UnitDef in heroes:
			if d.star >= s.reward_min_star and d.star <= s.reward_max_star and (best == null or d.star > best.star):
				best = d
		heroes.erase(best)
	var out: int = 0
	manuals.sort()
	var free: int = chapter.stage_defs.slice(0, index).filter(func(s: StageDef) -> bool: return s.manual_reward).size()
	for c in manuals.slice(0, maxi(0, manuals.size() - free)):
		out += c
	for d: UnitDef in heroes:
		out += e.cost_of(d)
	for d: UnitDef in squads:
		out += ceili(float(squads[d]) / e.squad_size) * d.squad_cost
	return out + _xp_cost(e, index, lineup.unit_count())


## 升到能带 count 个人的那一级，除了过关自动得的经验，还要花多少银两
static func _xp_cost(e: EconomyDef, index: int, count: int) -> int:
	for lv: LevelDef in e.levels:
		if lv.unit_cap >= count:
			return maxi(0, ceili(float(lv.xp - e.xp_per_stage * index) / e.xp_amount)) * e.xp_cost
	return 1 << 20

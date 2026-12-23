class_name AutoPlayer
extends RefCounted

## 自动玩家：只用 RunState 给玩家的那些操作打完一局，不看种子、不偷看卡池。
## 用来验证"从开局玩到通关没有阻断"，以及在随机商店下看难度合不合适。打法很朴素：
## 门派等级跟着关卡走 → 留够招满人的钱 → 能接上搭配的秘籍先买，侠客从贵到便宜买 → 弟子补满（一半前排一半远程）→ 剩下的钱刷新商店再买；
## 秘籍每关重新分一遍，每次挑"多出来的搭配最多"的那一对；
## 布阵先堵住有冲城门敌人的路，再按每一路敌人的血量分人，近战在前、远程在后。

var run: RunState


func _init(p_run: RunState) -> void:
	run = p_run


## 打完整局，返回 RunState（phase 是 WON 或 LOST）
func play_all() -> RunState:
	while run.phase == RunState.Phase.PREP:
		prepare()
		var sim: BattleSim = run.start_battle()
		while sim.is_running():
			sim.tick()
		run.finish_battle(sim)
		settle()
	return run


## 结算：奖励挑星级最高的侠客、最用得上的秘籍，进入下一关
func settle() -> void:
	if run.phase != RunState.Phase.SETTLE:
		return
	if not run.reward.is_empty():
		var best: int = 0
		for k in run.reward.size():
			if run.reward[k].star > run.reward[best].star:
				best = k
		run.choose_reward(best)
	if not run.manual_reward.is_empty():
		var scores: Array = run.manual_reward.map(_best_score)
		run.choose_manual(scores.find(scores.max()))
	run.next_stage()


func prepare() -> void:
	var e: EconomyDef = run.economy
	# 等级跟着关卡走，招满人的钱先留出来，剩下的才买侠客
	while run.level < run.stage_index + 1 and run.silver - e.xp_cost >= _fill_cost() and run.buy_xp():
		pass
	_buy_manuals(_fill_cost())
	_buy_heroes(_fill_cost())
	_recruit()
	while run.silver >= e.refresh_cost + 3 and run.refresh_shop():
		_buy_manuals(0)
		_buy_heroes(0)
	assign_manuals()
	deploy()


## 把人招满大概还要多少钱
func _fill_cost() -> int:
	var missing: int = run.unit_cap() - run.units.size()
	return maxi(0, ceili(float(missing) / run.economy.squad_size)) * 2


func _buy_heroes(reserve: int) -> void:
	var slots: Array = range(run.shop.size())
	slots.sort_custom(func(a: int, b: int) -> bool: return _star(run.shop[a]) > _star(run.shop[b]))
	for k in slots:
		if run.shop[k] != null and run.silver - run.economy.cost_of(run.shop[k]) >= reserve:
			run.buy(k)


## 秘籍至少要能给谁多接上一组搭配才买
func _buy_manuals(reserve: int) -> void:
	for k in run.manual_shop.size():
		var m: ManualDef = run.manual_shop[k]
		if m != null and run.silver - m.cost >= reserve and _best_score(m) >= PAIR_SCORE:
			run.buy_manual(k)


## 把手上的秘籍重新分给侠客：每次挑分数最高的一对（谁学哪本），直到分完
func assign_manuals() -> void:
	for m: ManualDef in run.manuals:
		run.unlearn(m)
	var left: Array = run.manuals.duplicate()
	while not left.is_empty():
		var best_score: float = -1.0
		var best_manual: ManualDef = null
		var best_unit: OwnedUnit = null
		for m: ManualDef in left:
			for u: OwnedUnit in run.heroes():
				var score: float = _score(u, m)
				if score > best_score:
					best_score = score
					best_manual = m
					best_unit = u
		if best_manual == null:
			return
		run.learn(best_unit, best_manual)
		left.erase(best_manual)


const PAIR_SCORE: float = 10.0

func _best_score(m: ManualDef) -> float:
	return run.heroes().map(func(u: OwnedUnit) -> float: return _score(u, m)).max() if not run.heroes().is_empty() else -1.0


## u 学 m 值多少：多出来的每组搭配 10 分，星级高的优先，护体的给血厚的；学不了、已经有秘籍的是 -1
func _score(u: OwnedUnit, m: ManualDef) -> float:
	if u.manual != null or m.learn_problem(u.def) != "":
		return -1.0
	# 定期护体的功法，给站在前排的人才用得上
	var front: float = u.def.hp / 1000.0 if m.skill_def != null and m.skill_def.trigger.code == TriggerDef.Type.PERIODIC else 0.0
	return SkillPairs.gained(u, m, run.heroes()) * PAIR_SCORE + u.def.star + front * 3.0


func _star(d: UnitDef) -> int:
	return d.star if d != null else 0


func _recruit() -> void:
	while run.units.size() < run.unit_cap():
		var front: int = 0
		for u: OwnedUnit in run.units:
			front += 1 if u.def.attack_range <= 1 else 0
		var want_front: bool = front * 2 <= run.units.size()
		var best: UnitDef = null
		for d: UnitDef in run.data.disciples():
			if run.recruit_problem(d) != "":
				continue
			if best == null or _fit(d, want_front) > _fit(best, want_front):
				best = d
		if best == null:
			return
		run.recruit(best)


func _fit(d: UnitDef, want_front: bool) -> float:
	return d.hp if want_front else maxf(d.atk, d.iat) + (1000.0 if d.attack_range > 1 else 0.0)


## 上阵：侠客全上，弟子补满；按每一路敌人的血量分人
func deploy() -> void:
	var map: BattleMap = run.map()
	var picked: Array = run.heroes()
	picked.append_array(run.units.filter(func(u: OwnedUnit) -> bool: return u.squad >= 0))
	picked = picked.slice(0, run.unit_cap())
	picked.sort_custom(func(a: OwnedUnit, b: OwnedUnit) -> bool:
		return a.def.attack_range < b.def.attack_range if a.def.attack_range != b.def.attack_range else a.def.hp > b.def.hp)

	var threat := PackedFloat64Array()
	threat.resize(map.deploy_areas.size())
	var rushers := PackedInt32Array()
	rushers.resize(threat.size())
	for p in run.enemies:
		var lane_area: int = _area_of_lane(map, map.lane_of[p[1]])
		threat[lane_area] += p[0].hp
		if p[0].suicider:
			rushers[lane_area] += 1
	var lists: Array = []
	for a in threat.size():
		lists.append([])
	# 冲城门的敌人只能靠人挡：先给每一路留够拦截的近战弟子，再分别的人
	for a in rushers.size():
		var guards: int = rushers[a] + 1 if rushers[a] > 0 else 0
		for u: OwnedUnit in picked.filter(func(v: OwnedUnit) -> bool: return v.squad >= 0 and v.def.attack_range <= 1).slice(0, guards):
			lists[a].append(u)
			picked.erase(u)
	# 每个人都分到"敌人血量 ÷（已有人数 + 1）"最大的那一路，前排远程自然均匀
	for u: OwnedUnit in picked:
		var best: int = 0
		for a in threat.size():
			if threat[a] / (lists[a].size() + 1) > threat[best] / (lists[best].size() + 1):
				best = a
		lists[best].append(u)
	for a in lists.size():
		var cells: Array = UnitLayout.ordered_cells(map, map.deploy_areas[a], true)
		for k in mini(lists[a].size(), cells.size()):
			run.place(lists[a][k], cells[k])


static func _area_of_lane(map: BattleMap, lane: int) -> int:
	for a in map.deploy_areas.size():
		if map.lane_of[map.deploy_areas[a][0]] == lane:
			return a
	return 0

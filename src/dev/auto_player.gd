class_name AutoPlayer
extends RefCounted

## 自动玩家：只用 RunState 给玩家的那些操作打完一局，不看种子、不偷看卡池。
## 用来验证"从开局玩到通关没有阻断"，以及在随机商店下看难度合不合适。打法很朴素：
## 门派等级跟着关卡走 → 留够招满人的钱 → 侠客从贵到便宜买 → 弟子补满（一半前排一半远程）→ 剩下的钱刷新商店再买；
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


## 结算：奖励挑星级最高的，进入下一关
func settle() -> void:
	if run.phase != RunState.Phase.SETTLE:
		return
	if not run.reward.is_empty():
		var best: int = 0
		for k in run.reward.size():
			if run.reward[k].star > run.reward[best].star:
				best = k
		run.choose_reward(best)
	run.next_stage()


func prepare() -> void:
	var e: EconomyDef = run.economy
	# 等级跟着关卡走，招满人的钱先留出来，剩下的才买侠客
	while run.level < run.stage_index + 1 and run.silver - e.xp_cost >= _fill_cost() and run.buy_xp():
		pass
	_buy_heroes(_fill_cost())
	_recruit()
	while run.silver >= e.refresh_cost + 3 and run.refresh_shop():
		_buy_heroes(0)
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

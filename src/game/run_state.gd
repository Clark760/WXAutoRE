class_name RunState
extends RefCounted

## 一局游戏（设计文档第 4 节）：准备 → 战斗 → 结算，一关接一关，任意一关失败就结束。
## 这里只有规则和数据，不碰任何界面：界面调用这里的方法，再读这里的字段刷新自己。
## 会被拒绝的操作都有一个对应的 xxx_problem()，返回不能做的原因（空文本 = 可以做）；真正执行的方法自己也会检查。

enum Phase { PREP, BATTLE, SETTLE, WON, LOST }

const MAX_GROUP: int = 9

var data: GameData
var chapter: ChapterDef
var economy: EconomyDef
var run_seed: int = 1

var phase: int = Phase.PREP
## 第几关，从 0 数
var stage_index: int = 0
var silver: int = 0
## 门派等级，从 1 数；xp 是累计经验
var level: int = 1
var xp: int = 0

var pool: HeroPool
## 商店的几个位置：UnitDef，买走以后是 null
var shop: Array = []
## 还没拿到的秘籍；商店的秘籍位置：ManualDef，买走以后是 null；手里的秘籍（装上的也在里面），谁学了看 OwnedUnit.manual
var manual_pool: ManualPool
var manual_shop: Array = []
var manuals: Array = []
## 手里的全部单位（Array of OwnedUnit），上没上阵看 cell
var units: Array = []
## 这一关的敌人：一组 [UnitDef, 格子]，开战前就全部可见（D-020）
var enemies: Array = []
## 结算时可以挑的侠客，挑过或者没有就是空的
var reward: Array = []
var manual_reward: Array = []
## 每打完一关记一条：打了多久、剩多少人、施法和连携次数、谁从哪一路破的门、收入明细
var history: Array = []

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _next_squad: int = 0


func _init(p_data: GameData, p_chapter: ChapterDef, p_seed: int) -> void:
	data = p_data
	chapter = p_chapter
	economy = data.economy()
	run_seed = p_seed
	_rng.seed = p_seed
	silver = economy.start_silver
	pool = HeroPool.new(data.heroes(), _rng)
	manual_pool = ManualPool.new(data.sorted("manuals"), p_seed)
	_enter_stage()


# ---------- 查询 ----------

func stage() -> StageDef:
	return chapter.stage_defs[stage_index]


func map() -> BattleMap:
	return stage().map_def.battle_map


func is_last_stage() -> bool:
	return stage_index == chapter.stage_defs.size() - 1


func level_def() -> LevelDef:
	return economy.levels[level - 1]


func is_max_level() -> bool:
	return level >= economy.levels.size()


func unit_cap() -> int:
	return level_def().unit_cap


func deployed() -> Array:
	return units.filter(func(u: OwnedUnit) -> bool: return u.is_deployed())


func deployed_count() -> int:
	return deployed().size()


func heroes() -> Array:
	return units.filter(func(u: OwnedUnit) -> bool: return u.def.kind == "hero")


## 学了这本秘籍的人，没人学是 null
func learner_of(m: ManualDef) -> OwnedUnit:
	for u: OwnedUnit in units:
		if u.manual == m:
			return u
	return null


## 弟子队，一队一个数组，按招募的先后
func squads() -> Array:
	var by_id: Dictionary = {}
	for u: OwnedUnit in units:
		if u.squad >= 0:
			if not by_id.has(u.squad):
				by_id[u.squad] = []
			by_id[u.squad].append(u)
	return by_id.values()


func squad_of(u: OwnedUnit) -> Array:
	return units.filter(func(v: OwnedUnit) -> bool: return v.squad == u.squad) if u.squad >= 0 else [u]


## 编在第 n 组的人
func group(n: int) -> Array:
	return units.filter(func(u: OwnedUnit) -> bool: return u.group == n)


## 用到的组号，从小到大
func group_numbers() -> Array:
	return range(1, MAX_GROUP + 1).filter(func(n: int) -> bool: return not group(n).is_empty())


## 第一个空着的组号，都用掉了返回 0
func free_group() -> int:
	for n in range(1, MAX_GROUP + 1):
		if group(n).is_empty():
			return n
	return 0


func unit_at(cell: int) -> OwnedUnit:
	for u: OwnedUnit in units:
		if u.cell == cell and cell >= 0:
			return u
	return null


## 上阵的本门侠客数：SectDef → 人数
func sect_counts() -> Dictionary:
	return SectLinks.count(deployed().map(func(u: OwnedUnit) -> UnitDef: return u.def))


# ---------- 商店、弟子、门派等级 ----------

func buy_problem(slot: int) -> String:
	if phase != Phase.PREP or slot < 0 or slot >= shop.size() or shop[slot] == null:
		return "这个位置没有侠客"
	return _silver_problem(economy.cost_of(shop[slot]))


func buy(slot: int) -> OwnedUnit:
	if buy_problem(slot) != "":
		return null
	var d: UnitDef = shop[slot]
	silver -= economy.cost_of(d)
	shop[slot] = null
	return _gain(d)


func manual_problem(slot: int) -> String:
	if phase != Phase.PREP or slot < 0 or slot >= manual_shop.size() or manual_shop[slot] == null:
		return "这个位置没有秘籍"
	return _silver_problem(manual_shop[slot].cost)


func buy_manual(slot: int) -> ManualDef:
	if manual_problem(slot) != "":
		return null
	var m: ManualDef = manual_shop[slot]
	silver -= m.cost
	manual_shop[slot] = null
	manuals.append(m)
	return m


func refresh_problem() -> String:
	return "现在不能刷新" if phase != Phase.PREP else _silver_problem(economy.refresh_cost)


func refresh_shop() -> bool:
	if refresh_problem() != "":
		return false
	silver -= economy.refresh_cost
	_roll_shop()
	return true


func xp_problem() -> String:
	if phase != Phase.PREP:
		return "现在不能升级"
	return "门派已经满级" if is_max_level() else _silver_problem(economy.xp_cost)


func buy_xp() -> bool:
	if xp_problem() != "":
		return false
	silver -= economy.xp_cost
	_gain_xp(economy.xp_amount)
	return true


func recruit_problem(d: UnitDef) -> String:
	if phase != Phase.PREP or d == null or d.kind != "disciple":
		return "现在不能招"
	if d.sect_def != null and not heroes().any(func(u: OwnedUnit) -> bool: return u.def.sect_def == d.sect_def):
		return "先要有一个%s侠客" % d.sect_def.name
	return _silver_problem(d.squad_cost)


## 招一队弟子，返回这一队的人
func recruit(d: UnitDef) -> Array:
	if recruit_problem(d) != "":
		return []
	silver -= d.squad_cost
	var out: Array = []
	for k in economy.squad_size:
		out.append(_gain(d, _next_squad))
	_next_squad += 1
	return out


## 解散一队弟子
func disband(squad: int) -> bool:
	if phase != Phase.PREP or squad < 0:
		return false
	var before: int = units.size()
	units = units.filter(func(u: OwnedUnit) -> bool: return u.squad != squad)
	if units.size() == before:
		return false
	silver += economy.squad_refund
	return true


# ---------- 秘籍（设计文档 5.5） ----------

func learn_problem(u: OwnedUnit, m: ManualDef) -> String:
	if phase != Phase.PREP or not manuals.has(m):
		return "现在不能装秘籍"
	return m.learn_problem(u.def)


## 让 u 学 m。m 原来在别人身上就先取下；u 原来学的那本回到手上
func learn(u: OwnedUnit, m: ManualDef) -> bool:
	if learn_problem(u, m) != "":
		return false
	unlearn(m)
	u.manual = m
	return true


func unlearn(m: ManualDef) -> void:
	var u: OwnedUnit = learner_of(m)
	if phase == Phase.PREP and u != null:
		u.manual = null


# ---------- 布阵 ----------

func place_problem(u: OwnedUnit, cell: int) -> String:
	if phase != Phase.PREP:
		return "现在不能布阵"
	if cell < 0 or map().cell_type[cell] != BattleMap.CellType.DEPLOY:
		return "只能放在部署区"
	if not u.is_deployed() and unit_at(cell) == null and deployed_count() >= unit_cap():
		return "上阵人数已满（%d 人），升门派等级可以多带人" % unit_cap()
	return ""


## 放到 cell。那格已经有自己人：两个都在场上就互换位置；从名册里拖来的顶替他，他回名册。
func place(u: OwnedUnit, cell: int) -> bool:
	if place_problem(u, cell) != "":
		return false
	var other: OwnedUnit = unit_at(cell)
	if other != null and other != u:
		if u.is_deployed():
			other.cell = u.cell
		else:
			_leave(other)
	u.cell = cell
	return true


## 把一整队放到 cell 周围：从近到远挨个放进同一块部署区的空格。人数上限不够时能放几个放几个，返回放下的人数。
func place_squad(members: Array, cell: int) -> int:
	if phase != Phase.PREP or cell < 0 or map().cell_type[cell] != BattleMap.CellType.DEPLOY:
		return 0
	for u: OwnedUnit in members:
		_leave(u)
	var room: int = mini(members.size(), unit_cap() - deployed_count())
	var free: PackedInt32Array = squad_cells(cell, room)
	for k in free.size():
		members[k].cell = free[k]
	return free.size()


## 以 cell 为中心、同一块部署区里最近的 count 个空格（members 自己占着的也算空）
func squad_cells(cell: int, count: int, members: Array = []) -> PackedInt32Array:
	var m: BattleMap = map()
	if cell < 0 or m.cell_type[cell] != BattleMap.CellType.DEPLOY:
		return PackedInt32Array()
	var taken: Dictionary = {}
	for u: OwnedUnit in units:
		if u.is_deployed() and not members.has(u):
			taken[u.cell] = true
	var free: Array = []
	for area in m.deploy_areas:
		if area.has(cell):
			for c in area:
				if not taken.has(c):
					free.append(Vector2i(m.distance(cell, c), c))
	free.sort()
	var out := PackedInt32Array()
	for k in mini(count, free.size()):
		out.append(free[k].y)
	return out


## 把 members 按 Formation.plan 排好的格子放下（保持队形）。已经在场上的人有一个没地方站，就整个不动。
## 返回上场的人数，0 = 没有动。
func place_formation(members: Array, anchor: OwnedUnit, cell: int) -> int:
	if phase != Phase.PREP:
		return 0
	var cells: PackedInt32Array = Formation.plan(self, members, anchor, cell)
	for k in members.size():
		if cells[k] < 0 and members[k].is_deployed():
			return 0
	var placed: int = 0
	for k in members.size():
		if cells[k] >= 0:
			members[k].cell = cells[k]
			placed += 1
	return placed


func bench(u: OwnedUnit) -> void:
	if phase == Phase.PREP:
		_leave(u)


# ---------- 编组和行为模式（设计文档 4.7、6.5） ----------

## 把 members 编成第 n 组（n 为 0 = 移出编组）。add 为 false 时，原来在这一组的人先移出。
## 加进已有的组时，跟着这一组的行为模式走（组里本来就有迎击有驻守的，就各管各的）。
func set_group(members: Array, n: int, add: bool = false) -> void:
	if phase != Phase.PREP or n < 0 or n > MAX_GROUP:
		return
	var rest: Array = group(n).filter(func(u: OwnedUnit) -> bool: return not members.has(u)) if n > 0 else []
	if not add:
		for u: OwnedUnit in rest:
			u.group = 0
	elif not rest.is_empty() and guard_of(rest) != Guard.MIXED:
		set_guard(members, rest[0].guard)
	for u: OwnedUnit in members:
		u.group = n


enum Guard { INTERCEPT, GUARD, MIXED }

## 这些人是都迎击、都驻守，还是都有
static func guard_of(members: Array) -> int:
	var on: int = members.filter(func(u: OwnedUnit) -> bool: return u.guard).size()
	return Guard.INTERCEPT if on == 0 else (Guard.GUARD if on == members.size() else Guard.MIXED)


func set_guard(members: Array, on: bool) -> void:
	if phase == Phase.PREP:
		for u: OwnedUnit in members:
			u.guard = on


# ---------- 战斗与结算 ----------

func start_problem() -> String:
	if phase != Phase.PREP:
		return "现在不能开战"
	return "还没有布置任何人" if deployed_count() == 0 else ""


## 开战，返回搭好的战斗；界面负责一帧帧推进，打完调用 finish_battle
func start_battle() -> BattleSim:
	if start_problem() != "":
		return null
	phase = Phase.BATTLE
	return build_battle()


## 按当前的布阵搭这一关的战斗。同一关搭多少次过程都一样，失败回放就靠它重算一遍。
func build_battle() -> BattleSim:
	var allies: Array = deployed().map(func(u: OwnedUnit) -> Array: return [u.learned, u.cell, u.guard])
	return BattleSetup.build(data, map(), allies, enemies, _battle_seed())


func finish_battle(sim: BattleSim) -> void:
	if phase != Phase.BATTLE:
		return
	var won: bool = sim.outcome == BattleSim.Outcome.WIN
	var record: Dictionary = {
		"stage": stage(), "won": won, "seconds": sim.time,
		"allies": deployed_count(), "allies_left": sim.st.alive_count[BattleState.TEAM_ALLY],
		"enemies": enemies.size(), "enemies_left": sim.st.alive_count[BattleState.TEAM_ENEMY],
		"casts": sim.skills.total(BattleSkills.Stat.DONE, BattleState.TEAM_ALLY),
		"combos": sim.skills.total(BattleSkills.Stat.COMBO, BattleState.TEAM_ALLY),
		"breacher": sim.st.unit_def(sim.breach_unit) if sim.breach_unit >= 0 else null,
		"lane": map().lane_names[map().lane_of[sim.st.cell[sim.breach_unit]]] if sim.breach_unit >= 0 else "",
		"income": 0, "interest": 0, "xp": 0,
	}
	history.append(record)
	if not won:
		phase = Phase.LOST
		return
	if is_last_stage():
		phase = Phase.WON
		return
	phase = Phase.SETTLE
	record["interest"] = economy.interest(silver)
	record["income"] = economy.income(stage_index + 1)
	record["xp"] = 0 if is_max_level() else economy.xp_per_stage
	silver += record["interest"] + record["income"]
	_gain_xp(economy.xp_per_stage)
	# 商店里没买的先放回卡池，关卡奖励从整个卡池里抽
	pool.put_back(shop)
	shop = []
	manual_pool.put_back(manual_shop)
	manual_shop = []
	if stage().reward_min_star > 0:
		reward = pool.draw_reward(economy.reward_choices, stage().reward_min_star, stage().reward_max_star)
	if stage().manual_reward:
		manual_reward = manual_pool.draw(economy.reward_choices)


## 挑一个关卡奖励，其余的放回卡池
func choose_reward(k: int) -> OwnedUnit:
	if phase != Phase.SETTLE or k < 0 or k >= reward.size():
		return null
	var d: UnitDef = reward[k]
	reward.remove_at(k)
	pool.put_back(reward)
	reward = []
	return _gain(d)


## 挑一本关卡奖励的秘籍，其余的放回去
func choose_manual(k: int) -> ManualDef:
	if phase != Phase.SETTLE or k < 0 or k >= manual_reward.size():
		return null
	var m: ManualDef = manual_reward.pop_at(k)
	manual_pool.put_back(manual_reward)
	manual_reward = []
	manuals.append(m)
	return m


## 还有奖励没挑
func has_reward() -> bool:
	return not reward.is_empty() or not manual_reward.is_empty()


## 进入下一关的准备阶段。还有奖励没挑时不能走。
func next_stage() -> bool:
	if phase != Phase.SETTLE or has_reward():
		return false
	for u: OwnedUnit in units:
		_leave(u)
	stage_index += 1
	_enter_stage()
	return true


# ---------- 内部 ----------

## 下阵，记住他刚才站在哪（整组再上场时保持队形用）
func _leave(u: OwnedUnit) -> void:
	if u.is_deployed():
		u.spot = Vector2i(map().cell_q[u.cell], map().cell_r[u.cell])
	u.cell = -1


## 每关地图不同，上一关的站位不带过来（4.7）；上一关倒下的人都会回来。
func _enter_stage() -> void:
	phase = Phase.PREP
	enemies = UnitLayout.enemies(map(), stage().enemies, _battle_seed())
	_roll_shop()


func _battle_seed() -> int:
	return (run_seed * 1000003 + (stage_index + 1) * 7919) & 0x7FFFFFFF


func _roll_shop() -> void:
	pool.put_back(shop)
	shop = pool.draw_shop(economy.shop_slots, level_def().star_odds)
	while shop.size() < economy.shop_slots:
		shop.append(null)
	manual_pool.put_back(manual_shop)
	manual_shop = manual_pool.draw(economy.manual_slots)


func _gain(d: UnitDef, squad: int = -1) -> OwnedUnit:
	var u := OwnedUnit.new(d, squad)
	units.append(u)
	return u


func _gain_xp(amount: int) -> void:
	if is_max_level():
		return
	xp += amount
	while not is_max_level() and xp >= economy.levels[level].xp:
		level += 1


func _silver_problem(cost: int) -> String:
	return "银两不够，要 %d 两" % cost if silver < cost else ""

class_name BattleSim
extends RefCounted

## 战斗模拟：固定 10Hz 逻辑帧（设计文档 6.2）。不依赖任何 Node，可以在 headless 下单独跑和压测。
## 一个逻辑帧：重建空间分桶 → 刷新一张动态距离场（两队错开）→ Buff 计时与持续伤害 → 处理上一帧的
## "友军阵亡""友军施法" → 逐个单位行动（施法 → 攻击 → 移动）→ 帧末结算死亡 → 城门与胜负检查。

const TICK: float = 0.1
const DEADLOCK_SECONDS: float = 300.0
## 敌方动态场只关心附近的情况，超过这个代价就不再展开。我方迎击场要看全图，不设上限。
const FIELD_LIMIT: int = 16
## 我方迎击场里，每个敌人的初始代价 = 它离城门的步数 ÷ 这个数。离城门越近越优先被拦截。
const THREAT_DIVISOR: int = 2
## 被击退、突进时滑到新格子要多久
const PUSH_SECONDS: float = 0.2
const DASH_SECONDS: float = 0.2

enum Outcome { RUNNING, WIN, LOSS_BREACH, LOSS_DEADLOCK }

const TEAM_ALLY: int = BattleState.TEAM_ALLY
const TEAM_ENEMY: int = BattleState.TEAM_ENEMY

var st: BattleState = BattleState.new()
var map: BattleMap

## 城门场：整局只算一次。敌人沿它冲城门；我方远程用它判断谁离城门最近。
var gate_field: DistanceField = DistanceField.new()
## 我方迎击场：每格到"最该拦截的敌人"的代价。起点是所有敌人，初始代价按离城门的远近加权；
## 自己人占着的格子加代价，后排会绕到侧面。我方单位迎敌时沿它移动。
var ally_field: DistanceField = DistanceField.new()
## 敌方动态场：每格到最近我方单位的纯走路距离（不加拥挤代价），敌人交战时沿它移动，
## 也用来判断"我方单位是否真的走得到"——隔着墙的不算。
var enemy_field: DistanceField = DistanceField.new()

var buckets: UnitBuckets = UnitBuckets.new()
var ally_ai: AllyAI = AllyAI.new()
var enemy_ai: EnemyAI = EnemyAI.new()
var buffs: BattleBuffs = BattleBuffs.new()
var skills: BattleSkills = BattleSkills.new()
var events: BattleEvents = BattleEvents.new()
var stats: BattleStats = BattleStats.new()
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
## 压测时挂上，平时为空。
var metrics: BattleMetrics = null

## 伤害公式常数（设计文档 6.6），来自 formulas.json；不传时用这里的默认值
var damage_base: float = 100.0
var damage_random_min: float = 0.95
var damage_random_max: float = 1.05
var crit_multiplier: float = 1.5
var mp_per_attack: float = 10.0
var mp_per_hit: float = 5.0
var support_enemy_radius: int = 6

var time: float = 0.0
var tick_index: int = 0
var outcome: int = Outcome.RUNNING
## 正式战斗里敌人踏上城门即失败；压测时关掉，只计数，让战斗继续跑完。
var end_on_breach: bool = true
var breach_count: int = 0
## 第一个踏上城门的敌人（失败回放要用）。
var breach_unit: int = -1
var attacks_this_tick: int = 0

var _sources: PackedInt32Array = PackedInt32Array()
var _source_cost: PackedInt32Array = PackedInt32Array()
var _started: bool = false


func setup(p_map: BattleMap, capacity: int, seed_value: int, formulas: FormulasDef = null) -> void:
	if formulas != null:
		damage_base = formulas.damage_base
		damage_random_min = formulas.damage_random_min
		damage_random_max = formulas.damage_random_max
		crit_multiplier = formulas.crit_multiplier
		mp_per_attack = formulas.mp_per_attack
		mp_per_hit = formulas.mp_per_hit
		support_enemy_radius = formulas.support_enemy_radius
	map = p_map
	st.setup(map, capacity)
	buffs.setup(st)
	skills.setup(capacity)
	stats.setup(capacity)
	rng.seed = seed_value
	gate_field.setup(map, map.walk_enemy)
	gate_field.build(map.gate_cells, map.gate_cells.size(), st.occupant, st.team, -1)
	ally_field.setup(map, map.walk_ally)
	enemy_field.setup(map, map.walk_enemy)
	_sources.resize(capacity)
	_source_cost.resize(capacity)


## extra_skills：这一场额外学到的功法（门派联动）
func add_unit(d: UnitDef, team: int, cell: int, extra_skills: Array = []) -> int:
	var i: int = st.add_unit(d, team, cell)
	if i >= 0:
		skills.add_unit(st, i, d.skill_defs + extra_skills)
		for k in d.skill_defs.size() + extra_skills.size():
			stats.add_skill()
	return i


## 放完单位以后调用一次：建好分桶和两张动态场，开战第一帧就能直接用。
func start() -> void:
	buckets.setup(map, st)
	ally_ai.bind(self)
	enemy_ai.bind(self)
	skills.bind(self)
	buckets.rebuild()
	_build_dynamic_field(TEAM_ALLY)
	_build_dynamic_field(TEAM_ENEMY)
	_started = true


func tick() -> void:
	if outcome != Outcome.RUNNING:
		return
	if not _started:
		start()
	tick_index += 1
	time += TICK
	attacks_this_tick = 0

	buckets.rebuild()
	# 两张动态场错开帧刷新，每帧只算一张
	if (tick_index & 1) == 0:
		_build_dynamic_field(TEAM_ALLY)
	else:
		_build_dynamic_field(TEAM_ENEMY)

	# AI 和功法只在逻辑帧期间持有 sim 的引用，帧结束就断开，避免互相引用导致内存泄漏
	ally_ai.sim = self
	enemy_ai.sim = self
	skills.sim = self

	buffs.update(self)
	skills.process_events()

	# 偶数帧正序、奇数帧倒序，避免下标小的单位永远先动
	var n: int = st.unit_count
	var forward: bool = (tick_index & 1) == 0
	var alive: PackedByteArray = st.alive
	var team: PackedByteArray = st.team
	var control: PackedByteArray = st.control
	var skill_count: PackedByteArray = st.skill_count
	for k in n:
		var i: int = k if forward else n - 1 - k
		if alive[i] == 0:
			continue
		# 大部分单位没有功法、也没被控制，直接走普通 AI
		if (skill_count[i] | control[i]) != 0 and skills.step(i):
			continue
		if team[i] == TEAM_ALLY:
			ally_ai.step(i)
		else:
			enemy_ai.step(i)
	ally_ai.sim = null
	enemy_ai.sim = null

	_resolve_deaths()
	skills.sim = null
	_check_end()


func is_running() -> bool:
	return outcome == Outcome.RUNNING


# ---------- 供 AI 调用的基础操作 ----------

func set_target(i: int, t: int) -> void:
	st.set_target(i, t)


func move_unit(i: int, to: int) -> void:
	var from: int = st.cell[i]
	st.occupant[from] = -1
	st.occupant[to] = i
	st.cell[i] = to
	st.move_from[i] = from
	st.move_start[i] = time
	st.move_cd[i] = BattleState.next_cd(st.move_cd[i], st.move_interval[i])
	# 滑动时间取整到逻辑帧：正好在下一次能动的那一帧滑到位，画面不会跳
	st.move_dur[i] = ceilf(st.move_cd[i] / TICK - 0.01) * TICK


## 普攻：伤害 = 攻击 × damage_base / (damage_base + 对应防御) × 随机(下限～上限)，暴击 × crit_multiplier（设计文档 6.6），
## 再乘上增伤和减伤。
func attack(i: int, t: int) -> void:
	hurt(t, _roll_damage(i, t, st.offense[i], st.damage_type[i] == BattleState.DAMAGE_INTERNAL), i, 0)
	st.attack_cd[i] = BattleState.next_cd(st.attack_cd[i], st.attack_interval[i])
	attacks_this_tick += 1
	# 远程开火延迟：敌人进入射程到第一次开火
	if st.range_since[i] >= 0.0:
		if metrics != null and st.team[i] == TEAM_ALLY:
			metrics.record_fire_latency(time - st.range_since[i])
		st.range_since[i] = -2.0
	if st.mp_max[i] > 0.0:
		gain_mp(i, mp_per_attack)
	if st.skill_count[i] > 0:
		skills.on_attack_hit(i, t)


## 功法伤害：和普攻同一个公式，攻击换成功法的威力
func skill_damage(i: int, t: int, power: float, internal: bool, depth: int, skill: int = -1) -> void:
	hurt(t, _roll_damage(i, t, power, internal), i, depth, skill)


## 持续伤害：吃防御和减伤，不随机、不暴击、不回内力，也不算"挨打"（不会惹怒普通敌人）
func dot_damage(t: int, power: float, internal: bool, source: int, skill: int = -1) -> void:
	var defense: float = st.def_int[t] if internal else st.def_ext[t]
	st.hurt_by[t] = source
	st.hurt_depth[t] = 0
	_lose_hp(t, power * damage_base / (damage_base + defense) * st.damage_taken[t], source, skill)


## 直接伤害的统一入口。depth：属于第几层连锁（普攻是 0）；skill：出自哪个功法，-1 = 普攻（记战报用）。
func hurt(t: int, damage: float, source: int, depth: int, skill: int = -1) -> void:
	st.hurt_by[t] = source
	st.hurt_depth[t] = depth
	_lose_hp(t, damage, source, skill)
	if skill >= 0:
		stats.skill_at[t] = time
	st.hit_time[t] = time
	if st.team[t] == TEAM_ENEMY:
		st.last_attacker[t] = source
		st.provoked_at[t] = time
	if st.mp_max[t] > 0.0:
		gain_mp(t, mp_per_hit)


## 返回实际回了多少。source、skill：谁用哪个功法治的（记战报用）
func heal(t: int, amount: float, source: int = -1, skill: int = -1) -> float:
	var before: float = st.hp[t]
	if before <= 0.0:
		return 0.0
	st.hp[t] = minf(st.hp_max[t], before + amount * st.heal_taken[t])
	var gained: float = st.hp[t] - before
	stats.add_heal(source, t, gained, skill)
	return gained


## i 用功法 skill 给 t 套上护盾，盖掉原来的
func give_shield(i: int, t: int, amount: float, seconds: float, skill: int) -> void:
	st.shield[t] = amount
	st.shield_until[t] = time + seconds
	stats.shield_by[t] = i
	stats.shield_skill[t] = skill


func gain_mp(i: int, amount: float) -> void:
	st.mp[i] = clampf(st.mp[i] + (amount * st.mp_gain[i] if amount > 0.0 else amount), 0.0, st.mp_max[i])


## 从 from 往外推 t，最多 steps 格，返回停在哪格。撞到墙、别的单位、城门就停下。
func push_cell(from: int, t: int, steps: int) -> int:
	var walk: PackedByteArray = map.walk_ally if st.team[t] == TEAM_ALLY else map.walk_enemy
	var c: int = st.cell[t]
	for s in steps:
		var dq: int = map.cell_q[c] - map.cell_q[from]
		var dr: int = map.cell_r[c] - map.cell_r[from]
		var d: int = map.distance(from, c)
		var best: int = -1
		var best_dot: int = 0
		for k in 6:
			var n: int = map.neighbors[c * 6 + k]
			if n < 0 or walk[n] == 0 or st.occupant[n] >= 0 or map.cell_type[n] == BattleMap.CellType.GATE \
					or map.distance(from, n) <= d:
				continue
			# 立方坐标的点积：和推的方向越一致越大
			var dir: Vector2i = Hex.DIRECTIONS[k]
			var dot: int = dq * dir.x + dr * dir.y + (dq + dr) * (dir.x + dir.y)
			if best < 0 or dot > best_dot:
				best = n
				best_dot = dot
		if best < 0:
			break
		c = best
	return c


## i 突进到 t 身边会落在哪格：t 旁边离 i 最近的空格。隔着墙或者没有空位返回 -1。
func dash_cell(i: int, t: int) -> int:
	var from: int = st.cell[i]
	var goal: int = st.cell[t]
	if not map.line_clear(from, goal):
		return -1
	var walk: PackedByteArray = map.walk_ally if st.team[i] == TEAM_ALLY else map.walk_enemy
	var best: int = -1
	var best_d: int = 1 << 30
	for k in 6:
		var n: int = map.neighbors[goal * 6 + k]
		if n < 0 or walk[n] == 0 or st.occupant[n] >= 0 or map.cell_type[n] == BattleMap.CellType.GATE:
			continue
		var d: int = map.distance(from, n)
		if d < best_d and map.line_clear(from, n):
			best = n
			best_d = d
	return best


## 击退、突进：直接挪到另一格，seconds 是表现层滑过去的时间
func relocate(i: int, to: int, seconds: float) -> void:
	var from: int = st.cell[i]
	st.occupant[from] = -1
	st.occupant[to] = i
	st.cell[i] = to
	st.move_from[i] = from
	st.move_start[i] = time
	st.move_dur[i] = seconds
	st.move_cd[i] = maxf(st.move_cd[i], seconds)


## 敌人踏上城门格。
func on_breach(i: int) -> void:
	breach_count += 1
	if breach_unit < 0:
		breach_unit = i
	if not end_on_breach:
		# 压测模式：把它移出战场，战斗继续
		st.hp[i] = -1.0


## 同一阵营 + 同一状态下的稳定哈希，用来验证确定性。
func state_hash() -> int:
	var h: int = 2166136261
	for i in st.unit_count:
		h = ((h ^ st.alive[i]) * 16777619) & 0xFFFFFFFF
		h = ((h ^ st.cell[i]) * 16777619) & 0xFFFFFFFF
		h = ((h ^ int(st.hp[i] * 10.0)) * 16777619) & 0xFFFFFFFF
	h = ((h ^ tick_index) * 16777619) & 0xFFFFFFFF
	return h


# ---------- 内部 ----------

func _roll_damage(i: int, t: int, power: float, internal: bool) -> float:
	var defense: float = st.def_int[t] if internal else st.def_ext[t]
	var dmg: float = power * damage_base / (damage_base + defense) \
			* rng.randf_range(damage_random_min, damage_random_max)
	if rng.randf() < st.crit[i]:
		dmg *= crit_multiplier
		stats.crit_at[t] = time
	var dealt: float = st.damage_dealt[i]
	if (st.vs_mask[i] & st.tag_mask[t]) != 0:
		dealt += buffs.bonus_vs(i, t)
	return dmg * dealt * st.damage_taken[t]


## 先扣护盾，再扣气血
func _lose_hp(t: int, damage: float, source: int, skill: int) -> void:
	var real: float = 0.0
	if st.shield[t] > 0.0:
		if time >= st.shield_until[t]:
			st.shield[t] = 0.0
		else:
			var absorbed: float = minf(st.shield[t], damage)
			st.shield[t] -= absorbed
			damage -= absorbed
			real = absorbed
			stats.add_absorb(t, absorbed)
	var before: float = st.hp[t]
	st.hp[t] = before - damage
	if before > 0.0:
		real += minf(before, damage)
	# 自损（血祭）不算打出的伤害
	stats.add_damage(source if source >= 0 and st.team[source] != st.team[t] else -1, t, real, skill)


func _build_dynamic_field(mover_team: int) -> void:
	# 我方场的起点是所有敌人，敌方场的起点是所有我方单位
	var source_team: int = TEAM_ENEMY if mover_team == TEAM_ALLY else TEAM_ALLY
	var count: int = 0
	var alive: PackedByteArray = st.alive
	var team: PackedByteArray = st.team
	var cell: PackedInt32Array = st.cell
	var gate_dist: PackedInt32Array = gate_field.dist
	for i in st.unit_count:
		if alive[i] == 1 and team[i] == source_team:
			_sources[count] = cell[i]
			_source_cost[count] = gate_dist[cell[i]] / THREAT_DIVISOR
			count += 1
	if mover_team == TEAM_ALLY:
		ally_field.build(_sources, count, st.occupant, st.team, TEAM_ALLY,
				DistanceField.UNREACHABLE, _source_cost)
	else:
		enemy_field.build(_sources, count, st.occupant, st.team, -1, FIELD_LIMIT)


func _resolve_deaths() -> void:
	for i in st.unit_count:
		if st.alive[i] == 1 and st.hp[i] <= 0.0:
			st.alive[i] = 0
			st.state[i] = BattleState.UnitState.DEAD
			if st.occupant[st.cell[i]] == i:
				st.occupant[st.cell[i]] = -1
			set_target(i, -1)
			_record_death(i)
			skills.on_death(i)
			buffs.clear(i)
			st.alive_count[st.team[i]] -= 1


func _record_death(i: int) -> void:
	var killer: int = st.hurt_by[i]
	stats.died_at[i] = time
	if killer >= 0 and st.team[killer] != st.team[i]:
		stats.kills[killer] += 1
	events.push(BattleEvents.Type.DEATH, i, killer, stats.last_skill[i], time)


func _check_end() -> void:
	if breach_unit >= 0 and end_on_breach:
		outcome = Outcome.LOSS_BREACH
	elif st.alive_count[TEAM_ENEMY] == 0:
		outcome = Outcome.WIN
	elif time >= DEADLOCK_SECONDS:
		outcome = Outcome.LOSS_DEADLOCK

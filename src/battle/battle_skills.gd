class_name BattleSkills
extends RefCounted

## 功法释放（设计文档第 7 节，针对红线"功法乱放"）。
## 触发器命中 → 能行动、冷却好、内力够 → 条件满足 → 选出有效目标 → 扣内力进冷却 → 施法 → 执行效果。
## 任何一步不满足就中止，不扣内力、不进冷却，并记下原因（施法诊断用）。
## "有效目标"的统一规则：这一招里至少有一个效果此刻对它真的有作用（_target_ok）。

const EPS: float = 0.001
## 一次施放最多引出几次连携；连锁触发最多几层（7.6 第 6 条、7.7）
const MAX_COMBO_RESPONSES: int = 2
const MAX_CHAIN_DEPTH: int = 3

## 施法诊断的各项计数。TRIGGERED：触发器命中；CAST：开始施放；DONE：施放完成；INVALID：放完了却没有任何作用；
## COMBO：其中由连携引出的次数；后面是各种中止原因。
enum Stat {
	TRIGGERED, CAST, DONE, INVALID, COMBO,
	NO_TARGET, CONDITION_FAILED, NOT_ENOUGH_MP, ON_COOLDOWN, CONTROLLED, BUSY, TARGET_LOST, INTERRUPTED,
}
const STAT_COUNT: int = 13
const STAT_NAMES: PackedStringArray = [
	"触发", "施放", "完成", "无效", "连携",
	"没有有效目标", "条件不满足", "内力不够", "冷却中", "被控制", "正在施法", "施法后目标没了", "施法被打断",
]

## 只在 BattleSim.tick() 期间有值（见 BattleSim.tick 的说明）。
var sim: BattleSim
var st: BattleState
var map: BattleMap
var buckets: UnitBuckets
var buffs: BattleBuffs
var gate_dist: PackedInt32Array

# ---------- 每个单位的每个功法一条，下标 k ----------
var defs: Array[SkillDef] = []
var owner: PackedInt32Array = PackedInt32Array()
var ready_at: PackedFloat32Array = PackedFloat32Array()
var next_at: PackedFloat32Array = PackedFloat32Array()
var used: PackedByteArray = PackedByteArray()
## 持续型触发（满蓝、气血过低）上一次中止的原因；-1 = 还没试过。同一个原因连续多帧只记一次
var last_fail: PackedInt32Array = PackedInt32Array()
var stats: PackedInt32Array = PackedInt32Array()
## 监听"友军阵亡""友军施法"的功法
var _death_listeners: PackedInt32Array = PackedInt32Array()
var _combo_listeners: PackedInt32Array = PackedInt32Array()

# ---------- 每个单位一条 ----------
var last_cast_tick: PackedInt32Array = PackedInt32Array()
var _cast_targets: Array[PackedInt32Array] = []
var _cast_depth: PackedByteArray = PackedByteArray()
var _cast_combo: PackedByteArray = PackedByteArray()

# ---------- 上一帧发生、这一帧开头处理的事件 ----------
## 友军阵亡，每条 4 个数：阵营、格子、击杀者、连锁层数
var _deaths: PackedInt32Array = PackedInt32Array()
## 友军施法，每条 4 个数：施法者、功法下标、主要目标、连锁层数
var _casts: PackedInt32Array = PackedInt32Array()

## 选目标的结果
var _sel: PackedInt32Array = PackedInt32Array()
var _sel_count: int = 0


func setup(capacity: int) -> void:
	last_cast_tick.resize(capacity)
	last_cast_tick.fill(-1)
	_cast_targets.resize(capacity)
	_cast_depth.resize(capacity)
	_cast_combo.resize(capacity)
	_sel.resize(capacity)


func add_unit(p_st: BattleState, i: int, skill_defs: Array) -> void:
	st = p_st
	p_st.first_skill[i] = defs.size()
	p_st.skill_count[i] = skill_defs.size()
	for s: SkillDef in skill_defs:
		var k: int = defs.size()
		defs.append(s)
		owner.append(i)
		ready_at.append(0.0)
		next_at.append(s.trigger.interval)
		used.append(0)
		last_fail.append(-1)
		if s.trigger.code == TriggerDef.Type.ALLY_DIED:
			_death_listeners.append(k)
		elif s.trigger.code == TriggerDef.Type.ALLY_CAST:
			_combo_listeners.append(k)
	stats.resize(defs.size() * STAT_COUNT)


func bind(p_sim: BattleSim) -> void:
	st = p_sim.st
	map = p_sim.map
	buckets = p_sim.buckets
	buffs = p_sim.buffs
	gate_dist = p_sim.gate_field.dist


# ---------- 每帧入口 ----------

## 帧开头：处理上一帧的"友军阵亡""友军施法"
func process_events() -> void:
	if not _deaths.is_empty():
		var deaths: PackedInt32Array = _deaths
		_deaths = PackedInt32Array()
		for e in range(0, deaths.size(), 4):
			_dispatch_death(deaths[e], deaths[e + 1], deaths[e + 2], deaths[e + 3])
	if not _casts.is_empty():
		var casts: PackedInt32Array = _casts
		_casts = PackedInt32Array()
		for e in range(0, casts.size(), 4):
			_dispatch_cast(casts[e], casts[e + 1], casts[e + 2], casts[e + 3])


## 单位 i 这一帧的施法和被控制处理。返回 true：这一帧不再走普通 AI（攻击、移动）。
func step(i: int) -> bool:
	var control: int = st.control[i]
	if st.cast_skill[i] >= 0:
		st.tick_timers(i, BattleSim.TICK)
		st.blocked_time[i] = 0.0
		st.state[i] = BattleState.UnitState.CASTING
		if (control & (BuffDef.CONTROL_STUN | BuffDef.CONTROL_SILENCE)) != 0:
			_interrupt(i)
		elif sim.time + EPS >= st.cast_until[i]:
			_finish_cast(i)
		return true
	if (control & BuffDef.CONTROL_STUN) != 0:
		st.tick_timers(i, BattleSim.TICK)
		st.blocked_time[i] = 0.0
		st.state[i] = BattleState.UnitState.CONTROLLED
		return true

	if st.skill_count[i] > 0 and st.hp[i] > 0.0:
		_poll_triggers(i)
		if st.cast_skill[i] >= 0:
			st.tick_timers(i, BattleSim.TICK)
			st.blocked_time[i] = 0.0
			st.state[i] = BattleState.UnitState.CASTING
			return true
	# 定身：移动冷却一直不走完，攻击照常
	if (control & BuffDef.CONTROL_ROOT) != 0:
		st.move_cd[i] = maxf(st.move_cd[i], BattleSim.TICK * 2.0)
	if (control & BuffDef.CONTROL_TAUNT) != 0:
		return _step_taunted(i)
	return false


## 普攻命中以后由 BattleSim.attack 调用
func on_attack_hit(i: int, t: int) -> void:
	var first: int = st.first_skill[i]
	for k in range(first, first + st.skill_count[i]):
		var trigger: TriggerDef = defs[k].trigger
		if trigger.code == TriggerDef.Type.ATTACK_HIT \
				and (trigger.chance >= 1.0 or sim.rng.randf() < trigger.chance):
			_try_cast(k, t, 1, false)


## 帧末结算死亡时由 BattleSim 调用
func on_death(i: int) -> void:
	if st.cast_skill[i] >= 0:
		_interrupt(i)
	if not _death_listeners.is_empty():
		_deaths.append_array(PackedInt32Array([st.team[i], st.cell[i], st.hurt_by[i], st.hurt_depth[i]]))


# ---------- 触发 ----------

func _poll_triggers(i: int) -> void:
	var first: int = st.first_skill[i]
	for k in range(first, first + st.skill_count[i]):
		var d: SkillDef = defs[k]
		# 每个单位每帧最多放一次（7.6 第 6 条），这一帧放过了就下一帧再查；开战触发的不受限，否则会漏掉
		if last_cast_tick[i] == sim.tick_index and d.trigger.code != TriggerDef.Type.COMBAT_START:
			continue
		if st.cast_skill[i] >= 0:
			return
		match d.trigger.code:
			TriggerDef.Type.MP_FULL:
				if st.mp[i] >= st.mp_max[i]:
					_try_cast(k, -1, 0, false)
			TriggerDef.Type.HP_BELOW:
				if used[k] == 0 and st.hp[i] < st.hp_max[i] * d.trigger.ratio \
						and _try_cast(k, st.hurt_by[i], st.hurt_depth[i] + 1, false):
					used[k] = 1
			TriggerDef.Type.PERIODIC:
				if sim.time + EPS >= next_at[k]:
					next_at[k] += d.trigger.interval
					_try_cast(k, -1, 0, false)
			TriggerDef.Type.COMBAT_START:
				if used[k] == 0:
					used[k] = 1
					_try_cast(k, -1, 0, false)


func _dispatch_death(team: int, cell: int, killer: int, depth: int) -> void:
	for k in _death_listeners:
		var o: int = owner[k]
		if st.team[o] == team and st.alive[o] == 1 and map.distance(st.cell[o], cell) <= defs[k].trigger.radius:
			_try_cast(k, killer, depth + 1, false)


## 直接连携（7.7）：离施法者近的优先，最多 2 个响应
func _dispatch_cast(caster: int, skill: int, target: int, depth: int) -> void:
	var tags: int = defs[skill].tag_mask
	var candidates: Array[Vector3i] = []
	for k in _combo_listeners:
		var o: int = owner[k]
		if o == caster or st.team[o] != st.team[caster] or st.alive[o] == 0:
			continue
		var trigger: TriggerDef = defs[k].trigger
		if (trigger.tag_mask & tags) == 0:
			continue
		var d: int = map.distance(st.cell[o], st.cell[caster])
		if d <= trigger.radius:
			candidates.append(Vector3i(d, o, k))
	# Vector3i 按 x、y、z 依次比较：距离 → 单位下标 → 功法下标
	candidates.sort()
	var responses: int = 0
	for c in candidates:
		if responses >= MAX_COMBO_RESPONSES:
			break
		if _try_cast(c.z, target, depth + 1, true):
			responses += 1
			sim.events.push(BattleEvents.Type.COMBO, c.y, caster, c.z, sim.time)


# ---------- 施放流程（7.5） ----------

## 试着施放第 k 个功法，返回有没有开始施放。event_target：触发事件里的目标；depth：第几层连锁。
func _try_cast(k: int, event_target: int, depth: int, combo: bool) -> bool:
	var i: int = owner[k]
	var d: SkillDef = defs[k]
	var lasting: bool = d.trigger.code == TriggerDef.Type.MP_FULL or d.trigger.code == TriggerDef.Type.HP_BELOW
	if not lasting or last_fail[k] < 0:
		_count(k, Stat.TRIGGERED)

	var fail: int = _check_caster(i, k, d, depth)
	if fail < 0:
		_select(i, d, event_target)
		if _sel_count < (d.target.min_count if _sel_count > 0 else 1):
			fail = Stat.NO_TARGET
	if fail >= 0:
		if not lasting or last_fail[k] != fail:
			_count(k, fail)
		last_fail[k] = fail
		return false

	last_fail[k] = -1
	last_cast_tick[i] = sim.tick_index
	ready_at[k] = sim.time + d.cooldown
	st.mp[i] = 0.0 if d.trigger.code == TriggerDef.Type.MP_FULL else st.mp[i] - d.mp_cost
	_count(k, Stat.CAST)
	if combo:
		_count(k, Stat.COMBO)
	var targets: PackedInt32Array = _sel.slice(0, _sel_count)
	if d.cast_time <= 0.0:
		_execute(k, targets, depth, combo)
	else:
		st.cast_skill[i] = k
		st.cast_until[i] = sim.time + d.cast_time
		_cast_targets[i] = targets
		_cast_depth[i] = depth
		_cast_combo[i] = 1 if combo else 0
	return true


## 施法者自己这边的检查，通过返回 -1，否则返回中止原因
func _check_caster(i: int, k: int, d: SkillDef, depth: int) -> int:
	var control: int = st.control[i]
	if st.hp[i] <= 0.0 or (control & (BuffDef.CONTROL_STUN | BuffDef.CONTROL_SILENCE)) != 0:
		return Stat.CONTROLLED
	if d.has_dash and (control & BuffDef.CONTROL_ROOT) != 0:
		return Stat.CONTROLLED
	if st.cast_skill[i] >= 0 or (last_cast_tick[i] == sim.tick_index \
			and d.trigger.code != TriggerDef.Type.COMBAT_START):
		return Stat.BUSY
	if sim.time + EPS < ready_at[k]:
		return Stat.ON_COOLDOWN
	if st.mp[i] < d.mp_cost:
		return Stat.NOT_ENOUGH_MP
	if depth > MAX_CHAIN_DEPTH:
		return Stat.CONDITION_FAILED
	for c: ConditionDef in d.conditions:
		if not _condition_ok(i, c):
			return Stat.CONDITION_FAILED
	if d.needs_enemy_nearby and buckets.gather(1 - st.team[i], st.cell[i], sim.support_enemy_radius) == 0:
		return Stat.CONDITION_FAILED
	return -1


func _condition_ok(i: int, c: ConditionDef) -> bool:
	match c.code:
		ConditionDef.Type.SELF_HP_BELOW:
			return st.hp[i] < st.hp_max[i] * c.ratio
		ConditionDef.Type.SELF_HP_ABOVE:
			return st.hp[i] >= st.hp_max[i] * c.ratio
		ConditionDef.Type.ENEMIES_NEAR:
			return buckets.gather(1 - st.team[i], st.cell[i], c.radius) >= c.count
		ConditionDef.Type.ALLIES_NEAR:
			# gather 会把自己也算进去
			return buckets.gather(st.team[i], st.cell[i], c.radius) - 1 >= c.count
		ConditionDef.Type.SELF_HAS_BUFF:
			return buffs.find(i, c.buff_def) >= 0
		ConditionDef.Type.SELF_NO_BUFF:
			return buffs.find(i, c.buff_def) < 0
	return false


func _finish_cast(i: int) -> void:
	var k: int = st.cast_skill[i]
	st.cast_skill[i] = -1
	# 施法期间目标可能死了，或者已经不需要了（比如别人先治好了）
	var d: SkillDef = defs[k]
	var kept := PackedInt32Array()
	for t in _cast_targets[i]:
		if st.alive[t] == 1 and _target_ok(i, t, d):
			kept.append(t)
	if kept.is_empty():
		_count(k, Stat.TARGET_LOST)
		sim.events.push(BattleEvents.Type.FAIL, i, -1, k, sim.time)
		return
	_execute(k, kept, _cast_depth[i], _cast_combo[i] == 1)


func _interrupt(i: int) -> void:
	_count(st.cast_skill[i], Stat.INTERRUPTED)
	if sim != null:
		sim.events.push(BattleEvents.Type.FAIL, i, -1, st.cast_skill[i], sim.time)
	st.cast_skill[i] = -1


func _execute(k: int, targets: PackedInt32Array, depth: int, combo: bool) -> void:
	var i: int = owner[k]
	var d: SkillDef = defs[k]
	var damage_before: float = sim.stats.skill_damage[k]
	var heal_before: float = sim.stats.skill_heal[k]
	var worked: bool = false
	for e: EffectDef in d.effects:
		for t in targets:
			# 前一个效果可能已经把目标打死，或者让后一个效果没有意义
			if st.hp[t] > 0.0 and _effect_ok(i, t, e):
				_apply(i, t, e, depth, k)
				worked = true
			if e.code == EffectDef.Type.DASH_TO_TARGET:
				break
	_count(k, Stat.DONE)
	if not worked:
		_count(k, Stat.INVALID)
	if not d.quiet:
		sim.events.push(BattleEvents.Type.CAST, i, targets[0], k, sim.time,
				sim.stats.skill_damage[k] - damage_before, sim.stats.skill_heal[k] - heal_before, targets.size())
		for t in targets:
			sim.events.push(BattleEvents.Type.HIT, i, t, k, sim.time)
	# 连携放出的功法不再引出连携；只有侠客能引出
	if not combo and d.tag_mask != 0 and (st.flags[i] & BattleState.FLAG_COMBO) != 0 and not _combo_listeners.is_empty():
		_casts.append_array(PackedInt32Array([i, k, targets[0], depth]))


# ---------- 选目标（7.3） ----------

## 结果写进 _sel / _sel_count，主要目标排在第一个
func _select(i: int, d: SkillDef, event_target: int) -> void:
	_sel_count = 0
	var tg: TargetDef = d.target
	var c: int = st.cell[i]
	var rng: int = tg.cast_range if tg.cast_range > 0 else st.attack_range[i]
	match tg.code:
		TargetDef.Type.SELF:
			_take_if_ok(i, i, d)
		TargetDef.Type.ATTACK_TARGET:
			var t: int = st.target[i]
			if t >= 0 and map.distance(c, st.cell[t]) <= st.attack_range[i]:
				_take_if_ok(i, t, d)
		TargetDef.Type.EVENT_TARGET:
			if event_target >= 0 and st.alive[event_target] == 1 and map.distance(c, st.cell[event_target]) <= rng:
				_take_if_ok(i, event_target, d)
		TargetDef.Type.NEAREST_ENEMY, TargetDef.Type.FARTHEST_ENEMY, TargetDef.Type.CLOSEST_TO_GATE_ENEMY, \
		TargetDef.Type.LOWEST_HP_ALLY:
			_select_best(i, d, c, rng)
		TargetDef.Type.ENEMIES_AROUND_TARGET:
			var t: int = st.target[i]
			if t >= 0 and map.distance(c, st.cell[t]) <= st.attack_range[i]:
				_select_area(i, d, st.cell[t], t)
		TargetDef.Type.DENSEST_ENEMIES:
			var center: int = _densest(1 - st.team[i], c, rng, tg.radius)
			if center >= 0:
				_select_area(i, d, st.cell[center], center)
		TargetDef.Type.ALLIES_AROUND_SELF:
			_select_area(i, d, c, i)


func _take_if_ok(i: int, t: int, d: SkillDef) -> void:
	if _target_ok(i, t, d):
		_sel[0] = t
		_sel_count = 1


## 单个目标：在范围内挑分数最低的有效目标；分数相同选下标小的
func _select_best(i: int, d: SkillDef, c: int, rng: int) -> void:
	var code: int = d.target.code
	var team: int = st.team[i] if code == TargetDef.Type.LOWEST_HP_ALLY else 1 - st.team[i]
	# buckets.result 是共用的：_target_ok 里不能再调 gather
	var count: int = buckets.gather(team, c, rng)
	var res: PackedInt32Array = buckets.result
	var best: int = -1
	var best_score: float = INF
	for n in count:
		var u: int = res[n]
		var score: float
		match code:
			TargetDef.Type.NEAREST_ENEMY:
				score = map.distance(c, st.cell[u])
			TargetDef.Type.FARTHEST_ENEMY:
				score = -map.distance(c, st.cell[u])
			TargetDef.Type.CLOSEST_TO_GATE_ENEMY:
				score = gate_dist[st.cell[u]]
			_:
				score = st.hp[u] / st.hp_max[u]
		if score > best_score or (score == best_score and u > best):
			continue
		if _target_ok(i, u, d):
			best = u
			best_score = score
	if best >= 0:
		_sel[0] = best
		_sel_count = 1


## 一片目标：center 周围 radius 格内的全部有效目标；primary 有效时排在第一个
func _select_area(i: int, d: SkillDef, center: int, primary: int) -> void:
	var team: int = st.team[primary]
	var count: int = buckets.gather(team, center, d.target.radius)
	var res: PackedInt32Array = buckets.result
	for n in count:
		var u: int = res[n]
		if not _target_ok(i, u, d):
			continue
		_sel[_sel_count] = u
		if u == primary and _sel_count > 0:
			_sel[_sel_count] = _sel[0]
			_sel[0] = u
		_sel_count += 1


## 范围内周围 radius 格敌人最多的那个敌人；一样多选离自己近的，再选下标小的
func _densest(team: int, c: int, rng: int, radius: int) -> int:
	# 一次取出"范围 + 半径"内的候选，中心只能在范围内，再两两数距离
	var count: int = buckets.gather(team, c, rng + radius)
	var res: PackedInt32Array = buckets.result
	var qs: PackedInt32Array = PackedInt32Array()
	var rs: PackedInt32Array = PackedInt32Array()
	qs.resize(count)
	rs.resize(count)
	for n in count:
		var uc: int = st.cell[res[n]]
		qs[n] = map.cell_q[uc]
		rs[n] = map.cell_r[uc]
	var best: int = -1
	var best_near: int = 0
	var best_d: int = 0
	for n in count:
		var d: int = map.distance(c, st.cell[res[n]])
		if d > rng or st.hp[res[n]] <= 0.0:
			continue
		var near: int = 0
		var q0: int = qs[n]
		var r0: int = rs[n]
		for m in count:
			var dq: int = qs[m] - q0
			var dr: int = rs[m] - r0
			# 和 Hex.distance_qr 同一个公式，展开写省掉函数调用
			if (absi(dq) + absi(dr) + absi(dq + dr)) >> 1 <= radius:
				near += 1
		if best < 0 or near > best_near or (near == best_near and (d < best_d or (d == best_d and res[n] < best))):
			best = res[n]
			best_near = near
			best_d = d
	return best


# ---------- 有效目标（7.6） ----------

func _target_ok(i: int, t: int, d: SkillDef) -> bool:
	if st.hp[t] <= 0.0:
		return false
	var tg: TargetDef = d.target
	if tg.max_hp_ratio < 1.0 and st.hp[t] >= st.hp_max[t] * tg.max_hp_ratio:
		return false
	if tg.with_mask != 0 and (st.tag_mask[t] & tg.with_mask) == 0:
		return false
	if tg.without_mask != 0 and (st.tag_mask[t] & tg.without_mask) != 0:
		return false
	# 突进类：过不去就整招不放，不能隔空打
	if d.has_dash and map.distance(st.cell[i], st.cell[t]) >= 2 \
			and ((st.control[i] & BuffDef.CONTROL_ROOT) != 0 or sim.dash_cell(i, t) < 0):
		return false
	for e: EffectDef in d.effects:
		if _effect_ok(i, t, e):
			return true
	return false


## 效果 e 此刻对 t 有没有作用
func _effect_ok(i: int, t: int, e: EffectDef) -> bool:
	var enemy: bool = st.team[i] != st.team[t]
	match e.code:
		EffectDef.Type.DAMAGE:
			return enemy
		EffectDef.Type.HEAL:
			var missing: float = st.hp_max[t] - st.hp[t]
			return not enemy and missing > 0.0 and missing >= st.hp_max[t] * e.min_missing_ratio
		EffectDef.Type.SHIELD:
			return not enemy and (st.shield_until[t] <= sim.time or st.shield[t] < _power(i, e) * 0.5)
		EffectDef.Type.APPLY_BUFF:
			return enemy == e.buff_def.is_debuff and buffs.can_apply(t, e.buff_def, sim.time)
		EffectDef.Type.REMOVE_BUFF:
			var debuff: bool = e.buff_kind == "debuff"
			return enemy != debuff and buffs.has_removable(t, debuff, e.buff_mask)
		EffectDef.Type.MP_CHANGE:
			if e.amount > 0.0:
				return not enemy and st.mp[t] < st.mp_max[t]
			return enemy and st.mp[t] > 0.0
		EffectDef.Type.KNOCKBACK:
			return enemy and (st.immune[t] & BuffDef.CONTROL_KNOCKBACK) == 0 \
					and sim.push_cell(st.cell[i], t, 1) != st.cell[t]
		EffectDef.Type.DASH_TO_TARGET:
			return enemy and map.distance(st.cell[i], st.cell[t]) >= 2 \
					and (st.control[i] & BuffDef.CONTROL_ROOT) == 0 and sim.dash_cell(i, t) >= 0
	return false


func _apply(i: int, t: int, e: EffectDef, depth: int, k: int) -> void:
	match e.code:
		EffectDef.Type.DAMAGE:
			sim.skill_damage(i, t, _power(i, e), e.is_internal, depth, k)
		EffectDef.Type.HEAL:
			sim.heal(t, _power(i, e), i, k)
		EffectDef.Type.SHIELD:
			sim.give_shield(i, t, _power(i, e), e.duration, k)
		EffectDef.Type.APPLY_BUFF:
			buffs.apply(t, e.buff_def, i, e.stacks, sim.time, k)
		EffectDef.Type.REMOVE_BUFF:
			buffs.remove(t, e.buff_kind == "debuff", e.buff_mask, e.count)
		EffectDef.Type.MP_CHANGE:
			sim.gain_mp(t, e.amount)
		EffectDef.Type.KNOCKBACK:
			sim.relocate(t, sim.push_cell(st.cell[i], t, e.distance), BattleSim.PUSH_SECONDS)
		EffectDef.Type.DASH_TO_TARGET:
			sim.relocate(i, sim.dash_cell(i, t), BattleSim.DASH_SECONDS)


func _power(i: int, e: EffectDef) -> float:
	return e.base + (st.iat[i] if e.scale_internal else st.atk[i]) * e.ratio


# ---------- 嘲讽 ----------

## 被嘲讽：只打施加者，够不着就往施加者那边走。走不过去时返回 false，交给普通 AI。
func _step_taunted(i: int) -> bool:
	var by: int = st.taunted_by[i]
	if by < 0 or st.alive[by] == 0:
		return false
	var c: int = st.cell[i]
	var goal: int = st.cell[by]
	var d: int = map.distance(c, goal)
	if d <= st.attack_range[i]:
		st.tick_timers(i, BattleSim.TICK)
		sim.set_target(i, by)
		st.state[i] = BattleState.UnitState.ATTACKING
		st.blocked_time[i] = 0.0
		if st.attack_cd[i] <= 0.0:
			sim.attack(i, by)
		return true
	var best: int = -1
	if st.move_cd[i] <= BattleSim.TICK:
		var walk: PackedByteArray = map.walk_ally if st.team[i] == BattleState.TEAM_ALLY else map.walk_enemy
		var rot: int = (i + sim.tick_index) % 6
		for kk in 6:
			var n: int = map.neighbors[c * 6 + (rot + kk) % 6]
			if n < 0 or walk[n] == 0 or st.occupant[n] >= 0 or map.cell_type[n] == BattleMap.CellType.GATE:
				continue
			if map.distance(n, goal) < d:
				best = n
				break
		if best < 0:
			return false
	st.tick_timers(i, BattleSim.TICK)
	sim.set_target(i, -1)
	st.state[i] = BattleState.UnitState.MOVING
	st.blocked_time[i] = 0.0
	if best >= 0:
		sim.move_unit(i, best)
	return true


# ---------- 施法诊断 ----------

func _count(k: int, stat: int) -> void:
	stats[k * STAT_COUNT + stat] += 1


## 全场某一项的总数；team 为 -1 时两边都算
func total(stat: int, team: int = -1) -> int:
	var out: int = 0
	for k in defs.size():
		if team < 0 or st.team[owner[k]] == team:
			out += stats[k * STAT_COUNT + stat]
	return out


## 无效施放率：放完了却没有任何作用的比例（红线"功法乱放"的验收指标）
func invalid_ratio() -> float:
	return float(total(Stat.INVALID)) / maxf(1.0, float(total(Stat.DONE)))


## 按功法汇总，每行一个：[SkillDef, 各项计数]
func summary() -> Array:
	var rows: Dictionary = {}
	for k in defs.size():
		var id: String = defs[k].id
		if not rows.has(id):
			var empty := PackedInt32Array()
			empty.resize(STAT_COUNT)
			rows[id] = [defs[k], empty]
		var counts: PackedInt32Array = rows[id][1]
		for s in STAT_COUNT:
			counts[s] += stats[k * STAT_COUNT + s]
		rows[id][1] = counts
	return rows.values()


## 一行文字，例如："伏魔掌：触发 5 · 施放 5 · 没有有效目标 2"
static func summary_line(row: Array) -> String:
	var parts := PackedStringArray()
	for s in STAT_COUNT:
		if row[1][s] > 0 and s != Stat.DONE:
			parts.append("%s %d" % [STAT_NAMES[s], row[1][s]])
	return "%s：%s" % [row[0].name, " · ".join(parts) if not parts.is_empty() else "没有触发"]

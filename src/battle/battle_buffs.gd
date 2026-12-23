class_name BattleBuffs
extends RefCounted

## Buff（设计文档 7.8、9.3）：池化存储，带空闲链表；每个单位一条链（BattleState.buff_head）。
## 一个单位身上同一个 Buff 只有一份：再次施加就叠层并刷新时间。
## 施加、移除后立刻重算这个单位的属性，当帧就生效。

const EPS: float = 0.001

var st: BattleState

var def: Array[BuffDef] = []
var source: PackedInt32Array = PackedInt32Array()
## 出自哪个功法（BattleSkills 的下标），-1 = 门派联动给的
var skill: PackedInt32Array = PackedInt32Array()
var stacks: PackedInt32Array = PackedInt32Array()
## 到期时刻；-1 = 持续到战斗结束
var until: PackedFloat32Array = PackedFloat32Array()
var next_tick: PackedFloat32Array = PackedFloat32Array()
## 每跳每层的强度，施加时按施加者当时的属性定下来
var power: PackedFloat32Array = PackedFloat32Array()
var next: PackedInt32Array = PackedInt32Array()

var _free: int = -1
var _add: PackedFloat32Array = PackedFloat32Array()
var _mult: PackedFloat32Array = PackedFloat32Array()


func setup(p_st: BattleState) -> void:
	st = p_st
	_add.resize(BuffModifierDef.STAT_COUNT)
	_mult.resize(BuffModifierDef.STAT_COUNT)


## 单位 t 身上的这个 Buff 在池里的下标，没有返回 -1
func find(t: int, d: BuffDef) -> int:
	var b: int = st.buff_head[t]
	while b >= 0:
		if def[b] == d:
			return b
		b = next[b]
	return -1


## 现在给 t 加这个 Buff 有没有作用（设计文档 7.6 第 2、4 条）
func can_apply(t: int, d: BuffDef, now: float) -> bool:
	if d.pure_control:
		var effective: int = d.control_mask & ~st.immune[t]
		return effective != 0 and (st.control[t] & effective) != effective
	var b: int = find(t, d)
	if b < 0 or stacks[b] < d.max_stacks:
		return true
	return d.duration >= 0.0 and until[b] - now <= d.duration * 0.5


func apply(t: int, d: BuffDef, from: int, count: int, now: float, from_skill: int = -1) -> void:
	var b: int = find(t, d)
	if b < 0:
		b = _alloc(d)
		stacks[b] = mini(count, d.max_stacks)
		next_tick[b] = now + d.tick_interval
		next[b] = st.buff_head[t]
		st.buff_head[t] = b
	else:
		stacks[b] = mini(stacks[b] + count, d.max_stacks)
	source[b] = from
	skill[b] = from_skill
	until[b] = now + d.duration if d.duration >= 0.0 else -1.0
	if d.tick_interval > 0.0:
		power[b] = d.tick_base + d.tick_ratio * (st.iat[from] if d.tick_scale == "iat" else st.atk[from])
	recalc(t)


## t 身上有没有能去掉的 Buff。mask 为 0 时不看标签
func has_removable(t: int, debuff: bool, mask: int) -> bool:
	var b: int = st.buff_head[t]
	while b >= 0:
		if def[b].is_debuff == debuff and (mask == 0 or (def[b].tag_mask & mask) != 0):
			return true
		b = next[b]
	return false


## 去掉最多 limit 个，返回实际去掉几个
func remove(t: int, debuff: bool, mask: int, limit: int) -> int:
	var removed: int = 0
	var prev: int = -1
	var b: int = st.buff_head[t]
	while b >= 0 and removed < limit:
		var after: int = next[b]
		if def[b].is_debuff == debuff and (mask == 0 or (def[b].tag_mask & mask) != 0):
			_unlink(t, prev, b)
			removed += 1
		else:
			prev = b
		b = after
	if removed > 0:
		recalc(t)
	return removed


## 阵亡时清掉全部 Buff，不用重算属性
func clear(t: int) -> void:
	while st.buff_head[t] >= 0:
		_unlink(t, -1, st.buff_head[t])
	st.control[t] = 0
	st.tag_mask[t] = 0


## 每个逻辑帧开头：到期的去掉，持续伤害 / 治疗结算
func update(sim: BattleSim) -> void:
	var now: float = sim.time + EPS
	var head: PackedInt32Array = st.buff_head
	for i in st.unit_count:
		if head[i] < 0 or st.alive[i] == 0:
			continue
		var changed: bool = false
		var prev: int = -1
		var b: int = head[i]
		while b >= 0:
			var after: int = next[b]
			var d: BuffDef = def[b]
			# 最后一跳和到期在同一帧时，先跳再去掉
			if d.tick_interval > 0.0 and now >= next_tick[b]:
				next_tick[b] += d.tick_interval
				if d.tick_effect == "heal":
					sim.heal(i, power[b] * stacks[b], source[b], skill[b])
				else:
					sim.dot_damage(i, power[b] * stacks[b], d.tick_type == "internal", source[b], skill[b])
			if until[b] >= 0.0 and now >= until[b]:
				_unlink(i, prev, b)
				changed = true
			else:
				prev = b
			b = after
		if changed:
			recalc(i)


## 从单位的基础属性重新算一遍：最终值 = (基础值 + add 之和) × (1 + mult 之和)
func recalc(i: int) -> void:
	var d: UnitDef = st.unit_def(i)
	var taunter: int = st.taunted_by[i]
	st.reset_stats(i, d)
	if st.buff_head[i] >= 0:
		_apply_buffs(i, d)
	# 嘲讽结束：放开被迫打的目标，不然死士会一直站在原地打下去
	if taunter >= 0 and st.taunted_by[i] != taunter:
		st.set_target(i, -1)


func _apply_buffs(i: int, d: UnitDef) -> void:
	var control: int = 0
	var tags: int = 0
	var vs: int = 0
	var modified: bool = false
	_add.fill(0.0)
	_mult.fill(0.0)
	var b: int = st.buff_head[i]
	while b >= 0:
		var bd: BuffDef = def[b]
		tags |= bd.tag_mask
		control |= bd.control_mask
		if (bd.control_mask & BuffDef.CONTROL_TAUNT) != 0 and st.taunted_by[i] < 0:
			st.taunted_by[i] = source[b]
		for m: BuffModifierDef in bd.modifiers:
			if m.vs_mask != 0:
				vs |= m.vs_mask
				continue
			_add[m.stat] += m.add * stacks[b]
			_mult[m.stat] += m.mult * stacks[b]
			modified = true
		b = next[b]
	st.control[i] = control & ~st.immune[i]
	st.tag_mask[i] = tags
	st.vs_mask[i] = vs
	if not modified:
		return

	const S := BuffModifierDef.Stat
	st.atk[i] = _final(S.ATK, d.atk)
	st.iat[i] = _final(S.IAT, d.iat)
	st.pick_offense(i)
	st.def_ext[i] = _final(S.DEF, d.def_ext)
	st.def_int[i] = _final(S.IDR, d.def_int)
	st.crit[i] = clampf(d.crit + _add[S.CRIT], 0.0, 1.0)
	st.attack_range[i] = clampi(d.attack_range + int(roundf(_add[S.RANGE])), 1, 12)
	st.attack_interval[i] = clampf(d.attack_interval / maxf(0.1, 1.0 + _mult[S.ATTACK_SPEED]), 0.1, 60.0)
	st.move_interval[i] = clampf(d.move_interval / maxf(0.1, 1.0 + _mult[S.MOVE_SPEED]), 0.05, 60.0)
	st.damage_dealt[i] = maxf(0.0, 1.0 + _mult[S.DAMAGE_DEALT])
	st.damage_taken[i] = maxf(0.0, 1.0 + _mult[S.DAMAGE_TAKEN])
	st.heal_taken[i] = maxf(0.0, 1.0 + _mult[S.HEAL_TAKEN])
	st.mp_gain[i] = maxf(0.0, 1.0 + _mult[S.MP_GAIN])


## i 对 t 的专门增伤（damage_dealt 带 vs_buff_tag 的那些）。只在 vs_mask 对得上时才调用。
func bonus_vs(i: int, t: int) -> float:
	var out: float = 0.0
	var b: int = st.buff_head[i]
	while b >= 0:
		for m: BuffModifierDef in def[b].modifiers:
			if (m.vs_mask & st.tag_mask[t]) != 0:
				out += m.mult * stacks[b]
		b = next[b]
	return out


func _final(stat: int, base: float) -> float:
	return maxf(0.0, (base + _add[stat]) * (1.0 + _mult[stat]))


func _alloc(d: BuffDef) -> int:
	if _free >= 0:
		var b: int = _free
		_free = next[b]
		def[b] = d
		return b
	def.append(d)
	source.append(-1)
	skill.append(-1)
	stacks.append(0)
	until.append(0.0)
	next_tick.append(0.0)
	power.append(0.0)
	next.append(-1)
	return def.size() - 1


func _unlink(t: int, prev: int, b: int) -> void:
	if prev < 0:
		st.buff_head[t] = next[b]
	else:
		next[prev] = next[b]
	next[b] = _free
	_free = b

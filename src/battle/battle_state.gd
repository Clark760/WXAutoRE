class_name BattleState
extends RefCounted

## 战斗状态：每个单位一个下标 i，每个字段一个 Packed 数组（设计文档 9.3）。
## 这里只放数据和最基础的读写；规则在 BattleSim 和各 AI 模块里。
## Packed 数组在 Godot 4.7 里按引用共享，所以各模块可以缓存同一份数组的引用直接读写，
## 但数组只能在 setup() 里分配一次，之后不能整体替换，否则缓存会失效。

const TEAM_ALLY: int = 0
const TEAM_ENEMY: int = 1

const FLAG_SUICIDER: int = 1
const FLAG_RANGED: int = 2
const FLAG_HERO: int = 4
## 真正的侠客（kind = hero）：只有他们能触发、能接连携
const FLAG_COMBO: int = 8

enum UnitState { GUARD, MOVING, ATTACKING, BLOCKED, RETURNING, ADVANCING, DEAD, CASTING, CONTROLLED }

## 我方行为模式（设计文档 6.5）：迎击 = 主动寻敌、优先拦截离城门近的；驻守 = 只在防区内迎敌。
const MODE_INTERCEPT: int = 0
const MODE_GUARD: int = 1

const TIMER_EPS: float = 0.001

## 0 = 外功（用 def_ext 减免），1 = 内功（用 def_int 减免）
const DAMAGE_EXTERNAL: int = 0
const DAMAGE_INTERNAL: int = 1

var map: BattleMap
var defs: Array[UnitDef] = []
var capacity: int = 0
var unit_count: int = 0

var team: PackedByteArray = PackedByteArray()
var def_index: PackedInt32Array = PackedInt32Array()
var alive: PackedByteArray = PackedByteArray()
var flags: PackedByteArray = PackedByteArray()
var state: PackedByteArray = PackedByteArray()
## 我方行为模式，见 MODE_*；敌方不用。
var mode: PackedByteArray = PackedByteArray()
var damage_type: PackedByteArray = PackedByteArray()

var cell: PackedInt32Array = PackedInt32Array()
var home: PackedInt32Array = PackedInt32Array()
var target: PackedInt32Array = PackedInt32Array()
var attackers: PackedInt32Array = PackedInt32Array()
var last_attacker: PackedInt32Array = PackedInt32Array()
var attack_range: PackedInt32Array = PackedInt32Array()
var guard_radius: PackedInt32Array = PackedInt32Array()
var alert_radius: PackedInt32Array = PackedInt32Array()

var hp: PackedFloat32Array = PackedFloat32Array()
var hp_max: PackedFloat32Array = PackedFloat32Array()
var offense: PackedFloat32Array = PackedFloat32Array()
var def_ext: PackedFloat32Array = PackedFloat32Array()
var def_int: PackedFloat32Array = PackedFloat32Array()
var attack_interval: PackedFloat32Array = PackedFloat32Array()
var move_interval: PackedFloat32Array = PackedFloat32Array()
var crit: PackedFloat32Array = PackedFloat32Array()

## 功法和 Buff 用到的属性。atk / iat 是算上 Buff 以后的值；offense 是两者里较高的，普攻用
var atk: PackedFloat32Array = PackedFloat32Array()
var iat: PackedFloat32Array = PackedFloat32Array()
var mp: PackedFloat32Array = PackedFloat32Array()
var mp_max: PackedFloat32Array = PackedFloat32Array()
## 倍率：造成的伤害、受到的伤害、受到的治疗、获得的内力
var damage_dealt: PackedFloat32Array = PackedFloat32Array()
var damage_taken: PackedFloat32Array = PackedFloat32Array()
var heal_taken: PackedFloat32Array = PackedFloat32Array()
var mp_gain: PackedFloat32Array = PackedFloat32Array()
var shield: PackedFloat32Array = PackedFloat32Array()
var shield_until: PackedFloat32Array = PackedFloat32Array()

## 正受到的控制、免疫的控制（位掩码，见 BuffDef.CONTROL_*）
var control: PackedByteArray = PackedByteArray()
var immune: PackedByteArray = PackedByteArray()
## 身上的状态标签；对哪些状态标签有专门的增伤（位掩码，见 TagDef.bit）
var tag_mask: PackedInt64Array = PackedInt64Array()
var vs_mask: PackedInt64Array = PackedInt64Array()
var taunted_by: PackedInt32Array = PackedInt32Array()
## 身上第一个 Buff 在 BattleBuffs 池里的下标，-1 = 没有
var buff_head: PackedInt32Array = PackedInt32Array()

## 功法在 BattleSkills 里的下标：从 first_skill 开始连续 skill_count 个
var first_skill: PackedInt32Array = PackedInt32Array()
var skill_count: PackedByteArray = PackedByteArray()
## 正在施放的功法（-1 = 没有）和施法结束的时刻
var cast_skill: PackedInt32Array = PackedInt32Array()
var cast_until: PackedFloat32Array = PackedFloat32Array()
## 最后一次伤害是谁打的、属于第几层连锁（ally_died、hp_below 的事件目标和连锁上限要用）
var hurt_by: PackedInt32Array = PackedInt32Array()
var hurt_depth: PackedByteArray = PackedByteArray()

## 计时器（秒）
var attack_cd: PackedFloat32Array = PackedFloat32Array()
var move_cd: PackedFloat32Array = PackedFloat32Array()
var retarget_cd: PackedFloat32Array = PackedFloat32Array()
var sidestep_cd: PackedFloat32Array = PackedFloat32Array()
var blocked_time: PackedFloat32Array = PackedFloat32Array()
var provoked_at: PackedFloat32Array = PackedFloat32Array()
## 远程开火延迟统计：-1 = 射程内没有敌人；>=0 = 敌人进入射程的时刻；-2 = 这一轮已经开过火
var range_since: PackedFloat32Array = PackedFloat32Array()

## 表现层插值用：从哪格走过来、什么时候开始走、走多久
var move_from: PackedInt32Array = PackedInt32Array()
var move_start: PackedFloat32Array = PackedFloat32Array()
var move_dur: PackedFloat32Array = PackedFloat32Array()
var hit_time: PackedFloat32Array = PackedFloat32Array()

## 每个格子上站着的单位下标，-1 表示空格。一个单位的位置只存这一份（加上 cell[i]）。
var occupant: PackedInt32Array = PackedInt32Array()

var alive_count: PackedInt32Array = PackedInt32Array([0, 0])


func setup(p_map: BattleMap, p_capacity: int) -> void:
	map = p_map
	capacity = p_capacity
	unit_count = 0
	# 逐个 resize：用 as 转型会复制出新数组，原数组不会变
	team.resize(capacity)
	alive.resize(capacity)
	flags.resize(capacity)
	state.resize(capacity)
	mode.resize(capacity)
	damage_type.resize(capacity)
	def_index.resize(capacity)
	cell.resize(capacity)
	home.resize(capacity)
	target.resize(capacity)
	attackers.resize(capacity)
	last_attacker.resize(capacity)
	attack_range.resize(capacity)
	guard_radius.resize(capacity)
	alert_radius.resize(capacity)
	move_from.resize(capacity)
	hp.resize(capacity)
	hp_max.resize(capacity)
	offense.resize(capacity)
	def_ext.resize(capacity)
	def_int.resize(capacity)
	attack_interval.resize(capacity)
	move_interval.resize(capacity)
	crit.resize(capacity)
	attack_cd.resize(capacity)
	move_cd.resize(capacity)
	retarget_cd.resize(capacity)
	sidestep_cd.resize(capacity)
	blocked_time.resize(capacity)
	provoked_at.resize(capacity)
	range_since.resize(capacity)
	move_start.resize(capacity)
	move_dur.resize(capacity)
	hit_time.resize(capacity)
	atk.resize(capacity)
	iat.resize(capacity)
	mp.resize(capacity)
	mp_max.resize(capacity)
	damage_dealt.resize(capacity)
	damage_taken.resize(capacity)
	heal_taken.resize(capacity)
	mp_gain.resize(capacity)
	shield.resize(capacity)
	shield_until.resize(capacity)
	control.resize(capacity)
	immune.resize(capacity)
	tag_mask.resize(capacity)
	vs_mask.resize(capacity)
	taunted_by.resize(capacity)
	buff_head.resize(capacity)
	first_skill.resize(capacity)
	skill_count.resize(capacity)
	cast_skill.resize(capacity)
	cast_until.resize(capacity)
	hurt_by.resize(capacity)
	hurt_depth.resize(capacity)
	occupant.resize(map.cell_count)
	occupant.fill(-1)
	alive_count[0] = 0
	alive_count[1] = 0


func def_id(d: UnitDef) -> int:
	var idx: int = defs.find(d)
	if idx < 0:
		defs.append(d)
		idx = defs.size() - 1
	return idx


## 放一个单位到指定格子。格子必须是该阵营能站的空格，否则返回 -1。
func add_unit(d: UnitDef, p_team: int, p_cell: int) -> int:
	if unit_count >= capacity:
		push_error("战斗单位超出容量 %d" % capacity)
		return -1
	var walk: PackedByteArray = map.walk_ally if p_team == TEAM_ALLY else map.walk_enemy
	if p_cell < 0 or p_cell >= map.cell_count or walk[p_cell] == 0 or occupant[p_cell] >= 0:
		push_error("单位 %s 不能放在格子 %d" % [d.id, p_cell])
		return -1

	var i: int = unit_count
	unit_count += 1
	team[i] = p_team
	def_index[i] = def_id(d)
	alive[i] = 1
	var f: int = 0
	if d.suicider:
		f |= FLAG_SUICIDER
	if d.attack_range >= 2:
		f |= FLAG_RANGED
	if d.is_hero:
		f |= FLAG_HERO
	if d.is_combo_hero:
		f |= FLAG_COMBO
	flags[i] = f
	state[i] = UnitState.GUARD if p_team == TEAM_ALLY else UnitState.ADVANCING
	mode[i] = MODE_INTERCEPT
	reset_stats(i, d)

	cell[i] = p_cell
	home[i] = p_cell
	target[i] = -1
	attackers[i] = 0
	last_attacker[i] = -1
	guard_radius[i] = d.guard_radius
	alert_radius[i] = d.alert_radius

	hp[i] = d.hp
	hp_max[i] = d.hp
	mp[i] = 0.0
	mp_max[i] = d.mp_max
	shield[i] = 0.0
	shield_until[i] = 0.0
	immune[i] = d.immune_mask
	buff_head[i] = -1
	first_skill[i] = 0
	skill_count[i] = 0
	cast_skill[i] = -1
	cast_until[i] = 0.0
	hurt_by[i] = -1
	hurt_depth[i] = 0

	attack_cd[i] = 0.0
	move_cd[i] = 0.0
	retarget_cd[i] = 0.0
	sidestep_cd[i] = 0.0
	blocked_time[i] = 0.0
	provoked_at[i] = -100.0
	range_since[i] = -1.0

	move_from[i] = p_cell
	move_start[i] = -100.0
	move_dur[i] = d.move_interval
	hit_time[i] = -100.0

	occupant[p_cell] = i
	alive_count[p_team] += 1
	return i


## 会被 Buff 修正的属性恢复成没有任何 Buff 时的值。放单位和重算属性（BattleBuffs.recalc）都从这里开始。
func reset_stats(i: int, d: UnitDef) -> void:
	atk[i] = d.atk
	iat[i] = d.iat
	pick_offense(i)
	def_ext[i] = d.def_ext
	def_int[i] = d.def_int
	attack_range[i] = maxi(1, d.attack_range)
	attack_interval[i] = d.attack_interval
	move_interval[i] = d.move_interval
	crit[i] = d.crit
	damage_dealt[i] = 1.0
	damage_taken[i] = 1.0
	heal_taken[i] = 1.0
	mp_gain[i] = 1.0
	control[i] = 0
	tag_mask[i] = 0
	vs_mask[i] = 0
	taunted_by[i] = -1


## 换普攻目标，顺带维护"有几个人在打它"
func set_target(i: int, t: int) -> void:
	var old: int = target[i]
	if old == t:
		return
	if old >= 0:
		attackers[old] -= 1
	target[i] = t
	if t >= 0:
		attackers[t] += 1


## 普攻用两种攻击里较高的一种
func pick_offense(i: int) -> void:
	if atk[i] >= iat[i]:
		damage_type[i] = DAMAGE_EXTERNAL
		offense[i] = atk[i]
	else:
		damage_type[i] = DAMAGE_INTERNAL
		offense[i] = iat[i]


## 单位行动前走一帧冷却；≤ 0 表示可以行动。
func tick_timers(i: int, dt: float) -> void:
	attack_cd[i] = _countdown(attack_cd[i], dt)
	move_cd[i] = _countdown(move_cd[i], dt)
	retarget_cd[i] = maxf(retarget_cd[i] - dt, 0.0)
	sidestep_cd[i] = maxf(sidestep_cd[i] - dt, 0.0)


## 走完时不足一帧的余数留成负数，下一次冷却从那里接着算（next_cd），所以 0.45 秒的间隔平均下来就是 0.45 秒，
## 攻速、移速的小幅加成也不会被 0.1 秒的逻辑帧吃掉。已经闲了一整帧的不留余数。
## 差不到 1 毫秒算走完：0.1 在 32 位浮点里不精确，一帧帧减下来会剩一点点。
static func _countdown(cd: float, dt: float) -> float:
	var left: float = cd - dt
	if left > TIMER_EPS:
		return left
	return left if cd > TIMER_EPS and left < -TIMER_EPS else 0.0


static func next_cd(cd: float, interval: float) -> float:
	return interval + minf(cd, 0.0)


func unit_def(i: int) -> UnitDef:
	return defs[def_index[i]]

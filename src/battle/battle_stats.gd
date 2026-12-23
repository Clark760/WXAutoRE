class_name BattleStats
extends RefCounted

## 战报用的累计数字：谁打了多少、扛了多少、救了多少、打倒几个，每个功法各贡献多少。
## 只记账，不影响战斗；战斗层往里加，界面自己隔一会儿来读。
## 伤害按真正打掉的算（护盾挡掉的也算，溢出的不算）；治疗按真正回的血算，护盾挡掉的伤害算在给盾的人头上。

const NEVER: float = -100.0

# ---------- 每个单位一条 ----------
var dealt: PackedFloat32Array = PackedFloat32Array()
var taken: PackedFloat32Array = PackedFloat32Array()
## 给别人的治疗和护盾；自己得到的治疗
var healed: PackedFloat32Array = PackedFloat32Array()
var got_heal: PackedFloat32Array = PackedFloat32Array()
var kills: PackedInt32Array = PackedInt32Array()
## 最近一次挨暴击、挨功法直接打的时刻（伤害数字用；毒伤之类的持续伤害不算）
var crit_at: PackedFloat32Array = PackedFloat32Array()
var skill_at: PackedFloat32Array = PackedFloat32Array()
var died_at: PackedFloat32Array = PackedFloat32Array()
## 最后一次伤害出自哪个功法（BattleSkills 的下标），-1 = 普攻
var last_skill: PackedInt32Array = PackedInt32Array()
## 身上的护盾是谁、用哪个功法给的
var shield_by: PackedInt32Array = PackedInt32Array()
var shield_skill: PackedInt32Array = PackedInt32Array()

# ---------- 每个功法一条，下标同 BattleSkills ----------
var skill_damage: PackedFloat32Array = PackedFloat32Array()
var skill_heal: PackedFloat32Array = PackedFloat32Array()


func setup(capacity: int) -> void:
	dealt.resize(capacity)
	taken.resize(capacity)
	healed.resize(capacity)
	got_heal.resize(capacity)
	kills.resize(capacity)
	crit_at.resize(capacity)
	crit_at.fill(NEVER)
	skill_at.resize(capacity)
	skill_at.fill(NEVER)
	died_at.resize(capacity)
	died_at.fill(NEVER)
	last_skill.resize(capacity)
	last_skill.fill(-1)
	shield_by.resize(capacity)
	shield_by.fill(-1)
	shield_skill.resize(capacity)
	shield_skill.fill(-1)


## 又学会一个功法（BattleSkills 每加一个就调一次）
func add_skill() -> void:
	skill_damage.append(0.0)
	skill_heal.append(0.0)


## from 为 -1 时只记挨打的一方（自损，或者找不到来源）
func add_damage(from: int, t: int, amount: float, skill: int) -> void:
	taken[t] += amount
	last_skill[t] = skill
	if from < 0:
		return
	dealt[from] += amount
	if skill >= 0:
		skill_damage[skill] += amount


func add_heal(from: int, t: int, amount: float, skill: int) -> void:
	got_heal[t] += amount
	_credit_heal(from, amount, skill)


## t 的护盾挡掉了 amount
func add_absorb(t: int, amount: float) -> void:
	_credit_heal(shield_by[t], amount, shield_skill[t])


func _credit_heal(from: int, amount: float, skill: int) -> void:
	if from < 0:
		return
	healed[from] += amount
	if skill >= 0:
		skill_heal[skill] += amount

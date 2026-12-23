class_name SkillPairs
extends RefCounted

## 功法搭配关系（设计文档 7.7）：谁能接谁的招（直接连携）、谁的状态给谁用（状态媒介）。
## 布阵时的连线、详情里的"搭配"说明都用它。学了秘籍的侠客要传学过以后的定义（OwnedUnit.learned）。

## 一组搭配
class Pair:
	extends RefCounted
	## 起手的人和功法
	var opener: UnitDef
	var opener_skill: SkillDef
	## 接招 / 受益的人和功法
	var follower: UnitDef
	var follower_skill: SkillDef
	## 直接连携：接招的人离起手的人多远以内才接得上；状态媒介是 -1（不看两人的距离）
	var radius: int = -1


## d 和 others 里每个侠客的全部搭配：连携、状态媒介，两个方向都算
static func all_with(d: UnitDef, others: Array) -> Array:
	var out: Array = []
	for o: UnitDef in others:
		out.append_array(combos(d, o) + combos(o, d) + mediums(d, o) + mediums(o, d))
	return out


## 假如 u 学了 m，每个侠客会是什么样：OwnedUnit → UnitDef。m 原来在谁身上，谁就没有了
static func trial(u: OwnedUnit, m: ManualDef, heroes: Array) -> Dictionary:
	var out: Dictionary = {}
	for o: OwnedUnit in heroes:
		out[o] = m.applied(o.def) if o == u else (o.def if o.manual == m else o.learned)
	return out


## u 学了 m 以后，和手上其他侠客多出几组搭配（和他没学任何秘籍时比）
static func gained(u: OwnedUnit, m: ManualDef, heroes: Array) -> int:
	var others: Array = trial(u, m, heroes).values()
	return all_with(m.applied(u.def), others).size() - all_with(u.def, others).size()


## 能学 m 的侠客，多出来的搭配多的在前：[多几组, OwnedUnit]
static func learners(m: ManualDef, heroes: Array) -> Array:
	var out: Array = []
	for u: OwnedUnit in heroes:
		if m.learn_problem(u.def) == "":
			out.append([gained(u, m, heroes), u])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] if a[0] != b[0] else a[1].def.star > b[1].def.star)
	return out


## a 起手、b 接招的直接连携
static func combos(a: UnitDef, b: UnitDef) -> Array:
	var out: Array = []
	if a.root() == b.root() or not a.is_combo_hero or not b.is_combo_hero:
		return out
	for s: SkillDef in a.skill_defs:
		# 连携放出来的功法不会再引出连携
		if s.is_combo() or s.tag_mask == 0:
			continue
		for t: SkillDef in b.skill_defs:
			if t.is_combo() and (t.trigger.tag_mask & s.tag_mask) != 0:
				out.append(_pair(a, s, b, t, t.trigger.radius))
	return out


## a 上状态、b 专打（或者对它增伤）的状态媒介
static func mediums(a: UnitDef, b: UnitDef) -> Array:
	var out: Array = []
	if a.root() == b.root():
		return out
	for s: SkillDef in a.skill_defs:
		var given: int = _debuff_tags(s)
		if given == 0:
			continue
		for t: SkillDef in b.skill_defs:
			if (_wanted_tags(t) & given) != 0:
				out.append(_pair(a, s, b, t, -1))
	return out


static func _pair(a: UnitDef, s: SkillDef, b: UnitDef, t: SkillDef, radius: int) -> Pair:
	var p := Pair.new()
	p.opener = a
	p.opener_skill = s
	p.follower = b
	p.follower_skill = t
	p.radius = radius
	return p


## 这个功法给敌人挂的状态标签
static func _debuff_tags(s: SkillDef) -> int:
	var out: int = 0
	for e: EffectDef in s.effects:
		if e.code == EffectDef.Type.APPLY_BUFF and e.buff_def != null and e.buff_def.is_debuff:
			out |= e.buff_def.tag_mask
	return out


## 这个功法要求目标身上有的状态，或者给自己加的"对某状态增伤"
static func _wanted_tags(s: SkillDef) -> int:
	var out: int = s.target.with_mask
	for e: EffectDef in s.effects:
		if e.code == EffectDef.Type.APPLY_BUFF and e.buff_def != null and not e.buff_def.is_debuff:
			for m: BuffModifierDef in e.buff_def.modifiers:
				out |= m.vs_mask
	return out

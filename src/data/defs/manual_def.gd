class_name ManualDef
extends GameDef

## 秘籍（mods/*/data/manuals，设计文档 5.5）：装在侠客身上。招式多教一个功法；心法改他的满蓝大招，或者开战时给一个常驻加成。
## 学了以后的侠客是一份新的 UnitDef（applied），功法、标签、开战 Buff 都改在那份上，原来的定义不动。

var name: String = ""
## 代表这本秘籍的一个字，标在图标和棋子上
var glyph: String = ""
var description: String = ""
var cost: int = 3
var skill: String = ""
var buff: String = ""
var ultimate_tags: Array = []
## Array of EffectDef
var ultimate_effects: Array = []

var skill_def: SkillDef = null
var buff_def: BuffDef = null
var ultimate_mask: int = 0
var ultimate_tag_names: PackedStringArray = PackedStringArray()


func finish(data: GameData, ctx: LoadContext) -> void:
	skill_def = data.skill(skill)
	buff_def = data.buff(buff)
	ultimate_mask = TagDef.mask_of(ultimate_tags, "skill", data, ctx, "ultimate.tags")
	ultimate_tag_names = TagDef.names_of(ultimate_tags, data)
	for k in ultimate_effects.size():
		ultimate_effects[k].finish(data, ctx, "ultimate.effects[%d]" % k)
	if skill == "" and buff == "" and not changes_ultimate():
		ctx.error("", "skill、buff、ultimate 至少写一个")
	# 内力只有一管，侠客人人都有满蓝大招，再教一个只会互相抢（D-034）
	if skill_def != null and skill_def.is_mp_full():
		ctx.error("skill", "功法「%s」是满蓝触发，会和侠客自己的大招抢内力；想加强大招就写 ultimate" % skill)
	if buff_def != null and buff_def.is_debuff:
		ctx.error("buff", "Buff「%s」是减益，不能挂在自己身上" % buff)


func changes_ultimate() -> bool:
	return not ultimate_tags.is_empty() or not ultimate_effects.is_empty()


## 招式：多一个功法；其余都算心法
func kind_name() -> String:
	return "招式" if skill != "" else "心法"


## d 能不能学，返回不能学的原因（空文本 = 可以学）。d 是侠客原来的定义，不是学过秘籍的那份。
func learn_problem(d: UnitDef) -> String:
	if not d.is_combo_hero:
		return "只有侠客能学秘籍"
	if skill_def != null:
		if d.skill_defs.has(skill_def):
			return "%s本来就会「%s」" % [d.name, skill_def.name]
		if skill_def.mp_cost > d.mp_max:
			return "%s的内力上限不够放「%s」" % [d.name, skill_def.name]
	return _ultimate_problem(d) if changes_ultimate() else ""


func _ultimate_problem(d: UnitDef) -> String:
	var ultimates: Array = d.skill_defs.filter(func(s: SkillDef) -> bool: return s.is_mp_full())
	if ultimates.is_empty():
		return "%s没有满蓝大招" % d.name
	for s: SkillDef in ultimates:
		for e: EffectDef in ultimate_effects:
			if not s.accepts(e):
				return "%s的「%s」%s，学不了" % [d.name, s.name,
					"打的是敌人" if s.target.side() == TargetDef.SIDE_ENEMY else "不是打敌人的"]
	if skill == "" and buff == "" and ultimates.all(_adds_nothing):
		return "%s的「%s」本来就有这个效果" % [d.name, ultimates[0].name]
	return ""


## 这一招本来就带这些标签、这些状态。伤害、击退这类效果再来一份仍然有用，不算重复
func _adds_nothing(s: SkillDef) -> bool:
	return (s.tag_mask & ultimate_mask) == ultimate_mask and ultimate_effects.all(func(e: EffectDef) -> bool:
		return e.code == EffectDef.Type.APPLY_BUFF and s.applies(e.buff_def))


## 学了这本秘籍以后的 d
func applied(d: UnitDef) -> UnitDef:
	var out: UnitDef = d.copy()
	out.origin = d.root()
	out.manual_def = self
	if changes_ultimate():
		out.skill_defs = out.skill_defs.map(func(s: SkillDef) -> SkillDef:
			return s.extended(self) if s.is_mp_full() else s)
	if skill_def != null:
		out.skill_defs.append(skill_def)
	if buff_def != null:
		out.start_buffs.append(buff_def)
	return out

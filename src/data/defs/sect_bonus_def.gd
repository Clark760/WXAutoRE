class_name SectBonusDef
extends RefCounted

## 门派的一档联动：上阵 heroes 个本门侠客时，本门全员得到一个 Buff 或学会一个功法。

var heroes: int = 2
var description: String = ""
var buff: String = ""
var skill: String = ""

var buff_def: BuffDef = null
var skill_def: SkillDef = null


func finish_bonus(data: GameData, ctx: LoadContext, path: String) -> void:
	buff_def = data.buff(buff)
	skill_def = data.skill(skill)
	if buff == "" and skill == "":
		ctx.error(path, "buff 和 skill 至少写一个")
	if buff_def != null and buff_def.is_debuff:
		ctx.error(path + ".buff", "Buff「%s」是减益，不能当联动加成" % buff)
	# 弟子也会学到，而连携只在侠客之间发生（设计文档 7.7）
	if skill_def != null and skill_def.is_combo():
		ctx.error(path + ".skill", "功法「%s」是连携（ally_cast），不能教给本门全员" % skill)

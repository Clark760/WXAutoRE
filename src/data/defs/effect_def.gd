class_name EffectDef
extends RefCounted

## 功法的一个效果，对每个选中的目标执行（设计文档 7.8）。各类型的参数见 SkillRegistry。
## 数值类效果的强度 = base + 施法者属性（scale）× ratio。

enum Type { DAMAGE, HEAL, SHIELD, APPLY_BUFF, REMOVE_BUFF, MP_CHANGE, KNOCKBACK, DASH_TO_TARGET }

var code: int = Type.DAMAGE
var type_name: String = ""

var damage_type: String = "external"
var base: float = 0.0
## "atk" / "iat"；damage 不写时跟着伤害类型走
var scale_stat: String = ""
var ratio: float = 0.0
var min_missing_ratio: float = 0.1
var duration: float = 5.0
var buff: String = ""
var stacks: int = 1
var buff_tag: String = ""
var buff_kind: String = ""
var count: int = 99
var amount: float = 0.0
var distance: int = 1

var buff_def: BuffDef = null
var buff_mask: int = 0
var is_internal: bool = false
var scale_internal: bool = false


## 这个效果只能作用在敌人还是友军身上
func side() -> int:
	match code:
		Type.HEAL, Type.SHIELD:
			return TargetDef.SIDE_ALLY
		Type.APPLY_BUFF:
			if buff_def == null:
				return TargetDef.SIDE_ANY
			return TargetDef.SIDE_ENEMY if buff_def.is_debuff else TargetDef.SIDE_ALLY
		Type.REMOVE_BUFF:
			return TargetDef.SIDE_ENEMY if buff_kind == "buff" else TargetDef.SIDE_ALLY
		Type.MP_CHANGE:
			return TargetDef.SIDE_ALLY if amount > 0.0 else TargetDef.SIDE_ENEMY
	return TargetDef.SIDE_ENEMY


func finish(data: GameData, ctx: LoadContext, path: String) -> void:
	is_internal = damage_type == "internal"
	if scale_stat == "":
		scale_stat = "iat" if is_internal or code != Type.DAMAGE else "atk"
	scale_internal = scale_stat == "iat"
	match code:
		Type.DAMAGE, Type.HEAL, Type.SHIELD:
			if base <= 0.0 and ratio <= 0.0:
				ctx.error(path, "base 和 ratio 至少写一个大于 0 的")
		Type.APPLY_BUFF:
			buff_def = data.buff(buff)
		Type.REMOVE_BUFF:
			if buff_tag != "":
				buff_mask = TagDef.mask_of([buff_tag], "status", data, ctx, path + ".buff_tag")
		Type.MP_CHANGE:
			if amount == 0.0:
				ctx.error(path + ".amount", "不能是 0")

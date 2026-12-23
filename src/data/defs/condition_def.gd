class_name ConditionDef
extends RefCounted

## 功法的额外条件：只看施法者自身和周围局势（设计文档 7.4）。各类型的参数见 SkillRegistry。

enum Type { SELF_HP_BELOW, SELF_HP_ABOVE, ENEMIES_NEAR, ALLIES_NEAR, SELF_HAS_BUFF, SELF_NO_BUFF }

var code: int = Type.SELF_HP_BELOW
var type_name: String = ""

var ratio: float = 0.5
var radius: int = 1
var count: int = 1
var buff: String = ""

var buff_def: BuffDef = null

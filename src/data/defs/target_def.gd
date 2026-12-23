class_name TargetDef
extends RefCounted

## 功法的目标选择器和过滤参数：对谁放（设计文档 7.3）。各类型能写哪些参数见 SkillRegistry。

enum Type {
	SELF, ATTACK_TARGET, EVENT_TARGET, NEAREST_ENEMY, FARTHEST_ENEMY, CLOSEST_TO_GATE_ENEMY,
	LOWEST_HP_ALLY, ENEMIES_AROUND_TARGET, DENSEST_ENEMIES, ALLIES_AROUND_SELF,
}

const SIDE_ANY: int = 0
const SIDE_ENEMY: int = 1
const SIDE_ALLY: int = 2

var code: int = Type.SELF
var type_name: String = ""

## -1 = 用施法者自己的射程
var cast_range: int = -1
var radius: int = 0
var min_count: int = 1
var max_hp_ratio: float = 1.0
var with_buff_tag: String = ""
var without_buff_tag: String = ""

var with_mask: int = 0
var without_mask: int = 0


## 这个选择器选出来的是敌人还是友军
func side() -> int:
	match code:
		Type.EVENT_TARGET:
			return SIDE_ANY
		Type.SELF, Type.LOWEST_HP_ALLY, Type.ALLIES_AROUND_SELF:
			return SIDE_ALLY
	return SIDE_ENEMY

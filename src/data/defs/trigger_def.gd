class_name TriggerDef
extends RefCounted

## 功法的触发器：什么时候检查要不要放（设计文档 7.2）。各类型的参数见 SkillRegistry。

enum Type { MP_FULL, COMBAT_START, ATTACK_HIT, HP_BELOW, ALLY_DIED, PERIODIC, ALLY_CAST }

var code: int = Type.MP_FULL
var type_name: String = ""

var chance: float = 1.0
var ratio: float = 0.5
var radius: int = 0
var interval: float = 1.0
var skill_tags: Array = []

## skill_tags 合成的位掩码
var tag_mask: int = 0


## 有没有"事件里的那个目标"（event_target 选择器要用）
func has_event_target() -> bool:
	return code == Type.ATTACK_HIT or code == Type.HP_BELOW or code == Type.ALLY_DIED or code == Type.ALLY_CAST

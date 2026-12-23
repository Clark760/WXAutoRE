class_name BuffDef
extends GameDef

## 状态（mods/*/data/buffs）：属性修正、持续伤害 / 治疗、控制、状态标签都通过它实现（设计文档 7.8）。

const CONTROL_STUN: int = 1
const CONTROL_ROOT: int = 2
const CONTROL_SILENCE: int = 4
const CONTROL_TAUNT: int = 8
## 不是 Buff 的控制，只用于单位的免疫列表
const CONTROL_KNOCKBACK: int = 16

const CONTROL_NAMES: PackedStringArray = ["stun", "root", "silence", "taunt"]
const IMMUNE_NAMES: PackedStringArray = ["stun", "root", "silence", "taunt", "knockback"]

var name: String = ""
var description: String = ""
var kind: String = "debuff"
var tags: Array = []
var duration: float = 1.0
var max_stacks: int = 1
var control: Array = []
var modifiers: Array = []

var tick_interval: float = 0.0
var tick_effect: String = "damage"
var tick_type: String = "internal"
var tick_base: float = 0.0
var tick_scale: String = "iat"
var tick_ratio: float = 0.0

## 显示在单位头上的字；空 = 不显示
var glyph: String = ""
var color: Color = Color.WHITE

var is_debuff: bool = true
var tag_mask: int = 0
var control_mask: int = 0
## 只有控制、没有别的作用：目标免疫或已被同类控制时，上它没有意义
var pure_control: bool = false


func finish(data: GameData, ctx: LoadContext) -> void:
	is_debuff = kind == "debuff"
	tag_mask = TagDef.mask_of(tags, "status", data, ctx, "tags")
	control_mask = control_bits(control)
	for k in modifiers.size():
		modifiers[k].finish(data, ctx, "modifiers[%d]" % k)
	pure_control = control_mask != 0 and modifiers.is_empty() and tick_interval <= 0.0
	if control_mask == 0 and modifiers.is_empty() and tick_interval <= 0.0 and tags.is_empty():
		ctx.error("", "这个 Buff 什么都不做：control、modifiers、tick、tags 至少写一个")
	if control_mask != 0 and duration < 0.0:
		ctx.error("duration", "带控制的 Buff 不能一直持续到战斗结束")
	if duration >= 0.0 and duration < 0.1:
		ctx.error("duration", "要么写 -1（持续到战斗结束），要么 ≥ 0.1 秒")


static func control_bits(names: Array) -> int:
	var out: int = 0
	for n in names:
		out |= 1 << maxi(0, IMMUNE_NAMES.find(n))
	return out

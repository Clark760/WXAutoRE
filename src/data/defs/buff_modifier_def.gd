class_name BuffModifierDef
extends RefCounted

## Buff 的一条属性修正。最终值 = (基础值 + add 之和) × (1 + mult 之和)，叠层时按层数翻倍。

enum Stat {
	ATK, IAT, DEF, IDR, CRIT, RANGE,
	ATTACK_SPEED, MOVE_SPEED, DAMAGE_DEALT, DAMAGE_TAKEN, HEAL_TAKEN, MP_GAIN,
}

## 数据里写的名字，顺序和 Stat 一致
const STAT_NAMES: PackedStringArray = [
	"atk", "iat", "def", "idr", "crit", "range",
	"attack_speed", "move_speed", "damage_dealt", "damage_taken", "heal_taken", "mp_gain",
]
const STAT_COUNT: int = 12

var stat_name: String = ""
var add: float = 0.0
var mult: float = 0.0
## 只对身上带这个状态的目标生效（只有 damage_dealt 能写）
var vs_buff_tag: String = ""

var stat: int = 0
var vs_mask: int = 0


func finish(data: GameData, ctx: LoadContext, path: String) -> void:
	stat = maxi(0, STAT_NAMES.find(stat_name))
	if add == 0.0 and mult == 0.0:
		ctx.error(path, "add 和 mult 至少写一个")
	if (stat == Stat.CRIT or stat == Stat.RANGE) and mult != 0.0:
		ctx.error(path + ".mult", "%s 只能用 add 修正" % stat_name)
	if stat >= Stat.ATTACK_SPEED and add != 0.0:
		ctx.error(path + ".add", "%s 是倍率，只能用 mult 修正" % stat_name)
	if vs_buff_tag != "":
		if stat != Stat.DAMAGE_DEALT:
			ctx.error(path + ".vs_buff_tag", "只有 damage_dealt 能写 vs_buff_tag")
		vs_mask = TagDef.mask_of([vs_buff_tag], "status", data, ctx, path + ".vs_buff_tag")

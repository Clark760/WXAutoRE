class_name FormulasDef
extends GameDef

## 公式常数（mods/*/data/formulas.json，单个对象，各 Mod 按字段合并）。设计文档 6.6：
## 伤害 = 攻击 × 倍率 × damage_base / (damage_base + 对应防御) × 随机(damage_random_min～damage_random_max)
## 暴击 = 伤害 × crit_multiplier

var damage_base: float = 100.0
var damage_random_min: float = 0.95
var damage_random_max: float = 1.05
var crit_multiplier: float = 1.5
## 内力获取：普攻命中、挨打（持续伤害不算）
var mp_per_attack: float = 10.0
var mp_per_hit: float = 5.0
## 增益类功法：施法者周围这么多格以内没有敌人就不放（设计文档 7.6 第 7 条）
var support_enemy_radius: int = 6


func finish(_data: GameData, ctx: LoadContext) -> void:
	if damage_random_min > damage_random_max:
		ctx.error("damage_random_min", "不能大于 damage_random_max（%s > %s）" % [damage_random_min, damage_random_max])

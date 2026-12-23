class_name EconomyDef
extends GameDef

## 局内经济（mods/*/data/economy.json，单个对象，各 Mod 按字段合并）。设计文档 4.3、4.4、4.6。

const MAX_STAR: int = 5

var start_silver: int = 10
var income_base: int = 10
var income_per_stage: int = 1
var interest_step: int = 10
var interest_max: int = 3
var shop_slots: int = 3
## 商店一次刷出几本秘籍，价钱写在秘籍自己的 cost 里
var manual_slots: int = 1
var refresh_cost: int = 2
var hero_cost: PackedFloat64Array = PackedFloat64Array([1, 2, 3, 4, 5])
var reward_choices: int = 3
var xp_cost: int = 4
var xp_amount: int = 4
var xp_per_stage: int = 2
var squad_size: int = 5
var squad_refund: int = 1
## Array of LevelDef，下标 0 是 1 级
var levels: Array = []


func finish(_data: GameData, ctx: LoadContext) -> void:
	for k in levels.size():
		var lv: LevelDef = levels[k]
		if k == 0 and lv.xp != 0:
			ctx.error("levels[0].xp", "第 1 级是开局的等级，累计经验要写 0")
		elif k > 0 and lv.xp <= levels[k - 1].xp:
			ctx.error("levels[%d].xp" % k, "累计经验要一级比一级多（%d ≤ %d）" % [lv.xp, levels[k - 1].xp])
		var sum: float = 0.0
		for p in lv.star_odds:
			sum += p
		if sum <= 0.0:
			ctx.error("levels[%d].star_odds" % k, "概率不能全是 0")


func max_unit_cap() -> int:
	var out: int = 0
	for lv: LevelDef in levels:
		out = maxi(out, lv.unit_cap)
	return out


func cost_of(d: UnitDef) -> int:
	return int(hero_cost[clampi(d.star, 1, MAX_STAR) - 1])


## 打完第 n 关（从 1 数）的收入，不含利息
func income(n: int) -> int:
	return income_base + income_per_stage * n


func interest(silver: int) -> int:
	return mini(silver / interest_step, interest_max)

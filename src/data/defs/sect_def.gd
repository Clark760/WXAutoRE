class_name SectDef
extends GameDef

## 门派（mods/*/data/sects，设计文档 5.2）：单位用 sect 字段加入门派，联动按上阵的本门侠客数算。

var name: String = ""
var glyph: String = ""
var color: Color = Color.WHITE
var description: String = ""
## Array of SectBonusDef，finish 之后按人数从少到多排好
var bonuses: Array = []


func finish(data: GameData, ctx: LoadContext) -> void:
	for k in bonuses.size():
		(bonuses[k] as SectBonusDef).finish_bonus(data, ctx, "bonuses[%d]" % k)
	bonuses.sort_custom(func(a: SectBonusDef, b: SectBonusDef) -> bool: return a.heroes < b.heroes)

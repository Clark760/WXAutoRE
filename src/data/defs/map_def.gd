class_name MapDef
extends GameDef

## 字符画地图（mods/*/data/maps），加载时就解析成 BattleMap 并做设计文档 6.1 的检查。

var name: String = ""
var rows: PackedStringArray = PackedStringArray()
## 解析结果；字符画有错时为空
var battle_map: BattleMap = null


func finish(_data: GameData, ctx: LoadContext) -> void:
	var result := MapParser.parse(rows)
	for e in result.errors:
		ctx.error("rows", e)
	battle_map = result.map

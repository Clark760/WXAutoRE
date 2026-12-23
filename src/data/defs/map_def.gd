class_name MapDef
extends GameDef

## 字符画地图（mods/*/data/maps），加载时就解析成 BattleMap 并做设计文档 6.1 的检查。

var name: String = ""
var rows: PackedStringArray = PackedStringArray()
## 每一路的名字，可以不写
var lanes: Array = []
## 解析结果；字符画有错时为空
var battle_map: BattleMap = null


func finish(_data: GameData, ctx: LoadContext) -> void:
	var result := MapParser.parse(rows)
	for e in result.errors:
		ctx.error("rows", e)
	battle_map = result.map
	if battle_map == null:
		return
	var count: int = battle_map.gate_areas.size()
	if lanes.is_empty():
		battle_map.lane_names = _default_lanes(count)
	elif lanes.size() != count:
		ctx.error("lanes", "写了 %d 路的名字，但地图有 %d 片连着的城门" % [lanes.size(), count])
	else:
		battle_map.lane_names = PackedStringArray(lanes)


static func _default_lanes(count: int) -> PackedStringArray:
	match count:
		1:
			return PackedStringArray(["正路"])
		2:
			return PackedStringArray(["左路", "右路"])
		3:
			return PackedStringArray(["左路", "中路", "右路"])
	var out := PackedStringArray()
	for k in count:
		out.append("第 %d 路" % (k + 1))
	return out

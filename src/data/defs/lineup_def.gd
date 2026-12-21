class_name LineupDef
extends GameDef

## 我方阵容（mods/*/data/lineups）：压测场景用；M3 起关卡的参考解也用它。

var name: String = ""
## Array of UnitGroupDef
var units: Array = []
## 怎么摆：目前只有 auto（近战在前、远程在后，从中间往两边排）
var placement: String = "auto"


func finish(data: GameData, ctx: LoadContext) -> void:
	for k in units.size():
		var g: UnitGroupDef = units[k]
		g.unit_def = data.unit(g.unit)
		if g.unit_def != null and not g.unit_def.is_ally_side():
			ctx.error("units[%d].unit" % k, "「%s」的种类是 %s，阵容里只能放我方单位（hero / disciple）" % [
				g.unit, g.unit_def.kind])


func unit_count() -> int:
	return UnitGroupDef.total(units)

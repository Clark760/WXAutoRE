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
		if g.unit_def != null and g.unit_def.is_combo_hero:
			# 侠客全局唯一（D-011）
			if g.count > 1:
				ctx.error("units[%d].count" % k, "侠客「%s」全局唯一，数量只能是 1" % g.unit)
			for j in k:
				if units[j].unit == g.unit:
					ctx.error("units[%d].unit" % k, "侠客「%s」全局唯一，不能写两次" % g.unit)
					break


func unit_count() -> int:
	return UnitGroupDef.total(units)

class_name StageDef
extends GameDef

## 关卡（mods/*/data/stages）：用哪张地图、开局有哪些敌人（设计文档 4.5、8.4）。

var name: String = ""
var map: String = ""
## Array of UnitGroupDef
var enemies: Array = []
var map_def: MapDef = null


func finish(data: GameData, ctx: LoadContext) -> void:
	map_def = data.map_def(map)
	for k in enemies.size():
		var g: UnitGroupDef = enemies[k]
		g.unit_def = data.unit(g.unit)
		if g.unit_def != null and not g.unit_def.is_enemy_side():
			ctx.error("enemies[%d].unit" % k, "「%s」的种类是 %s，关卡里只能放敌方单位（enemy / elite / boss）" % [
				g.unit, g.unit_def.kind])
	if map_def == null or map_def.battle_map == null:
		return
	var m: BattleMap = map_def.battle_map
	UnitGroupDef.check_areas(enemies, m.spawn_areas, m.spawn_cells.size(), "enemies", "出生区", ctx)


func enemy_count() -> int:
	return UnitGroupDef.total(enemies)

class_name StageDef
extends GameDef

## 关卡（mods/*/data/stages）：用哪张地图、开局有哪些敌人（设计文档 4.5、8.4）。

var name: String = ""
var map: String = ""
## Array of UnitGroupDef
var enemies: Array = []
var description: String = ""
## 打赢以后侠客三选一的星级范围，最低星级 0 = 没有
var reward_min_star: int = 0
var reward_max_star: int = 5
## 打赢以后秘籍几选一（选几本看 economy 的 reward_choices）
var manual_reward: bool = false
var reference_solution: String = ""

var map_def: MapDef = null
## 参考解（设计文档 4.5、10.1 的 B5），可以没有
var reference_def: LineupDef = null


func finish(data: GameData, ctx: LoadContext) -> void:
	map_def = data.map_def(map)
	reference_def = data.lineup(reference_solution)
	if reward_min_star > reward_max_star:
		ctx.error("reward.min_star", "不能大于 max_star（%d > %d）" % [reward_min_star, reward_max_star])
	for k in enemies.size():
		var g: UnitGroupDef = enemies[k]
		g.unit_def = data.unit(g.unit)
		if g.unit_def != null and not g.unit_def.is_enemy_side():
			ctx.error("enemies[%d].unit" % k, "「%s」的种类是 %s，关卡里只能放敌方单位（enemy / elite / boss）" % [
				g.unit, g.unit_def.kind])
		if g.manual != "":
			ctx.error("enemies[%d].manual" % k, "只有阵容里的侠客能学秘籍")
	if map_def == null or map_def.battle_map == null:
		return
	var m: BattleMap = map_def.battle_map
	UnitGroupDef.check_areas(enemies, m.spawn_areas, m.spawn_cells.size(), "enemies", "出生区", ctx)
	if reference_def != null:
		UnitGroupDef.check_areas(reference_def.units, m.deploy_areas, m.deploy_cells.size(), "reference_solution", "部署区",
				ctx, "阵容「%s」放不下：" % reference_solution, false)


func enemy_count() -> int:
	return UnitGroupDef.total(enemies)

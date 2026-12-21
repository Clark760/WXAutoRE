class_name ScenarioDef
extends GameDef

## 调试场景（mods/*/data/scenarios）：一个关卡 + 一套我方阵容 + 随机种子，压测和演示用。

var name: String = ""
var description: String = ""
var stage: String = ""
var lineup: String = ""
## JSON 里叫 seed（seed 是 GDScript 的全局函数名，属性换个名字）
var rng_seed: int = 1
var stage_def: StageDef = null
var lineup_def: LineupDef = null


func finish(data: GameData, ctx: LoadContext) -> void:
	stage_def = data.stage(stage)
	lineup_def = data.lineup(lineup)
	if stage_def == null or lineup_def == null or stage_def.map_def == null:
		return
	var m: BattleMap = stage_def.map_def.battle_map
	if m == null:
		return
	# 阵容要放得进关卡地图的部署区
	UnitGroupDef.check_areas(lineup_def.units, m.deploy_areas, m.deploy_cells.size(), "lineup", "部署区", ctx,
			"阵容「%s」放不进关卡「%s」：" % [lineup, stage], false)

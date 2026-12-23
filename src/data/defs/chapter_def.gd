class_name ChapterDef
extends GameDef

## 章节（mods/*/data/chapters）：一局按顺序打哪几关（设计文档 4.1、4.5）。

var name: String = ""
var description: String = ""
var stages: Array = []
## Array of StageDef
var stage_defs: Array = []


func finish(data: GameData, ctx: LoadContext) -> void:
	var cap: int = data.economy().max_unit_cap()
	for k in stages.size():
		var s: StageDef = data.stage(stages[k])
		if s == null:
			continue
		stage_defs.append(s)
		if s.map_def == null or s.map_def.battle_map == null:
			continue
		# 玩家可能把上阵上限用满（设计文档 6.1）
		var cells: int = s.map_def.battle_map.deploy_cells.size()
		if cells < cap:
			ctx.error("stages[%d]" % k, "关卡「%s」的部署区只有 %d 格，放不下上阵上限 %d 人" % [s.id, cells, cap])

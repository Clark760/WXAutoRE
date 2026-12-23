class_name ScenarioBuilder
extends RefCounted

## 调试场景（关卡 + 阵容 + 种子）：按名称查找、搭成一场战斗。压测和演示用。


## 按 id 或名称（如 "B2"，不分大小写）找调试场景
static func find(data: GameData, key: String) -> ScenarioDef:
	var s: ScenarioDef = data.scenario(key)
	if s != null:
		return s
	for sc in data.scenarios_sorted():
		if (sc.name as String).to_lower() == key.to_lower():
			return sc
	return null


static func build(data: GameData, scenario: ScenarioDef, seed_override: int = -1) -> BattleSim:
	return BattleSetup.build_lineup(data, scenario.stage_def, scenario.lineup_def,
			scenario.rng_seed if seed_override < 0 else seed_override)

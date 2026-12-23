class_name BattleSetup
extends RefCounted

## 搭一场战斗：地图 + 双方每个单位站哪格 + 种子，顺带给我方加上门派联动和秘籍的常驻加成。
## 正式的局、参考解、压测和演示都从这里搭，所以规则完全一样；同样的输入，战斗过程完全一样。


## allies、enemies：一组 [UnitDef, 格子]；我方可以多带一项：是不是驻守，不带就是迎击
static func build(data: GameData, map: BattleMap, allies: Array, enemies: Array, seed_value: int) -> BattleSim:
	var sim := BattleSim.new()
	sim.setup(map, allies.size() + enemies.size(), seed_value, data.formulas())
	var heroes: Dictionary = SectLinks.count(allies.map(func(p: Array) -> UnitDef: return p[0]))
	for p in allies:
		var d: UnitDef = p[0]
		var bonuses: Array = SectLinks.active(d.sect_def, heroes[d.sect_def]) if heroes.has(d.sect_def) else []
		var extra: Array = []
		for b: SectBonusDef in bonuses:
			if b.skill_def != null and not d.skill_defs.has(b.skill_def):
				extra.append(b.skill_def)
		var i: int = sim.add_unit(d, BattleState.TEAM_ALLY, p[1], extra)
		if p.size() > 2 and p[2]:
			sim.st.mode[i] = BattleState.MODE_GUARD
		for b: SectBonusDef in bonuses:
			if b.buff_def != null:
				sim.buffs.apply(i, b.buff_def, i, 1, 0.0)
		for b: BuffDef in d.start_buffs:
			sim.buffs.apply(i, b, i, 1, 0.0)
	for p in enemies:
		sim.add_unit(p[0], BattleState.TEAM_ENEMY, p[1])
	return sim


## 按关卡和一套阵容自动摆好（参考解、压测、演示）
static func build_lineup(data: GameData, stage: StageDef, lineup: LineupDef, seed_value: int) -> BattleSim:
	var map: BattleMap = stage.map_def.battle_map
	return build(data, map, UnitLayout.allies(map, lineup.units), UnitLayout.enemies(map, stage.enemies, seed_value), seed_value)

class_name SkillTestCase
extends TestCase

## 功法测试的公共部分：开阔地、站桩单位、直接用 JSON 写法定义功法和 Buff。
## 伤害随机浮动固定为 1、单位防御和暴击为 0，所以伤害 = 功法威力，可以直接算出来。

const ALLY: int = BattleState.TEAM_ALLY
const ENEMY: int = BattleState.TEAM_ENEMY
const S := BattleSkills.Stat
## 站桩单位的气血
const HP: float = 10000.0

var data: GameData = ModLoader.default_data()


## 15×12 开阔地：上面两行出生区，下面一行部署区，最下面中间 3 格城门（第 6～8 列）。
func open_rows() -> PackedStringArray:
	var rows := PackedStringArray()
	for k in 2:
		rows.append("E".repeat(15))
	for k in 8:
		rows.append(".".repeat(15))
	rows.append("A".repeat(15))
	rows.append("######GGG######")
	return rows


func new_sim(rows: PackedStringArray = open_rows()) -> BattleSim:
	var parsed := MapParser.parse(rows)
	check(parsed.ok(), "测试地图应当合法：%s" % "；".join(parsed.errors))
	var sim := BattleSim.new()
	sim.setup(parsed.map, 32, 1, data.formulas())
	sim.damage_random_min = 1.0
	sim.damage_random_max = 1.0
	sim.end_on_breach = false
	return sim


func at(sim: BattleSim, col: int, row: int) -> int:
	return row * sim.map.width + col


## 用数据文件里的写法定义一个功法，过一遍和加载时一样的检查
func skill(raw: Dictionary) -> SkillDef:
	var full: Dictionary = {"id": "skill_test", "name": "测试功法"}
	full.merge(raw, true)
	return _parse("skills", full) as SkillDef


func buff(raw: Dictionary) -> BuffDef:
	var full: Dictionary = {"id": "buff_test", "name": "测试状态", "kind": "debuff", "duration": 5}
	full.merge(raw, true)
	return _parse("buffs", full) as BuffDef


func _parse(type_id: String, raw: Dictionary) -> GameDef:
	var schema: DefSchema = DataRegistry.get_type(type_id)
	var ctx := LoadContext.new().at("test", "测试", 0, raw["id"])
	var obj: GameDef = SchemaParser.parse(schema, raw, ctx) as GameDef
	SchemaParser.check_refs(schema, obj, data, ctx)
	obj.finish(data, ctx)
	check(ctx.report.is_empty(), "测试数据应当合法：%s" % "；".join(ctx.report.lines()))
	return obj


## 把功法里某个 apply_buff 换成测试里现做的 Buff
func with_buff(s: SkillDef, b: BuffDef) -> SkillDef:
	for e: EffectDef in s.effects:
		if e.code == EffectDef.Type.APPLY_BUFF:
			e.buff_def = b
	return s


## 站桩单位：不会自己攻击和移动，除非测试把冷却改掉
func add(sim: BattleSim, team: int, col: int, row: int, skills: Array = [], overrides: Dictionary = {}) -> int:
	var d := UnitDef.new()
	d.id = "test_unit"
	d.name = "测试单位"
	d.kind = "hero" if team == ALLY else "enemy"
	d.is_combo_hero = team == ALLY
	d.hp = HP
	d.mp_max = 100.0
	d.atk = 100.0
	d.iat = 50.0
	d.crit = 0.0
	d.attack_range = 4
	d.alert_radius = 0
	d.skill_defs = skills
	for prop in overrides:
		d.set(prop, overrides[prop])
	var i: int = sim.add_unit(d, team, at(sim, col, row))
	freeze(sim, i)
	return i


func freeze(sim: BattleSim, i: int) -> void:
	sim.st.attack_cd[i] = 100000.0
	sim.st.move_cd[i] = 100000.0


func fill_mp(sim: BattleSim, i: int) -> void:
	sim.st.mp[i] = sim.st.mp_max[i]


func run(sim: BattleSim, ticks: int) -> void:
	for k in ticks:
		sim.tick()


func lost(sim: BattleSim, i: int) -> float:
	return sim.st.hp_max[i] - sim.st.hp[i]


## 单位 i 的第 nth 个功法的某项计数
func stat(sim: BattleSim, i: int, which: int, nth: int = 0) -> int:
	return sim.skills.stats[(sim.st.first_skill[i] + nth) * BattleSkills.STAT_COUNT + which]


func has_buff(sim: BattleSim, i: int, id: String) -> bool:
	return sim.buffs.find(i, data.buff(id)) >= 0


func check_near(actual: float, expected: float, message: String, tolerance: float = 0.1) -> void:
	if absf(actual - expected) > tolerance:
		failures.append("%s：%s（实际 %s，期望 %s）" % [current, message, str(actual), str(expected)])

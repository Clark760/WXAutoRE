extends TestCase

## 功法和 Buff 的数据校验（设计文档 7.9），以及注册表里的示例都能用。

const ROOT: String = "res://tests/fixtures/mod_roots/broken_skills"

static var _broken: GameData = null


func _lines() -> PackedStringArray:
	if _broken == null:
		_broken = ModLoader.load_game_data(PackedStringArray(["res://mods"]), PackedStringArray([ROOT]))
	return _broken.problem_lines()


## 有一条报错同时包含这些片段，而且写明了文件
func _expect(file: String, parts: Array) -> void:
	for line in _lines():
		if line.contains("broken_skills/data/%s/坏.json" % file) and parts.all(func(p): return line.contains(p)):
			return
	failures.append("%s：没有同时包含 %s 的报错；全部报错：\n      %s" % [current, parts, "\n      ".join(_lines())])


func test_target_errors() -> void:
	_expect("skills", ["（s_no_selector）target.selector", "缺少必填字段"])
	_expect("skills", ["（s_typo_selector）target.selector", "未知目标选择器 \"lowest_hp_aly\"", "是不是想写 \"lowest_hp_ally\"", "attack_target"])
	_expect("skills", ["（s_typo_key）target.selector", "缺少必填字段"])
	_expect("skills", ["（s_no_event）target.selector", "没有事件目标"])
	_expect("skills", ["（s_params）target.radius", "未知字段"])


func test_trigger_errors() -> void:
	_expect("skills", ["（s_periodic）trigger_params.interval", "超出范围", "≥ 1"])
	_expect("skills", ["（s_attack_hit）trigger_params", "必须写 chance"])
	_expect("skills", ["（s_params）trigger_params.interval", "没有任何参数可写"])
	_expect("skills", ["（s_mp_cost）mp_cost", "固定清空内力"])


func test_combo_errors() -> void:
	_expect("skills", ["（s_combo_no_radius）trigger_params.radius", "缺少必填字段"])
	_expect("skills", ["（s_combo_no_radius）cooldown", "≥ 2 秒"])
	_expect("skills", ["（s_combo_big_radius）trigger_params.radius", "超出范围", "≤ 6"])
	_expect("skills", ["（s_combo_bad_tag）trigger_params.skill_tags", "类别是 status"])
	_expect("units", ["（u_disciple_combo）skills[0]", "只能给侠客"])


func test_effect_errors() -> void:
	_expect("skills", ["（s_no_buff）effects[0].buff", "找不到Buff「buff_nope」"])
	_expect("skills", ["（s_wrong_side）effects[0]", "只能作用在友军身上"])
	_expect("skills", ["（s_no_effects）effects", "项数不对"])
	_expect("skills", ["（s_no_tag）tags[0]", "找不到标签「skill_nope」"])
	_expect("skills", ["（s_no_tag）target.with_buff_tag", "找不到标签「status_nope」"])


func test_buff_errors() -> void:
	_expect("buffs", ["（b_nothing）", "什么都不做"])
	_expect("buffs", ["（b_forever_stun）duration", "不能一直持续到战斗结束"])
	_expect("buffs", ["（b_control_typo）control[0]", "stun / root / silence / taunt"])
	_expect("buffs", ["（b_speed_add）modifiers[0].add", "只能用 mult"])
	_expect("buffs", ["（b_skill_tag）tags", "只能用 status 类的标签"])


func test_unit_errors() -> void:
	_expect("units", ["（u_no_mp）skills[0]", "stats.mp_max 是 0"])
	_expect("units", ["（u_no_skill）skills[0]", "找不到功法「skill_nope」"])
	_expect("lineups", ["（l_two_heroes）units[0].count", "全局唯一"])


func test_valid_records_are_not_reported() -> void:
	for line in _lines():
		check(not line.contains("s_combo_ok）") and not line.contains("s_mp_ok）"), "合法的功法不该报错：%s" % line)
	check(not _broken.fatal and _broken.skill("s_mp_ok") == null, "整个 Mod 被禁用，本体照常")


## 注册表里每一项的示例都拿来拼成一个完整的功法，必须一次通过全部检查
func test_registry_examples_are_valid() -> void:
	var data: GameData = ModLoader.default_data()
	var hit: Dictionary = {"op": "damage", "base": 10}
	var cure: Dictionary = {"op": "heal", "base": 10}
	for v in SkillRegistry.triggers().variants:
		var raw: Dictionary = {"target": {"selector": "self"}, "effects": [cure], "cooldown": 3}
		raw.merge(v.example, true)
		_check_skill(data, "触发器 " + v.name, raw)
	for v in SkillRegistry.selectors().variants:
		var probe := TargetDef.new()
		probe.code = v.code
		_check_skill(data, "选择器 " + v.name, {"trigger": "attack_hit", "cooldown": 1, "target": v.example,
				"effects": [cure if probe.side() == TargetDef.SIDE_ALLY else hit]})
	for v in SkillRegistry.conditions().variants:
		_check_skill(data, "条件 " + v.name, {"trigger": "mp_full", "target": {"selector": "self"}, "conditions": [v.example], "effects": [cure]})
	for v in SkillRegistry.effects().variants:
		_check_skill(data, "效果 " + v.name, {"trigger": "attack_hit", "cooldown": 1, "target": {"selector": "event_target"}, "effects": [v.example]})


func _check_skill(data: GameData, what: String, raw: Dictionary) -> void:
	raw["id"] = "skill_example"
	raw["name"] = "示例"
	var ctx := LoadContext.new().at("example", what, 0, "skill_example")
	var schema: DefSchema = DataRegistry.get_type("skills")
	var s: SkillDef = SchemaParser.parse(schema, raw, ctx) as SkillDef
	SchemaParser.check_refs(schema, s, data, ctx)
	s.finish(data, ctx)
	check(ctx.report.is_empty(), "%s 的示例有错：%s" % [what, "；".join(ctx.report.lines())])


## 本体数据用到了全部触发器、选择器、效果：既是示范，也保证压测真的跑到它们
func test_base_skills_use_every_op() -> void:
	var data: GameData = ModLoader.default_data()
	var used: Dictionary = {}
	for s: SkillDef in data.table("skills").values():
		used[s.trigger.type_name] = true
		used[s.target.type_name] = true
		for e in s.effects:
			used[e.type_name] = true
	for set_index in [0, 1, 3]:
		for name in SkillRegistry.all()[set_index].names():
			check(used.has(name), "本体功法里没有用到 %s" % name)

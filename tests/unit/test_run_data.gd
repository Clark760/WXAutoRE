extends TestCase

## 局内循环用到的数据：门派、星级、章节、经济（设计文档 4、5、8）。

const ROOTS: String = "res://tests/fixtures/mod_roots/"


func _load_with(user_root: String) -> GameData:
	return ModLoader.load_game_data(PackedStringArray(["res://mods"]), PackedStringArray([ROOTS + user_root]))


func _expect(data: GameData, parts: Array, message: String) -> void:
	for line in data.problem_lines():
		if parts.all(func(part: String) -> bool: return line.contains(part)):
			return
	failures.append("%s：%s（没有同时包含 %s 的报错；全部报错：\n      %s）" % [
		current, message, parts, "\n      ".join(data.problem_lines())])


## 本体内容和设计文档 4.5、4.6、5.3 的清单对得上
func test_base_content() -> void:
	var data: GameData = ModLoader.default_data()
	var heroes: Array = data.heroes()
	check_eq(heroes.size(), 18, "侠客数")
	var by_star := PackedInt32Array([0, 0, 0, 0, 0, 0])
	var by_sect: Dictionary = {}
	for d: UnitDef in heroes:
		by_star[d.star] += 1
		by_sect[d.sect] = int(by_sect.get(d.sect, 0)) + 1
		check_eq(d.skill_defs.size(), 2, "%s 有 2 个功法" % d.name)
		check(d.description != "", "%s 有说明" % d.name)
	check_eq(by_star, PackedInt32Array([0, 3, 4, 4, 4, 3]), "1～5 星各几个")
	check_eq(by_sect, {"sect_shaolin": 5, "sect_wudang": 5, "sect_tangmen": 5, "": 3}, "每个门派几个")
	check_eq(data.disciples().size(), 4, "弟子种类")
	var chapter: ChapterDef = data.chapter("chapter_01")
	check_eq(chapter.stage_defs.size(), 6, "一局 6 关")
	check_eq(chapter.stage_defs.map(func(s: StageDef) -> int: return s.enemy_count()), [20, 40, 70, 100, 150, 200], "每关敌人数")
	check_eq(data.economy().max_unit_cap(), 50, "最高带 50 人")


## 每个侠客至少和另外一个侠客有搭配：不然抽到他就只是一个数值
func test_every_hero_has_a_partner() -> void:
	var heroes: Array = ModLoader.default_data().heroes()
	for a: UnitDef in heroes:
		var found: bool = false
		for b: UnitDef in heroes:
			for pair in [[a, b], [b, a]]:
				if not SkillPairs.combos(pair[0], pair[1]).is_empty() or not SkillPairs.mediums(pair[0], pair[1]).is_empty():
					found = true
		check(found, "%s 和谁都没有搭配" % a.name)


func test_reference_solutions_fit_budget() -> void:
	var data: GameData = ModLoader.default_data()
	var chapter: ChapterDef = data.chapter("chapter_01")
	for k in chapter.stage_defs.size():
		var s: StageDef = chapter.stage_defs[k]
		check(s.reference_def != null, "%s 有参考解" % s.name)
		if s.reference_def == null:
			continue
		var cost: int = ReferenceBudget.cost(chapter, k, s.reference_def, data.economy())
		var budget: int = ReferenceBudget.earned(data.economy(), k)
		check(cost <= budget, "%s 的参考解要 %d 两，打到这里最多只有 %d 两" % [s.name, cost, budget])


func test_mod_adds_sect_and_chapter() -> void:
	var data: GameData = _load_with("new_run")
	check_eq(data.problem_lines().size(), 0, "没有问题：%s" % "；".join(data.problem_lines()))
	var chapter: ChapterDef = data.chapter("chapter_new")
	check(chapter != null and data.sorted("chapters").size() == 2, "多一个章节")
	if chapter == null:
		return
	var run := RunState.new(data, chapter, 1)
	check_eq(run.silver, 50, "经济按字段合并：改了的")
	check_eq(run.shop.size(), 5, "商店 5 个位置")
	check_eq(data.economy().refresh_cost, 2, "没改的字段保留本体的值")
	check_eq(run.stage().id, "stage_02", "新章节可以引用本体的关卡")
	check_eq(run.pool.heroes.size() + run.shop.size(), 19, "新侠客进了卡池")
	# 直接给一个新侠客，验证联动
	var hero: OwnedUnit = run._gain(data.unit("hero_new_bangzhu"))
	run.place(hero, run.map().deploy_cells[0])
	check_eq(run.recruit_problem(data.unit("disciple_new_gaibang")), "", "有本门侠客就能招新门派的弟子")
	var sim: BattleSim = run.build_battle()
	check(sim.buffs.find(0, data.buff("buff_sect_shaolin_tiebu")) >= 0, "新门派的联动生效")
	var m: ManualDef = data.manual("manual_new_all")
	var luohan: UnitDef = m.applied(data.unit("hero_shaolin_luohan"))
	check_eq([run.manual_pool.manuals.size() + run.manual_shop.size(), m.cost], [13, 5], "新秘籍进了池子")
	check_eq([luohan.skill_defs.size(), luohan.start_buffs.size(), luohan.skill_defs[0].effects.size()], [3, 1, 4], "三样同时生效")


func test_broken_run_data() -> void:
	var data: GameData = _load_with("broken_run")
	check(not data.fatal, "第三方 Mod 有错不致命")
	_expect(data, ["坏.json", "hero_bad_nostar", "star", "侠客必须写星级"], "侠客没写星级")
	_expect(data, ["坏.json", "disciple_bad_star", "star", "只有侠客有星级"], "弟子写了星级")
	_expect(data, ["坏.json", "disciple_bad_sect", "sect", "找不到门派「sect_nope」"], "门派写错")
	_expect(data, ["sect_bad", "bonuses[0]", "buff 和 skill 至少写一个"], "联动什么都没给")
	_expect(data, ["sect_bad", "bonuses[1].buff", "是减益"], "联动给自己人挂减益")
	_expect(data, ["sect_bad", "bonuses[2].skill", "是连携"], "联动教连携")
	_expect(data, ["chapter_bad", "stages[1]", "找不到关卡「stage_nope」"], "章节引用不存在的关卡")
	_expect(data, ["map_small", "lanes", "写了 2 路的名字，但地图有 1 片连着的城门"], "路名和城门对不上")
	_expect(data, ["stage_small", "reward.min_star", "不能大于 max_star"], "奖励星级写反")
	_expect(data, ["economy.json", "hero_cost", "正好 5 项"], "价钱要写 5 个")
	_expect(data, ["manual_empty", "至少写一个"], "秘籍什么都没给")
	_expect(data, ["manual_mp_full", "skill", "满蓝触发", "抢内力"], "秘籍教满蓝大招")
	_expect(data, ["manual_debuff", "buff", "是减益"], "秘籍给自己挂减益")
	_expect(data, ["manual_bad_effect", "ultimate.effects[0].op", "是不是想写 \"knockback\""], "心法的效果写错")
	_expect(data, ["manual_two_glyphs", "glyph", "应当是一个字"], "代表字写了两个")


func test_broken_lineup_manuals() -> void:
	var data: GameData = _load_with("broken_run")
	_expect(data, ["lineup_bad_manual", "units[0].manual", "不是打敌人的"], "清风道人学不了震山劲")
	_expect(data, ["lineup_bad_manual", "units[1].manual", "只有侠客能学"], "弟子不能学")
	_expect(data, ["lineup_bad_manual", "units[3].manual", "全局唯一"], "同一本写了两次")
	_expect(data, ["stage_small", "enemies[0].manual", "只有阵容里的侠客"], "敌人不能学")


## 经济的跨字段检查：单独改等级表
func test_economy_level_checks() -> void:
	var report := LoadContext.new().at("test", "economy.json", 0, "")
	var e := EconomyDef.new()
	for v in [[10, 3, [100, 0, 0, 0, 0]], [20, 3, [0, 0, 0, 0, 0]]]:
		var lv := LevelDef.new()
		lv.unit_cap = v[0]
		lv.xp = v[1]
		lv.star_odds = PackedFloat64Array(v[2])
		e.levels.append(lv)
	e.finish(null, report)
	var lines: PackedStringArray = report.report.lines()
	check_contains(lines, "第 1 级是开局的等级", "1 级要从 0 经验开始")
	check_contains(lines, "一级比一级多", "经验要递增")
	check_contains(lines, "概率不能全是 0", "概率全 0")


## 章节里的每一关都要放得下最高等级的人数
func test_chapter_checks_deploy_space() -> void:
	var data: GameData = ModLoader.default_data()
	var chapter := ChapterDef.new()
	chapter.stages = ["stage_tiny"]
	var tiny := StageDef.new()
	tiny.id = "stage_tiny"
	tiny.map_def = MapDef.new()
	tiny.map_def.battle_map = MapParser.parse(PackedStringArray(["EEE", "...", "AAA", ".G."])).map
	data = _with_stage(data, tiny)
	var ctx := LoadContext.new().at("test", "chapters", 0, "chapter_tiny")
	chapter.finish(data, ctx)
	check_contains(ctx.report.lines(), "部署区只有 3 格", "部署区放不下上阵上限")


func _with_stage(base: GameData, s: StageDef) -> GameData:
	var out := GameData.new()
	out.tables = base.tables.duplicate()
	out.tables["stages"] = base.tables["stages"].duplicate()
	out.tables["stages"][s.id] = s
	out.singles = base.singles
	return out

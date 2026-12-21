extends TestCase

## Mod 加载、合并、校验与报错归属（设计文档 8.2）。测试用的 Mod 在 tests/fixtures/mod_roots/ 下。

const ROOTS: String = "res://tests/fixtures/mod_roots/"
const BASE: PackedStringArray = ["res://mods"]


func _load_with(user_root: String) -> GameData:
	return ModLoader.load_game_data(BASE, PackedStringArray([ROOTS + user_root]))


func _mod(data: GameData, id: String) -> ModInfo:
	for m in data.mods:
		if m.id() == id:
			return m
	return null


## 报错里要同时出现这些片段（文件、字段路径、原因）
func _expect(data: GameData, parts: Array, message: String) -> void:
	for line in data.problem_lines():
		var all_found: bool = true
		for part in parts:
			if not line.contains(part):
				all_found = false
				break
		if all_found:
			return
	failures.append("%s：%s（没有同时包含 %s 的报错；全部报错：\n      %s）" % [
		current, message, parts, "\n      ".join(data.problem_lines())])


func test_base_data_is_clean() -> void:
	var data: GameData = ModLoader.default_data()
	check(not data.fatal, "本体数据没有错误")
	check_eq(data.problems.size(), 0, "本体数据的问题数")
	check_eq(data.table("units").size(), 10, "单位数")
	check_eq(data.table("scenarios").size(), 4, "调试场景数")
	check_eq(data.unit("disciple_shaolin_wuseng").source_file, "mods/base/data/units/弟子.json", "记录来源")


func test_override_and_add() -> void:
	var data: GameData = _load_with("override")
	check(not data.fatal, "没有致命错误")
	check_eq(data.problems.size(), 0, "没有问题：%s" % [data.problem_lines()])
	var wuseng: UnitDef = data.unit("disciple_shaolin_wuseng")
	check_eq(wuseng.hp, 2000.0, "同 id 整条覆盖")
	check_eq(wuseng.name, "少林武僧（加强）", "覆盖后的名字")
	check_eq(wuseng.source_mod, "override_test", "覆盖后的来源")
	check_eq(wuseng.overrode_mod, "base", "记下覆盖了谁")
	check(data.unit("enemy_test_raider") != null, "新增单位")
	var stage: StageDef = data.stage("stage_test_new")
	check(stage != null and stage.enemy_count() == 8, "新增关卡，可以引用本体的地图和单位")
	check_eq(data.formulas().crit_multiplier, 2.0, "公式按字段合并：改了的字段")
	check_eq(data.formulas().damage_base, 100.0, "公式按字段合并：没改的字段保留本体的值")
	check_eq(_mod(data, "override_test").manifest.version, "1.2.3", "读到 mod.json")
	check(_mod(data, "override_test").enabled, "Mod 已加载")


func test_broken_mod_is_disabled_and_reported() -> void:
	var data: GameData = _load_with("broken")
	check(not data.fatal, "第三方 Mod 有错不致命")
	var m: ModInfo = _mod(data, "broken_test")
	check(m != null and not m.enabled, "有错的 Mod 被禁用")
	check_eq(m.status, "已禁用：数据有错", "禁用原因")
	check_eq(data.unit("disciple_shaolin_wuseng").hp, 1500.0, "本体数据不受影响")
	check(data.stage("stage_bad") == null and data.unit("disciple_bad_a") == null, "被禁用 Mod 的数据不加载")
	check_eq(data.formulas().damage_random_min, 0.95, "被禁用 Mod 的公式改动也不生效")

	var units: String = "broken_test/data/units/坏.json"
	_expect(data, [units, "第 1 条（disciple_bad_a）", "stats.hpp", "是不是想写 \"hp\""], "拼错的字段给出建议")
	_expect(data, [units, "第 2 条（disciple_bad_b）", "name", "缺少必填字段"], "缺必填字段")
	_expect(data, [units, "disciple_bad_c", "glyph", "应当是一个字"], "棋子的字只能一个")
	_expect(data, [units, "disciple_bad_c", "color", "颜色格式不对"], "颜色格式")
	_expect(data, [units, "disciple_bad_c", "stats.range", "应当是整数"], "整数字段")
	_expect(data, [units, "第 4 条", "id", "不合规"], "id 格式")
	_expect(data, ["坏2.json", "id", "同一个 Mod 里 id 不能重复"], "同一个 Mod 里 id 重复")
	_expect(data, ["坏关.json", "stage_bad", "enemies[0].unit", "找不到单位「no_such_unit」"], "引用不存在")
	_expect(data, ["坏关.json", "stage_bad_area", "enemies[0].area", "只有 1 块出生区"], "区域编号越界")
	_expect(data, ["坏阵.json", "units[0].unit", "阵容里只能放我方单位"], "阵容只能放我方")
	_expect(data, ["语法错.json", "JSON 格式错误"], "JSON 语法错误")
	_expect(data, ["broken_test/data/formulas.json", "damage_random_min", "不能大于 damage_random_max"],
			"公式跨字段检查，归到改了这个字段的 Mod")
	_expect(data, ["broken_test/data/formulas.json", "crit_multipler", "是不是想写 \"crit_multiplier\""], "公式字段拼错")


func test_dependencies() -> void:
	var data: GameData = _load_with("deps")
	check(not data.fatal, "依赖问题不致命")
	var a: ModInfo = _mod(data, "needs_missing")
	var b: ModInfo = _mod(data, "needs_needs")
	check(a != null and not a.enabled, "依赖缺失的 Mod 不加载")
	check(b != null and not b.enabled, "依赖一个没加载的 Mod，也不加载")
	_expect(data, ["needs_missing/mod.json", "depends", "依赖的 Mod「not_here」没有加载"], "说明缺哪个依赖")
	_expect(data, ["needs_needs/mod.json", "依赖的 Mod「needs_missing」没有加载"], "连锁禁用的原因")
	_expect(data, ["no_manifest/mod.json", "没有 mod.json"], "没有 mod.json 的文件夹")


func test_duplicate_mod_id() -> void:
	var data: GameData = _load_with("dup")
	var first: ModInfo = null
	var second: ModInfo = null
	for m in data.mods:
		if m.root.ends_with("a_first"):
			first = m
		elif m.root.ends_with("b_second"):
			second = m
	check(first != null and first.enabled, "先加载的保留")
	check(second != null and not second.enabled, "后加载的同 id Mod 被禁用")
	_expect(data, ["b_second/mod.json", "id 重复"], "说明 id 重复")


## Mod 本身没错，但把本体地图改小了，本体关卡和场景放不下：禁用这个 Mod，本体照常。
func test_mod_that_breaks_base_is_disabled() -> void:
	var data: GameData = _load_with("breaks_base")
	check(not data.fatal, "不致命")
	var m: ModInfo = _mod(data, "tiny_map")
	check(m != null and not m.enabled, "把本体改坏的 Mod 被禁用")
	check_eq(m.status, "已禁用：它改动的数据导致本体数据出错", "禁用原因")
	_expect(data, ["mods/base/data/stages/压测.json", "stage_bench_b1", "出生区一共只有 3 格"], "说明本体哪里坏了")
	check_eq(data.map_def("map_bench_open").battle_map.spawn_cells.size(), 120, "本体地图恢复原样")


func test_broken_base_is_fatal() -> void:
	var data: GameData = ModLoader.load_game_data(PackedStringArray([ROOTS + "base_broken"]),
			PackedStringArray([ROOTS + "override"]))
	check(data.fatal, "本体有错是致命错误")
	_expect(data, ["base_broken/base/data/units/坏.json", "disciple_x", "stats", "缺少必填字段"], "列出本体的错误")
	var m: ModInfo = _mod(data, "override_test")
	check(m != null and not m.enabled and m.status == "未加载：本体数据有错", "本体有错时第三方 Mod 不加载")

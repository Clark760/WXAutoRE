class_name DataRegistry
extends RefCounted

## 注册表：所有数据类型的结构都在这里声明一次（设计文档 8.3）。
## Mod 加载按它校验，tools/gen_mod_doc.gd 按它生成 doc/mod数据格式.md，两边不会对不上。
## 类型的顺序就是检查顺序：后面的类型可以引用前面的（功法引用 Buff，单位引用门派和功法，阵容引用秘籍，章节引用关卡）。
## 功法的触发器、选择器、条件、效果登记在 SkillRegistry。

const K := FieldSpec.Kind

static var _types: Array = []
static var _manifest: DefSchema = null


static func types() -> Array:
	if _types.is_empty():
		_types = _build_types()
	return _types


static func get_type(type_id: String) -> DefSchema:
	for t in types():
		if t.type_id == type_id:
			return t
	return null


static func manifest() -> DefSchema:
	if _manifest == null:
		_manifest = DefSchema.new("mod", "Mod 信息（mod.json）", ModManifest, "每个 Mod 文件夹根目录下的 mod.json。")
		_manifest.add(_id()) \
			.add(_f("name", K.STRING, "显示名称").req()) \
			.add(_f("version", K.STRING, "版本号").or_default("0.0.0")) \
			.add(_f("load_order", K.INT, "加载顺序：越小越先加载；同 id 的数据，后加载的整条覆盖先加载的").or_default(100) \
				.between(-100000, 100000)) \
			.add(_f("depends", K.STRING_LIST, "依赖的其他 Mod 的 id；依赖没有加载时，这个 Mod 也不加载").or_default([])) \
			.add(_f("description", K.STRING, "说明").or_default("")) \
			.add(_f("author", K.STRING, "作者").or_default(""))
	return _manifest


static func _f(key: String, kind: int, description: String, prop: String = "") -> FieldSpec:
	return FieldSpec.new(key, kind, description, prop)


static func _id() -> FieldSpec:
	return _f("id", K.STRING, "唯一标识：小写字母开头，只能有小写字母、数字、下划线").req()


static func _build_types() -> Array:
	var out: Array = []

	var tags := DefSchema.new("tags", "标签", TagDef, "状态、技能类别等标签。Buff 带 status 类标签，功法带 skill 类标签，" \
			+ "状态媒介和直接连携都靠它们。门派不是标签，见 sects。")
	tags.add(_id()) \
		.add(_f("name", K.STRING, "显示名称").req()) \
		.add(_f("kind", K.ENUM, "类别：status 状态、skill 技能类别、misc 其他").or_default("misc") \
			.one_of(["status", "skill", "misc"])) \
		.add(_f("description", K.STRING, "说明").or_default(""))
	out.append(tags)

	var modifier := DefSchema.new("buff_modifier", "属性修正", BuffModifierDef, "Buff 的一条属性修正。")
	modifier.has_id = false
	modifier.add(_f("stat", K.ENUM, "改哪个属性。attack_speed 攻速、move_speed 移速、damage_dealt 造成的伤害、damage_taken 受到的伤害、" \
				+ "heal_taken 受到的治疗、mp_gain 获得的内力，这几个是倍率，只能写 mult；crit 和 range 只能写 add", "stat_name") \
			.req().one_of(BuffModifierDef.STAT_NAMES)) \
		.add(_f("add", K.FLOAT, "加上固定值").or_default(0.0).between(-100000, 100000)) \
		.add(_f("mult", K.FLOAT, "按比例加减，0.2 = +20%，-0.3 = -30%").or_default(0.0).between(-1, 20)) \
		.add(_f("vs_buff_tag", K.REF, "只对身上带这个状态标签的目标生效，只有 damage_dealt 能写").refs("tags"))

	var buffs := DefSchema.new("buffs", "Buff", BuffDef,
			"状态：属性修正、持续伤害 / 治疗、控制、状态标签。一个单位身上同一个 Buff 只有一份，再次施加就叠层并刷新时间。")
	buffs.add(_id()) \
		.add(_f("name", K.STRING, "显示名称").req()) \
		.add(_f("description", K.STRING, "说明").or_default("")) \
		.add(_f("kind", K.ENUM, "buff 增益（只能给友军）、debuff 减益（只能给敌人）").req().one_of(["buff", "debuff"])) \
		.add(_f("tags", K.REF_LIST, "状态标签（kind 是 status 的标签）").refs("tags").or_default([])) \
		.add(_f("duration", K.FLOAT, "持续时间（秒），-1 = 持续到战斗结束").req().between(-1, 600)) \
		.add(_f("max_stacks", K.INT, "最多叠几层；属性修正和持续效果按层数翻倍").or_default(1).between(1, 99)) \
		.add(_f("control", K.ENUM_LIST, "控制：stun 眩晕（什么都不能做）、root 定身（不能移动）、silence 封脉（不能放功法）、" \
			+ "taunt 嘲讽（只能打施加者）").or_default([]).one_of(BuffDef.CONTROL_NAMES)) \
		.add(_f("modifiers", K.LIST, "属性修正：最终值 = (基础值 + add 之和) × (1 + mult 之和)").or_default([]).items(modifier)) \
		.add(_f("tick", K.OBJECT, "持续伤害 / 持续治疗，不写就没有").with_fields([
			_f("interval", K.FLOAT, "间隔（秒）", "tick_interval").req().between(0.5, 60),
			_f("effect", K.ENUM, "damage 掉血、heal 回血", "tick_effect").or_default("damage").one_of(["damage", "heal"]),
			_f("type", K.ENUM, "伤害类型：external 外功、internal 内功", "tick_type").or_default("internal") \
				.one_of(["external", "internal"]),
			_f("base", K.FLOAT, "每跳的固定部分", "tick_base").or_default(0.0).between(0, 100000),
			_f("scale", K.ENUM, "按施加者的哪种攻击算", "tick_scale").or_default("iat").one_of(["atk", "iat"]),
			_f("ratio", K.FLOAT, "倍率：每跳 = base + 施加者的 scale × ratio，施加时就定下来", "tick_ratio").or_default(0.0) \
				.between(0, 100),
		])) \
		.add(_f("glyph", K.CHAR, "显示在单位头上的字，不写就不显示")) \
		.add(_f("color", K.COLOR, "头上那个字的颜色"))
	out.append(buffs)

	var skills := DefSchema.new("skills", "功法", SkillDef,
			"触发器命中 → 能行动、冷却好、内力够 → 条件全部满足 → 选出有效目标 → 施法 → 执行效果。" \
			+ "没有有效目标就不放，不扣内力、不进冷却。")
	skills.add(_id()) \
		.add(_f("name", K.STRING, "显示名称").req()) \
		.add(_f("description", K.STRING, "说明").or_default("")) \
		.add(_f("tags", K.REF_LIST, "技能标签（kind 是 skill 的标签），给连携用").refs("tags").or_default([])) \
		.add(_f("trigger", K.VARIANT, "什么时候检查要不要放").req().variants(SkillRegistry.triggers(), "trigger_params")) \
		.add(_f("target", K.VARIANT, "对谁放，必填，没有默认值").req().variants(SkillRegistry.selectors())) \
		.add(_f("conditions", K.VARIANT_LIST, "额外条件，全部满足才放").or_default([]).variants(SkillRegistry.conditions())) \
		.add(_f("effects", K.VARIANT_LIST, "效果，按顺序执行").req().between(1, 20).variants(SkillRegistry.effects())) \
		.add(_f("cooldown", K.FLOAT, "冷却（秒）").or_default(0.0).between(0, 600)) \
		.add(_f("cast_time", K.FLOAT, "施法时间（秒）：期间不动也不普攻，被眩晕或封脉会打断，内力不退").or_default(0.0).between(0, 5)) \
		.add(_f("mp_cost", K.FLOAT, "消耗内力；满蓝触发（mp_full）固定清空，不能写").or_default(0.0).between(0, 100000)) \
		.add(_f("quiet", K.BOOL, "不飘功法名、不画连线：给一直在触发的被动功法用，免得刷屏").or_default(false))
	out.append(skills)

	var bonus := DefSchema.new("sect_bonus", "门派联动", SectBonusDef, "门派的一档联动。")
	bonus.has_id = false
	bonus.add(_f("heroes", K.INT, "上阵几个本门侠客时生效（全局计数，不分路）").req().between(1, 50)) \
		.add(_f("description", K.STRING, "说明，显示在联动面板上").req()) \
		.add(_f("buff", K.REF, "开战时给本门全员（侠客和弟子）加的 Buff").refs("buffs")) \
		.add(_f("skill", K.REF, "开战时教给本门全员的功法，不能是连携（ally_cast）").refs("skills"))

	var sects := DefSchema.new("sects", "门派", SectDef,
			"门派和它的联动。单位用 sect 字段加入门派；上阵的本门侠客数达到某一档，本门全员就得到那一档的加成，各档可以同时生效。")
	sects.add(_id()) \
		.add(_f("name", K.STRING, "显示名称").req()) \
		.add(_f("glyph", K.CHAR, "代表这个门派的一个字").req()) \
		.add(_f("color", K.COLOR, "门派颜色").req()) \
		.add(_f("description", K.STRING, "说明").or_default("")) \
		.add(_f("bonuses", K.LIST, "各档联动").or_default([]).items(bonus))
	out.append(sects)

	var units := DefSchema.new("units", "单位", UnitDef, "侠客、弟子和敌人。")
	units.add(_id()) \
		.add(_f("name", K.STRING, "显示名称").req()) \
		.add(_f("kind", K.ENUM, "种类：hero 侠客、disciple 弟子、enemy 普通敌人、elite 精英、boss 首领。" \
				+ "前两种是我方，后三种是敌方；侠客、精英、首领的棋子画大一圈").req() \
			.one_of(UnitDef.ALLY_KINDS + UnitDef.ENEMY_KINDS)) \
		.add(_f("glyph", K.CHAR, "棋子上显示的一个字").req()) \
		.add(_f("color", K.COLOR, "棋子颜色").req()) \
		.add(_f("description", K.STRING, "一句话说明，显示在商店和详情里").or_default("")) \
		.add(_f("sect", K.REF, "门派；不写就是没有门派（江湖散人）").refs("sects")) \
		.add(_f("star", K.INT, "星级，侠客必填（1～5）：决定价格和在商店里出现的概率").or_default(0).between(0, 5)) \
		.add(_f("squad_cost", K.INT, "弟子招一队要多少银两；一队几个人见 economy.json 的 squad_size。" \
				+ "有门派的弟子，至少拥有一个本门侠客才能招").or_default(2).between(0, 1000)) \
		.add(_f("skills", K.REF_LIST, "功法，按顺序检查，排在前面的先放。连携（ally_cast）只能给侠客").refs("skills").or_default([])) \
		.add(_f("immune", K.ENUM_LIST, "免疫的控制").or_default([]).one_of(BuffDef.IMMUNE_NAMES)) \
		.add(_f("suicider", K.BOOL, "死士：挨打不反击，只有被挡住才交战，其余时间直冲城门").or_default(false)) \
		.add(_f("stats", K.OBJECT, "属性").req().with_fields([
			_f("hp", K.FLOAT, "气血上限").req().between(1, 1000000),
			_f("mp_max", K.FLOAT, "内力上限，满了才放满蓝功法；0 = 没有内力").or_default(0.0).between(0, 100000),
			_f("atk", K.FLOAT, "外功攻击").req().between(0, 100000),
			_f("iat", K.FLOAT, "内功攻击；普攻用 atk 和 iat 里较高的一种").or_default(0.0).between(0, 100000),
			_f("def", K.FLOAT, "外功防御，减免外功伤害", "def_ext").req().between(0, 100000),
			_f("idr", K.FLOAT, "内功防御，减免内功伤害", "def_int").req().between(0, 100000),
			_f("attack_interval", K.FLOAT, "攻击间隔（秒）").req().between(0.1, 60),
			_f("range", K.INT, "射程（格），近战为 1", "attack_range").req().between(1, 12),
			_f("move_interval", K.FLOAT, "移动间隔（秒/格）").req().between(0.05, 60),
			_f("crit", K.FLOAT, "暴击率").or_default(0.05).between(0, 1),
			_f("guard_radius", K.INT, "驻守半径（格）：我方处于驻守模式时，能离开部署格的最大距离").or_default(3) \
				.between(0, 20),
			_f("alert_radius", K.INT, "警戒半径（格）：敌方在这个范围内发现我方单位就交战").or_default(2).between(0, 20),
		]))
	out.append(units)

	var manuals := DefSchema.new("manuals", "秘籍", ManualDef,
			"装在侠客身上，每人一本。skill 教一个功法（招式），ultimate 改他的满蓝大招、buff 给常驻加成（心法）；三样至少写一样。")
	manuals.add(_id()) \
		.add(_f("name", K.STRING, "显示名称").req()) \
		.add(_f("glyph", K.CHAR, "代表这本秘籍的一个字，标在图标和棋子上").req()) \
		.add(_f("description", K.STRING, "说明，显示在商店和详情里").req()) \
		.add(_f("cost", K.INT, "在商店里卖多少银两").or_default(3).between(0, 1000)) \
		.add(_f("skill", K.REF, "教给他的功法。不能是满蓝触发（mp_full），会和他自己的大招抢内力").refs("skills")) \
		.add(_f("buff", K.REF, "开战时挂在他身上的 Buff，只能是增益").refs("buffs")) \
		.add(_f("ultimate", K.OBJECT, "改他的满蓝大招").with_fields([
			_f("tags", K.REF_LIST, "大招多带几个技能标签，队友就能接这一招", "ultimate_tags").refs("tags").or_default([]),
			_f("effects", K.VARIANT_LIST, "大招多几个效果，写法和功法的 effects 完全一样。作用的一方和大招不一致的侠客学不了",
					"ultimate_effects").or_default([]).variants(SkillRegistry.effects()),
		]))
	out.append(manuals)

	var maps := DefSchema.new("maps", "地图", MapDef, "字符画地图，加载时检查：每行等长、只用规定的字符、每个出生区格子都能走到城门。")
	maps.add(_id()) \
		.add(_f("name", K.STRING, "显示名称").req()) \
		.add(_f("rows", K.ROWS, "字符画，每行一个字符串，按奇行偏移排成六边形：" \
				+ ". 空地  # 墙  E 敌方出生区  A 我方部署区  G 城门").req()) \
		.add(_f("lanes", K.STRING_LIST, "每一路的名字，从左到右。一路对应一片连着的城门格，数量要对得上；" \
				+ "不写就叫 左路、右路 / 左路、中路、右路 / 第 n 路").or_default([]))
	out.append(maps)

	var group := DefSchema.new("unit_group", "单位组", UnitGroupDef, "一组同种单位。")
	group.has_id = false
	group.add(_f("unit", K.REF, "单位").refs("units").req()) \
		.add(_f("count", K.INT, "数量").req().between(1, 1000)) \
		.add(_f("area", K.INT, "区域编号（从左到右 0、1、2…）；-1 表示在所有区域里平均分").or_default(-1).between(-1, 99)) \
		.add(_f("manual", K.REF, "侠客学的秘籍，只有阵容里能写").refs("manuals"))

	var lineups := DefSchema.new("lineups", "阵容", LineupDef, "我方的一套阵容：关卡的参考解、压测场景用。只能放 hero / disciple。")
	lineups.add(_id()) \
		.add(_f("name", K.STRING, "显示名称").req()) \
		.add(_f("units", K.LIST, "我方单位，放在部署区（A）").req().items(group)) \
		.add(_f("placement", K.ENUM, "摆法：auto = 近战在前、远程在后，每行从中间往两边排").or_default("auto") \
			.one_of(["auto"]))
	out.append(lineups)

	var stages := DefSchema.new("stages", "关卡", StageDef, "用哪张地图、开局有哪些敌人。敌人只能是 enemy / elite / boss，出生区要放得下。")
	stages.add(_id()) \
		.add(_f("name", K.STRING, "显示名称").req()) \
		.add(_f("description", K.STRING, "说明：这一关考验什么").or_default("")) \
		.add(_f("map", K.REF, "地图").refs("maps").req()) \
		.add(_f("enemies", K.LIST, "开局的敌人，放在出生区（E）").req().items(group)) \
		.add(_f("reward", K.OBJECT, "打赢以后侠客三选一的星级范围；不写就没有").with_fields([
			_f("min_star", K.INT, "最低星级，0 = 没有奖励", "reward_min_star").or_default(0).between(0, 5),
			_f("max_star", K.INT, "最高星级", "reward_max_star").or_default(5).between(1, 5),
		])) \
		.add(_f("manual_reward", K.BOOL, "打赢以后秘籍三选一").or_default(false)) \
		.add(_f("reference_solution", K.REF, "参考解：一套能稳定通关的阵容，压测 B5 用它验收这一关").refs("lineups"))
	out.append(stages)

	var chapters := DefSchema.new("chapters", "章节", ChapterDef, "一局由哪几关组成，按顺序打。主界面上每个章节一个入口。")
	chapters.add(_id()) \
		.add(_f("name", K.STRING, "显示名称").req()) \
		.add(_f("description", K.STRING, "说明").or_default("")) \
		.add(_f("stages", K.REF_LIST, "关卡，按顺序").refs("stages").req().between(1, 50))
	out.append(chapters)

	var scenarios := DefSchema.new("scenarios", "调试场景", ScenarioDef, "一个关卡 + 一套阵容 + 随机种子，压测和演示用。")
	scenarios.dev_only = true
	scenarios.add(_id()) \
		.add(_f("name", K.STRING, "显示名称，压测命令行可以直接用它（如 B2）").req()) \
		.add(_f("description", K.STRING, "说明").or_default("")) \
		.add(_f("stage", K.REF, "关卡").refs("stages").req()) \
		.add(_f("lineup", K.REF, "我方阵容，要放得进关卡地图的部署区").refs("lineups").req()) \
		.add(_f("seed", K.INT, "随机种子；同一个种子结果完全一样", "rng_seed").or_default(1).between(0, 2147483647))
	out.append(scenarios)

	var formulas := DefSchema.new("formulas", "公式常数", FormulasDef,
			"单个对象，放在 data/formulas.json。各 Mod 按字段合并：后加载的 Mod 只改它写了的字段。")
	formulas.single = true
	formulas.add(_f("damage_base", K.FLOAT, "伤害公式里的常数：伤害 = 攻击 × damage_base / (damage_base + 防御)") \
			.or_default(100.0).between(1, 100000)) \
		.add(_f("damage_random_min", K.FLOAT, "伤害随机浮动的下限").or_default(0.95).between(0, 10)) \
		.add(_f("damage_random_max", K.FLOAT, "伤害随机浮动的上限，不能小于下限").or_default(1.05).between(0, 10)) \
		.add(_f("crit_multiplier", K.FLOAT, "暴击伤害倍率").or_default(1.5).between(1, 100)) \
		.add(_f("mp_per_attack", K.FLOAT, "普攻命中一次获得的内力").or_default(10.0).between(0, 10000)) \
		.add(_f("mp_per_hit", K.FLOAT, "挨打一次获得的内力，持续伤害不算").or_default(5.0).between(0, 10000)) \
		.add(_f("support_enemy_radius", K.INT, "增益类功法（护盾、增益 Buff、回内力）：施法者周围这么多格以内没有敌人就不放") \
			.or_default(6).between(1, 30))
	out.append(formulas)

	var level := DefSchema.new("sect_level", "门派等级", LevelDef, "门派的一级。")
	level.has_id = false
	level.add(_f("unit_cap", K.INT, "上阵上限（侠客 + 弟子）").req().between(1, 1000)) \
		.add(_f("xp", K.INT, "升到这一级需要的累计经验，第 1 级写 0").req().between(0, 100000)) \
		.add(_f("star_odds", K.NUMBER_LIST, "商店刷出 1～5 星侠客的概率（按比例算，不要求加起来是 100）").req().between(5, 5))

	var economy := DefSchema.new("economy", "局内经济", EconomyDef,
			"单个对象，放在 data/economy.json：银两、商店、弟子队、门派等级。各 Mod 按字段合并。")
	economy.single = true
	economy.add(_f("start_silver", K.INT, "开局银两").or_default(10).between(0, 100000)) \
		.add(_f("income_base", K.INT, "每通过一关的收入 = income_base + income_per_stage × 第几关").or_default(10).between(0, 100000)) \
		.add(_f("income_per_stage", K.INT, "见 income_base").or_default(1).between(0, 100000)) \
		.add(_f("interest_step", K.INT, "利息：过关时每持有这么多银两 +1").or_default(10).between(1, 100000)) \
		.add(_f("interest_max", K.INT, "利息上限").or_default(3).between(0, 100000)) \
		.add(_f("shop_slots", K.INT, "商店一次刷出几个侠客").or_default(3).between(1, 10)) \
		.add(_f("manual_slots", K.INT, "商店一次刷出几本秘籍").or_default(1).between(0, 10)) \
		.add(_f("refresh_cost", K.INT, "刷新商店的价钱；每关开始自动免费刷新一次").or_default(2).between(0, 1000)) \
		.add(_f("hero_cost", K.NUMBER_LIST, "1～5 星侠客的价钱").or_default([1, 2, 3, 4, 5]).between(5, 5)) \
		.add(_f("reward_choices", K.INT, "关卡奖励几选一").or_default(3).between(1, 10)) \
		.add(_f("xp_cost", K.INT, "买一次门派经验的价钱").or_default(4).between(0, 1000)) \
		.add(_f("xp_amount", K.INT, "买一次得多少经验").or_default(4).between(1, 1000)) \
		.add(_f("xp_per_stage", K.INT, "每通过一关自动得多少经验").or_default(2).between(0, 1000)) \
		.add(_f("squad_size", K.INT, "弟子一队几个人").or_default(5).between(1, 50)) \
		.add(_f("squad_refund", K.INT, "解散一队弟子返还的银两").or_default(1).between(0, 1000)) \
		.add(_f("levels", K.LIST, "门派等级，从 1 级开始").req().between(1, 50).items(level))
	out.append(economy)

	return out

class_name DataRegistry
extends RefCounted

## 注册表：所有数据类型的结构都在这里声明一次（设计文档 8.3）。
## Mod 加载按它校验，tools/gen_mod_doc.gd 按它生成 doc/mod数据格式.md，两边不会对不上。
## 类型的顺序就是检查顺序：后面的类型可以引用前面的（功法引用 Buff，单位引用功法，场景引用关卡和阵容）。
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

	var tags := DefSchema.new("tags", "标签", TagDef, "门派、状态、技能类别等标签。Buff 带 status 类标签，功法带 skill 类标签，" \
			+ "状态媒介和直接连携都靠它们。")
	tags.add(_id()) \
		.add(_f("name", K.STRING, "显示名称").req()) \
		.add(_f("kind", K.ENUM, "类别：sect 门派、status 状态、skill 技能类别、misc 其他").or_default("misc") \
			.one_of(["sect", "status", "skill", "misc"])) \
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
		.add(_f("mp_cost", K.FLOAT, "消耗内力；满蓝触发（mp_full）固定清空，不能写").or_default(0.0).between(0, 100000))
	out.append(skills)

	var units := DefSchema.new("units", "单位", UnitDef, "侠客、弟子和敌人。")
	units.add(_id()) \
		.add(_f("name", K.STRING, "显示名称").req()) \
		.add(_f("kind", K.ENUM, "种类：hero 侠客、disciple 弟子、enemy 普通敌人、elite 精英、boss 首领。" \
				+ "前两种是我方，后三种是敌方；侠客、精英、首领的棋子画大一圈").req() \
			.one_of(UnitDef.ALLY_KINDS + UnitDef.ENEMY_KINDS)) \
		.add(_f("glyph", K.CHAR, "棋子上显示的一个字").req()) \
		.add(_f("color", K.COLOR, "棋子颜色").req()) \
		.add(_f("tags", K.REF_LIST, "带的标签").refs("tags").or_default([])) \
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

	var maps := DefSchema.new("maps", "地图", MapDef, "字符画地图，加载时检查：每行等长、只用规定的字符、每个出生区格子都能走到城门。")
	maps.add(_id()) \
		.add(_f("name", K.STRING, "显示名称").req()) \
		.add(_f("rows", K.ROWS, "字符画，每行一个字符串，按奇行偏移排成六边形：" \
				+ ". 空地  # 墙  E 敌方出生区  A 我方部署区  G 城门").req())
	out.append(maps)

	var group := DefSchema.new("unit_group", "单位组", UnitGroupDef, "一组同种单位。")
	group.has_id = false
	group.add(_f("unit", K.REF, "单位").refs("units").req()) \
		.add(_f("count", K.INT, "数量").req().between(1, 1000)) \
		.add(_f("area", K.INT, "区域编号（从左到右 0、1、2…）；-1 表示在所有区域里平均分").or_default(-1).between(-1, 99))

	var stages := DefSchema.new("stages", "关卡", StageDef, "用哪张地图、开局有哪些敌人。敌人只能是 enemy / elite / boss，出生区要放得下。")
	stages.add(_id()) \
		.add(_f("name", K.STRING, "显示名称").req()) \
		.add(_f("map", K.REF, "地图").refs("maps").req()) \
		.add(_f("enemies", K.LIST, "开局的敌人，放在出生区（E）").req().items(group))
	out.append(stages)

	var lineups := DefSchema.new("lineups", "阵容", LineupDef, "我方的一套阵容。压测场景用；M3 起关卡的参考解也用它。只能放 hero / disciple。")
	lineups.add(_id()) \
		.add(_f("name", K.STRING, "显示名称").req()) \
		.add(_f("units", K.LIST, "我方单位，放在部署区（A）").req().items(group)) \
		.add(_f("placement", K.ENUM, "摆法：auto = 近战在前、远程在后，每行从中间往两边排").or_default("auto") \
			.one_of(["auto"]))
	out.append(lineups)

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

	return out

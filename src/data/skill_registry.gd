class_name SkillRegistry
extends RefCounted

## 功法用到的全部触发器、目标选择器、条件、效果，在这里各登记一次（设计文档 7.2～7.4、7.8、8.3）。
## 加载校验、doc/mod数据格式.md 都从这里生成；每一项的行为都有测试（tests/scenario/test_skill_ops.gd）。
## 要加新的一项：在对应的 Def 里加编号，在这里登记，在 src/battle/battle_skills.gd 里实现，再补一个行为测试。

const K := FieldSpec.Kind

static var _triggers: VariantSet = null
static var _selectors: VariantSet = null
static var _conditions: VariantSet = null
static var _effects: VariantSet = null


static func _f(key: String, kind: int, description: String, prop: String = "") -> FieldSpec:
	return FieldSpec.new(key, kind, description, prop)


static func all() -> Array:
	return [triggers(), selectors(), conditions(), effects()]


static func triggers() -> VariantSet:
	if _triggers != null:
		return _triggers
	var s := VariantSet.new("触发器", "trigger", TriggerDef,
			"什么时候检查要不要放。类型写在 `trigger`，参数写在旁边的 `trigger_params`。")
	const T := TriggerDef.Type
	s.add("mp_full", T.MP_FULL, "内力满时每帧检查。放出来才清空内力；条件不满足或没有有效目标就保持满蓝，照常普攻，下一帧再试", [],
			{"trigger": "mp_full"})
	s.add("combat_start", T.COMBAT_START, "开战第一帧检查一次，每场一次。适合开局挂永久增益", [],
			{"trigger": "combat_start"})
	s.add("attack_hit", T.ATTACK_HIT, "普攻命中后检查。必须写 `chance`（小于 1）或者 `cooldown`。事件目标是挨打的敌人", [
		_f("chance", K.FLOAT, "触发概率").or_default(1.0).between(0.01, 1),
	], {"trigger": "attack_hit", "trigger_params": {"chance": 0.3}})
	s.add("hp_below", T.HP_BELOW, "自身气血比例首次跌破阈值。每场只放一次；当时放不出来（被控制、没有目标）就等到能放为止，" \
			+ "只要气血还在阈值以下。事件目标是最后打中自己的敌人", [
		_f("ratio", K.FLOAT, "气血比例阈值").req().between(0.01, 0.99),
	], {"trigger": "hp_below", "trigger_params": {"ratio": 0.5}})
	s.add("ally_died", T.ALLY_DIED, "半径内有友军阵亡，下一帧检查。事件目标是击杀者", [
		_f("radius", K.INT, "半径（格），以自己为中心").req().between(1, 6),
	], {"trigger": "ally_died", "trigger_params": {"radius": 4}})
	s.add("periodic", T.PERIODIC, "每隔一段时间检查一次，从开战起算；当时放不出来就等下一次", [
		_f("interval", K.FLOAT, "间隔（秒）").req().between(1, 600),
	], {"trigger": "periodic", "trigger_params": {"interval": 6}})
	s.add("ally_cast", T.ALLY_CAST, "**直接连携**：半径内的友方侠客放出带指定标签的功法，下一帧检查。只有侠客能触发、能接；" \
			+ "必须写 `cooldown`（≥ 2 秒）；一次施放最多引出 2 次连携，离得近的优先；连携放出的功法不会再引出连携。" \
			+ "事件目标是队友那一招打的目标", [
		_f("skill_tags", K.REF_LIST, "监听的技能标签，对上任意一个就算").refs("tags").req().between(1, 8),
		_f("radius", K.INT, "半径（格），以自己为中心").req().between(1, 6),
	], {"trigger": "ally_cast", "trigger_params": {"skill_tags": ["skill_knockback"], "radius": 4}})
	_triggers = s
	return s


## 过滤参数：大部分选择器都能写
static func _filters() -> Array:
	return [
		_f("max_hp_ratio", K.FLOAT, "只选气血比例低于它的").or_default(1.0).between(0.01, 1),
		_f("with_buff_tag", K.REF, "只选身上有这个状态标签的（**状态媒介**靠它）").refs("tags"),
		_f("without_buff_tag", K.REF, "只选身上没有这个状态标签的").refs("tags"),
	]


static func _range() -> FieldSpec:
	return _f("range", K.INT, "范围（格）；不写就用施法者自己的射程", "cast_range").between(1, 12)


static func _radius(text: String) -> FieldSpec:
	return _f("radius", K.INT, text).req().between(1, 6)


static func _min_count() -> FieldSpec:
	return _f("min_count", K.INT, "有效目标少于这么多个就不放").or_default(1).between(1, 50)


static func selectors() -> VariantSet:
	if _selectors != null:
		return _selectors
	var s := VariantSet.new("目标选择器", "selector", TargetDef,
			"对谁放。和普攻用同一个距离函数。选中的目标还要过一遍\"有效目标\"规则：对它放这一招要真的有作用，否则不算数。")
	const T := TargetDef.Type
	s.add("self", T.SELF, "自己", _filters(), {"selector": "self"})
	s.add("attack_target", T.ATTACK_TARGET, "当前普攻目标", _filters(), {"selector": "attack_target"})
	s.add("event_target", T.EVENT_TARGET, "触发事件里的那个目标（各触发器的说明里写了是谁），要在范围内；" \
			+ "只能配 attack_hit、hp_below、ally_died、ally_cast", [_range()] + _filters(),
			{"selector": "event_target", "range": 5})
	s.add("nearest_enemy", T.NEAREST_ENEMY, "范围内最近的敌人", [_range()] + _filters(), {"selector": "nearest_enemy"})
	s.add("farthest_enemy", T.FARTHEST_ENEMY, "范围内最远的敌人", [_range()] + _filters(),
			{"selector": "farthest_enemy", "range": 4})
	s.add("closest_to_gate_enemy", T.CLOSEST_TO_GATE_ENEMY, "范围内离城门最近的敌人", [_range()] + _filters(),
			{"selector": "closest_to_gate_enemy", "range": 6, "with_buff_tag": "status_root"})
	s.add("lowest_hp_ally", T.LOWEST_HP_ALLY, "范围内气血比例最低的友军，包括自己", [_range()] + _filters(),
			{"selector": "lowest_hp_ally", "range": 4, "max_hp_ratio": 0.7})
	s.add("enemies_around_target", T.ENEMIES_AROUND_TARGET, "当前普攻目标和它周围半径内的敌人",
			[_radius("半径（格），以普攻目标为中心"), _min_count()] + _filters(),
			{"selector": "enemies_around_target", "radius": 1, "min_count": 2})
	s.add("densest_enemies", T.DENSEST_ENEMIES, "范围内周围敌人最多的那个敌人，和它半径内的敌人",
			[_range(), _radius("半径（格），以选中的那个敌人为中心"), _min_count()] + _filters(),
			{"selector": "densest_enemies", "range": 5, "radius": 2, "min_count": 3})
	s.add("allies_around_self", T.ALLIES_AROUND_SELF, "自己和周围半径内的友军",
			[_radius("半径（格），以自己为中心"), _min_count()] + _filters(),
			{"selector": "allies_around_self", "radius": 3})
	_selectors = s
	return s


static func conditions() -> VariantSet:
	if _conditions != null:
		return _conditions
	var s := VariantSet.new("条件", "type", ConditionDef, "只看施法者自身和周围局势，写了多条就要全部满足。目标身上的要求写在 `target` 里。")
	const T := ConditionDef.Type
	s.add("self_hp_below", T.SELF_HP_BELOW, "自己的气血比例低于", [
		_f("ratio", K.FLOAT, "气血比例").req().between(0.01, 1)], {"type": "self_hp_below", "ratio": 0.5})
	s.add("self_hp_above", T.SELF_HP_ABOVE, "自己的气血比例不低于", [
		_f("ratio", K.FLOAT, "气血比例").req().between(0.01, 1)], {"type": "self_hp_above", "ratio": 0.3})
	s.add("enemies_near", T.ENEMIES_NEAR, "自己周围半径内至少有几个敌人", [
		_f("radius", K.INT, "半径（格）").req().between(1, 12),
		_f("count", K.INT, "人数").or_default(1).between(1, 50)], {"type": "enemies_near", "radius": 2, "count": 3})
	s.add("allies_near", T.ALLIES_NEAR, "自己周围半径内至少有几个友军，不算自己", [
		_f("radius", K.INT, "半径（格）").req().between(1, 12),
		_f("count", K.INT, "人数").or_default(1).between(1, 50)], {"type": "allies_near", "radius": 3, "count": 2})
	s.add("self_has_buff", T.SELF_HAS_BUFF, "自己身上有某个 Buff", [
		_f("buff", K.REF, "Buff").refs("buffs").req()], {"type": "self_has_buff", "buff": "buff_kuangbao"})
	s.add("self_no_buff", T.SELF_NO_BUFF, "自己身上没有某个 Buff", [
		_f("buff", K.REF, "Buff").refs("buffs").req()], {"type": "self_no_buff", "buff": "buff_kuangbao"})
	_conditions = s
	return s


static func _power_fields(what: String) -> Array:
	return [
		_f("base", K.FLOAT, "固定部分").or_default(0.0).between(0, 1000000),
		_f("ratio", K.FLOAT, "倍率：%s = base + 施法者的 scale × ratio" % what).or_default(0.0).between(0, 100),
		_f("scale", K.ENUM, "按施法者的哪种攻击算", "scale_stat").one_of(["atk", "iat"]),
	]


static func effects() -> VariantSet:
	if _effects != null:
		return _effects
	var s := VariantSet.new("效果", "op", EffectDef,
			"按顺序对每个选中的目标执行。范围伤害不是单独的效果，用能选出多个目标的选择器就行。效果作用的一方要和选择器选的一方一致。")
	const T := EffectDef.Type
	s.add("damage", T.DAMAGE, "造成伤害，走普攻同一个公式：减防、随机浮动、暴击、增伤减伤都算。`scale` 不写时，外功按 atk、内功按 iat", [
		_f("type", K.ENUM, "external 外功、internal 内功", "damage_type").or_default("external") \
			.one_of(["external", "internal"])] + _power_fields("威力"),
			{"op": "damage", "type": "external", "base": 100, "ratio": 2.0})
	s.add("heal", T.HEAL, "治疗友军。目标缺的气血太少时视为无效目标。`scale` 不写时按 iat", _power_fields("治疗量") + [
		_f("min_missing_ratio", K.FLOAT, "至少缺这么多比例的气血才治").or_default(0.1).between(0, 1)],
			{"op": "heal", "base": 120, "ratio": 1.0})
	s.add("shield", T.SHIELD, "给友军加护盾，先扣护盾再扣气血。一个单位只有一层护盾，新的替换旧的；" \
			+ "旧护盾还剩一半以上时视为无效目标。`scale` 不写时按 iat", _power_fields("护盾值") + [
		_f("duration", K.FLOAT, "持续时间（秒）").or_default(5.0).between(0.5, 600)],
			{"op": "shield", "base": 200, "ratio": 1.5, "scale": "atk", "duration": 6})
	s.add("apply_buff", T.APPLY_BUFF, "加 Buff：debuff 只能给敌人，buff 只能给友军。目标已有同一个 Buff 时叠层并刷新时间；" \
			+ "不能再叠、剩余时间又超过一半时视为无效目标；目标免疫或已被同类控制时，纯控制的 Buff 也视为无效", [
		_f("buff", K.REF, "Buff").refs("buffs").req(),
		_f("stacks", K.INT, "一次加几层").or_default(1).between(1, 20)],
			{"op": "apply_buff", "buff": "buff_dingshen"})
	s.add("remove_buff", T.REMOVE_BUFF, "驱散 / 净化：`kind` 写 buff 是驱散敌人的增益，写 debuff 是净化友军的减益", [
		_f("kind", K.ENUM, "去掉哪一类", "buff_kind").req().one_of(["buff", "debuff"]),
		_f("buff_tag", K.REF, "只去掉带这个状态标签的").refs("tags"),
		_f("count", K.INT, "最多去掉几个").or_default(99).between(1, 99)],
			{"op": "remove_buff", "kind": "debuff", "count": 1})
	s.add("mp_change", T.MP_CHANGE, "增减内力：正数给友军，负数削敌人", [
		_f("amount", K.FLOAT, "变化量").req().between(-1000, 1000)], {"op": "mp_change", "amount": 20})
	s.add("knockback", T.KNOCKBACK, "把敌人从施法者身边推开；撞到墙、别的单位或城门就停下，不会把敌人推上城门", [
		_f("distance", K.INT, "最多推几格").or_default(1).between(1, 5)], {"op": "knockback", "distance": 2})
	s.add("dash_to_target", T.DASH_TO_TARGET, "突进到第一个目标旁边的空格。中间隔着墙、目标身边没有空位、自己被定身时放不出来", [],
			{"op": "dash_to_target"})
	_effects = s
	return s
